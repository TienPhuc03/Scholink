import { Controller, Get, NotFoundException, ServiceUnavailableException } from '@nestjs/common';
import { ApiTags, ApiOperation, ApiResponse } from '@nestjs/swagger';
import { createConnection } from 'node:net';
import { Public, RedisService } from '@shared';
import { MICROSERVICE_ROUTES } from './proxy.middleware';

export const GRPC_ROUTING_TABLE = Object.freeze([
  {
    prefix: '/api/v1/auth',
    service: 'IdentityGrpcService',
    transport: 'gRPC',
    defaultTarget: 'localhost:50051',
  },
  {
    prefix: '/api/v1/profiles',
    service: 'IdentityGrpcService',
    transport: 'gRPC',
    defaultTarget: 'localhost:50051',
  },
  {
    prefix: '/api/v1/opportunities',
    service: 'OpportunityGrpcService',
    transport: 'gRPC',
    defaultTarget: 'localhost:50052',
  },
  {
    prefix: '/api/v1/applications',
    service: 'OpportunityGrpcService',
    transport: 'gRPC',
    defaultTarget: 'localhost:50052',
  },
  {
    prefix: '/api/v1/teams',
    service: 'CollaborationGrpcService',
    transport: 'gRPC',
    defaultTarget: 'localhost:50053',
  },
  {
    prefix: '/api/v1/chats',
    service: 'CollaborationGrpcService',
    transport: 'gRPC',
    defaultTarget: 'localhost:50053',
  },
  {
    prefix: '/api/v1/wallets',
    service: 'BillingGrpcService',
    transport: 'gRPC',
    defaultTarget: 'localhost:50054',
  },
  {
    prefix: '/api/v1/notifications',
    service: 'NotificationGrpcService',
    transport: 'gRPC',
    defaultTarget: 'localhost:50055',
  },
]);

@ApiTags('Gateway Health')
@Controller()
export class HealthController {
  constructor(private readonly redis: RedisService) {}

  @Public()
  @Get(['health', 'api/v1/health'])
  @ApiOperation({ summary: 'Kiểm tra trạng thái API Gateway và cấu hình Microservices' })
  @ApiResponse({ status: 200, description: 'Gateway hoạt động bình thường' })
  check() {
    const status = {
      status: 'ok',
      service: 'api-gateway',
      timestamp: new Date().toISOString(),
      uptime: process.uptime(),
    };
    if (process.env.NODE_ENV === 'production') return status;

    return {
      ...status,
      port: Number(process.env.GATEWAY_PORT || 3000),
      microservices: {
        identity: process.env.IDENTITY_SERVICE_URL || 'http://localhost:3001',
        opportunity: process.env.OPPORTUNITY_SERVICE_URL || 'http://localhost:3002',
        collaboration: process.env.COLLABORATION_SERVICE_URL || 'http://localhost:3003',
        billing: process.env.BILLING_SERVICE_URL || 'http://localhost:3004',
        notification: process.env.NOTIFICATION_SERVICE_URL || 'http://localhost:3005',
      },
      grpcMicroservices: {
        identity: process.env.IDENTITY_GRPC_URL || 'localhost:50051',
        opportunity: process.env.OPPORTUNITY_GRPC_URL || 'localhost:50052',
        collaboration: process.env.COLLABORATION_GRPC_URL || 'localhost:50053',
        billing: process.env.BILLING_GRPC_URL || 'localhost:50054',
        notification: process.env.NOTIFICATION_GRPC_URL || 'localhost:50055',
      },
    };
  }

  @Public()
  @Get(['routes', 'api/v1/routes'])
  @ApiOperation({ summary: 'Xem bảng định tuyến của API Gateway' })
  @ApiResponse({ status: 200, description: 'Danh sách các tiền tố route và microservice phụ trách' })
  getRoutes() {
    if (process.env.NODE_ENV === 'production') throw new NotFoundException();
    return {
      gatewayPort: Number(process.env.GATEWAY_PORT || 3000),
      httpRoutes: MICROSERVICE_ROUTES.map((r) => ({
        prefix: r.prefix,
        service: r.serviceName,
        targetUrl: r.getTargetUrl(),
        defaultPort: r.defaultPort,
      })),
      grpcRoutes: GRPC_ROUTING_TABLE,
    };
  }

  @Public()
  @Get(['ready', 'api/v1/ready'])
  async readiness() {
    const targets = new Set([
      process.env.OPPORTUNITY_SERVICE_URL || 'http://localhost:3002',
      ...MICROSERVICE_ROUTES.map((route) => route.getTargetUrl()),
    ]);
    const reachable = await Promise.all([...targets].map((target) => this.canConnect(target)));
    if (!this.redis.isAvailable || reachable.includes(false)) {
      throw new ServiceUnavailableException('Gateway dependencies are unavailable');
    }
    return { status: 'ready' };
  }

  private async canConnect(target: string): Promise<boolean> {
    try {
      const url = new URL(target);
      const port = Number(url.port || (url.protocol === 'https:' ? 443 : 80));
      return await new Promise<boolean>((resolve) => {
        const socket = createConnection({ host: url.hostname, port });
        const finish = (reachable: boolean) => {
          socket.destroy();
          resolve(reachable);
        };
        socket.setTimeout(1200);
        socket.once('connect', () => finish(true));
        socket.once('timeout', () => finish(false));
        socket.once('error', () => finish(false));
      });
    } catch {
      return false;
    }
  }
}
