import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import 'data/job_chat_repository.dart';
import 'data/chat_outbox.dart';

final jobChatRepositoryProvider = Provider<JobChatRepository>(
  (ref) => JobChatRepository(ref.watch(safeDioProvider)),
);

final chatOutboxProvider = Provider<ChatOutbox>((ref) => ChatOutbox());

final jobChatMessagesProvider = FutureProvider.autoDispose
    .family<List<JobChatMessage>, String>(
      (ref, jobId) => ref.watch(jobChatRepositoryProvider).list(jobId),
    );

final chatConversationsProvider = FutureProvider.autoDispose
    .family<List<ChatConversation>, String>(
      (ref, query) =>
          ref.watch(jobChatRepositoryProvider).conversations(query: query),
    );

final unreadChatCountProvider = Provider.autoDispose<int>((ref) {
  final convs = ref.watch(chatConversationsProvider('')).asData?.value;
  if (convs == null) return 0;
  var total = 0;
  for (final c in convs) {
    if (c.unreadCount > 0) total += c.unreadCount;
  }
  return total;
});
