import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter_test/flutter_test.dart';
import 'package:scholink_mobile/core/errors/failures.dart';
import 'package:scholink_mobile/core/network/api_client.dart';
import 'package:scholink_mobile/core/realtime/mqtt_manager.dart';
import 'package:scholink_mobile/core/storage/secure_storage_helper.dart';
import 'package:scholink_mobile/features/chat/chat_model.dart';
import 'package:scholink_mobile/features/chat/chat_repository.dart';
import 'package:scholink_mobile/features/chat/chat_viewmodel.dart';

class _FakeSecureStorage implements SecureStorageHelper {
  String? userId = 'user-1';

  @override
  Future<String?> getAccessToken() async => 'token';

  @override
  Future<String?> getRefreshToken() async => 'refresh';

  @override
  Future<String?> getUserId() async => userId;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    String? userId,
  }) async {
    this.userId = userId;
  }

  @override
  Future<void> clear() async {
    userId = null;
  }
}

class _FakeMqttManager implements MqttManager {
  final StreamController<Map<String, String>> _messages =
      StreamController<Map<String, String>>.broadcast();
  final StreamController<bool> _status = StreamController<bool>.broadcast();

  bool connected = true;
  final List<String> subscribed = <String>[];
  final List<String> unsubscribed = <String>[];

  @override
  VoidCallback? onAutoReconnected;

  @override
  bool get isConnected => connected;

  @override
  Stream<Map<String, String>> get messageStream => _messages.stream;

  @override
  Stream<bool> get connectionStatusStream => _status.stream;

  bool get hasMessageListeners => _messages.hasListener;
  bool get hasStatusListeners => _status.hasListener;

  void emitMessage(String topic, Map<String, dynamic> payload) {
    _messages.add(<String, String>{
      'topic': topic,
      'payload': jsonEncode(payload),
    });
  }

  void emitConnectionStatus(bool value) {
    connected = value;
    _status.add(value);
  }

  @override
  Future<bool> connect(String userId) async {
    connected = true;
    return true;
  }

  @override
  void disconnect() {
    connected = false;
  }

  @override
  void subscribe(String topic) {
    subscribed.add(topic);
  }

  @override
  void unsubscribe(String topic) {
    unsubscribed.add(topic);
  }

  @override
  void publish(String topic, String message) {}

  Future<void> close() async {
    await _messages.close();
    await _status.close();
  }
}

class _FakeChatApiClient implements ApiClient {
  Future<Response<dynamic>> Function(String path)? onGet;
  Future<Response<dynamic>> Function(String path, dynamic data)? onPost;
  final List<String> getPaths = <String>[];

  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    getPaths.add(path);
    if (onGet != null) {
      final Response<dynamic> res = await onGet!(path);
      return Response<T>(
        data: res.data as T,
        statusCode: res.statusCode,
        requestOptions: res.requestOptions,
      );
    }
    return Response<T>(
      data: <String, dynamic>{'messages': <dynamic>[]} as T,
      statusCode: 200,
      requestOptions: RequestOptions(path: path),
    );
  }

  @override
  Future<Response<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    if (onPost != null) {
      final Response<dynamic> res = await onPost!(path, data);
      return Response<T>(
        data: res.data as T,
        statusCode: res.statusCode,
        requestOptions: res.requestOptions,
      );
    }
    return Response<T>(
      data: <String, dynamic>{'ok': true} as T,
      statusCode: 200,
      requestOptions: RequestOptions(path: path),
    );
  }

  @override
  Future<Response<T>> put<T>(String path, {dynamic data, Options? options}) =>
      throw UnimplementedError();

  @override
  Future<Response<T>> patch<T>(String path, {dynamic data, Options? options}) =>
      throw UnimplementedError();

  @override
  Future<Response<T>> delete<T>(String path, {dynamic data, Options? options}) =>
      throw UnimplementedError();
}

Map<String, dynamic> _msgJson(String roomId, int seq, {String? content}) {
  return <String, dynamic>{
    'id': 'm_${roomId}_$seq',
    'roomId': roomId,
    'senderId': 'user-2',
    'content': content ?? 'Tin nhắn $seq',
    'seq': seq,
    'createdAt': DateTime(2026, 12, 26, 9, seq % 60).toIso8601String(),
  };
}

ChatRoomModel _room(String id, {String name = 'Đội AI'}) {
  return ChatRoomModel(
    id: id,
    type: ChatRoomType.team,
    refId: 'team_$id',
    name: name,
    participants: const <String>['user-1', 'user-2'],
  );
}

void main() {
  test('a direct chat shows the other person\'s own photo, never a stock face', () {
    ChatRoomModel room(String? photo) => ChatRoomModel(
          id: 'd1',
          type: ChatRoomType.direct,
          participants: const <String>['me', 'you'],
          members: <String, ({String? name, String? avatarUrl})>{
            'me': (name: 'Tôi', avatarUrl: 'mine.jpg'),
            'you': (name: 'Bạn', avatarUrl: photo),
          },
        );
    expect(room('yours.jpg').avatarImageUrl('me'), 'yours.jpg');
    expect(room(null).avatarImageUrl('me'), '');
  });

  late _FakeChatApiClient api;
  late _FakeMqttManager mqtt;
  late _FakeSecureStorage storage;
  late ChatViewModel vm;
  bool disposed = false;

  setUp(() {
    api = _FakeChatApiClient();
    mqtt = _FakeMqttManager();
    storage = _FakeSecureStorage();
    vm = ChatViewModel(
      repository: ChatRepository(api),
      mqttManager: mqtt,
      secureStorage: storage,
    );
  });

  tearDown(() async {
    if (!disposed) vm.dispose();
    disposed = false;
    await mqtt.close();
  });

  group('loadOlderMessages', () {
    test('loads older pages via beforeSeq, deduplicates, and stops at seq 1',
        () async {
      api.onGet = (String path) async {
        if (path.contains('beforeSeq=3')) {
          return Response<dynamic>(
            data: <String, dynamic>{
              'messages': <Map<String, dynamic>>[
                _msgJson('r1', 1),
                _msgJson('r1', 2),
                // Duplicate seq 3 should not be inserted twice
                _msgJson('r1', 3),
              ],
            },
            statusCode: 200,
            requestOptions: RequestOptions(path: path),
          );
        }
        return Response<dynamic>(
          data: <String, dynamic>{
            'messages': <Map<String, dynamic>>[
              _msgJson('r1', 3),
              _msgJson('r1', 4),
              _msgJson('r1', 5),
            ],
          },
          statusCode: 200,
          requestOptions: RequestOptions(path: path),
        );
      };

      await vm.selectRoom(_room('r1'));
      expect(vm.messages.map((ChatMessageModel m) => m.seq).toList(),
          <int>[3, 4, 5]);
      expect(vm.hasMoreOlder, isTrue);

      await vm.loadOlderMessages();
      expect(api.getPaths.last, contains('beforeSeq=3'));
      expect(vm.messages.map((ChatMessageModel m) => m.seq).toList(),
          <int>[1, 2, 3, 4, 5]);
      expect(vm.hasMoreOlder, isFalse);
      expect(vm.isLoadingOlder, isFalse);
    });

    test('sets hasMoreOlder false when older page returns empty', () async {
      api.onGet = (String path) async {
        if (path.contains('beforeSeq=10')) {
          return Response<dynamic>(
            data: <String, dynamic>{'messages': <dynamic>[]},
            statusCode: 200,
            requestOptions: RequestOptions(path: path),
          );
        }
        return Response<dynamic>(
          data: <String, dynamic>{
            'messages': <Map<String, dynamic>>[_msgJson('r1', 10)],
          },
          statusCode: 200,
          requestOptions: RequestOptions(path: path),
        );
      };

      await vm.selectRoom(_room('r1'));
      expect(vm.hasMoreOlder, isTrue);

      await vm.loadOlderMessages();
      expect(vm.hasMoreOlder, isFalse);
      expect(vm.messages.map((ChatMessageModel m) => m.seq).toList(), <int>[10]);
    });

    test('allows only one request at a time and ignores stale room response',
        () async {
      final Completer<Response<dynamic>> olderCompleter =
          Completer<Response<dynamic>>();
      int olderCalls = 0;

      api.onGet = (String path) async {
        if (path.contains('/r1/messages') && path.contains('beforeSeq=')) {
          olderCalls++;
          return olderCompleter.future;
        }
        if (path.contains('/r1/messages')) {
          return Response<dynamic>(
            data: <String, dynamic>{
              'messages': <Map<String, dynamic>>[_msgJson('r1', 5)],
            },
            statusCode: 200,
            requestOptions: RequestOptions(path: path),
          );
        }
        return Response<dynamic>(
          data: <String, dynamic>{
            'messages': <Map<String, dynamic>>[_msgJson('r2', 1)],
          },
          statusCode: 200,
          requestOptions: RequestOptions(path: path),
        );
      };

      await vm.selectRoom(_room('r1'));
      final Future<void> first = vm.loadOlderMessages();
      final Future<void> second = vm.loadOlderMessages();
      expect(vm.isLoadingOlder, isTrue);
      expect(olderCalls, 1);

      // Switch to room r2 before r1's older page finishes.
      await vm.selectRoom(_room('r2', name: 'Đội 2'));
      olderCompleter.complete(Response<dynamic>(
        data: <String, dynamic>{
          'messages': <Map<String, dynamic>>[_msgJson('r1', 1)],
        },
        statusCode: 200,
        requestOptions: RequestOptions(path: '/r1/messages'),
      ));
      await Future.wait<void>(<Future<void>>[first, second]);

      expect(vm.selectedRoom?.id, 'r2');
      expect(vm.messages.map((ChatMessageModel m) => m.id).toList(),
          <String>['m_r2_1']);
    });

    test('keeps list on failure and allows retry', () async {
      int olderAttempt = 0;
      api.onGet = (String path) async {
        if (path.contains('beforeSeq=4')) {
          olderAttempt++;
          if (olderAttempt == 1) {
            throw const NetworkFailure();
          }
          return Response<dynamic>(
            data: <String, dynamic>{
              'messages': <Map<String, dynamic>>[
                _msgJson('r1', 1),
                _msgJson('r1', 2),
                _msgJson('r1', 3),
              ],
            },
            statusCode: 200,
            requestOptions: RequestOptions(path: path),
          );
        }
        return Response<dynamic>(
          data: <String, dynamic>{
            'messages': <Map<String, dynamic>>[
              _msgJson('r1', 4),
              _msgJson('r1', 5),
            ],
          },
          statusCode: 200,
          requestOptions: RequestOptions(path: path),
        );
      };

      await vm.selectRoom(_room('r1'));
      await vm.loadOlderMessages();

      expect(vm.isLoadingOlder, isFalse);
      expect(vm.hasMoreOlder, isTrue);
      expect(vm.olderErrorMessage, isNotNull);
      expect(vm.messages.map((ChatMessageModel m) => m.seq).toList(),
          <int>[4, 5]);

      await vm.loadOlderMessages();
      expect(vm.olderErrorMessage, isNull);
      expect(vm.hasMoreOlder, isFalse);
      expect(vm.messages.map((ChatMessageModel m) => m.seq).toList(),
          <int>[1, 2, 3, 4, 5]);
    });
  });

  group('stale room race in selectRoom and loadMessages', () {
    test('late response from previous room does not overwrite current room',
        () async {
      final Completer<Response<dynamic>> r1Completer =
          Completer<Response<dynamic>>();

      api.onGet = (String path) async {
        if (path.contains('/r1/messages')) {
          return r1Completer.future;
        }
        return Response<dynamic>(
          data: <String, dynamic>{
            'messages': <Map<String, dynamic>>[_msgJson('r2', 1)],
          },
          statusCode: 200,
          requestOptions: RequestOptions(path: path),
        );
      };

      final Future<void> openR1 = vm.selectRoom(_room('r1', name: 'Phòng 1'));
      await vm.selectRoom(_room('r2', name: 'Phòng 2'));

      r1Completer.complete(Response<dynamic>(
        data: <String, dynamic>{
          'messages': <Map<String, dynamic>>[_msgJson('r1', 9)],
        },
        statusCode: 200,
        requestOptions: RequestOptions(path: '/r1/messages'),
      ));
      await openR1;

      expect(vm.selectedRoom?.id, 'r2');
      expect(vm.messages.map((ChatMessageModel m) => m.id).toList(),
          <String>['m_r2_1']);
    });

    test('closing room while loading stops selectRoom without setting isReady',
        () async {
      final Completer<Response<dynamic>> r1Completer =
          Completer<Response<dynamic>>();
      api.onGet = (String path) => r1Completer.future;

      final Future<void> openR1 = vm.selectRoom(_room('r1'));
      vm.clearSelectedRoom();

      r1Completer.complete(Response<dynamic>(
        data: <String, dynamic>{
          'messages': <Map<String, dynamic>>[_msgJson('r1', 1)],
        },
        statusCode: 200,
        requestOptions: RequestOptions(path: '/r1/messages'),
      ));
      await openR1;

      expect(vm.selectedRoom, isNull);
      expect(vm.isReady, isFalse);
      expect(vm.messages, isEmpty);
    });
  });

  group('lost permission decided by ServerFailure.statusCode == 403', () {
    test('loadMessages revokes permission on statusCode 403 with Vietnamese text',
        () async {
      api.onGet = (String path) async {
        throw const ServerFailure(
          message: 'Bạn không còn là thành viên của đội này.',
          statusCode: 403,
        );
      };

      await vm.selectRoom(_room('r1'));
      expect(vm.hasPermission, isFalse);
      expect(vm.isReady, isFalse);
      expect(vm.permissionErrorMessage,
          'Bạn không còn là thành viên của đội này.');
      expect(mqtt.unsubscribed, contains('scholink/rooms/r1/messages'));
    });

    test('catchUpMissingMessages and sendMessage revoke permission on 403 only',
        () async {
      int getCount = 0;
      api.onGet = (String path) async {
        getCount++;
        if (getCount == 1) {
          return Response<dynamic>(
            data: <String, dynamic>{
              'messages': <Map<String, dynamic>>[_msgJson('r1', 1)],
            },
            statusCode: 200,
            requestOptions: RequestOptions(path: path),
          );
        }
        // Non-403 failure containing digits "403" must NOT revoke permission.
        if (getCount == 2) {
          throw const ServerFailure(
            message: 'Lỗi máy chủ mã 4030',
            statusCode: 500,
          );
        }
        throw const ServerFailure(
          message: 'Bạn đã bị mời khỏi đội.',
          statusCode: 403,
        );
      };

      await vm.selectRoom(_room('r1'));
      await vm.catchUpMissingMessages();
      expect(vm.hasPermission, isTrue);

      await vm.catchUpMissingMessages();
      expect(vm.hasPermission, isFalse);
      expect(vm.isReady, isFalse);

      // Verify sendMessage also revokes permission on statusCode 403.
      api.onGet = (String path) async => Response<dynamic>(
            data: <String, dynamic>{'messages': <dynamic>[]},
            statusCode: 200,
            requestOptions: RequestOptions(path: path),
          );
      api.onPost = (String path, dynamic data) async {
        throw const ServerFailure(
          message: 'Bạn không còn quyền gửi tin.',
          statusCode: 403,
        );
      };

      await vm.selectRoom(_room('r2'));
      final bool sent = await vm.sendMessage('Xin chào');
      expect(sent, isFalse);
      expect(vm.hasPermission, isFalse);
      expect(vm.isReady, isFalse);
      expect(vm.messages.single.isFailed, isTrue);
      expect(vm.messages.single.errorMessage, 'Bạn không còn quyền gửi tin.');
    });
  });

  group('endSession and dispose', () {
    test('endSession unsubscribes, cancels streams, and clears own reconnect hook',
        () async {
      api.onGet = (String path) async => Response<dynamic>(
            data: <String, dynamic>{'messages': <dynamic>[]},
            statusCode: 200,
            requestOptions: RequestOptions(path: path),
          );

      await vm.selectRoom(_room('r1'));
      expect(mqtt.hasMessageListeners, isTrue);
      expect(mqtt.hasStatusListeners, isTrue);
      expect(mqtt.onAutoReconnected, isNotNull);

      vm.endSession();

      expect(mqtt.unsubscribed, contains('scholink/rooms/r1/messages'));
      expect(mqtt.hasMessageListeners, isFalse);
      expect(mqtt.hasStatusListeners, isFalse);
      expect(mqtt.onAutoReconnected, isNull);
    });

    test('endSession preserves onAutoReconnected when owned by another instance',
        () async {
      final ChatViewModel newer = ChatViewModel(
        repository: ChatRepository(api),
        mqttManager: mqtt,
        secureStorage: storage,
      );
      final VoidCallback? newerCallback = mqtt.onAutoReconnected;

      vm.endSession();
      expect(identical(mqtt.onAutoReconnected, newerCallback), isTrue);

      newer.dispose();
      expect(mqtt.onAutoReconnected, isNull);
    });

    test('does not notifyListeners after dispose even when async load resolves',
        () async {
      final Completer<Response<dynamic>> completer =
          Completer<Response<dynamic>>();
      api.onGet = (String path) => completer.future;

      int notifications = 0;
      vm.addListener(() => notifications++);

      final Future<void> pending = vm.selectRoom(_room('r1'));
      final int countBeforeDispose = notifications;
      vm.dispose();
      disposed = true;

      completer.complete(Response<dynamic>(
        data: <String, dynamic>{
          'messages': <Map<String, dynamic>>[_msgJson('r1', 1)],
        },
        statusCode: 200,
        requestOptions: RequestOptions(path: '/r1/messages'),
      ));
      await pending;

      expect(notifications, countBeforeDispose);
    });
  });
}
