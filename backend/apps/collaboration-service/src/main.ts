import { NestFactory } from '@nestjs/core';
import { Logger } from '@nestjs/common';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { MicroserviceOptions, Transport } from '@nestjs/microservices';
import * as path from 'path';
import { json, urlencoded } from 'express';
import { CollaborationServiceModule } from './collaboration-service.module';
import { COLLABORATION_GRPC_LOADER } from './presentation/collaboration-grpc.controller';
import { GlobalExceptionFilter, CorrelationIdInterceptor } from '@shared';

async function bootstrap() {
  const logger = new Logger('CollaborationMicroservice');
  const app = await NestFactory.create(CollaborationServiceModule);

  app.use(json({ limit: '15mb' }));
  app.use(urlencoded({ extended: true, limit: '15mb' }));
  app.enableCors({ origin: '*' });
  app.useGlobalInterceptors(new CorrelationIdInterceptor());
  app.useGlobalFilters(new GlobalExceptionFilter());
  app.enableShutdownHooks();

  // Connect gRPC Transport for High-Load East-West Communication
  const grpcPort = process.env.COLLABORATION_GRPC_PORT || 50053;
  // gRPC has no login check: on a developer's Wi-Fi only this machine may call it.
  const grpcHost = process.env.NODE_ENV === 'production' ? '0.0.0.0' : '127.0.0.1';
  const protoPath = path.join(process.cwd(), 'proto/collaboration.proto');

  app.connectMicroservice<MicroserviceOptions>({
    transport: Transport.GRPC,
    options: {
      package: 'collaboration',
      protoPath,
      loader: COLLABORATION_GRPC_LOADER,
      url: `${grpcHost}:${grpcPort}`,
    },
  });

  const config = new DocumentBuilder()
    .setTitle('Collaboration Microservice (Port 3003 & gRPC 50053)')
    .setDescription('Dịch vụ quản lý đội thi (Team-Up), ghép đội, phòng chat đội, Roster Freeze và gRPC endpoint.')
    .setVersion('3.2')
    .addBearerAuth()
    .build();

  const document = SwaggerModule.createDocument(app, config);
  SwaggerModule.setup('docs', app, document);

  await app.startAllMicroservices();

  const port = process.env.COLLABORATION_SERVICE_PORT || 3003;
  await app.listen(port);
  logger.log(`🚀 Collaboration Microservice HTTP running on: http://localhost:${port}`);
  logger.log(`⚡ Collaboration Microservice gRPC running on: ${grpcHost}:${grpcPort}`);
  logger.log(`📚 Collaboration Swagger UI: http://localhost:${port}/docs`);
}

bootstrap();
