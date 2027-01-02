import 'package:flutter_test/flutter_test.dart';

import 'package:ispilo_lite/features/chat/data/chat_realtime.dart';

void main() {
  test('own typing events are ignored while peer typing events are shown', () {
    const me = 'user-me';
    expect(
      isRealtimeEventFromCurrentUser({'user_id': me}, me),
      isTrue,
      reason: 'echoed typing events from the local user must be ignored',
    );
    expect(
      isRealtimeEventFromCurrentUser({'user_id': ' user-me '}, me),
      isTrue,
    );
    expect(
      isRealtimeEventFromCurrentUser({'user_id': 'user-peer'}, me),
      isFalse,
      reason: 'typing from the recipient must be displayed',
    );
  });

  test('events without sender identity never match the current user', () {
    expect(isRealtimeEventFromCurrentUser({}, 'user-me'), isFalse);
    expect(isRealtimeEventFromCurrentUser({'user_id': 'user-me'}, ''), isFalse);
    expect(isRealtimeEventFromCurrentUser({'user_id': ''}, 'user-me'), isFalse);
  });

  test('typing event data carries the sender identity shape', () {
    const event = ChatRealtimeEvent('typing', {
      'conversation_id': 'conversation-1',
      'user_id': 'user-peer',
    });
    expect(event.type, 'typing');
    expect(isRealtimeEventFromCurrentUser(event.data, 'user-me'), isFalse);
    expect(isRealtimeEventFromCurrentUser(event.data, 'user-peer'), isTrue);
  });
}
