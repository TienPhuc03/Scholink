import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { ClientSession, Model } from 'mongoose';
import { IPaymentRepository } from '../../domain/ports/payment.repository.port';
import { PaymentOrder, PaymentStatus } from '../../domain/payment.entity';
import { PaymentOrderModel, PaymentOrderDocument } from './payment.schema';

@Injectable()
export class MongoosePaymentRepository implements IPaymentRepository, OnModuleInit {
  private readonly logger = new Logger(MongoosePaymentRepository.name);

  constructor(
    @InjectModel(PaymentOrderModel.name) private readonly model: Model<PaymentOrderDocument>,
  ) {}

  async onModuleInit(): Promise<void> {
    if (process.env.NODE_ENV === 'test') return;
    try {
      const indexes = await this.model.collection.indexes();
      const legacyIdx = indexes.find(
        (idx) => idx.name === 'provider_1_merchantOrderId_1' && !idx.partialFilterExpression,
      );
      if (legacyIdx) {
        await this.model.collection.dropIndex('provider_1_merchantOrderId_1');
        await this.model.syncIndexes();
        this.logger.log('Đã nâng cấp index provider_1_merchantOrderId_1 sang partialFilterExpression.');
      }
    } catch (err: unknown) {
      const msg = err instanceof Error ? err.message : String(err);
      this.logger.warn(`Không thể đồng bộ index payment_orders: ${msg}`);
    }
  }

  async findById(id: string): Promise<PaymentOrder | null> {
    const doc = await this.model.findOne({ id }).exec();
    if (!doc) return null;
    return new PaymentOrder(doc.id, {
      userId: doc.userId,
      amountVnd: doc.amountVnd,
      provider: doc.provider,
      orderCode: doc.orderCode,
      checkoutUrl: doc.checkoutUrl,
      qrCode: doc.qrCode,
      status: doc.status as PaymentStatus,
      idempotencyKey: doc.idempotencyKey,
      version: doc.version,
    });
  }

  async findByOrderCode(orderCode: number): Promise<PaymentOrder | null> {
    const doc = await this.model.findOne({ orderCode }).exec();
    if (!doc) return null;
    return new PaymentOrder(doc.id, {
      userId: doc.userId,
      amountVnd: doc.amountVnd,
      provider: doc.provider,
      orderCode: doc.orderCode,
      checkoutUrl: doc.checkoutUrl,
      qrCode: doc.qrCode,
      status: doc.status as PaymentStatus,
      idempotencyKey: doc.idempotencyKey,
      version: doc.version,
    });
  }

  async save(order: PaymentOrder): Promise<void> {
    await this.model.create({
      id: order.id,
      userId: order.userId,
      amountVnd: order.amountVnd,
      provider: order.props.provider,
      orderCode: order.props.orderCode,
      merchantOrderId: order.props.orderCode ? String(order.props.orderCode) : order.id,
      checkoutUrl: order.props.checkoutUrl,
      qrCode: order.props.qrCode,
      status: order.status,
      idempotencyKey: order.props.idempotencyKey,
      version: order.version,
    });
  }

  async update(order: PaymentOrder): Promise<void> {
    await this.model
      .updateOne(
        { id: order.id },
        {
          status: order.status,
          version: order.version,
          checkoutUrl: order.props.checkoutUrl,
          qrCode: order.props.qrCode,
        },
      )
      .exec();
  }

  // Not only PENDING: callers hold a verified payment, so money that arrives after the order timed
  // out or was cancelled must still be credited. The status change makes it happen once.
  async markSucceededIfPending(orderId: string, session?: unknown): Promise<boolean> {
    const res = await this.model
      .updateOne(
        { id: orderId, status: { $in: ['PENDING', 'EXPIRED', 'CANCELLED', 'FAILED'] } },
        { $set: { status: 'SUCCEEDED' }, $inc: { version: 1 } },
        session ? { session: session as ClientSession } : undefined,
      )
      .exec();
    return res.modifiedCount === 1;
  }

  async markStatusIfPending(
    orderId: string,
    nextStatus: 'FAILED' | 'CANCELLED' | 'EXPIRED',
    session?: unknown,
  ): Promise<boolean> {
    const res = await this.model
      .updateOne(
        { id: orderId, status: 'PENDING' },
        { $set: { status: nextStatus }, $inc: { version: 1 } },
        session ? { session: session as ClientSession } : undefined,
      )
      .exec();
    return res.modifiedCount === 1;
  }

  async findPendingOrders(olderThanDate: Date, limit: number = 50): Promise<PaymentOrder[]> {
    const docs = await this.model
      .find({ status: 'PENDING', createdAt: { $lte: olderThanDate } })
      .sort({ createdAt: 1 })
      .limit(limit)
      .exec();

    return docs.map(
      (doc) =>
        new PaymentOrder(doc.id, {
          userId: doc.userId,
          amountVnd: doc.amountVnd,
          provider: doc.provider,
          orderCode: doc.orderCode,
          checkoutUrl: doc.checkoutUrl,
          qrCode: doc.qrCode,
          status: doc.status as PaymentStatus,
          idempotencyKey: doc.idempotencyKey,
          createdAt: (doc as unknown as { createdAt?: Date }).createdAt,
          version: doc.version,
        }),
    );
  }
}
