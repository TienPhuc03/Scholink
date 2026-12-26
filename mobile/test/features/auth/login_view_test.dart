import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholink_mobile/core/constants/api_endpoints.dart';
import 'package:scholink_mobile/features/auth/auth_repository.dart';
import 'package:scholink_mobile/features/auth/login_view.dart';
import 'package:scholink_mobile/features/auth/login_viewmodel.dart';

import 'auth_test_fakes.dart';

class _HoldingLoginApiClient extends ScriptedApiClient {
  final Completer<Map<String, dynamic>> loginCompleter =
      Completer<Map<String, dynamic>>();

  @override
  Future<Response<T>> post<T>(String path,
      {dynamic data,
      Map<String, dynamic>? queryParameters,
      Options? options}) async {
    if (path == ApiEndpoints.login) {
      calls.add(RecordedCall('POST', path, data,
          headers: options?.headers, query: queryParameters));
      final Map<String, dynamic> body = await loginCompleter.future;
      return Response<T>(
        requestOptions: RequestOptions(path: path),
        statusCode: 200,
        data: body as T,
      );
    }
    return super.post<T>(path,
        data: data, queryParameters: queryParameters, options: options);
  }
}

void main() {
  group('LoginView (FE-T3)', () {
    testWidgets(
        'FE-11 & FE-19: removes dead bell and remember-me checkbox; password toggle has tooltip and 48dp target',
        (WidgetTester tester) async {
      final ScriptedApiClient api = ScriptedApiClient();
      final LoginViewModel vm = LoginViewModel(
        AuthRepository(apiClient: api, secureStorage: InMemorySecureStorage()),
      );

      await tester.pumpWidget(MaterialApp(
        home: LoginView(
          viewModel: vm,
          onLoginSuccess: () {},
          onEmailNotVerified: (_, __) {},
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.notifications_none_rounded), findsNothing);
      expect(find.text('Ghi nhớ đăng nhập'), findsNothing);
      expect(find.byType(Checkbox), findsNothing);

      final Finder showPwd = find.byTooltip('Hiện mật khẩu');
      expect(showPwd, findsOneWidget);
      final Size toggleSize = tester.getSize(showPwd);
      expect(toggleSize.width, greaterThanOrEqualTo(48));
      expect(toggleSize.height, greaterThanOrEqualTo(48));

      await tester.tap(showPwd);
      await tester.pump();
      expect(find.byTooltip('Ẩn mật khẩu'), findsOneWidget);
    });

    testWidgets(
        'FE-15: keyboard Done key does not send a second login while one is running',
        (WidgetTester tester) async {
      final _HoldingLoginApiClient api = _HoldingLoginApiClient();
      final LoginViewModel vm = LoginViewModel(
        AuthRepository(apiClient: api, secureStorage: InMemorySecureStorage()),
      );
      int successCount = 0;

      await tester.pumpWidget(MaterialApp(
        home: LoginView(
          viewModel: vm,
          onLoginSuccess: () => successCount++,
          onEmailNotVerified: (_, __) {},
        ),
      ));
      await tester.pumpAndSettle();

      final Finder fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'sv@uni.edu.vn');
      await tester.enterText(fields.at(1), 'matkhau123');

      await tester.showKeyboard(fields.at(1));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(vm.isLoading, isTrue);
      expect(api.callsTo(ApiEndpoints.login), hasLength(1));

      // Pressing Done again while in flight must not send a second request.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(api.callsTo(ApiEndpoints.login), hasLength(1));

      api.loginCompleter.complete(loginBody());
      await tester.pumpAndSettle();
      expect(successCount, 1);
      expect(api.callsTo(ApiEndpoints.login), hasLength(1));
    });
  });
}
