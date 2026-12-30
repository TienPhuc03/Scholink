import { join } from 'path';
import { ClientGrpc, ClientProxyFactory, MicroserviceOptions, Transport } from '@nestjs/microservices';
import { Test } from '@nestjs/testing';
import { firstValueFrom } from 'rxjs';
import { ChatUseCase } from '../application/use-cases/chat.use-case';
import { TeamUseCase } from '../application/use-cases/team.use-case';
import { COLLABORATION_GRPC_LOADER, CollaborationGrpcController } from './collaboration-grpc.controller';

describe('CollaborationGrpcController over a real gRPC connection', () => {
  it('receives every field Opportunity sends and answers with fields it can read', async () => {
    const teams = {
      validateReservation: jest.fn().mockResolvedValue({ isValid: true, status: 'VALID', errorCode: '' }),
      confirmSubmission: jest.fn().mockResolvedValue({ status: 'CONFIRMED' }),
    };
    const module = await Test.createTestingModule({
      controllers: [CollaborationGrpcController],
      providers: [{ provide: TeamUseCase, useValue: teams }, { provide: ChatUseCase, useValue: {} }],
    }).compile();
    const options = {
      package: 'collaboration',
      protoPath: join(process.cwd(), 'proto/collaboration.proto'),
      url: '127.0.0.1:50993',
    };
    const server = module.createNestMicroservice<MicroserviceOptions>({
      transport: Transport.GRPC,
      options: { ...options, loader: COLLABORATION_GRPC_LOADER },
    });
    await server.listen();
    // Same options as opportunity-service.module.ts.
    const client = ClientProxyFactory.create({
      transport: Transport.GRPC,
      options: { ...options, loader: { keepCase: true } },
    }) as unknown as ClientGrpc & { close(): void };
    try {
      const grpc = client.getService<any>('CollaborationGrpcService');
      const check: any = await firstValueFrom(grpc.validateReservation({ team_id: 't1', fencing_token: 7, roster_version: 3 }));
      expect(teams.validateReservation).toHaveBeenCalledWith('t1', 7, 3);
      expect(check.is_valid).toBe(true);
      const done: any = await firstValueFrom(grpc.confirmSubmission({ team_id: 't1', reservation_id: 'res_1', fencing_token: 7 }));
      expect(teams.confirmSubmission).toHaveBeenCalledWith('res_1', 7);
      expect(done.success).toBe(true);
    } finally {
      client.close();
      await server.close();
    }
  });
});
