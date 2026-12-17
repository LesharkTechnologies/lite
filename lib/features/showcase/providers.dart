import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/app_providers.dart';
import 'data/showcase_post_model.dart';
import 'data/showcase_repository.dart';

final showcaseRepositoryProvider = Provider<ShowcaseRepository>((ref) {
  return ShowcaseRepository(ref.watch(safeDioProvider));
});

final userShowcasePostsProvider = FutureProvider.autoDispose.family<List<ShowcasePost>, String>((
  ref,
  userId,
) async {
  if (userId.isEmpty) return const [];
  return ref.watch(showcaseRepositoryProvider).getPostsForUser(userId);
});

final postCommentsProvider = FutureProvider.autoDispose.family<List<PostComment>, String>((
  ref,
  postId,
) async {
  if (postId.isEmpty) return const [];
  return ref.watch(showcaseRepositoryProvider).getComments(postId);
});
