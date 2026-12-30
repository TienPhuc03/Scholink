import { Logger, Module, OnModuleInit } from "@nestjs/common";
import { ConfigModule } from "@nestjs/config";
import { InjectModel, MongooseModule, getModelToken } from "@nestjs/mongoose";
import { Model } from "mongoose";
import { BullModule } from "@nestjs/bullmq"; // <-- Cần có để tạo Queue cho BookmarkListener
import { EventEmitterModule } from "@nestjs/event-emitter";
import { SharedModule, DatabaseModule, validateEnv } from "@shared";

import {
  NotificationDocument,
  NotificationModel,
  NotificationSchema,
  ReminderModel,
  ReminderSchema,
  NotificationPreferenceModel,
  NotificationPreferenceSchema,
  DeviceTokenModel,
  DeviceTokenSchema,
  DeviceTokenDocument,
} from "./infrastructure/persistence/notification.schema";
import { NOTIFICATION_REPOSITORY } from "./domain/ports/notification.repository.port";
import { MongooseNotificationRepository } from "./infrastructure/persistence/notification.repository";
import { NotificationUseCase } from "./application/use-cases/notification.use-case";
import { NotificationController } from "./presentation/notification.controller";
import { NotificationPreferenceController } from "./presentation/notification-preference.controller";
import { NotificationPreferenceUseCase } from "./application/use-cases/notification-preference.use-case";

// Module F23
import { QuietHoursService } from "./application/use-cases/services/quiet-hours.service";
import { BookmarkListener } from "./application/use-cases/listeners/bookmark.listener";
import { ReminderWorker } from "./application/use-cases/workers/reminder.worker";
import { MqttPushPublisher } from "./infrastructure/push/mqtt-push.publisher";
import { FcmPushPublisher, createFcmPublisher } from "./infrastructure/push/fcm-push.publisher";
import { PushPublisher } from "./infrastructure/push/push.publisher";
import { DeviceTokenController } from "./presentation/device-token.controller";

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      envFilePath: ".env",
      validate: validateEnv,
    }),
    EventEmitterModule.forRoot(),
    DatabaseModule.forService("NOTIFICATION_DB_NAME", "scholink_notification"),
    SharedModule,

    // Đăng ký toàn bộ Schema của Notification và Reminder
    MongooseModule.forFeature([
      { name: NotificationModel.name, schema: NotificationSchema },
      { name: ReminderModel.name, schema: ReminderSchema },
      {
        name: NotificationPreferenceModel.name,
        schema: NotificationPreferenceSchema,
      },
      { name: DeviceTokenModel.name, schema: DeviceTokenSchema },
    ]),

    // 1. Cấu hình kết nối Redis cho BullMQ
    BullModule.forRoot({
      connection: {
        host: process.env.REDIS_HOST || "localhost",
        port: Number(process.env.REDIS_PORT) || 6379,
      },
    }),

    // 2. Đăng ký Queue "reminder-queue" để BookmarkListener tiêm (@InjectQueue) thành công
    BullModule.registerQueue({
      name: "reminder-queue",
      defaultJobOptions: {
        attempts: 3,
        backoff: {
          type: "exponential",
          delay: 2000,
        },
        removeOnComplete: true,
        removeOnFail: false,
      },
    }),
  ],
  // NotificationPreferenceController first: its static "preferences" path must win over
  // NotificationController's ":id" routes.
  controllers: [NotificationPreferenceController, DeviceTokenController, NotificationController],
  providers: [
    NotificationUseCase,
    NotificationPreferenceUseCase,
    {
      provide: NOTIFICATION_REPOSITORY,
      useClass: MongooseNotificationRepository,
    },
    QuietHoursService,
    BookmarkListener,
    ReminderWorker,
    // Push channel over EMQX (MQTT_BROKER_URL, MQTT_USERNAME, MQTT_PASSWORD). MQTT_PUSH_ENABLED=false
    // turns it off: reminders then go to the inbox only.
    {
      provide: MqttPushPublisher,
      useFactory: () => (process.env.MQTT_PUSH_ENABLED === 'false' ? null : new MqttPushPublisher()),
    },
    // FCM (GOOGLE_APPLICATION_CREDENTIALS = service account JSON); null when not configured.
    {
      provide: FcmPushPublisher,
      inject: [getModelToken(DeviceTokenModel.name)],
      useFactory: (tokenModel: Model<DeviceTokenDocument>) => createFcmPublisher(tokenModel),
    },
    // What the reminder worker and transactional notifications push through: FCM + MQTT.
    {
      provide: PushPublisher,
      inject: [MqttPushPublisher, FcmPushPublisher],
      useFactory: (mqtt: MqttPushPublisher | null, fcm: FcmPushPublisher | null) =>
        mqtt || fcm ? new PushPublisher(mqtt, fcm) : null,
    },
  ],
  exports: [NotificationUseCase, NOTIFICATION_REPOSITORY, BullModule],
})
export class NotificationServiceModule implements OnModuleInit {
  constructor(@InjectModel(NotificationModel.name) private readonly notifications: Model<NotificationDocument>) {}

  /** The seed script used to make businessKey unique for all users, so only the first one was notified. */
  async onModuleInit(): Promise<void> {
    await this.notifications.collection.dropIndex('businessKey_1').catch((err: any) => {
      if (!['IndexNotFound', 'NamespaceNotFound'].includes(err?.codeName)) {
        new Logger(NotificationServiceModule.name).warn(`Không gỡ được index businessKey_1: ${err.message}`);
      }
    });
  }
}
