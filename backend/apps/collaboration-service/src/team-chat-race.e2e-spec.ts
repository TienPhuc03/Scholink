/**
 * Concurrency checks of teams and chat against a real MongoDB replica set, where the optimistic
 * lock, unique indexes and write conflicts are the ones production uses.
 *
 * Run: `pnpm run test:race` (needs MongoDB rs0; uses MONGODB_URI or localhost:27017). It works in
 * its own database `scholink_race_collab`, dropped before and after the run.
 */
import mongoose, { Connection } from 'mongoose';
import { TeamUseCase } from './application/use-cases/team.use-case';
import { Team } from './domain/team.entity';
import { ChatRoom } from './domain/chat.entity';
import { JoinRequest } from './domain/join-request.entity';
import { MongooseTeamRepository } from './infrastructure/persistence/team.repository';
import { MongooseChatRepository } from './infrastructure/persistence/chat.repository';
import {
  ActiveMembershipSchema,
  JoinRequestSchema,
  SubmissionReservationSchema,
  TeamSchema,
} from './infrastructure/persistence/team.schema';
import {
  ChatRoomSchema,
  MessageSchema,
  OutboxSchema,
  ReadReceiptSchema,
} from './infrastructure/persistence/chat.schema';

jest.setTimeout(120_000);

const URI = process.env.MONGODB_URI || 'mongodb://localhost:27017';

let conn: Connection;
let teams: MongooseTeamRepository;
let chat: MongooseChatRepository;
let useCase: TeamUseCase;

beforeAll(async () => {
  conn = await mongoose
    .createConnection(URI, { dbName: 'scholink_race_collab', directConnection: true })
    .asPromise();
  await conn.dropDatabase();
  const team = conn.model('TeamModel', TeamSchema);
  const membership = conn.model('ActiveMembershipModel', ActiveMembershipSchema);
  const joinRequest = conn.model('JoinRequestModel', JoinRequestSchema);
  const reservation = conn.model('SubmissionReservationModel', SubmissionReservationSchema);
  const room = conn.model('ChatRoomModel', ChatRoomSchema);
  const message = conn.model('MessageModel', MessageSchema);
  const outbox = conn.model('OutboxModel', OutboxSchema);
  const receipt = conn.model('ReadReceiptModel', ReadReceiptSchema);
  await Promise.all([team, membership, joinRequest, reservation, room, message, outbox, receipt].map((m: any) => m.init()));
  const any = (m: unknown) => m as any;
  teams = new MongooseTeamRepository(conn, any(team), any(membership), any(joinRequest), any(reservation), any(room), any(outbox));
  chat = new MongooseChatRepository(conn, any(room), any(message), any(outbox), any(receipt));
  useCase = new TeamUseCase(teams, chat);
});

afterAll(async () => {
  await conn.dropDatabase();
  await conn.close();
});

async function createTeam(leader: string, competitionId: string) {
  return useCase.createTeam(leader, { competitionId, name: 'Race team', minSize: 2, maxSize: 5 });
}

async function apply(teamId: string, competitionId: string, applicantId: string) {
  const request = new JoinRequest(`req_${teamId}_${applicantId}`, {
    teamId,
    competitionId,
    applicantId,
    status: 'PENDING',
    appliedAt: new Date(),
  });
  await teams.saveJoinRequest(request);
  return request.id;
}

describe('Team roster under concurrency', () => {
  it('never drops a member when two applicants are accepted at once', async () => {
    for (let round = 0; round < 15; round++) {
      const comp = `comp_accept_${round}`;
      const { id } = await createTeam('leader', comp);
      const requests = await Promise.all(['a', 'b'].map((s) => apply(id, comp, s)));

      const results = await Promise.allSettled(
        requests.map((r) => useCase.reviewJoinRequest(id, r, 'leader', { decision: 'ACCEPT' })),
      );

      const accepted = ['a', 'b'].filter((_, i) => results[i].status === 'fulfilled');
      const roster = (await teams.findById(id))!.members.map((m) => m.studentId);
      expect(accepted.length).toBeGreaterThan(0);
      expect(roster.sort()).toEqual(['leader', ...accepted].sort());
    }
  });

  it('refuses an update based on a stale copy of the team', async () => {
    const { id } = await createTeam('leader', 'comp_stale');
    const first = (await teams.findById(id))!;
    const second = (await teams.findById(id))!;
    first.updateInfo({ name: 'First edit' });
    second.updateInfo({ name: 'Second edit' });
    await teams.update(first);
    await expect(teams.update(second)).rejects.toMatchObject({ code: 'STATE_CONFLICT' });
    expect((await teams.findById(id))!.props.name).toBe('First edit');
  });

  it('still edits, accepts and submits for teams stored before they had a version', async () => {
    const team = await createTeam('stu_old', 'comp_old');
    const stripVersion = () => conn.collection('teams').updateOne({ id: team.id }, { $unset: { version: '' } });
    await stripVersion();
    await useCase.reviewJoinRequest(team.id, await apply(team.id, 'comp_old', 'stu_old_2'), 'stu_old', { decision: 'ACCEPT' });
    expect((await teams.findById(team.id)).members).toHaveLength(2);
    await stripVersion();
    await useCase.updateTeam(team.id, 'stu_old', { name: 'Renamed' });
    expect((await teams.findById(team.id)).props.name).toBe('Renamed');
    await stripVersion();
    const loaded = await teams.findById(team.id);
    const locked = await teams.conditionalPrepareSubmission(team.id, 'stu_old', 'res_old', loaded.version, 1, loaded.rosterVersion + 1);
    expect(locked?.status).toBe('SUBMITTING');
  });

  it('leaves no ghost team when a student creates two teams at once', async () => {
    for (let round = 0; round < 10; round++) {
      const comp = `comp_create_${round}`;
      const results = await Promise.allSettled([createTeam('solo', comp), createTeam('solo', comp)]);
      expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
      expect(results.find((r) => r.status === 'rejected')).toMatchObject({ reason: { code: 'STATE_CONFLICT' } });
      expect(await teams.findManyByCompetition(comp)).toHaveLength(1);
    }
  });
});

describe('Chat under concurrency', () => {
  const newRoom = async (id: string, participants: string[]) =>
    chat.saveRoom(new ChatRoom(id, { type: 'DIRECT', participants, lastSeq: 0 }));

  it('accepts simultaneous messages in one room, each with its own seq', async () => {
    await newRoom('room_burst', ['a', 'b']);
    const sent = await Promise.allSettled(
      Array.from({ length: 60 }, (_, i) =>
        chat.saveMessageWithOutboxInTransaction('room_burst', i % 2 ? 'a' : 'b', `m${i}`, `c${i}`),
      ),
    );
    expect(sent.filter((r) => r.status === 'rejected')).toEqual([]);
    const seqs = (await chat.findMessagesByRoom('room_burst', undefined, 100)).map((m) => m.seq);
    expect(seqs).toEqual(Array.from({ length: 60 }, (_, i) => i + 1));
  });

  it('keeps the message counter when a member leaves while others are chatting', async () => {
    await newRoom('room_leave', ['a', 'b']);
    const stale = (await chat.findRoomById('room_leave'))!;
    await chat.saveMessageWithOutboxInTransaction('room_leave', 'a', 'hello', 'c1');
    stale.removeParticipant('b');
    await chat.updateRoom(stale);
    const room = (await chat.findRoomById('room_leave'))!;
    expect(room.lastSeq).toBe(1);
    expect([...room.participants]).toEqual(['a']);
  });

  it('opens a long room at the newest messages and pages back with beforeSeq', async () => {
    await newRoom('room_long', ['a']);
    for (let i = 1; i <= 7; i++) await chat.saveMessageWithOutboxInTransaction('room_long', 'a', `m${i}`, `c${i}`);
    const seqs = async (afterSeq?: number, beforeSeq?: number) =>
      (await (chat as any).findMessagesByRoom('room_long', afterSeq, 3, beforeSeq)).map((m: any) => m.seq);
    expect(await seqs()).toEqual([5, 6, 7]);
    expect(await seqs(undefined, 5)).toEqual([2, 3, 4]);
    expect(await seqs(2)).toEqual([3, 4, 5]);
  });
});
