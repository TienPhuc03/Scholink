import 'package:flutter_test/flutter_test.dart';
import 'package:scholink_mobile/features/chat/chat_model.dart';

void main() {
  test('rooms carry member names so bubbles show people, not ids', () {
    final ChatRoomModel room = ChatRoomModel.fromJson(<String, dynamic>{
      'id': 'r1',
      'contextType': 'TEAM',
      'memberIds': <String>['u1', 'u2'],
      'members': <Map<String, dynamic>>[
        <String, dynamic>{'studentId': 'u1', 'fullName': 'Nguyễn An', 'avatarUrl': ''},
        <String, dynamic>{'studentId': 'u2'},
      ],
    });
    expect(room.nameOf('u1'), 'Nguyễn An');
    expect(room.members['u1']?.avatarUrl, isNull); // gRPC sends "" for unset
    expect(room.nameOf('u2'), isNull);
    expect(room.copyWith(unreadCount: 3).nameOf('u1'), 'Nguyễn An');
  });
}
