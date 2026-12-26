import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart' show VoidCallback;
import '../../core/errors/failures.dart';
import '../../core/errors/result.dart';
import '../../core/realtime/mqtt_manager.dart';
import '../../core/storage/secure_storage_helper.dart';
import '../../core/viewmodels/base_viewmodel.dart';
import 'chat_model.dart';
import 'chat_repository.dart';

/// ViewModel managing state and operations for Realtime Chat in MVVM architecture (SCHOL-26).
class ChatViewModel extends BaseViewModel {
  final ChatRepository _repository;
  final MqttManager _mqttManager;
  final SecureStorageHelper _secureStorage;

  List<ChatRoomModel> _rooms = <ChatRoomModel>[];
  List<ChatMessageModel> _messages = <ChatMessageModel>[];
  ChatRoomModel? _selectedRoom;
  String? _currentUserId;

  /// Monotonic sequence cursor for the current active room.
  int _lastSeq = 0;

  /// Permission status in the current room (becomes false on 403/kicked/left team).
  bool _hasPermission = true;
  String? _permissionErrorMessage;

  /// Room readiness status (ready when messages loaded and MQTT topic subscribed).
  bool _isReady = false;

  /// Older history pagination state.
  bool _isLoadingOlder = false;
  bool _hasMoreOlder = false;
  String? _olderErrorMessage;

  /// Active MQTT room topic currently subscribed.
  String? _activeMqttTopic;

  StreamSubscription<Map<String, String>>? _mqttSubscription;
  StreamSubscription<bool>? _connectionStatusSub;
  late final VoidCallback _reconnectCallback;

  /// While a room is open and MQTT is down (broker unreachable from this network), new
  /// messages are fetched by seq every few seconds instead of only after leaving the room.
  Timer? _pollTimer;
  String? _catchingUpRoomId;
  bool _sessionEnded = false;
  bool _disposed = false;

  List<ChatRoomModel> get rooms => _rooms;
  List<ChatMessageModel> get messages => _messages;
  ChatRoomModel? get selectedRoom => _selectedRoom;
  String? get currentUserId => _currentUserId;
  int get lastSeq => _lastSeq;
  bool get hasPermission => _hasPermission;
  String? get permissionErrorMessage => _permissionErrorMessage;
  bool get isReady => _isReady;
  bool get isLoadingOlder => _isLoadingOlder;
  bool get hasMoreOlder => _hasMoreOlder;
  String? get olderErrorMessage => _olderErrorMessage;
  bool get isMqttConnected => _mqttManager.isConnected;

  ChatViewModel({
    required ChatRepository repository,
    required MqttManager mqttManager,
    required SecureStorageHelper secureStorage,
  })  : _repository = repository,
        _mqttManager = mqttManager,
        _secureStorage = secureStorage {
    _initMqttListeners();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  bool _isForbidden(Failure failure) =>
      failure is ServerFailure && failure.statusCode == 403;

  void _revokePermission(String? message) {
    _hasPermission = false;
    _isReady = false;
    _permissionErrorMessage = message;
    _pollTimer?.cancel();
    _pollTimer = null;
    if (_activeMqttTopic != null) {
      _mqttManager.unsubscribe(_activeMqttTopic!);
      _activeMqttTopic = null;
    }
  }

  int? _smallestLoadedSeq() {
    int? smallest;
    for (final ChatMessageModel m in _messages) {
      if (m.seq > 0 && (smallest == null || m.seq < smallest)) {
        smallest = m.seq;
      }
    }
    return smallest;
  }

  void _initMqttListeners() {
    // 1. Listen for real-time messages broadcast over MQTT
    _mqttSubscription =
        _mqttManager.messageStream.listen((Map<String, String> data) {
      if (_disposed || _sessionEnded) return;
      final String? topic = data['topic'];
      final String? payloadStr = data['payload'];

      if (topic != null && payloadStr != null) {
        _handleIncomingMqttMessage(topic, payloadStr);
      }
    });

    // 2. Listen for reconnection events to perform gap-recovery / catch-up via REST afterSeq
    _reconnectCallback = () {
      if (!_disposed && !_sessionEnded && _selectedRoom != null && _hasPermission) {
        unawaited(catchUpMissingMessages());
      }
    };
    _mqttManager.onAutoReconnected = _reconnectCallback;

    _connectionStatusSub =
        _mqttManager.connectionStatusStream.listen((bool connected) {
      if (_disposed || _sessionEnded) return;
      _safeNotify();
    });
  }

  /// Handles incoming MQTT message payload, deduplicates, and merges into the UI.
  void _handleIncomingMqttMessage(String topic, String payloadStr) {
    if (_disposed || _sessionEnded) return;
    try {
      final dynamic decoded = jsonDecode(payloadStr);
      if (decoded is! Map<String, dynamic>) return;

      final String roomId = (decoded['roomId'] ?? '') as String;

      // Check if message belongs to the current room
      // Large attachments arrive without content: load them through REST by seq.
      if (_selectedRoom?.id == roomId && decoded['content'] == null) {
        unawaited(catchUpMissingMessages());
      } else if (_selectedRoom != null && _selectedRoom!.id == roomId) {
        final ChatMessageModel incoming = ChatMessageModel.fromJson(decoded);
        _mergeAndDeduplicateIncoming(incoming);

        // Update read cursor if user is actively in this room
        if (incoming.seq > _lastSeq) {
          _lastSeq = incoming.seq;
          unawaited(_repository.markAsRead(roomId, _lastSeq));
        }
      }

      // Update room preview snippet and unread count in room list
      final int roomIndex =
          _rooms.indexWhere((ChatRoomModel r) => r.id == roomId);
      if (roomIndex != -1) {
        final ChatRoomModel current = _rooms[roomIndex];
        final String content = (decoded['content'] ?? '[Tệp đính kèm]') as String;
        final int msgSeq = (decoded['seq'] ?? (current.lastSeq + 1)) as int;
        final bool isCurrentSelected = _selectedRoom?.id == roomId;

        _rooms[roomIndex] = current.copyWith(
          lastMessageSnippet: content,
          lastMessageAt: DateTime.now(),
          lastSeq: max(current.lastSeq, msgSeq),
          unreadCount: isCurrentSelected ? 0 : current.unreadCount + 1,
        );
        _safeNotify();
      }
    } catch (_) {
      // Ignored non-json payloads or notifications
    }
  }

  /// Merges a newly received message and eliminates duplicates by (clientMsgId, seq, id).
  void _mergeAndDeduplicateIncoming(ChatMessageModel incoming) {
    final List<ChatMessageModel> updated =
        List<ChatMessageModel>.from(_messages);

    // 1. Check if matches any existing pending optimistic message by clientMsgId
    if (incoming.clientMsgId != null && incoming.clientMsgId!.isNotEmpty) {
      final int pendingIndex = updated.indexWhere(
        (ChatMessageModel m) => m.clientMsgId == incoming.clientMsgId,
      );
      if (pendingIndex != -1) {
        updated[pendingIndex] =
            incoming.copyWith(sendStatus: MessageSendStatus.sent);
        _sortAndAssignMessages(updated);
        return;
      }
    }

    // 2. Check if already exists by id or seq (idempotent delivery)
    final bool alreadyExists = updated.any(
      (ChatMessageModel m) =>
          (m.id.isNotEmpty && m.id == incoming.id) ||
          (m.seq > 0 && m.seq == incoming.seq),
    );

    if (alreadyExists) return;

    updated.add(incoming.copyWith(sendStatus: MessageSendStatus.sent));
    _sortAndAssignMessages(updated);
  }

  /// Sorts messages in ascending order by sequence, keeping pending/failed messages at the bottom.
  void _sortAndAssignMessages(List<ChatMessageModel> list) {
    list.sort((ChatMessageModel a, ChatMessageModel b) {
      if (a.seq > 0 && b.seq > 0) {
        return a.seq.compareTo(b.seq);
      }
      if (a.seq > 0 && b.seq <= 0) return -1;
      if (a.seq <= 0 && b.seq > 0) return 1;
      return a.createdAt.compareTo(b.createdAt);
    });

    _messages = list;
    if (_messages.isNotEmpty) {
      final Iterable<int> seqs = _messages
          .where((ChatMessageModel m) => m.seq > 0)
          .map((ChatMessageModel m) => m.seq);
      if (seqs.isNotEmpty) {
        _lastSeq = max(_lastSeq, seqs.reduce(max));
      }
    }
    _safeNotify();
  }

  Future<void> initUser() async {
    _currentUserId = await _secureStorage.getUserId();
    if (_disposed || _sessionEnded) return;
    if (_currentUserId != null && !_mqttManager.isConnected) {
      await _mqttManager.connect(_currentUserId!);
    }
  }

  Future<void> loadRooms() async {
    if (_disposed || _sessionEnded) return;
    setLoading();
    await initUser();
    if (_disposed || _sessionEnded) return;

    final Result<List<ChatRoomModel>, Failure> result =
        await _repository.getMyRooms();
    if (_disposed || _sessionEnded) return;

    result.fold<void>(
      onSuccess: (List<ChatRoomModel> data) {
        _rooms = data;
        setSuccess();
      },
      onFailure: (Failure failure) {
        setError(failure.message);
      },
    );
  }

  /// Opens a room, subscribes to its MQTT topic, loads history, and resets unread count.
  Future<void> selectRoom(ChatRoomModel room) async {
    if (_disposed || _sessionEnded) return;

    // Stop previous room's polling and unsubscribe before switching.
    _pollTimer?.cancel();
    _pollTimer = null;
    if (_activeMqttTopic != null) {
      _mqttManager.unsubscribe(_activeMqttTopic!);
      _activeMqttTopic = null;
    }

    _selectedRoom = room;
    _hasPermission = true;
    _permissionErrorMessage = null;
    _isReady = false;
    _lastSeq = 0;
    _messages = <ChatMessageModel>[];
    _isLoadingOlder = false;
    _hasMoreOlder = false;
    _olderErrorMessage = null;
    _catchingUpRoomId = null;
    _safeNotify();

    // Subscribe to new room topic: scholink/rooms/{roomId}/messages
    _activeMqttTopic = 'scholink/rooms/${room.id}/messages';
    _mqttManager.subscribe(_activeMqttTopic!);

    // Load initial history
    await loadMessages(room.id);

    // Stop if the room changed, session ended, or access was denied while loading.
    if (_disposed || _sessionEnded || _selectedRoom?.id != room.id) return;
    if (!_hasPermission) return;

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (Timer t) {
      if (_disposed || _sessionEnded || _selectedRoom?.id != room.id) {
        t.cancel();
        return;
      }
      if (!_mqttManager.isConnected) unawaited(catchUpMissingMessages());
      // Presence: the server skips chat pushes to members who read the room in the last 30 s.
      if (t.tick % 5 == 0 && _hasPermission) {
        unawaited(_repository.markAsRead(room.id, _lastSeq));
      }
    });

    // Reset unread in UI and inform backend of read receipt
    final int idx = _rooms.indexWhere((ChatRoomModel r) => r.id == room.id);
    if (idx != -1) {
      _rooms[idx] = _rooms[idx].copyWith(unreadCount: 0, lastReadSeq: _lastSeq);
    }

    if (_lastSeq > 0) {
      unawaited(_repository.markAsRead(room.id, _lastSeq));
    }

    _isReady = true;
    _safeNotify();
  }

  void clearSelectedRoom() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (_activeMqttTopic != null) {
      _mqttManager.unsubscribe(_activeMqttTopic!);
      _activeMqttTopic = null;
    }
    _selectedRoom = null;
    _messages = <ChatMessageModel>[];
    _lastSeq = 0;
    _hasPermission = true;
    _permissionErrorMessage = null;
    _isReady = false;
    _isLoadingOlder = false;
    _hasMoreOlder = false;
    _olderErrorMessage = null;
    _catchingUpRoomId = null;
    _safeNotify();
  }

  /// Loads initial message history. Handles 403 Forbidden if user is kicked or left team.
  Future<void> loadMessages(String roomId, {bool showLoading = true}) async {
    if (_disposed || _sessionEnded) return;
    if (showLoading) setLoading();

    final Result<List<ChatMessageModel>, Failure> result =
        await _repository.getMessages(roomId, limit: 50);

    // Stop if the room changed or session ended while the request was in flight.
    if (_disposed || _sessionEnded || _selectedRoom?.id != roomId) return;

    result.fold<void>(
      onSuccess: (List<ChatMessageModel> data) {
        _hasPermission = true;
        _permissionErrorMessage = null;
        _sortAndAssignMessages(data);
        final int? smallest = _smallestLoadedSeq();
        _hasMoreOlder = smallest != null && smallest > 1;
        setSuccess();
      },
      onFailure: (Failure failure) {
        if (_isForbidden(failure)) {
          _revokePermission(failure.message);
          setError(failure.message);
        } else {
          setError(failure.message);
        }
      },
    );
  }

  /// Loads the page of messages strictly before the smallest loaded seq.
  Future<void> loadOlderMessages() async {
    final ChatRoomModel? room = _selectedRoom;
    if (_disposed ||
        _sessionEnded ||
        room == null ||
        !_hasPermission ||
        _isLoadingOlder ||
        !_hasMoreOlder) {
      return;
    }

    final int? beforeSeq = _smallestLoadedSeq();
    if (beforeSeq == null || beforeSeq <= 1) {
      _hasMoreOlder = false;
      _safeNotify();
      return;
    }

    final String roomId = room.id;
    _isLoadingOlder = true;
    _olderErrorMessage = null;
    _safeNotify();

    final Result<List<ChatMessageModel>, Failure> result =
        await _repository.getMessages(
      roomId,
      beforeSeq: beforeSeq,
      limit: 50,
    );

    if (_disposed || _sessionEnded || _selectedRoom?.id != roomId) return;

    _isLoadingOlder = false;

    result.fold<void>(
      onSuccess: (List<ChatMessageModel> olderMsgs) {
        if (olderMsgs.isEmpty) {
          _hasMoreOlder = false;
          _safeNotify();
          return;
        }
        final List<ChatMessageModel> merged =
            List<ChatMessageModel>.from(_messages);
        for (final ChatMessageModel msg in olderMsgs) {
          final bool exists = merged.any(
            (ChatMessageModel m) =>
                (m.id.isNotEmpty && m.id == msg.id) ||
                (m.seq > 0 && m.seq == msg.seq),
          );
          if (!exists) {
            merged.add(msg);
          }
        }
        int? newSmallest;
        for (final ChatMessageModel m in merged) {
          if (m.seq > 0 && (newSmallest == null || m.seq < newSmallest)) {
            newSmallest = m.seq;
          }
        }
        _hasMoreOlder =
            newSmallest != null && newSmallest > 1 && newSmallest < beforeSeq;
        _sortAndAssignMessages(merged);
      },
      onFailure: (Failure failure) {
        if (_isForbidden(failure)) {
          _revokePermission(failure.message);
          _safeNotify();
        } else {
          // Keep existing messages and _hasMoreOlder so the user can retry.
          _olderErrorMessage = failure.message;
          _safeNotify();
        }
      },
    );
  }

  /// Gap-recovery: When MQTT reconnects, query missing messages using afterSeq and merge.
  Future<void> catchUpMissingMessages() async {
    if (_disposed ||
        _sessionEnded ||
        _selectedRoom == null ||
        !_hasPermission) {
      return;
    }
    final String roomId = _selectedRoom!.id;
    if (_catchingUpRoomId == roomId) return;

    _catchingUpRoomId = roomId;
    final Result<List<ChatMessageModel>, Failure> result =
        await _repository.getMessages(
      roomId,
      afterSeq: _lastSeq,
      limit: 100,
    );
    if (_catchingUpRoomId == roomId) {
      _catchingUpRoomId = null;
    }
    // The user switched rooms or session ended while this was loading.
    if (_disposed || _sessionEnded || _selectedRoom?.id != roomId) return;

    result.fold<void>(
      onSuccess: (List<ChatMessageModel> newMsgs) {
        if (newMsgs.isNotEmpty) {
          final List<ChatMessageModel> merged =
              List<ChatMessageModel>.from(_messages);
          for (final ChatMessageModel msg in newMsgs) {
            final bool exists = merged.any(
              (ChatMessageModel m) =>
                  (m.id.isNotEmpty && m.id == msg.id) ||
                  (m.seq > 0 && m.seq == msg.seq),
            );
            if (!exists) {
              merged.add(msg);
            }
          }
          _sortAndAssignMessages(merged);

          if (_lastSeq > 0) {
            unawaited(_repository.markAsRead(roomId, _lastSeq));
          }
        }
      },
      onFailure: (Failure failure) {
        if (_isForbidden(failure)) {
          _revokePermission(failure.message);
          _safeNotify();
        }
      },
    );
  }

  /// Sends a message with an idempotent clientMsgId.
  /// Displays as Pending immediately, transitions to Sent upon ACK, or Failed on error.
  Future<bool> sendMessage(String content, {String? assetId}) async {
    if (_disposed ||
        _sessionEnded ||
        _selectedRoom == null ||
        !_hasPermission ||
        !_isReady) {
      return false;
    }

    final String trimmed = content.trim();
    if (trimmed.isEmpty) return false;

    // Stable clientMsgId format: cmsg_<timestamp>_<random>
    final String clientMsgId =
        'cmsg_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(99999).toString().padLeft(5, '0')}';

    final ChatMessageModel pendingMsg = ChatMessageModel(
      id: 'temp_$clientMsgId',
      roomId: _selectedRoom!.id,
      senderId: _currentUserId ?? 'me',
      content: trimmed,
      seq: 0,
      clientMsgId: clientMsgId,
      assetId: assetId,
      createdAt: DateTime.now(),
      sendStatus: MessageSendStatus.pending,
    );

    // Optimistic UI update
    _messages.add(pendingMsg);
    _safeNotify();

    return _executeSendMessage(pendingMsg);
  }

  /// Retries sending a previously failed message using the SAME clientMsgId (Idempotent).
  Future<bool> retryMessage(ChatMessageModel failedMsg) async {
    if (_disposed || _sessionEnded || _selectedRoom == null || !_hasPermission) {
      return false;
    }

    final int index = _messages.indexWhere(
        (ChatMessageModel m) => m.clientMsgId == failedMsg.clientMsgId);
    if (index != -1) {
      _messages[index] = _messages[index].copyWith(
        sendStatus: MessageSendStatus.pending,
        errorMessage: null,
      );
      _safeNotify();
    }

    return _executeSendMessage(failedMsg);
  }

  Future<bool> _executeSendMessage(ChatMessageModel msg) async {
    final Result<ChatMessageModel, Failure> result =
        await _repository.sendMessage(
      roomId: msg.roomId,
      content: msg.content,
      clientMsgId: msg.clientMsgId!,
      assetId: msg.assetId,
    );

    if (_disposed || _sessionEnded || _selectedRoom?.id != msg.roomId) {
      return false;
    }

    return result.fold<bool>(
      onSuccess: (ChatMessageModel sent) {
        final int index = _messages.indexWhere(
          (ChatMessageModel m) => m.clientMsgId == msg.clientMsgId,
        );
        if (index != -1) {
          _messages[index] = sent.copyWith(sendStatus: MessageSendStatus.sent);
          _sortAndAssignMessages(_messages);
        }
        return true;
      },
      onFailure: (Failure failure) {
        final int index = _messages.indexWhere(
          (ChatMessageModel m) => m.clientMsgId == msg.clientMsgId,
        );
        if (_isForbidden(failure)) {
          _revokePermission(failure.message);
        }
        if (index != -1) {
          _messages[index] = _messages[index].copyWith(
            sendStatus: MessageSendStatus.failed,
            errorMessage: failure.message,
          );
        }
        _safeNotify();
        return false;
      },
    );
  }

  /// Handles user leaving the team or session revocation: unsubscribes topic and disables composer.
  void handleTeamLeft(String teamId) {
    if (_disposed || _sessionEnded) return;
    if (_selectedRoom?.refId == teamId) {
      _revokePermission('Bạn đã rời khỏi đội này.');
      _safeNotify();
    }
  }

  /// Ends the active chat session without notifying listeners (safe to call on logout/reset).
  void endSession() {
    _sessionEnded = true;
    _pollTimer?.cancel();
    _pollTimer = null;
    if (_activeMqttTopic != null) {
      _mqttManager.unsubscribe(_activeMqttTopic!);
      _activeMqttTopic = null;
    }
    if (_mqttSubscription != null) {
      unawaited(_mqttSubscription!.cancel());
      _mqttSubscription = null;
    }
    if (_connectionStatusSub != null) {
      unawaited(_connectionStatusSub!.cancel());
      _connectionStatusSub = null;
    }
    if (identical(_mqttManager.onAutoReconnected, _reconnectCallback)) {
      _mqttManager.onAutoReconnected = null;
    }
    _selectedRoom = null;
    _isReady = false;
    _isLoadingOlder = false;
    _hasMoreOlder = false;
    _catchingUpRoomId = null;
  }

  @override
  void dispose() {
    _disposed = true;
    endSession();
    super.dispose();
  }
}
