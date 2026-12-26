/**
 * Wallet and purchase rules against a real MongoDB replica set (transactions, unique indexes).
 *
 * Run: `pnpm run test:race` (needs MongoDB rs0; uses MONGODB_URI or localhost:27017). It works in
 * its own database `scholink_race_billing`, dropped before and after the run.
 */
import mongoose, { Connection } from 'mongoose';
import { WalletUseCase } from './application/use-cases/wallet.use-case';
import { MongooseWalletRepository } from './infrastructure/persistence/wallet.repository';
import { MongoosePaymentRepository } from './infrastructure/persistence/payment.repository';
import { WalletSchema } from './infrastructure/persistence/wallet.schema';
import {
  HoldSchema,
  LedgerEntrySchema,
  PaymentOrderSchema,
  PurchaseSchema,
} from './infrastructure/persistence/payment.schema';

jest.setTimeout(120_000);

const DAY = 24 * 60 * 60 * 1000;
let conn: Connection;
let wallets: MongooseWalletRepository;
let billing: WalletUseCase;
let payos: { queryOrder: jest.Mock; verifyWebhook: jest.Mock; createPayment: jest.Mock };

beforeAll(async () => {
  conn = await mongoose
    .createConnection(process.env.MONGODB_URI || 'mongodb://localhost:27017', {
      dbName: 'scholink_race_billing',
      directConnection: true,
    })
    .asPromise();
  await conn.dropDatabase();
  const wallet = conn.model('WalletModel', WalletSchema);
  const order = conn.model('PaymentOrderModel', PaymentOrderSchema);
  const purchase = conn.model('PurchaseModel', PurchaseSchema);
  const hold = conn.model('HoldModel', HoldSchema);
  const ledger = conn.model('LedgerEntryModel', LedgerEntrySchema);
  await Promise.all([wallet, order, purchase, hold, ledger].map((m: any) => m.init()));
  const any = (m: unknown) => m as any;
  payos = {
    createPayment: jest.fn().mockResolvedValue({ checkoutUrl: 'https://pay', qrCode: 'qr' }),
    verifyWebhook: jest.fn(),
    queryOrder: jest.fn(),
  };
  wallets = new MongooseWalletRepository(any(wallet));
  billing = new WalletUseCase(
    wallets,
    new MongoosePaymentRepository(any(order)),
    any({ getAdapter: () => payos }),
    any(purchase),
    any(hold),
    any(ledger),
    conn,
  );
});

afterAll(async () => {
  await conn.dropDatabase();
  await conn.close();
});

const daysLeft = (iso: string | null) => Math.round((new Date(iso!).getTime() - Date.now()) / DAY);
const buy = (user: string, skuCode: any) => billing.purchaseSku(user, { skuCode, priceVersion: 1 });

describe('Wallet', () => {
  it('opens a new wallet once when the app asks twice at the same time', async () => {
    const seen = await Promise.all(Array.from({ length: 6 }, () => billing.getMyWallet('new_user')));
    expect(seen.map((w) => w.balanceVnd)).toEqual([0, 0, 0, 0, 0, 0]);
  });
});

describe('Buying a plan', () => {
  it('adds a renewal to the time that is left', async () => {
    await wallets.creditAtomically('renew', 1_000_000);
    await buy('renew', 'PLUS_1_YEAR');
    const second = await buy('renew', 'PLUS_1_MONTH');
    expect(daysLeft(second.expiresAt)).toBe(395);
    expect(daysLeft((await billing.getMyEntitlements('renew')).entitlements.plusExpiresAt)).toBe(395);
  });

  it('counts both of two simultaneous renewals', async () => {
    await wallets.creditAtomically('double', 1_000_000);
    await Promise.all([buy('double', 'PLUS_1_MONTH'), buy('double', 'PLUS_1_MONTH')]);
    expect(daysLeft((await billing.getMyEntitlements('double')).entitlements.plusExpiresAt)).toBe(60);
    expect((await billing.getMyWallet('double')).balanceVnd).toBe(1_000_000 - 2 * 49_000);
  });

  it('does not charge twice for the permanent badge', async () => {
    await wallets.creditAtomically('badge', 100_000);
    await buy('badge', 'VERIFICATION_BADGE');
    await expect(buy('badge', 'VERIFICATION_BADGE')).rejects.toMatchObject({ statusCode: 409 });
    expect((await billing.getMyWallet('badge')).balanceVnd).toBe(71_000);
  });
});

describe('Money that arrives late', () => {
  const paid = (orderCode: number) => ({ isValid: true, status: 'SUCCEEDED', orderCode, amountVnd: 50_000 });

  it('reconciles an order that expired before the payment was seen', async () => {
    const order = await billing.createTopupOrder('late', { amountVnd: 50_000, provider: 'PAYOS' });
    await conn.collection('payment_orders').updateOne({ id: order.orderId }, { $set: { status: 'EXPIRED' } });
    payos.queryOrder.mockResolvedValue(paid(order.orderCode!));
    await expect(billing.reconcileOrder(order.orderId, 'late')).resolves.toMatchObject({ reconciled: true, newBalanceVnd: 50_000 });
  });

  it('credits a verified payment of a cancelled order, once', async () => {
    const order = await billing.createTopupOrder('cancelled', { amountVnd: 50_000, provider: 'PAYOS' });
    await conn.collection('payment_orders').updateOne({ id: order.orderId }, { $set: { status: 'CANCELLED' } });
    payos.verifyWebhook.mockResolvedValue(paid(order.orderCode!));
    await Promise.all([billing.handleWebhook('PAYOS', {}), billing.handleWebhook('PAYOS', {})]);
    expect((await billing.getMyWallet('cancelled')).balanceVnd).toBe(50_000);
  });
});
