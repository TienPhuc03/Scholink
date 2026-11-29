import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { MediaAssetDocument, MediaAssetModel } from '../persistence/passport.schema';

/** Upload links live 15 minutes; past twice that, an UPLOADING asset can never complete. */
export const STALE_UPLOAD_MS = 30 * 60 * 1000;
const SWEEP_EVERY_MS = 10 * 60 * 1000;

/**
 * Closes uploads that never finished (the PUT failed, e.g. a wrong MinIO host, or the app was
 * closed): they turn REJECTED so they never show as pending or get attached later.
 * shortcut: bytes that did reach the bucket without `complete` stay there; add a bucket
 * lifecycle rule on `uploads/` if storage use ever matters.
 */
@Injectable()
export class StaleUploadSweeperService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(StaleUploadSweeperService.name);
  private timer: NodeJS.Timeout | null = null;

  constructor(
    @InjectModel(MediaAssetModel.name)
    private readonly assets: Model<MediaAssetDocument>,
  ) {}

  onModuleInit() {
    if (process.env.NODE_ENV === 'test') return;
    void this.sweep();
    this.timer = setInterval(() => void this.sweep(), SWEEP_EVERY_MS);
  }

  onModuleDestroy() {
    if (this.timer) clearInterval(this.timer);
  }

  async sweep(now = Date.now()): Promise<number> {
    try {
      const res = await this.assets.updateMany(
        {
          status: 'UPLOADING',
          createdAt: { $lt: new Date(now - STALE_UPLOAD_MS) },
        },
        { $set: { status: 'REJECTED' }, $inc: { version: 1 } },
      );
      if (res.modifiedCount > 0) {
        this.logger.log(
          `Đã đóng ${res.modifiedCount} lượt tải tệp không hoàn tất (quá ${STALE_UPLOAD_MS / 60000} phút).`,
        );
      }
      return res.modifiedCount;
    } catch (err: any) {
      this.logger.warn(`Không dọn được tệp tải dở: ${err.message}`);
      return 0;
    }
  }
}
