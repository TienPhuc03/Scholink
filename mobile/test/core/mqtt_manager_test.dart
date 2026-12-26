import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholink_mobile/core/realtime/mqtt_manager.dart';

/// Just enough MQTT 3.1.1 to see what the app sends and to answer CONNECT.
class FakeBroker {
  FakeBroker(this._server, this.acceptToken) {
    _server.listen((Socket socket) {
      sockets.add(socket);
      socket.listen((Uint8List data) => _onData(socket, data),
          onError: (Object _) {});
    });
  }

  static Future<FakeBroker> start(String acceptToken) async => FakeBroker(
      await ServerSocket.bind(InternetAddress.loopbackIPv4, 0), acceptToken);

  final ServerSocket _server;
  String acceptToken;
  final List<Socket> sockets = <Socket>[];
  final List<String> logins = <String>[];
  final StringBuffer subscriptions = StringBuffer();
  int get port => _server.port;

  void _onData(Socket socket, Uint8List data) {
    final String text = latin1.decode(data);
    if (data[0] >> 4 == 1) {
      final bool ok = text.endsWith(acceptToken);
      logins.add(text.contains('user-1') && ok ? 'accepted' : 'refused');
      socket.add(<int>[0x20, 2, 0, ok ? 0 : 5]);
    } else if (data[0] >> 4 == 8) {
      subscriptions.write(text);
    }
  }

  Future<void> close() async {
    for (final Socket s in sockets) {
      s.destroy();
    }
    await _server.close();
  }
}

Future<void> until(bool Function() done) async {
  for (int i = 0; i < 100 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  expect(done(), isTrue);
}

void main() {
  test('signs in with the token and retries with the current one', () async {
    final FakeBroker broker = await FakeBroker.start('token-new');
    String token = 'token-old';
    final MqttManagerImpl mqtt = MqttManagerImpl(
      accessToken: () async => token,
      server: '127.0.0.1',
      port: broker.port,
      retryDelay: const Duration(milliseconds: 100),
    );
    int recovered = 0;
    mqtt.onAutoReconnected = () => recovered++;
    mqtt.subscribe('scholink/rooms/r1/messages');

    expect(await mqtt.connect('user-1'), isFalse);
    token = 'token-new'; // an API call refreshed the session meanwhile
    await until(() => mqtt.isConnected);
    expect(broker.logins.first, 'refused');
    expect(broker.logins.last, 'accepted');
    expect(recovered, 1);

    // The broker drops the connection: back online, still in the room's topic.
    broker.subscriptions.clear();
    broker.sockets.last.destroy();
    await until(() => recovered == 2);
    await until(() => broker.subscriptions.toString().contains('rooms/r1'));

    // After logout nothing reconnects.
    final int logins = broker.logins.length;
    mqtt.disconnect();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(broker.logins.length, logins);
    expect(mqtt.isConnected, isFalse);
    await broker.close();
  });
}
