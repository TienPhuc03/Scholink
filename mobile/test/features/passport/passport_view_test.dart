import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholink_mobile/core/constants/api_endpoints.dart';
import 'package:scholink_mobile/core/di/service_locator.dart';
import 'package:scholink_mobile/core/widgets/app_animations.dart';
import 'package:scholink_mobile/features/passport/passport_repository.dart';
import 'package:scholink_mobile/features/passport/passport_view.dart';
import 'package:scholink_mobile/features/passport/passport_viewmodel.dart';
import 'package:scholink_mobile/features/passport/profile_view_screen.dart'
    show FileLinkTile;
import 'package:scholink_mobile/features/wallet/wallet_repository.dart';

import '../auth/auth_test_fakes.dart';
import 'passport_test.dart' show grpcPassport;

Map<String, dynamic> entitlementsJson({bool hasPlus = false}) =>
    <String, dynamic>{
      'activeSkus': hasPlus ? <String>['SCHOLINK_PLUS'] : <String>[],
      'entitlements': <String, dynamic>{
        'hasPlus': hasPlus,
        'hasVerificationBadge': false,
        'hasOpportunityBoost': false,
      },
    };

void main() {
  group('PassportView (FE-T3)', () {
    setUp(() {
      if (sl.isRegistered<WalletRepository>()) {
        sl.unregister<WalletRepository>();
      }
    });

    tearDown(() {
      if (sl.isRegistered<WalletRepository>()) {
        sl.unregister<WalletRepository>();
      }
    });

    testWidgets('FE-12: 0% completion score renders a 0% progress bar',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final ScriptedApiClient api = ScriptedApiClient()
        ..reply(ApiEndpoints.passport, <String, dynamic>{
          ...grpcPassport(),
          'completionScore': 0,
        });
      final PassportViewModel vm = PassportViewModel(PassportRepository(api));

      await tester.pumpWidget(MaterialApp(
        home: PassportView(viewModel: vm, onLogout: () async {}),
      ));
      await tester.pumpAndSettle();

      expect(find.text('0%'), findsOneWidget);
      final AnimatedProgressBar bar = tester.widget<AnimatedProgressBar>(
        find.byType(AnimatedProgressBar),
      );
      expect(bar.progress, 0.0);
    });

    testWidgets(
        'FE-01: removes fake PDF export button, offers FileLinkTile for CV and shows real GPA scale',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final ScriptedApiClient api = ScriptedApiClient()
        ..reply(ApiEndpoints.passport, <String, dynamic>{
          ...grpcPassport(),
          'education': <String, dynamic>{
            'institution': 'ĐH Bách Khoa',
            'major': 'KHMT',
            'startYear': 2023,
            'endYear': 0,
            'gpa': 8.5,
            'gpaScale': 10,
          },
          'cvAssetId': 'ast_cv',
          'cvFile': <String, dynamic>{
            'assetId': 'ast_cv',
            'fileName': 'CV_NguyenVanA.pdf',
            'mimeType': 'application/pdf',
            'sizeBytes': 120 * 1024,
            'viewUrl': 'https://files.example.com/cv',
            'downloadUrl': 'https://files.example.com/cv?dl=1',
          },
        })
        ..reply(
            ApiEndpoints.walletEntitlements, entitlementsJson(hasPlus: true));
      sl.registerSingleton<WalletRepository>(WalletRepository(apiClient: api));

      final PassportViewModel vm = PassportViewModel(PassportRepository(api));
      await tester.pumpWidget(MaterialApp(
        home: PassportView(
          viewModel: vm,
          onLogout: () async {},
          onOpenWallet: () async {},
        ),
      ));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byType(FileLinkTile),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(FileLinkTile), findsOneWidget);

      await tester.ensureVisible(find.text('Xem CV'));
      await tester.tap(find.text('Xem CV'));
      await tester.pumpAndSettle();

      expect(find.text('Xuất PDF Không Watermark'), findsNothing);
      expect(find.textContaining('8.5 / 10'), findsWidgets);
      expect(find.textContaining('/ 4.0'), findsNothing);
      expect(find.byType(FileLinkTile), findsWidgets);
      expect(find.byTooltip('Đóng'), findsOneWidget);
    });

    testWidgets(
        'FE-16: awaits onOpenWallet before reloading entitlements and reloads on pull to refresh',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final ScriptedApiClient api = ScriptedApiClient()
        ..reply(ApiEndpoints.passport, grpcPassport())
        ..reply(ApiEndpoints.walletEntitlements, entitlementsJson());
      sl.registerSingleton<WalletRepository>(WalletRepository(apiClient: api));

      final Completer<void> walletRoute = Completer<void>();
      final PassportViewModel vm = PassportViewModel(PassportRepository(api));
      await tester.pumpWidget(MaterialApp(
        home: PassportView(
          viewModel: vm,
          onLogout: () async {},
          onOpenWallet: () => walletRoute.future,
        ),
      ));
      await tester.pumpAndSettle();
      expect(api.callsTo(ApiEndpoints.walletEntitlements), hasLength(1));

      await tester.tap(find.byKey(const Key('passport_wallet')));
      await tester.pump();
      // Must NOT reload entitlements until the wallet route future completes.
      expect(api.callsTo(ApiEndpoints.walletEntitlements), hasLength(1));

      api.reply(
          ApiEndpoints.walletEntitlements, entitlementsJson(hasPlus: true));
      walletRoute.complete();
      await tester.pumpAndSettle();
      expect(api.callsTo(ApiEndpoints.walletEntitlements), hasLength(2));
      expect(find.text('PLUS'), findsOneWidget);

      // Pull to refresh also reloads entitlements.
      await tester.fling(find.byType(ListView).first, const Offset(0, 300), 1000);
      await tester.pumpAndSettle();
      expect(api.callsTo(ApiEndpoints.walletEntitlements), hasLength(3));
    });

    testWidgets(
        'FE-22: delete account dialog refuses empty password with a field error',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final ScriptedApiClient api = ScriptedApiClient()
        ..reply(ApiEndpoints.passport, grpcPassport());
      final PassportViewModel vm = PassportViewModel(PassportRepository(api));
      int deleteCalls = 0;

      await tester.pumpWidget(MaterialApp(
        home: PassportView(
          viewModel: vm,
          onLogout: () async {},
          onDeleteAccount: (String pwd, {required bool purgeSnapshots}) async {
            deleteCalls++;
            return null;
          },
        ),
      ));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('passport_delete_account')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('passport_delete_account')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('passport_delete_account')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('delete_account_confirm')));
      await tester.pump();

      expect(deleteCalls, 0);
      expect(find.text('Vui lòng nhập mật khẩu hiện tại.'), findsOneWidget);
    });
  });
}
