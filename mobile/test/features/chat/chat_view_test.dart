import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholink_mobile/core/errors/failures.dart';
import 'package:scholink_mobile/core/network/api_client.dart';
import 'package:scholink_mobile/core/realtime/mqtt_manager.dart';
import 'package:scholink_mobile/core/storage/secure_storage_helper.dart';
import 'package:scholink_mobile/features/chat/chat_model.dart';
import 'package:scholink_mobile/features/chat/chat_repository.dart';
import 'package:scholink_mobile/features/chat/chat_view.dart';
import 'package:scholink_mobile/features/chat/chat_viewmodel.dart';

class _TestSecureStorage implements SecureStorageHelper {
  @override
  Future<String?> getAccessToken() async => 'token';

  @override
  Future<String?> getRefreshToken() async => 'refresh';

  @override
  Future<String?> getUserId() async => 'user-1';

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    String? userId,
  }) async {}

  @override
  Future<void> clear() async {}
}

class _TestMqttManager implements MqttManager {
  final StreamController<Map<String, String>> _messages =
      StreamController<Map<String, String>>.broadcast();
  final StreamController<bool> _status = StreamController<bool>.broadcast();
  bool connected;

  _TestMqttManager({this.connected = true});

  @override
  VoidCallback? onAutoReconnected;

  @override
  bool get isConnected => connected;

  @override
  Stream<Map<String, String>> get messageStream => _messages.stream;

  @override
  Stream<bool> get connectionStatusStream => _status.stream;

  @override
  Future<bool> connect(String userId) async => connected;

  @override
  void disconnect() {
    connected = false;
  }

  @override
  void subscribe(String topic) {}

  @override
  void unsubscribe(String topic) {}

  @override
  void publish(String topic, String message) {}

  Future<void> close() async {
    await _messages.close();
    await _status.close();
  }
}

class _TestChatApiClient implements ApiClient {
  List<Map<String, dynamic>> rooms = <Map<String, dynamic>>[];
  Future<Response<dynamic>> Function(String path)? onGetMessages;
  Future<Response<dynamic>> Function(String path, dynamic data)? onPost;

  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    if (path == '/api/v1/chats/rooms') {
      return Response<T>(
        data: <String, dynamic>{'data': rooms} as T,
        statusCode: 200,
        requestOptions: RequestOptions(path: path),
      );
    }
    if (onGetMessages != null) {
      final Response<dynamic> res = await onGetMessages!(path);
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

void main() {
  late _TestChatApiClient api;
  late _TestMqttManager mqtt;
  late ChatViewModel vm;

  setUp(() {
    api = _TestChatApiClient();
    mqtt = _TestMqttManager(connected: true);
    vm = ChatViewModel(
      repository: ChatRepository(api),
      mqttManager: mqtt,
      secureStorage: _TestSecureStorage(),
    );
  });

  tearDown(() async {
    vm.dispose();
    await mqtt.close();
  });

  testWidgets(
      'empty room shows Chưa có tin nhắn without invented time/seq and MY_TEAMS filters team rooms only',
      (WidgetTester tester) async {
    api.rooms = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'team-1',
        'contextType': 'TEAM',
        'name': 'Đội AI Bách Khoa',
        'participants': <String>['user-1', 'user-2'],
        'lastSeq': 0,
        'unreadCount': 0,
      },
      <String, dynamic>{
        'id': 'direct-1',
        'contextType': 'DIRECT',
        'name': 'Trần Minh',
        'participants': <String>['user-1', 'user-3'],
        'lastMessageSnippet': 'Hẹn gặp chiều nay',
        'lastMessageAt': DateTime(2026, 12, 26, 10, 5).toIso8601String(),
        'lastSeq': 4,
        'unreadCount': 2,
      },
    ];

    await tester.pumpWidget(MaterialApp(home: ChatView(viewModel: vm)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Đội AI Bách Khoa'), findsOneWidget);
    expect(find.text('Trần Minh'), findsOneWidget);
    expect(find.text('Chưa có tin nhắn'), findsOneWidget);
    expect(find.text('7:54'), findsNothing);
    expect(find.text('#2'), findsNothing);
    expect(find.text('#4'), findsOneWidget);

    // Filter "Đội của tôi" must show team rooms only.
    await tester.tap(find.text('Đội của tôi'));
    await tester.pump();

    expect(find.text('Đội AI Bách Khoa'), findsOneWidget);
    expect(find.text('Trần Minh'), findsNothing);
  });

  testWidgets(
      'hides reconnect banner when connected, hides simulated call buttons outside debug, and renders real date labels',
      (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day, 10, 0);
    final DateTime yesterday = today.subtract(const Duration(days: 1));
    final DateTime older = DateTime(2025, 3, 5, 8, 30);

    api.onGetMessages = (String path) async => Response<dynamic>(
          data: <String, dynamic>{
            'messages': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'm1',
                'roomId': 'r1',
                'senderId': 'user-2',
                'content': 'Tin cũ',
                'seq': 1,
                'createdAt': older.toIso8601String(),
              },
              <String, dynamic>{
                'id': 'm2',
                'roomId': 'r1',
                'senderId': 'user-2',
                'content': 'Tin hôm qua',
                'seq': 2,
                'createdAt': yesterday.toIso8601String(),
              },
              <String, dynamic>{
                'id': 'm3',
                'roomId': 'r1',
                'senderId': 'user-1',
                'content': 'Tin hôm nay',
                'seq': 3,
                'createdAt': today.toIso8601String(),
              },
            ],
          },
          statusCode: 200,
          requestOptions: RequestOptions(path: path),
        );

    await vm.selectRoom(const ChatRoomModel(
      id: 'r1',
      type: ChatRoomType.team,
      name: 'Đội AI',
      participants: <String>['user-1', 'user-2'],
    ));

    await tester.pumpWidget(
      MaterialApp(
        home: ChatView(
          viewModel: vm,
          showSimulatedCalls: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Reconnect banner hidden when connected.
    expect(find.text('Đang kết nối lại...'), findsNothing);

    // Simulated call controls hidden outside debug mode.
    expect(find.byTooltip('Gọi thoại'), findsNothing);
    expect(find.byTooltip('Gọi Video'), findsNothing);
    expect(find.text('Mô phỏng cuộc gọi đến'), findsNothing);

    // Real date separators.
    expect(find.text('Hôm nay'), findsOneWidget);
    expect(find.text('Hôm qua'), findsOneWidget);
    expect(find.text('05/03/2025'), findsOneWidget);

    // Vietnamese tooltips on composer & navigation icon buttons.
    expect(find.byTooltip('Quay lại'), findsOneWidget);
    expect(find.byTooltip('Đính kèm tệp'), findsOneWidget);
    expect(find.byTooltip('Gửi tin nhắn'), findsOneWidget);

    vm.endSession();
  });

  testWidgets('a failed load says so instead of "Chưa có tin nhắn", and retries',
      (WidgetTester tester) async {
    bool online = false;
    api.onGetMessages = (String path) async {
      if (!online) throw const NetworkFailure();
      return Response<dynamic>(
        data: <String, dynamic>{'messages': <dynamic>[]},
        statusCode: 200,
        requestOptions: RequestOptions(path: path),
      );
    };
    await tester.pumpWidget(MaterialApp(home: ChatView(viewModel: vm)));
    await vm.selectRoom(const ChatRoomModel(
        id: 'r1', type: ChatRoomType.team, name: 'Đội', participants: <String>[]));
    await tester.pump();
    expect(find.text('Không tải được tin nhắn'), findsOneWidget);
    expect(find.text('Chưa có tin nhắn'), findsNothing);

    online = true;
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Chưa có tin nhắn'), findsOneWidget);
    vm.endSession();
  });

  testWidgets(
      'empty conversation shows no date pill and failed message shows retry tooltip',
      (WidgetTester tester) async {
    api.onGetMessages = (String path) async => Response<dynamic>(
          data: <String, dynamic>{'messages': <dynamic>[]},
          statusCode: 200,
          requestOptions: RequestOptions(path: path),
        );
    api.onPost = (String path, dynamic data) async {
      throw const NetworkFailure();
    };

    await vm.selectRoom(const ChatRoomModel(
      id: 'r1',
      type: ChatRoomType.team,
      name: 'Đội trống',
      participants: <String>['user-1'],
    ));

    await tester.pumpWidget(MaterialApp(home: ChatView(viewModel: vm)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Chưa có tin nhắn'), findsOneWidget);
    expect(find.text('Hôm nay'), findsNothing);

    // Send a failing message to check the Vietnamese retry tooltip.
    await vm.sendMessage('Thử gửi');
    await tester.pump();
    expect(find.byTooltip('Gửi lại'), findsOneWidget);

    vm.endSession();
  });

  testWidgets(
      'scrolling near top triggers loadOlderMessages without jumping to bottom',
      (WidgetTester tester) async {
    final Completer<Response<dynamic>> olderCompleter =
        Completer<Response<dynamic>>();

    api.onGetMessages = (String path) async {
      if (path.contains('beforeSeq=21')) {
        return olderCompleter.future;
      }
      return Response<dynamic>(
        data: <String, dynamic>{
          'messages': List<Map<String, dynamic>>.generate(
            20,
            (int i) => <String, dynamic>{
              'id': 'm_${21 + i}',
              'roomId': 'r1',
              'senderId': 'user-2',
              'content': 'Tin nhắn số ${21 + i}',
              'seq': 21 + i,
              'createdAt': DateTime(2026, 12, 26, 10, i).toIso8601String(),
            },
          ),
        },
        statusCode: 200,
        requestOptions: RequestOptions(path: path),
      );
    };

    await vm.selectRoom(const ChatRoomModel(
      id: 'r1',
      type: ChatRoomType.team,
      name: 'Đội lịch sử',
      participants: <String>['user-1', 'user-2'],
    ));

    await tester.pumpWidget(MaterialApp(home: ChatView(viewModel: vm)));
    await tester.pump();
    await tester.pump();

    // Drag down until near the top (oldest loaded message #21) triggers loadOlderMessages.
    for (int i = 0; i < 6 && !vm.isLoadingOlder; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pump();
    }

    expect(vm.isLoadingOlder, isTrue);
    expect(find.byKey(const Key('chat_loading_older')), findsOneWidget);

    final ScrollableState scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    final double pixelsBeforeInsert = scrollable.position.pixels;
    expect(pixelsBeforeInsert, greaterThan(0));

    olderCompleter.complete(Response<dynamic>(
      data: <String, dynamic>{
        'messages': List<Map<String, dynamic>>.generate(
          20,
          (int i) => <String, dynamic>{
            'id': 'm_${1 + i}',
            'roomId': 'r1',
            'senderId': 'user-2',
            'content': 'Tin nhắn số ${1 + i}',
            'seq': 1 + i,
            'createdAt': DateTime(2026, 12, 26, 9, i).toIso8601String(),
          },
        ),
      },
      statusCode: 200,
      requestOptions: RequestOptions(path: '/api/v1/chats/rooms/r1/messages'),
    ));
    await tester.pump();
    await tester.pump();

    expect(vm.isLoadingOlder, isFalse);
    expect(vm.hasMoreOlder, isFalse);
    expect(vm.messages.length, 40);
    // Viewport stayed at the older position rather than auto-scrolling back to 0 (bottom).
    expect(scrollable.position.pixels, closeTo(pixelsBeforeInsert, 1.0));

    vm.endSession();
  });
}
