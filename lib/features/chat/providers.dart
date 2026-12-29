import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import '../mall/providers.dart';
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
    .family<List<ChatConversation>, String>((ref, query) async {
      final coreList = await ref
          .watch(jobChatRepositoryProvider)
          .conversations(query: query);
      final mallEnabled = ref.watch(mallEnabledProvider);
      if (!mallEnabled) return coreList;

      try {
        final shopThreads = await ref
            .read(mallRepositoryProvider)
            .fetchMyShopChats();
        final q = query.trim().toLowerCase();
        final shopConvs = shopThreads
            .where((t) {
              if (t.shopSlug.isEmpty) return false;
              if (q.isEmpty) return true;
              return t.shopName.toLowerCase().contains(q) ||
                  t.shopSlug.toLowerCase().contains(q);
            })
            .map(
              (t) => ChatConversation(
                jobId: 'mall:${t.id}',
                title: 'Mall Shop',
                peerName: t.shopName.isNotEmpty ? t.shopName : 'Shop Chat',
                peerAvatar: '',
                lastMessage: 'Mall shop conversation · Tap to open',
                lastMessageAt: t.lastMessageAt,
                lastSeenAt: null,
                unreadCount: 0,
                isPinned: false,
                conversationType: 'mall_shop',
                peerId: t.shopId,
                conversationStatus: 'accepted',
                shopSlug: t.shopSlug,
              ),
            )
            .toList(growable: false);
        if (shopConvs.isEmpty) return coreList;
        final merged = <ChatConversation>[...coreList, ...shopConvs];
        merged.sort((a, b) {
          if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
          final at = a.lastMessageAt;
          final bt = b.lastMessageAt;
          if (at == null && bt == null) return 0;
          if (at == null) return 1;
          if (bt == null) return -1;
          return bt.compareTo(at);
        });
        return merged;
      } catch (_) {
        return coreList;
      }
    });

final unreadChatCountProvider = Provider.autoDispose<int>((ref) {
  final convs = ref.watch(chatConversationsProvider('')).asData?.value;
  if (convs == null) return 0;
  var total = 0;
  for (final c in convs) {
    if (!c.isMuted && c.unreadCount > 0) total += c.unreadCount;
  }
  return total;
});
