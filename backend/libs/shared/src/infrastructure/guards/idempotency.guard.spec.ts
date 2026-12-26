import { Reflector } from '@nestjs/core';
import { IdempotencyGuard } from './idempotency.guard';

const context = () => {
  const response = { setHeader: jest.fn(), status: jest.fn().mockReturnThis(), json: jest.fn(), statusCode: 201 };
  const request = {
    headers: { 'idempotency-key': 'k1' },
    user: { userId: 'u1' },
    method: 'POST',
    baseUrl: '',
    path: '/api/v1/wallet/purchases',
    body: { skuCode: 'PLUS_1_MONTH' },
  };
  return {
    getHandler: () => context,
    getClass: () => context,
    switchToHttp: () => ({ getRequest: () => request, getResponse: () => response }),
  } as any;
};

describe('IdempotencyGuard', () => {
  it('does not run the operation when Redis cannot say who owns the key', async () => {
    // RedisService turns a dropped connection into false / null.
    const redis = { isAvailable: true, setNx: async () => false, get: async () => null };
    const guard = new IdempotencyGuard(new Reflector(), redis as any);
    await expect(guard.canActivate(context())).rejects.toMatchObject({ code: 'REQUEST_IN_PROGRESS', statusCode: 409 });
  });

  it('lets the first request through and blocks its twin', async () => {
    const store = new Map<string, string>();
    const redis = {
      isAvailable: true,
      setNx: async (k: string, v: string) => !store.has(k) && Boolean(store.set(k, v)),
      get: async (k: string) => store.get(k) ?? null,
    };
    const guard = new IdempotencyGuard(new Reflector(), redis as any);
    await expect(guard.canActivate(context())).resolves.toBe(true);
    await expect(guard.canActivate(context())).rejects.toMatchObject({ code: 'REQUEST_IN_PROGRESS' });
  });
});
