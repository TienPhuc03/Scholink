import { userPushTopic } from '../../notification-service/src/infrastructure/push/mqtt-push.publisher';
import { ConfigService } from '@nestjs/config';
import { Reflector } from '@nestjs/core';
import { ROLES_KEY } from '@shared';
import { TeamUseCase } from './application/use-cases/team.use-case';
import { ChatUseCase } from './application/use-cases/chat.use-case';
import { CreateTeamDtoSchema } from './application/dtos/collaboration.dto';
import { ChatOutboxWorkerService } from './infrastructure/workers/chat-outbox-worker.service';
import { TeamController } from './presentation/team.controller';
import { ChatController } from './presentation/chat.controller';
import { SubmissionReservation } from './domain/reservation.entity';
import { Team, TeamStatus } from './domain/team.entity';

const team = (status: TeamStatus = 'ACTIVE', currentReservationId?: string) =>
  new Team('t1', {
    competitionId: 'comp',
    name: 'Team',
    leaderId: 'leader',
    minSize: 2,
    maxSize: 4,
    status,
    rosterVersion: 1,
    fencingToken: 1,
    currentReservationId,
    members: ['leader', 'mate', 'third'].map((studentId, i) => ({
      studentId,
      role: i === 0 ? 'LEADER' : 'MEMBER',
      joinedAt: new Date(),
    })),
  });

const repo = (t: Team) => ({
  findById: jest.fn().mockResolvedValue(t),
  update: jest.fn(),
  deleteActiveMembership: jest.fn(),
  findActiveReservationByTeam: jest.fn().mockResolvedValue(null),
  updateReservation: jest.fn(),
  findReservationById: jest.fn().mockResolvedValue(
    new SubmissionReservation('res', {
      teamId: 't1',
      competitionId: 'comp',
      fencingToken: 1,
      rosterVersion: 1,
      members: ['leader', 'mate', 'third'],
      leaseExpiresAt: new Date(Date.now() + 60_000),
      status: 'PENDING',
      consents: [],
    }),
  ),
});

describe('Who may touch a team', () => {
  it('leaving a team you are not in keeps your membership of another team', async () => {
    const teams = repo(team());
    const useCase = new TeamUseCase(teams as any, {} as any);
    await expect(useCase.leaveTeam('t1', 'outsider')).rejects.toMatchObject({ statusCode: 403 });
    expect(teams.deleteActiveMembership).not.toHaveBeenCalled();
  });

  it('only the leader (or an admin) releases a submission session', async () => {
    const teams = repo(team('SUBMITTING', 'res'));
    const controller = new TeamController(new TeamUseCase(teams as any, {} as any));
    const as = (userId: string, role = 'STUDENT') => ({ user: { userId, role } }) as any;

    await expect(controller.abortSubmission(as('mate'), 'res')).rejects.toMatchObject({ statusCode: 403 });
    expect(teams.updateReservation).not.toHaveBeenCalled();
    await expect(controller.abortSubmission(as('leader'), 'res')).resolves.toMatchObject({ status: 'ABORTED', teamStatus: 'ACTIVE' });
    await expect(controller.abortSubmission(as('root', 'ADMIN'), 'res')).resolves.toMatchObject({ status: 'ABORTED' });
  });

  it('aborting does not rewrite a team that is no longer in that session', async () => {
    const teams = repo(team('ACTIVE'));
    await new TeamUseCase(teams as any, {} as any).abortSubmission('res');
    expect(teams.update).not.toHaveBeenCalled();
  });

  it('students cannot mark a team as submitted', () => {
    expect(new Reflector().get(ROLES_KEY, TeamController.prototype.confirmSubmission)).toEqual(['ADMIN']);
  });
});

describe('Team size', () => {
  it('rejects a minimum above the maximum', () => {
    const dto = { competitionId: 'c', name: 'Team', minSize: 5, maxSize: 3 };
    expect(CreateTeamDtoSchema.safeParse(dto).success).toBe(false);
    expect(() => team().updateInfo({ minSize: 5 })).toThrow('tối thiểu');
  });

  it('cannot shrink below the members it already has', () => {
    expect(() => team().updateInfo({ maxSize: 2 })).toThrow('3 thành viên');
    expect(team().updateInfo({ maxSize: 3 })).toBeUndefined();
  });
});

describe('Chat access', () => {
  it('refuses a direct room without a target user', async () => {
    await expect(new ChatUseCase({} as any, {} as any).createDirectRoom('me', undefined as any)).rejects.toMatchObject({
      statusCode: 400,
    });
  });

  it('does not accept a refresh token as the MQTT password', async () => {
    const jwt = { verify: () => ({ sub: 'u1', typ: 'refresh' }) };
    const controller = new ChatController({} as any, jwt as any);
    expect(await controller.mqttAuth({ username: 'u1', password: 'token' })).toEqual({ result: 'deny' });
  });

  it('MQTT: only the exact service password gets the publisher role', async () => {
    const jwt = { verify: () => ({ sub: 'scholink-backend', typ: 'access' }) };
    const controller = new ChatController({} as any, jwt as any);
    const original = process.env;
    process.env = { ...original, MQTT_USERNAME: 'scholink-backend', MQTT_PASSWORD: 'service-secret' };
    try {
      expect(await controller.mqttAuth({ username: 'scholink-backend', password: 'service-secret' })).toEqual({
        result: 'allow',
        is_superuser: true,
      });
      expect(await controller.mqttAuth({ username: 'scholink-backend', password: 'token' })).toEqual({ result: 'deny' });
    } finally {
      process.env = original;
    }
  });

  it('MQTT: a user reads their own push topic only, and never publishes', async () => {
    const chat = new ChatUseCase({ findRoomById: async () => null } as any, {} as any);
    const may = async (topic: string, action: 'subscribe' | 'publish') =>
      (await chat.validateMqttAcl('u1', topic, action)).allowed;
    expect(await may(userPushTopic('u1'), 'subscribe')).toBe(true);
    expect(await may(userPushTopic('u2'), 'subscribe')).toBe(false);
    expect(await may('users/+/notifications', 'subscribe')).toBe(false);
    expect(await may('scholink/rooms/+/messages', 'subscribe')).toBe(false);
    expect(await may('#', 'subscribe')).toBe(false);
    expect(await may(userPushTopic('u1'), 'publish')).toBe(false);
  });
});

describe('Team notifications', () => {
  const originalEnv = process.env.NODE_ENV;
  afterEach(() => {
    process.env.NODE_ENV = originalEnv;
    jest.restoreAllMocks();
  });

  it.each([
    ['the service is down', () => Promise.reject(new Error('ECONNREFUSED'))],
    ['the service answers 500', () => Promise.resolve(new Response('', { status: 500 }))],
  ])('stays in the outbox for a retry when %s', async (_name, reply) => {
    process.env.NODE_ENV = 'development';
    jest.spyOn(global, 'fetch').mockImplementation(reply as any);
    const chatRepo = {
      findPendingOutboxEvents: jest.fn().mockResolvedValue([
        { id: 'evt', aggregateType: 'TEAM', eventType: 'TEAM_JOIN_REQUEST', retryCount: 0, payload: { userId: 'leader' } },
      ]),
      markOutboxPublished: jest.fn(),
      markOutboxFailed: jest.fn(),
    };
    await new ChatOutboxWorkerService(chatRepo as any, new ConfigService({})).processOutboxBatch();
    expect(chatRepo.markOutboxPublished).not.toHaveBeenCalled();
    expect(chatRepo.markOutboxFailed).toHaveBeenCalledTimes(1);
  });
});

describe('Submission interrupted between the reservation and the team', () => {
  it.each(['confirm', 'abort'] as const)('a repeated %s finishes the team instead of leaving it SUBMITTING', async (action) => {
    let teamStatus = 'SUBMITTING';
    const finish = (status: string) => () => (teamStatus = status);
    const repo = {
      findReservationById: async () => ({ id: 'res_1', teamId: 't1', status: action === 'confirm' ? 'CONFIRMED' : 'ABORTED' }),
      findById: async () => ({
        id: 't1',
        currentReservationId: 'res_1',
        get status() {
          return teamStatus;
        },
        confirmSubmission: finish('SUBMITTED'),
        abortSubmission: finish('ACTIVE'),
      }),
      update: jest.fn(),
    };
    const useCase = new TeamUseCase(repo as any, {} as any, {} as any);
    const res = await (action === 'confirm' ? useCase.confirmSubmission('res_1') : useCase.abortSubmission('res_1'));
    expect(res.teamStatus).toBe(action === 'confirm' ? 'SUBMITTED' : 'ACTIVE');
    expect(repo.update).toHaveBeenCalledTimes(1);
  });
});
