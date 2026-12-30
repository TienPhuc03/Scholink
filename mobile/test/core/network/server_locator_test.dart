import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholink_mobile/core/constants/api_endpoints.dart';
import 'package:scholink_mobile/core/database/local_cache_manager.dart';
import 'package:scholink_mobile/core/network/api_client.dart';
import 'package:scholink_mobile/core/network/server_locator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/auth_test_fakes.dart';

/// 127.0.0.x and 127.0.1.x stand for two Wi-Fi networks.
Future<HttpServer> serve(String host, int port, String service,
    {List<String>? seen}) async {
  final HttpServer server = await HttpServer.bind(host, port);
  server.listen((HttpRequest request) async {
    seen?.add('${request.method} ${request.uri.path} '
        '${request.headers.value('Idempotency-Key')}');
    request.response.headers.contentType = ContentType.json;
    request.response
        .write(jsonEncode(<String, String>{'service': service, 'host': host}));
    await request.response.close();
  });
  return server;
}

void main() {
  late LocalCacheManager cache;
  late String phone;
  late ServerLocator locator;
  late ApiClient api;
  late int port;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    cache = await SharedPreferencesCacheManager.create();
    final ServerSocket free = await ServerSocket.bind('127.0.0.1', 0);
    port = free.port;
    await free.close();
    phone = '127.0.0.9';
    // Nothing answers here, like the emulator address on a real tablet.
    ApiEndpoints.locatedBaseUrl.value = 'http://127.0.0.200:$port';
    ServerLocator create() => ServerLocator(
          cache: cache,
          localAddresses: () async => <String>[phone],
          port: port,
          retryAfterFailure: Duration.zero,
        );
    locator = create();
    api = DioApiClient(
        secureStorage: InMemorySecureStorage(),
        extraInterceptors: <Interceptor>[locator]);
  });
  tearDown(() => ApiEndpoints.locatedBaseUrl.value = null);

  Future<String> hostOf(Future<Response<dynamic>> answer) async =>
      ((await answer).data as Map<String, dynamic>)['host'] as String;

  test('finds the gateway, follows it to another network, ignores strangers',
      () async {
    final HttpServer stranger = await serve('127.0.0.30', port, 'printer');
    HttpServer gateway = await serve('127.0.0.77', port, 'api-gateway');
    expect(await hostOf(api.get<dynamic>('/x')), '127.0.0.77');
    expect(ApiEndpoints.mqttBrokerUri, '127.0.0.77');

    // Both devices join another Wi-Fi.
    await gateway.close(force: true);
    phone = '127.0.1.9';
    final List<String> seen = <String>[];
    gateway = await serve('127.0.1.55', port, 'api-gateway', seen: seen);
    expect(await hostOf(api.get<dynamic>('/x')), '127.0.1.55');

    // Only the computer gets a new address: the failed request is repeated there, same key.
    await gateway.close(force: true);
    seen.clear();
    gateway = await serve('127.0.1.66', port, 'api-gateway', seen: seen);
    expect(
        await hostOf(api.post<dynamic>('/pay',
            options: Options(
                headers: <String, dynamic>{'Idempotency-Key': 'key-1'}))),
        '127.0.1.66');
    expect(seen.where((String s) => s.startsWith('POST')),
        <String>['POST /pay key-1']);
    await gateway.close(force: true);
    await stranger.close(force: true);
  });

  test('a typed address is checked, remembered and preferred', () async {
    final HttpServer near = await serve('127.0.0.20', port, 'api-gateway');
    final HttpServer mine = await serve('127.0.5.5', port, 'api-gateway');
    expect(await locator.use('127.0.0.99'), isFalse);
    expect(await locator.use('not a host'), isFalse);
    expect(await locator.use(' 127.0.5.5 '), isTrue);
    expect(await hostOf(api.get<dynamic>('/x')), '127.0.5.5');

    ApiEndpoints.locatedBaseUrl.value = null; // app restarted
    final ServerLocator restarted = ServerLocator(
        cache: cache,
        localAddresses: () async => <String>[phone],
        port: port);
    expect(await restarted.current(), 'http://127.0.5.5:$port');
    await near.close(force: true);
    await mine.close(force: true);
  });
}
