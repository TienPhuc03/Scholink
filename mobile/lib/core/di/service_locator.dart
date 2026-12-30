import 'package:dio/dio.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';

// Core Infrastructure
import '../firebase/fcm_service.dart';
import '../network/performance_interceptor.dart';
import '../database/local_cache_manager.dart';
import '../database/room_database.dart';
import '../device/device_services.dart';
import '../device/ios_notifications.dart';
import '../network/session_events.dart';
import '../network/api_client.dart';
import '../network/server_locator.dart';
import '../realtime/mqtt_manager.dart';
import '../storage/secure_storage_helper.dart';

// Feature: Application (F19)
import '../../features/application/application_repository.dart';
import '../../features/application/apply_viewmodel.dart';
import '../../features/application/file_attachment_picker.dart';
import '../../features/application/media_repository.dart';
import '../../features/application/submission_store.dart';
import '../../features/application/team_submission_repository.dart';

// Feature 1: Auth
import '../../features/auth/auth_repository.dart';
import '../../features/auth/email_verification_viewmodel.dart';
import '../../features/auth/login_viewmodel.dart';
import '../../features/auth/password_reset_viewmodel.dart';
import '../../features/auth/register_viewmodel.dart';

// Feature 2: Opportunity (Tuần 1 - F02 & Tuần 2 - F11)
import '../../features/opportunity/opportunity_repository.dart';
import '../../features/opportunity/opportunity_viewmodel.dart';

// Feature 3: Team
import '../../features/team/team_repository.dart';
import '../../features/team/team_viewmodel.dart';

// Feature 4: Chat
import '../../features/chat/chat_repository.dart';
import '../../features/chat/chat_viewmodel.dart';

// Feature 5: Passport
import '../../features/passport/passport_repository.dart';
import '../../features/passport/passport_viewmodel.dart';

// Feature 6: Notification & Calendar Sync (Tuần 3 - F20)
import '../../features/notification/notification_repository.dart';
import '../../features/notification/notification_viewmodel.dart';
import '../../features/auth/social_sign_in.dart';
import '../../features/notification/push_listener.dart';
import '../../features/wallet/wallet_repository.dart';
import '../../features/wallet/wallet_viewmodel.dart';

final GetIt sl = GetIt.instance;

/// Centralized Dependency Injection setup for MVVM + Repository pattern.
/// [firebase]: Firebase initialized, so Analytics, Performance and FCM are wired in.
Future<void> setupServiceLocator({bool firebase = false}) async {
  final SecureStorageHelper secureStorage = SecureStorageHelperImpl();
  final SessionEvents sessionEvents = SessionEvents();
  // The native device channel is Android-only; iOS gets notifications from a plugin.
  final IosLocalNotifications? ios = defaultTargetPlatform == TargetPlatform.iOS
      ? IosLocalNotifications()
      : null;
  final LocalCacheManager localCache =
      await SharedPreferencesCacheManager.create();
  final ServerLocator? locator =
      kDebugMode && !kIsWeb ? ServerLocator(cache: localCache) : null;
  if (locator != null) sl.registerSingleton<ServerLocator>(locator);
  registerDependencies(
    secureStorage: secureStorage,
    localCache: localCache,
    sessionEvents: sessionEvents,
    apiClient: DioApiClient(
      secureStorage: secureStorage,
      sessionEvents: sessionEvents,
      extraInterceptors: <Interceptor>[
        if (locator != null) locator,
        if (firebase) PerformanceInterceptor(FirebasePerformance.instance),
      ],
    ),
    mqttManager: MqttManagerImpl(
      accessToken: secureStorage.getAccessToken,
      findServer: locator?.current,
    ),
    attachmentPicker: FileAttachmentPicker(),
    socialSignIn: FirebaseSocialSignIn(),
    notificationPermission:
        ios ?? const MethodChannelDeviceServices() as NotificationPermission,
    localNotifier: ios ?? const MethodChannelDeviceServices() as LocalNotifier,
  );
  if (!firebase) return;
  sl.registerSingleton<FirebaseAnalytics>(FirebaseAnalytics.instance);
  // iOS push needs APNs, i.e. an Apple Developer account: not set up yet.
  if (defaultTargetPlatform == TargetPlatform.android) {
    sl.registerSingleton<FcmService>(FcmService(
        messaging: FirebaseMessaging.instance, apiClient: sl<ApiClient>()));
  }
}

/// Registers every dependency from the given infrastructure. Widget tests of the whole app
/// call this with in-memory fakes (F37 multi-account checks).
void registerDependencies({
  required SecureStorageHelper secureStorage,
  required LocalCacheManager localCache,
  required SessionEvents sessionEvents,
  required ApiClient apiClient,
  required MqttManager mqttManager,
  required AttachmentPicker attachmentPicker,
  SocialSignIn? socialSignIn,
  // F29: device calendar + Android notification permission (fakes in tests).
  DeviceCalendar deviceCalendar = const MethodChannelDeviceServices(),
  NotificationPermission notificationPermission =
      const MethodChannelDeviceServices(),
  LocalNotifier localNotifier = const MethodChannelDeviceServices(),
}) {
  sl.registerSingleton<DeviceCalendar>(deviceCalendar);
  sl.registerSingleton<NotificationPermission>(notificationPermission);
  sl.registerSingleton<LocalNotifier>(localNotifier);

  // 1. Core Infrastructure Singletons
  sl.registerSingleton<SecureStorageHelper>(secureStorage);
  sl.registerSingleton<LocalCacheManager>(localCache);

  // Room Database for structured table schemas and offline caching
  final RoomDatabase roomDb = RoomDatabaseImpl(localCache);
  sl.registerSingleton<RoomDatabase>(roomDb);

  sl.registerSingleton<SessionEvents>(sessionEvents);
  sl.registerSingleton<ApiClient>(apiClient);
  sl.registerSingleton<MqttManager>(mqttManager);

  // 2. Feature Repositories (Lazy Singletons)
  sl.registerLazySingleton<AuthRepository>(
    () => AuthRepository(
      apiClient: sl<ApiClient>(),
      secureStorage: sl<SecureStorageHelper>(),
      socialSignIn: socialSignIn,
    ),
  );

  sl.registerLazySingleton<OpportunityRepository>(
    () => OpportunityRepository(
      apiClient: sl<ApiClient>(),
      roomDb: sl<RoomDatabase>(),
      localCache: sl<LocalCacheManager>(),
      // Guests browse without calling account APIs (bookmark sync, external marks).
      isSignedIn: () async =>
          (await sl<SecureStorageHelper>().getAccessToken())?.isNotEmpty ??
          false,
    ),
  );

  sl.registerLazySingleton<TeamRepository>(
    () => TeamRepository(sl<ApiClient>()),
  );

  sl.registerLazySingleton<ChatRepository>(
    () => ChatRepository(sl<ApiClient>()),
  );

  sl.registerLazySingleton<PassportRepository>(
    () => PassportRepository(sl<ApiClient>()),
  );

  sl.registerLazySingleton<NotificationRepository>(
    () => NotificationRepository(
      apiClient: sl<ApiClient>(),
      roomDb: sl<RoomDatabase>(),
      calendar: sl<DeviceCalendar>(),
      notificationPermission: sl<NotificationPermission>(),
    ),
  );

  // F29: push over MQTT (one listener for the signed-in account)
  sl.registerLazySingleton<PushListener>(
    () => PushListener(mqtt: sl<MqttManager>(), notifier: sl<LocalNotifier>()),
  );

  // F19: individual application flow (view models are built per screen in app.dart)
  sl.registerLazySingleton<ApplicationRepository>(
    () => ApplicationRepository(sl<ApiClient>()),
  );

  // F37: team submission (APP-05)
  sl.registerLazySingleton<TeamSubmissionRepository>(
    () =>
        TeamSubmissionRepository(sl<ApiClient>(), sl<ApplicationRepository>()),
  );

  sl.registerLazySingleton<MediaRepository>(
    () => MediaRepository(sl<ApiClient>()),
  );

  sl.registerLazySingleton<SubmissionStore>(
    () => SubmissionStore(sl<LocalCacheManager>(),
        currentUserId: sl<SecureStorageHelper>().getUserId),
  );

  sl.registerSingleton<AttachmentPicker>(attachmentPicker);

  // 3. Feature ViewModels (Factory instances for Views)
  sl.registerFactory<LoginViewModel>(
    () => LoginViewModel(sl<AuthRepository>()),
  );

  // F10: register, email OTP verification and password reset flows
  sl.registerFactory<RegisterViewModel>(
    () => RegisterViewModel(sl<AuthRepository>()),
  );

  sl.registerFactory<EmailVerificationViewModel>(
    () => EmailVerificationViewModel(sl<AuthRepository>()),
  );

  sl.registerFactory<PasswordResetViewModel>(
    () => PasswordResetViewModel(sl<AuthRepository>()),
  );

  sl.registerFactory<OpportunityViewModel>(
    () => OpportunityViewModel(sl<OpportunityRepository>()),
  );

  sl.registerFactory<TeamViewModel>(
    () => TeamViewModel(
      repository: sl<TeamRepository>(),
      secureStorage: sl<SecureStorageHelper>(),
    ),
  );

  sl.registerFactory<ChatViewModel>(
    () => ChatViewModel(
      repository: sl<ChatRepository>(),
      mqttManager: sl<MqttManager>(),
      secureStorage: sl<SecureStorageHelper>(),
    ),
  );

  sl.registerFactory<PassportViewModel>(
    () => PassportViewModel(sl<PassportRepository>(),
        media: sl<MediaRepository>()),
  );

  sl.registerFactory<NotificationViewModel>(
    () => NotificationViewModel(sl<NotificationRepository>()),
  );

  // Feature 7: Wallet & Billing (PayOS VietQR)
  sl.registerLazySingleton<WalletRepository>(
    () => WalletRepository(apiClient: sl<ApiClient>()),
  );

  sl.registerFactory<WalletViewModel>(
    () => WalletViewModel(repository: sl<WalletRepository>()),
  );
}
