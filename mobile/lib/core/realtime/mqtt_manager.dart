import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import '../constants/api_endpoints.dart';

/// Contract for real-time messaging using EMQX MQTT Broker.
abstract interface class MqttManager {
  Future<bool> connect(String userId);
  void disconnect();
  void subscribe(String topic);
  void unsubscribe(String topic);
  void publish(String topic, String message);
  Stream<Map<String, String>> get messageStream;
  Stream<bool> get connectionStatusStream;
  bool get isConnected;
  VoidCallback? onAutoReconnected;
}

/// Concrete implementation of MqttManager utilizing mqtt_server_client.
class MqttManagerImpl implements MqttManager {
  final String? _server;
  final int _port;
  MqttServerClient? _client;
  final StreamController<Map<String, String>> _messageController =
      StreamController<Map<String, String>>.broadcast();
  final StreamController<bool> _statusController =
      StreamController<bool>.broadcast();

  final Set<String> _subscribedTopics = <String>{};

  @override
  VoidCallback? onAutoReconnected;

  /// The broker checks this token and which topics its user may read.
  final Future<String?> Function() _accessToken;
  final Duration _retryDelay;

  /// Runs before each attempt, so the broker is looked for on the network the phone is on now.
  final Future<void> Function()? _findServer;
  Timer? _retryTimer;
  int _failures = 0;

  MqttManagerImpl({
    required Future<String?> Function() accessToken,
    String? server,
    int? port,
    Duration retryDelay = const Duration(seconds: 5),
    Future<void> Function()? findServer,
  })  : _accessToken = accessToken,
        _retryDelay = retryDelay,
        _findServer = findServer,
        _server = server,
        _port = port ?? ApiEndpoints.mqttPort;

  @override
  bool get isConnected =>
      _client?.connectionStatus?.state == MqttConnectionState.connected;

  @override
  Stream<Map<String, String>> get messageStream => _messageController.stream;

  @override
  Stream<bool> get connectionStatusStream => _statusController.stream;

  String? _userId;
  Future<bool>? _pending;

  /// Chat and the push listener both connect at startup: one connection per user, the second
  /// caller waits for the first instead of opening (and leaking) another socket.
  @override
  Future<bool> connect(String userId) {
    if (_userId == userId && isConnected) return Future<bool>.value(true);
    final Future<bool>? pending = _pending;
    if (_userId == userId && pending != null) return pending;
    _retryTimer?.cancel();
    final MqttServerClient? old = _client;
    _client = null;
    old?.disconnect();
    if (_userId != userId) _failures = 0;
    _userId = userId;
    final Future<bool> attempt = _connect(userId);
    _pending = attempt;
    attempt.whenComplete(() {
      if (identical(_pending, attempt)) _pending = null;
    });
    return attempt;
  }

  /// The package's own reconnect resends the first token, which expires after minutes, and
  /// retries a refused login without a pause. This one reads the current token and backs off.
  void _scheduleReconnect(String userId) {
    if (_userId != userId || (_retryTimer?.isActive ?? false)) return;
    final int factor = 1 << (_failures < 4 ? _failures : 4);
    _failures++;
    _retryTimer = Timer(_retryDelay * factor, () async {
      if (_userId == userId && await connect(userId)) onAutoReconnected?.call();
    });
  }

  Future<bool> _connect(String userId) async {
    await _findServer?.call();
    final String? token = await _accessToken();
    if (_userId != userId) return false;
    final String server = _server ?? ApiEndpoints.mqttBrokerUri;
    final String clientId =
        'scholink_flutter_${userId}_${DateTime.now().millisecondsSinceEpoch}';
    final MqttServerClient client =
        MqttServerClient.withPort(server, clientId, _port,
            maxConnectionAttempts: 1);
    _client = client;

    client.logging(on: false);
    client.keepAlivePeriod = 20;
    // Changing Wi-Fi can leave a dead socket that never reports an error.
    client.disconnectOnNoResponsePeriod = 10;

    // Callbacks for connection monitoring
    client.onConnected = () {
      debugPrint('[MQTT] onConnected triggered');
      _statusController.add(true);
    };

    client.onDisconnected = () {
      debugPrint('[MQTT] onDisconnected triggered');
      if (!identical(_client, client)) return;
      _statusController.add(false);
      _scheduleReconnect(userId);
    };

    final MqttConnectMessage connMessage = MqttConnectMessage()
        .withClientIdentifier(clientId)
        .startClean()
        .withWillQos(MqttQos.atLeastOnce);
    if (token != null) connMessage.authenticateAs(userId, token);
    client.connectionMessage = connMessage;

    try {
      final MqttClientConnectionStatus? status = await client.connect();
      if (!identical(_client, client)) {
        client.disconnect(); // logged out or switched account meanwhile
        return false;
      }
      if (status?.state == MqttConnectionState.connected) {
        debugPrint('[MQTT] Connected successfully to $server:$_port');
        _failures = 0;
        _statusController.add(true);

        // Subscribe to user private notification & chat topics, plus any room topic a screen
        // asked for while the connection was still opening (subscribe() only queued it).
        subscribe('users/$userId/notifications');
        subscribe('users/$userId/chat');
        for (final String topic in _subscribedTopics) {
          client.subscribe(topic, MqttQos.atLeastOnce);
        }

        // Listen for incoming messages
        client.updates
            ?.listen((List<MqttReceivedMessage<MqttMessage>> messages) {
          for (final MqttReceivedMessage<MqttMessage> msg in messages) {
            final MqttPublishMessage pubMsg = msg.payload as MqttPublishMessage;
            final String payload = MqttPublishPayload.bytesToStringAsString(
              pubMsg.payload.message,
            );
            _messageController.add(<String, String>{
              'topic': msg.topic,
              'payload': payload,
            });
          }
        });
        return true;
      }
    } catch (e) {
      debugPrint('[MQTT] Connection failed: $e');
      client.disconnect();
    }
    if (identical(_client, client)) {
      _statusController.add(false);
      _scheduleReconnect(userId);
    }
    return false;
  }

  @override
  void subscribe(String topic) {
    _subscribedTopics.add(topic);
    if (_client != null && isConnected) {
      _client!.subscribe(topic, MqttQos.atLeastOnce);
      debugPrint('[MQTT] Subscribed to topic: $topic');
    }
  }

  @override
  void unsubscribe(String topic) {
    _subscribedTopics.remove(topic);
    if (_client != null && isConnected) {
      _client!.unsubscribe(topic);
      debugPrint('[MQTT] Unsubscribed from topic: $topic');
    }
  }

  @override
  void publish(String topic, String message) {
    if (_client != null && isConnected) {
      final MqttClientPayloadBuilder builder = MqttClientPayloadBuilder();
      builder.addString(message);
      _client!.publishMessage(topic, MqttQos.atLeastOnce, builder.payload!);
    }
  }

  @override
  void disconnect() {
    _retryTimer?.cancel();
    _failures = 0;
    _subscribedTopics.clear();
    _userId = null;
    _pending = null;
    final MqttServerClient? old = _client;
    _client = null;
    old?.disconnect();
    _statusController.add(false);
  }
}
