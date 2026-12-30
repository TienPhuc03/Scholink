import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show ValueNotifier, kIsWeb;

/// Centralized API Endpoints matching Scholink Gateway and Microservices routes.
abstract final class ApiEndpoints {
  static const String _envBackendUrl = String.fromEnvironment('BACKEND_URL');
  static const String _envMqttBroker = String.fromEnvironment('MQTT_BROKER_URI');

  /// Where ServerLocator found the gateway; null until then and in release builds.
  static final ValueNotifier<String?> locatedBaseUrl =
      ValueNotifier<String?>(null);

  static String get defaultBaseUrl {
    final String? located = locatedBaseUrl.value;
    if (located != null) return located;
    if (_envBackendUrl.isNotEmpty) return _envBackendUrl;
    if (!kIsWeb && Platform.isAndroid) return 'http://10.0.2.2:3000';
    return 'http://localhost:3000';
  }

  static String get mqttBrokerUri {
    if (_envMqttBroker.isNotEmpty) return _envMqttBroker;
    // EMQX runs on the same machine as the gateway.
    return Uri.parse(defaultBaseUrl).host;
  }
  static const int mqttPort = 1883;

  // Identity Service routes
  static const String login = '/api/v1/auth/login';
  static const String socialLogin = '/api/v1/auth/social';
  static const String register = '/api/v1/auth/register';
  static const String refreshToken = '/api/v1/auth/refresh';
  static const String logout = '/api/v1/auth/logout';
  static const String deleteAccount = '/api/v1/auth/delete-account';
  static const String sendOtp = '/api/v1/auth/send-otp';
  static const String verifyOtp = '/api/v1/auth/verify-otp';
  static const String forgotPassword = '/api/v1/auth/forgot-password';
  static const String resetPassword = '/api/v1/auth/reset-password';

  // Passport lives under the profiles routes of the gateway (GET/PUT /api/v1/profiles/me).
  static const String passport = '/api/v1/profiles/me';
  // FR-PROF-05: field visibility and profile views
  static const String passportPrivacy = '/api/v1/profiles/me/privacy';
  static const String passportView = '/api/v1/profiles/me/view';
  static const String passportCvSkills = '/api/v1/profiles/me/cv-skills';
  static const String profileSuggestions = '/api/v1/profiles/suggestions';
  static String publicProfile(String studentId) =>
      '/api/v1/profiles/$studentId';
  static String teammateProfile(String teamId, String studentId) =>
      '/api/v1/teams/$teamId/members/$studentId/profile';
  static const String readiness = '/api/v1/profiles/me/readiness';
  static const String consents = '/api/v1/profiles/me/consents';

  // Media (identity service, F13): simulated storage, see media.use-case.ts
  static const String mediaUploadUrl = '/api/v1/media/upload-url';
  static String mediaComplete(String assetId) =>
      '/api/v1/media/$assetId/complete';
  static String mediaAsset(String assetId) => '/api/v1/media/$assetId';

  // Applications (opportunity service, F19)
  static const String applicationPreviews = '/api/v1/applications/previews';
  static const String applications = '/api/v1/applications';
  static const String myApplications = '/api/v1/applications/me';
  static String applicationDetail(String id) => '/api/v1/applications/$id';
  static String withdrawApplication(String id) =>
      '/api/v1/applications/$id/withdraw';

  // Opportunity Service routes
  static const String opportunities = '/api/v1/opportunities';
  static String opportunityDetail(String id) => '/api/v1/opportunities/$id';
  // F14/F29: bookmark sync (body {bookmarked: bool} is idempotent) and APP-04 external mark.
  static const String myBookmarks = '/api/v1/opportunities/bookmarks/me';
  static String opportunityBookmark(String id) =>
      '/api/v1/opportunities/$id/bookmark';
  static String opportunityExternalMark(String id) =>
      '/api/v1/opportunities/$id/external-mark';

  // Notification Service routes (F20/F29)
  static const String notifications = '/api/v1/notifications';
  static const String notificationsReadAll = '/api/v1/notifications/read-all';
  static String notificationRead(String id) => '/api/v1/notifications/$id/read';
  static const String notificationPreferences =
      '/api/v1/notifications/preferences';
  // FCM token of this device for the signed-in account (POST {token, platform}).
  static const String notificationDevices = '/api/v1/notifications/devices';

  // Collaboration Service routes
  static const String teams = '/api/v1/teams';
  static const String myTeams = '/api/v1/teams/me';
  static const String competitionSuggestions =
      '/api/v1/opportunities/suggestions';
  static const String myCompetitionSuggestions =
      '/api/v1/opportunities/suggestions/me';
  static String teamDetail(String id) => '/api/v1/teams/$id';

  // Team submission (APP-05, F37)
  static String teamSubmission(String teamId) =>
      '/api/v1/teams/$teamId/submission';
  static String prepareTeamSubmission(String teamId) =>
      '/api/v1/teams/$teamId/prepare-submission';
  static String reopenTeam(String teamId) => '/api/v1/teams/$teamId/reopen';
  static String teamSubmissionConsents(String reservationId) =>
      '/api/v1/teams/submissions/$reservationId/consents';
  static String abortTeamSubmission(String reservationId) =>
      '/api/v1/teams/submissions/$reservationId/abort';
  static String competitionTeams(String compId) =>
      '/api/v1/teams/competitions/$compId';
  static String joinTeam(String id) => '/api/v1/teams/$id/join-requests';
  static const String myJoinRequests = '/api/v1/teams/join-requests/me';
  static String leaveTeam(String id) => '/api/v1/teams/$id/leave';
  static String teamJoinRequests(String teamId) =>
      '/api/v1/teams/$teamId/join-requests';
  static String reviewJoinRequest(String teamId, String requestId) =>
      '/api/v1/teams/$teamId/join-requests/$requestId/review';
  static String withdrawJoinRequest(String requestId) =>
      '/api/v1/teams/join-requests/$requestId/withdraw';

  // Chat routes (Collaboration Service SCHOL-26)
  static const String chatRooms = '/api/v1/chats/rooms';
  static String chatMessages(
    String roomId, {
    int? afterSeq,
    int? beforeSeq,
    int limit = 50,
  }) {
    final List<String> params = <String>[
      if (afterSeq != null && afterSeq > 0) 'afterSeq=$afterSeq',
      if (beforeSeq != null && beforeSeq > 0) 'beforeSeq=$beforeSeq',
      'limit=$limit',
    ];
    return '/api/v1/chats/rooms/$roomId/messages?${params.join('&')}';
  }

  static String markChatRead(String roomId) =>
      '/api/v1/chats/rooms/$roomId/read';
  static const String directChatRoom = '/api/v1/chats/direct-rooms';

  // Billing & Wallet routes (PayOS VietQR Napas)
  static const String wallet = '/api/v1/wallet';
  static const String topups = '/api/v1/payments/topups';
  static String orderStatus(String id) => '/api/v1/payments/orders/$id/status';
  static String reconcileOrder(String id) => '/api/v1/payments/orders/$id/reconcile';
  static const String walletPurchases = '/api/v1/wallet/purchases';
  static const String walletEntitlements = '/api/v1/wallet/entitlements';
  static String boostOpportunity(String id) => '/api/v1/opportunities/$id/boost';
}
