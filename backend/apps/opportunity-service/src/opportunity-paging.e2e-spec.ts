/**
 * Paging of the public list against a real MongoDB, whose sort and cursor filter must agree.
 *
 * Run: `pnpm run test:race` (uses MONGODB_URI or localhost:27017). It works in its own database
 * `scholink_race_paging`, dropped before and after the run.
 */
import mongoose, { Connection } from 'mongoose';
import { OpportunityUseCase } from './application/use-cases/opportunity.use-case';
import { MongooseOpportunityRepository } from './infrastructure/persistence/opportunity.repository';
import { OpportunitySchema } from './infrastructure/persistence/opportunity.schema';

jest.setTimeout(60_000);
let conn: Connection;

beforeAll(async () => {
  conn = await mongoose
    .createConnection(process.env.MONGODB_URI || 'mongodb://localhost:27017', {
      dbName: 'scholink_race_paging',
      directConnection: true,
    })
    .asPromise();
  await conn.dropDatabase();
});

afterAll(async () => {
  await conn.dropDatabase();
  await conn.close();
});

it('shows every opportunity exactly once when promoted ones have late deadlines', async () => {
  const model = conn.model('OpportunityModel', OpportunitySchema);
  await model.create(
    Array.from({ length: 11 }, (_, i) => ({
      id: `opp_${i}`,
      type: 'SCHOLARSHIP',
      title: `Opportunity ${i}`,
      slug: `opp-${i}`,
      description: 'd',
      organizerName: 'o',
      applyMode: 'IN_APP',
      status: 'PUBLISHED',
      timezone: 'Asia/Ho_Chi_Minh',
      registerDeadline: new Date(Date.now() + (i + 1) * 86_400_000),
      isPromoted: i >= 7,
      version: 1,
    })) as any,
  );
  const useCase = new OpportunityUseCase(new MongooseOpportunityRepository(model as any));
  const seen: string[] = [];
  let cursor: string | undefined;
  do {
    const page = await useCase.list({ limit: 3, cursor } as any);
    seen.push(...page.items.map((o) => o.id as string));
    cursor = page.nextCursor ?? undefined;
  } while (cursor && seen.length < 40);
  expect(seen).toEqual([7, 8, 9, 10, 0, 1, 2, 3, 4, 5, 6].map((i) => `opp_${i}`));
});
