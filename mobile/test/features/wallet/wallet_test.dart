import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:scholink_mobile/core/errors/failures.dart';
import 'package:scholink_mobile/core/network/api_client.dart';
import 'package:scholink_mobile/features/wallet/wallet_model.dart';
import 'package:scholink_mobile/features/wallet/wallet_repository.dart';
import 'package:scholink_mobile/features/wallet/wallet_view.dart';
import 'package:scholink_mobile/features/wallet/wallet_viewmodel.dart';

class MockApiClient implements ApiClient {
  Map<String, dynamic>? mockWalletResponse;
  Map<String, dynamic>? mockEntitlementsResponse;
  Map<String, dynamic>? mockTopupResponse;
  Map<String, dynamic>? mockStatusResponse;
  Map<String, dynamic>? mockReconcileResponse;
  Map<String, dynamic>? mockPurchaseResponse;
  Future<Response<dynamic>> Function(String path)? onGet;
  Future<Response<dynamic>> Function(String path, dynamic data, Options? options)?
      onPost;
  final List<String> sentIdempotencyKeys = <String>[];

  @override
  Future<Response<T>> get<T>(String path, {Map<String, dynamic>? queryParameters, Options? options}) async {
    if (onGet != null) {
      final Response<dynamic> res = await onGet!(path);
      return Response<T>(
        data: res.data as T,
        statusCode: res.statusCode,
        requestOptions: res.requestOptions,
      );
    }
    if (path.contains('/api/v1/wallet/entitlements')) {
      return Response<T>(
        data: (mockEntitlementsResponse ?? <String, dynamic>{
          'activeSkus': <String>['PLUS_1_MONTH', 'VERIFICATION_BADGE'],
          'entitlements': <String, dynamic>{
            'hasPlus': true,
            'hasVerificationBadge': true,
            'hasOpportunityBoost': false,
            'plusExpiresAt': '2026-12-30T00:00:00.000Z',
          },
        }) as T,
        statusCode: 200,
        requestOptions: RequestOptions(path: path),
      );
    }
    if (path.contains('/api/v1/wallet')) {
      return Response<T>(
        data: (mockWalletResponse ?? <String, dynamic>{
          'userId': 'usr_test_123',
          'balanceVnd': 200000,
          'heldVnd': 0,
          'availableVnd': 200000,
        }) as T,
        statusCode: 200,
        requestOptions: RequestOptions(path: path),
      );
    }
    if (path.contains('/api/v1/payments/orders')) {
      return Response<T>(
        data: (mockStatusResponse ?? <String, dynamic>{
          'orderId': 'pay_order_1',
          'orderCode': 123456,
          'amountVnd': 100000,
          'provider': 'PAYOS',
          'status': 'SUCCEEDED',
        }) as T,
        statusCode: 200,
        requestOptions: RequestOptions(path: path),
      );
    }
    throw UnimplementedError('GET $path');
  }

  @override
  Future<Response<T>> post<T>(String path, {dynamic data, Map<String, dynamic>? queryParameters, Options? options}) async {
    final dynamic key = options?.headers?['Idempotency-Key'];
    if (key is String) {
      sentIdempotencyKeys.add(key);
    }
    if (onPost != null) {
      final Response<dynamic> res = await onPost!(path, data, options);
      return Response<T>(
        data: res.data as T,
        statusCode: res.statusCode,
        requestOptions: res.requestOptions,
      );
    }
    if (path.contains('/reconcile')) {
      return Response<T>(
        data: (mockReconcileResponse ?? <String, dynamic>{
          'orderId': 'pay_order_1',
          'orderCode': 123456,
          'amountVnd': 100000,
          'provider': 'PAYOS',
          'status': 'PENDING',
        }) as T,
        statusCode: 200,
        requestOptions: RequestOptions(path: path),
      );
    }
    if (path.contains('/api/v1/payments/topups')) {
      return Response<T>(
        data: (mockTopupResponse ?? <String, dynamic>{
          'orderId': 'pay_order_1',
          'orderCode': 123456,
          'amountVnd': 100000,
          'provider': 'PAYOS',
          'status': 'PENDING',
          'checkoutUrl': 'https://pay.scholink.edu.vn/checkout/pay_order_1',
          'qrCode': 'https://img.vietqr.io/image/mock.png',
        }) as T,
        statusCode: 201,
        requestOptions: RequestOptions(path: path),
      );
    }
    if (path.contains('/api/v1/wallet/purchases')) {
      return Response<T>(
        data: (mockPurchaseResponse ?? <String, dynamic>{
          'success': true,
          'skuCode': 'PLUS_1_MONTH',
          'priceVnd': 49000,
          'remainingBalanceVnd': 151000,
        }) as T,
        statusCode: 200,
        requestOptions: RequestOptions(path: path),
      );
    }
    throw UnimplementedError('POST $path');
  }

  @override
  Future<Response<T>> put<T>(String path, {dynamic data, Options? options}) => throw UnimplementedError();

  @override
  Future<Response<T>> patch<T>(String path, {dynamic data, Options? options}) => throw UnimplementedError();

  @override
  Future<Response<T>> delete<T>(String path, {dynamic data, Options? options}) => throw UnimplementedError();
}

void main() {
  group('Wallet Feature & PayOS VietQR Tests', () {
    late MockApiClient mockApi;
    late WalletRepository repository;
    late WalletViewModel viewModel;

    setUp(() {
      mockApi = MockApiClient();
      repository = WalletRepository(apiClient: mockApi);
      viewModel = WalletViewModel(repository: repository);
    });

    test('loadWallet loads balance correctly', () async {
      await viewModel.loadWallet();

      expect(viewModel.wallet, isNotNull);
      expect(viewModel.wallet!.balanceVnd, 200000);
      expect(viewModel.wallet!.availableVnd, 200000);
      expect(viewModel.hasError, isFalse);
    });

    test('loadWallet loads active entitlements correctly', () async {
      await viewModel.loadWallet();
      expect(viewModel.hasPlus, isTrue);
      expect(viewModel.hasVerificationBadge, isTrue);
      expect(viewModel.hasOpportunityBoost, isFalse);
      expect(viewModel.isSkuActive('PLUS_1_MONTH'), isTrue);
      expect(viewModel.isSkuActive('VERIFICATION_BADGE'), isTrue);
      expect(viewModel.isSkuActive('OPPORTUNITY_BOOST'), isFalse);
      expect(viewModel.getSkuExpiry('PLUS_1_MONTH'), isNotNull);
    });

    test('createTopup generates PayOS VietQR order', () async {
      final TopupOrderModel? order = await viewModel.createTopup(100000, provider: 'PAYOS');

      expect(order, isNotNull);
      expect(order!.orderCode, 123456);
      expect(order.amountVnd, 100000);
      expect(order.checkoutUrl, isNotEmpty);
      expect(order.qrCodeUrl, contains('vietqr.io'));
      expect(viewModel.isPolling, isTrue);

      viewModel.stopPolling();
      expect(viewModel.isPolling, isFalse);
    });

    test('purchaseSku deducts wallet balance successfully', () async {
      await viewModel.loadWallet();
      final bool success = await viewModel.purchaseSku('PLUS_1_MONTH');

      expect(success, isTrue);
      expect(viewModel.actionMessage, contains('thành công'));
    });

    test('preserves server Failure messages instead of falling through to unknown error', () async {
      final _FailingApiClient failingApi = _FailingApiClient();
      final WalletRepository repo = WalletRepository(apiClient: failingApi);
      final WalletViewModel vm = WalletViewModel(repository: repo);

      final bool ok = await vm.purchaseSku('PLUS_1_MONTH');
      expect(ok, isFalse);
      expect(vm.errorMessage, 'Số dư khả dụng không đủ để mua gói này');
      vm.dispose();
    });

    testWidgets('renders EMVCo PayOS qrCode string natively via QrImageView', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      mockApi.mockTopupResponse = <String, dynamic>{
        'orderId': 'pay_emv_1',
        'orderCode': 789012,
        'amountVnd': 50000,
        'provider': 'PAYOS',
        'status': 'PENDING',
        'checkoutUrl': 'https://pay.payos.vn/web/emv',
        'qrCode': '00020101021238570010A000000727012700069704220113CAS0016304ABCD',
      };
      mockApi.mockPurchaseResponse = <String, dynamic>{
        'orderId': 'pay_emv_1',
        'orderCode': 789012,
        'amountVnd': 50000,
        'provider': 'PAYOS',
        'status': 'SUCCEEDED',
      };

      await tester.pumpWidget(MaterialApp(home: WalletView(viewModel: viewModel)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.text('50k'));
      await tester.pump();
      await tester.tap(find.textContaining('Tạo Mã VietQR Nạp'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const Key('payos_qr_matrix')), findsOneWidget);
      expect(find.byKey(const Key('reconcile_payment_button')), findsOneWidget);
      expect(find.byTooltip('Đóng'), findsOneWidget);
      expect(find.byTooltip('Sao chép mã đơn'), findsOneWidget);
      viewModel.stopPolling();
    });

    test(
        'reuses Idempotency-Key for purchase retries after unknown outcomes and rotates after success or 4xx',
        () async {
      int attempt = 0;
      mockApi.onPost = (String path, dynamic data, Options? options) async {
        attempt++;
        if (attempt == 1) throw const NetworkFailure();
        if (attempt == 2) {
          throw const ServerFailure(message: 'Timeout', statusCode: null);
        }
        if (attempt == 3) {
          throw const ServerFailure(message: 'Server error', statusCode: 502);
        }
        if (attempt == 4) {
          throw const ServerFailure(
            message: 'Đang xử lý',
            code: 'REQUEST_IN_PROGRESS',
            statusCode: 409,
          );
        }
        if (attempt == 5) {
          // Definite 4xx refusal rotates the key on the next attempt.
          throw const ServerFailure(
            message: 'Số dư không đủ',
            code: 'INSUFFICIENT_FUNDS',
            statusCode: 422,
          );
        }
        return Response<dynamic>(
          data: <String, dynamic>{'success': true},
          statusCode: 200,
          requestOptions: RequestOptions(path: path),
        );
      };

      expect(await viewModel.purchaseSku('PLUS_1_MONTH'), isFalse);
      expect(await viewModel.purchaseSku('PLUS_1_MONTH'), isFalse);
      expect(await viewModel.purchaseSku('PLUS_1_MONTH'), isFalse);
      expect(await viewModel.purchaseSku('PLUS_1_MONTH'), isFalse);
      expect(await viewModel.purchaseSku('PLUS_1_MONTH'), isFalse);
      expect(await viewModel.purchaseSku('PLUS_1_MONTH'), isTrue);
      expect(await viewModel.purchaseSku('PLUS_1_MONTH'), isTrue);

      final List<String> keys = mockApi.sentIdempotencyKeys;
      expect(keys.length, 7);
      // Attempts 1..5 all share the same key (network, null status, 502, 409 REQUEST_IN_PROGRESS).
      expect(keys[1], keys[0]);
      expect(keys[2], keys[0]);
      expect(keys[3], keys[0]);
      expect(keys[4], keys[0]);
      // Attempt 6 after definite 422 uses a new key.
      expect(keys[5], isNot(keys[0]));
      // Attempt 7 after success uses another new key.
      expect(keys[6], isNot(keys[5]));
    });

    test(
        'reuses Idempotency-Key for topup retries with same amount/provider and rotates after success or 4xx',
        () async {
      int attempt = 0;
      mockApi.onPost = (String path, dynamic data, Options? options) async {
        attempt++;
        if (attempt == 1) throw const NetworkFailure();
        if (attempt == 2) {
          throw const ServerFailure(
            message: 'Đang xử lý',
            code: 'REQUEST_IN_PROGRESS',
            statusCode: 409,
          );
        }
        if (attempt == 3) {
          throw const ServerFailure(
            message: 'Số tiền không hợp lệ',
            code: 'VALIDATION_ERROR',
            statusCode: 400,
          );
        }
        return Response<dynamic>(
          data: <String, dynamic>{
            'orderId': 'ord_$attempt',
            'orderCode': 1000 + attempt,
            'amountVnd': 100000,
            'provider': 'PAYOS',
            'status': 'PENDING',
          },
          statusCode: 201,
          requestOptions: RequestOptions(path: path),
        );
      };

      expect(await viewModel.createTopup(100000, provider: 'PAYOS'), isNull);
      expect(await viewModel.createTopup(100000, provider: 'PAYOS'), isNull);
      expect(await viewModel.createTopup(100000, provider: 'PAYOS'), isNull);
      expect(await viewModel.createTopup(100000, provider: 'PAYOS'), isNotNull);
      viewModel.stopPolling();
      expect(await viewModel.createTopup(100000, provider: 'PAYOS'), isNotNull);
      viewModel.stopPolling();

      final List<String> keys = mockApi.sentIdempotencyKeys;
      expect(keys.length, 5);
      expect(keys[1], keys[0]);
      expect(keys[2], keys[0]);
      expect(keys[3], isNot(keys[0]));
      expect(keys[4], isNot(keys[3]));
    });

    test('closing and reopening the wallet after a lost answer still retries the same purchase',
        () async {
      mockApi.onPost = (_, __, ___) async => throw const NetworkFailure();
      expect(await viewModel.purchaseSku('PLUS_1_MONTH'), isFalse);
      viewModel.dispose();

      viewModel = WalletViewModel(repository: repository);
      expect(await viewModel.purchaseSku('PLUS_1_MONTH'), isFalse);
      expect(await viewModel.purchaseSku('PLUS_1_YEAR'), isFalse);

      final List<String> keys = mockApi.sentIdempotencyKeys;
      expect(keys[1], keys[0]);
      expect(keys[2], isNot(keys[0]));
    });

    test('never offers OPPORTUNITY_BOOST and hides VERIFICATION_BADGE once owned',
        () async {
      // Initially not owned.
      mockApi.mockEntitlementsResponse = <String, dynamic>{
        'activeSkus': <String>[],
        'entitlements': <String, dynamic>{
          'hasPlus': false,
          'hasVerificationBadge': false,
          'hasOpportunityBoost': false,
        },
      };
      await viewModel.loadWallet();
      expect(
        viewModel.offeredSkus.map((SkuItem s) => s.skuCode),
        isNot(contains('OPPORTUNITY_BOOST')),
      );
      expect(
        viewModel.offeredSkus.map((SkuItem s) => s.skuCode),
        contains('VERIFICATION_BADGE'),
      );

      // Once VERIFICATION_BADGE is owned, it is no longer offered.
      mockApi.mockEntitlementsResponse = <String, dynamic>{
        'activeSkus': <String>['VERIFICATION_BADGE'],
        'entitlements': <String, dynamic>{
          'hasPlus': false,
          'hasVerificationBadge': true,
          'hasOpportunityBoost': false,
        },
      };
      await viewModel.loadWallet();
      expect(
        viewModel.offeredSkus.map((SkuItem s) => s.skuCode),
        isNot(contains('VERIFICATION_BADGE')),
      );
    });

    testWidgets(
        'shows loading then error with Thử lại instead of 0 đ when first load fails',
        (WidgetTester tester) async {
      final Completer<Response<dynamic>> firstLoad =
          Completer<Response<dynamic>>();
      int calls = 0;

      mockApi.onGet = (String path) async {
        if (path.contains('/entitlements')) {
          return Response<dynamic>(
            data: <String, dynamic>{
              'activeSkus': <String>[],
              'entitlements': <String, dynamic>{},
            },
            statusCode: 200,
            requestOptions: RequestOptions(path: path),
          );
        }
        calls++;
        if (calls == 1) {
          return firstLoad.future;
        }
        return Response<dynamic>(
          data: <String, dynamic>{
            'userId': 'u1',
            'balanceVnd': 150000,
            'heldVnd': 0,
            'availableVnd': 150000,
          },
          statusCode: 200,
          requestOptions: RequestOptions(path: path),
        );
      };

      await tester.pumpWidget(MaterialApp(home: WalletView(viewModel: viewModel)));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.textContaining('0 đ'), findsNothing);
      expect(find.byTooltip('Làm mới'), findsOneWidget);

      firstLoad.completeError(const ServerFailure(
        message: 'Không thể kết nối ví.',
        statusCode: 503,
      ));
      await tester.pump();
      await tester.pump();

      expect(find.text('Không thể kết nối ví.'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.textContaining('0 đ'), findsNothing);

      // Tapping Thử lại loads the real balance.
      await tester.tap(find.text('Thử lại'));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('150.000'), findsWidgets);
    });

    testWidgets(
        'failed topup keeps loaded wallet visible, disables buttons while busy, and manual check shows pending/error text',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      mockApi.mockEntitlementsResponse = <String, dynamic>{
        'activeSkus': <String>[],
        'entitlements': <String, dynamic>{
          'hasPlus': false,
          'hasVerificationBadge': false,
          'hasOpportunityBoost': false,
        },
      };

      final Completer<Response<dynamic>> topupCompleter =
          Completer<Response<dynamic>>();
      int postCall = 0;
      mockApi.onPost = (String path, dynamic data, Options? options) async {
        postCall++;
        if (postCall == 1) {
          return topupCompleter.future;
        }
        if (path.contains('/topups')) {
          return Response<dynamic>(
            data: <String, dynamic>{
              'orderId': 'pay_check_1',
              'orderCode': 555666,
              'amountVnd': 100000,
              'provider': 'PAYOS',
              'status': 'PENDING',
              'qrCode': '00020101021238570010A000000727012700069704220113CAS0016304ABCD',
            },
            statusCode: 201,
            requestOptions: RequestOptions(path: path),
          );
        }
        if (path.contains('/reconcile')) {
          if (postCall == 3) {
            return Response<dynamic>(
              data: <String, dynamic>{
                'orderId': 'pay_check_1',
                'orderCode': 555666,
                'amountVnd': 100000,
                'provider': 'PAYOS',
                'status': 'PENDING',
              },
              statusCode: 200,
              requestOptions: RequestOptions(path: path),
            );
          }
          throw const ServerFailure(
            message: 'PayOS đang bận, thử lại sau.',
            statusCode: 503,
          );
        }
        throw UnimplementedError(path);
      };

      await tester.pumpWidget(MaterialApp(home: WalletView(viewModel: viewModel)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // OPPORTUNITY_BOOST is not shown.
      expect(find.textContaining('Ghim Nổi Bật'), findsNothing);

      // Start topup: both topup and "Mua ngay" buttons must be disabled while in flight.
      await tester.tap(find.textContaining('Tạo Mã VietQR Nạp'));
      await tester.pump();

      final ElevatedButton topupBtn = tester.widget<ElevatedButton>(
        find.ancestor(
          of: find.textContaining('Tạo Mã VietQR Nạp'),
          matching: find.byWidgetPredicate((Widget w) => w is ElevatedButton),
        ),
      );
      expect(topupBtn.onPressed, isNull);

      final ElevatedButton muaNgayBtn = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Mua ngay').first,
      );
      expect(muaNgayBtn.onPressed, isNull);

      // Complete topup with failure: SnackBar shows message and loaded wallet remains visible.
      topupCompleter.completeError(const ServerFailure(
        message: 'Cổng thanh toán tạm bảo trì.',
        statusCode: 503,
      ));
      await tester.pump();
      await tester.pump();

      expect(find.text('Cổng thanh toán tạm bảo trì.'), findsOneWidget);
      expect(find.textContaining('200.000'), findsWidgets);
      expect(find.text('Thử lại'), findsNothing);

      // Next topup succeeds and opens QR sheet; test manual reconcile pending & error messages.
      await tester.tap(find.textContaining('Tạo Mã VietQR Nạp'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byKey(const Key('reconcile_payment_button')));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('chưa nhận được thanh toán'), findsOneWidget);

      await tester.tap(find.byKey(const Key('reconcile_payment_button')));
      await tester.pump();
      await tester.pump();
      expect(find.text('PayOS đang bận, thử lại sau.'), findsOneWidget);

      // Removing WalletView disposes the view model cleanly without throwing on polling/close.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump(const Duration(seconds: 4));
      expect(viewModel.isPolling, isFalse);
    });
  });
}

class _FailingApiClient extends MockApiClient {
  @override
  Future<Response<T>> post<T>(String path, {dynamic data, Map<String, dynamic>? queryParameters, Options? options}) {
    throw const ServerFailure(
      message: 'Số dư khả dụng không đủ để mua gói này',
      code: 'INSUFFICIENT_FUNDS',
      statusCode: 422,
    );
  }
}
