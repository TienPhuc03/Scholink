import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import '../constants/api_endpoints.dart';
import '../database/local_cache_manager.dart';

/// Finds the gateway on the current Wi-Fi, so a debug build keeps working after the phone and the
/// computer move to another network: last known address first, then every host of the /24.
///
/// Debug builds only: requests carry the session token, and any machine on the network can claim
/// to be the gateway. Release builds use the fixed address they were built with.
/// shortcut: a computer outside the phone's /24 (large campus networks) must be typed in with [use].
class ServerLocator extends Interceptor {
  ServerLocator({
    required LocalCacheManager cache,
    Future<List<String>> Function() localAddresses = privateIpv4Addresses,
    int port = 3000,
    Duration retryAfterFailure = const Duration(seconds: 10),
  })  : _cache = cache,
        _localAddresses = localAddresses,
        _port = port,
        _retryAfterFailure = retryAfterFailure;

  static const String _cacheKey = 'dev_server_url';
  static const String _retried = 'serverLocatorRetried';
  static const Duration _probeTimeout = Duration(milliseconds: 1500);
  static const int _scanBatch = 128;

  final LocalCacheManager _cache;
  final Future<List<String>> Function() _localAddresses;
  final int _port;
  final Duration _retryAfterFailure;
  final Dio _plainDio = Dio();

  /// Networks of the last successful check; null forces the next call to check again.
  String? _checkedNetwork;
  DateTime? _failedAt;
  Future<String>? _pending;

  /// Address to use now. [recheck] when the known one just failed.
  Future<String> current({bool recheck = false}) async {
    final Future<String>? pending = _pending;
    if (pending != null) return pending;
    final List<String> addresses = await _localAddresses();
    final String network = addresses.join(',');
    if (!recheck && _checkedNetwork == network) {
      return ApiEndpoints.defaultBaseUrl;
    }
    final DateTime? failedAt = _failedAt;
    if (failedAt != null &&
        DateTime.now().difference(failedAt) < _retryAfterFailure) {
      return ApiEndpoints.defaultBaseUrl;
    }
    return _pending ??=
        _locate(addresses, network).whenComplete(() => _pending = null);
  }

  /// Uses the address someone typed ("192.168.1.22" or a full URL). False when it does not answer.
  Future<bool> use(String input) async {
    String url = input.trim();
    if (!url.contains('://')) url = 'http://$url';
    final Uri? uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return false;
    final String origin =
        '${uri.scheme}://${uri.host}:${uri.hasPort ? uri.port : _port}';
    if (!await _isGateway(origin)) return false;
    await _remember(origin, (await _localAddresses()).join(','));
    return true;
  }

  Future<String> _locate(List<String> addresses, String network) async {
    _checkedNetwork = null;
    final String? saved = await _cache.getString(_cacheKey);
    // One at a time: with two gateways around, the one used before wins.
    for (final String url in <String>{
      if (saved != null) saved,
      ApiEndpoints.defaultBaseUrl,
    }) {
      if (await _isGateway(url)) return _remember(url, network);
    }

    final List<String> hosts = <String>{
      '127.0.0.1', // USB cable with "adb reverse"
      for (final String address in addresses)
        for (int i = 1; i < 255; i++)
          '${address.substring(0, address.lastIndexOf('.'))}.$i',
    }.toList();
    for (int i = 0; i < hosts.length; i += _scanBatch) {
      final List<String?> found = await Future.wait(
        hosts.skip(i).take(_scanBatch).map((String host) async {
          final String url = 'http://$host:$_port';
          return await _isGateway(url) ? url : null;
        }),
      );
      for (final String? url in found) {
        if (url != null) return _remember(url, network);
      }
    }
    _failedAt = DateTime.now();
    return ApiEndpoints.defaultBaseUrl;
  }

  Future<String> _remember(String url, String network) async {
    _failedAt = null;
    _checkedNetwork = network;
    ApiEndpoints.locatedBaseUrl.value = url;
    await _cache.saveString(_cacheKey, url);
    return url;
  }

  static Future<bool> _isGateway(String url) async {
    final HttpClient client = HttpClient()..connectionTimeout = _probeTimeout;
    try {
      return await () async {
        final HttpClientResponse response =
            await (await client.getUrl(Uri.parse('$url/health'))).close();
        final dynamic body =
            jsonDecode(await response.transform(utf8.decoder).join());
        return body is Map<String, dynamic> && body['service'] == 'api-gateway';
      }()
          .timeout(_probeTimeout * 2);
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    options.baseUrl = await current();
    // On a LAN the computer answers at once or not at all.
    options.connectTimeout = const Duration(seconds: 5);
    handler.next(options);
  }

  /// The computer moved while the phone stayed: find it and send the request there. Mutating
  /// requests carry an Idempotency-Key, so a repeat is not applied twice.
  @override
  Future<void> onError(
      DioException err, ErrorInterceptorHandler handler) async {
    final RequestOptions request = err.requestOptions;
    final bool unreachable = err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.connectionTimeout;
    if (!unreachable || request.extra[_retried] == true) {
      return handler.next(err);
    }
    final String url = await current(recheck: true);
    if (url == request.baseUrl) return handler.next(err);
    request
      ..baseUrl = url
      ..extra[_retried] = true;
    try {
      handler.resolve(await _plainDio.fetch<dynamic>(request));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }
}

/// IPv4 addresses of this device on private networks. Mobile data and VPNs are left out: the
/// computer is never there.
Future<List<String>> privateIpv4Addresses() async {
  final RegExp notLan = RegExp('^(v4-)?(rmnet|ccmni|pdp|tun|ppp|ipsec)');
  final RegExp private =
      RegExp(r'^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)');
  final List<NetworkInterface> interfaces =
      await NetworkInterface.list(type: InternetAddressType.IPv4);
  return <String>[
    for (final NetworkInterface i in interfaces)
      if (!notLan.hasMatch(i.name))
        for (final InternetAddress a in i.addresses)
          if (private.hasMatch(a.address)) a.address,
  ]..sort();
}
