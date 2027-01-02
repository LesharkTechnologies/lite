import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/cache/media_local_store.dart';
import '../../core/network/connectivity_service.dart';
import '../../core/security/url_allowlist.dart';
import '../../core/utils/seo_meta.dart';
import '../../core/utils/feed_shuffler.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_skeleton.dart';
import '../../widgets/ispilo_share_sheet.dart';
import '../../widgets/media_viewer_sheet.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/theme_mode_toggle_button.dart';
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../mall/providers.dart';
import '../mall/widgets/mall_inline_ad_card.dart';
import 'stack_answer_live.dart';
import '../auth/providers.dart';
import '../profile/providers.dart';

bool stackCanWrite(String? role) =>
    const {'isp', 'technician', 'both', 'admin'}.contains(role);

class StackTag {
  const StackTag({required this.id, required this.slug, required this.name});
  final String id, slug, name;
  factory StackTag.fromJson(Map<String, dynamic> json) => StackTag(
    id: '${json['id'] ?? json['slug'] ?? ''}',
    slug: '${json['slug'] ?? ''}',
    name: '${json['name'] ?? json['slug'] ?? ''}',
  );
}

String _stackDisplayAuthor(
  Map<dynamic, dynamic> json, {
  String fallback = 'ISPilo member',
}) {
  final uname = (json['author_username'] ?? json['username'] ?? '')
      .toString()
      .trim();
  if (uname.isNotEmpty) {
    return uname.startsWith('@') ? uname : '@$uname';
  }
  for (final key in const ['author_name', 'display_name', 'name']) {
    final s = (json[key] ?? '').toString().trim();
    if (s.isNotEmpty) return s;
  }
  return fallback;
}

class StackQuestion {
  const StackQuestion({
    required this.id,
    required this.title,
    this.body = '',
    required this.category,
    required this.author,
    this.authorUsername = '',
    this.authorAvatar = '',
    required this.score,
    required this.answers,
    required this.solved,
    this.tags = const [],
    this.imageUrls = const [],
    this.authorRole,
    this.ratingCount = 0,
    this.ratingAverage,
  });
  final String id, title, body, category, author, authorUsername, authorAvatar;
  final int score, answers, ratingCount;
  final bool solved;
  final List<StackTag> tags;
  final List<String> imageUrls;
  final String? authorRole;
  final double? ratingAverage;

  String get displayAuthor {
    final uname = authorUsername.trim();
    if (uname.isNotEmpty) {
      return uname.startsWith('@') ? uname : '@$uname';
    }
    return author;
  }

  static List<String> _parseImages(Map<String, dynamic> json) {
    final urls = <String>[];
    void addRaw(Object? item) {
      if (item is String) {
        final s = item.trim();
        if (s.isNotEmpty) urls.add(s);
      } else if (item is Map) {
        final u = (item['media_url'] ?? item['url'] ?? '').toString().trim();
        if (u.isNotEmpty) urls.add(u);
      }
    }

    for (final key in const [
      'attachments',
      'images',
      'attachment_urls',
      'media_urls',
    ]) {
      final raw = json[key];
      if (raw is List) {
        for (final entry in raw) {
          addRaw(entry);
        }
      }
    }
    return urls.toSet().toList(growable: false);
  }

  factory StackQuestion.fromJson(Map<String, dynamic> json) {
    final uname = (json['author_username'] ?? json['username'] ?? '')
        .toString()
        .trim();
    final name =
        (json['author_name'] ??
                json['display_name'] ??
                json['name'] ??
                (uname.isNotEmpty ? uname : 'ISPilo member'))
            .toString()
            .trim();
    final avatar =
        (json['author_avatar'] ??
                json['avatar_url'] ??
                json['author_avatar_url'] ??
                json['profile_picture'] ??
                '')
            .toString()
            .trim();
    final bodyText =
        (json['body'] ??
                json['body_preview'] ??
                json['excerpt'] ??
                json['summary'] ??
                '')
            .toString()
            .trim();
    return StackQuestion(
      id: '${json['id'] ?? ''}',
      title: '${json['title'] ?? ''}',
      body: bodyText,
      category: ((json['category'] as Map?)?['name'] ?? 'General').toString(),
      author: name.isEmpty ? 'ISPilo member' : name,
      authorUsername: uname,
      authorAvatar: avatar,
      score: (json['score'] as num?)?.toInt() ?? 0,
      answers: (json['answer_count'] as num?)?.toInt() ?? 0,
      solved: json['resolution_state'] == 'solved',
      tags: (json['tags'] as List? ?? const [])
          .whereType<Map>()
          .map((v) => StackTag.fromJson(Map<String, dynamic>.from(v)))
          .toList(),
      imageUrls: _parseImages(json),
      authorRole: json['author_role']?.toString(),
      ratingCount: (json['rating_count'] as num?)?.toInt() ?? 0,
      ratingAverage: (json['rating_average'] as num?)?.toDouble(),
    );
  }
}

class StackPage {
  const StackPage(this.items, this.nextCursor);
  final List<StackQuestion> items;
  final String? nextCursor;
}

class StackRepository {
  StackRepository(this._dio);
  final Dio _dio;
  Future<List<StackQuestion>> questions({
    String query = '',
    String category = '',
    String status = '',
    String tag = '',
  }) async {
    final response = await _dio.get<Object?>(
      '/stack/questions',
      queryParameters: {
        if (query.isNotEmpty) 'q': query,
        if (category.isNotEmpty) 'category_id': category,
        if (status.isNotEmpty) 'solved': status,
        if (tag.isNotEmpty) 'tag': tag,
      },
    );
    final root = response.data as Map?;
    final raw = root?['data'];
    return raw is List
        ? raw
              .whereType<Map>()
              .map((v) => StackQuestion.fromJson(Map<String, dynamic>.from(v)))
              .toList()
        : const [];
  }

  Future<StackPage> page({
    String query = '',
    String status = '',
    String tag = '',
    String? cursor,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        '/stack/questions',
        queryParameters: {
          if (query.isNotEmpty) 'q': query,
          if (status.isNotEmpty) 'solved': status,
          if (tag.isNotEmpty) 'tag': tag,
          'cursor': ?cursor,
        },
      );
      final root = response.data as Map?;
      final raw = root?['data'];
      final meta = root?['meta'];
      final nextCursor = meta is Map ? meta['next_cursor']?.toString() : null;
      return StackPage(
        raw is List
            ? raw
                  .whereType<Map>()
                  .map(
                    (v) => StackQuestion.fromJson(Map<String, dynamic>.from(v)),
                  )
                  .toList()
            : const [],
        nextCursor,
      );
    } on DioException {
      rethrow;
    }
  }

  Future<List<StackQuestion>> bookmarks() async {
    final response = await _dio.get<Object?>('/stack/bookmarks');
    final raw = (response.data as Map?)?['data'];
    return raw is List
        ? raw
              .whereType<Map>()
              .map((v) => StackQuestion.fromJson(Map<String, dynamic>.from(v)))
              .toList()
        : const [];
  }

  Future<void> subscription(
    String id, {
    required bool bookmark,
    required bool active,
  }) async {
    final path = '/stack/questions/$id/${bookmark ? 'bookmark' : 'follow'}';
    if (active) {
      await _dio.put<Object?>(path);
    } else {
      await _dio.delete<Object?>(path);
    }
  }

  Future<Map<String, dynamic>> contributor(String id) async {
    final response = await _dio.get<Object?>('/stack/users/$id/statistics');
    final raw = (response.data as Map?)?['data'];
    return raw is Map ? Map<String, dynamic>.from(raw) : const {};
  }

  Future<bool> newAnswerNotifications() async {
    final response = await _dio.get<Object?>(
      '/stack/notifications/preferences',
    );
    return ((response.data as Map?)?['data'] as Map?)?['new_answers'] != false;
  }

  Future<void> setNewAnswerNotifications(bool enabled) async {
    await _dio.put<Object?>(
      '/stack/notifications/preferences',
      data: {'new_answers': enabled},
    );
  }

  Future<List<StackQuestion>> discover() async {
    final response = await _dio.get<Object?>('/stack/feed');
    final data = (response.data as Map?)?['data'];
    if (data is List) {
      return data
          .whereType<Map>()
          .map((v) => StackQuestion.fromJson(Map<String, dynamic>.from(v)))
          .toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> question(String id) async {
    final response = await _dio.get<Object?>('/stack/questions/$id');
    final root = response.data as Map?;
    return root?['data'] is Map
        ? Map<String, dynamic>.from(root!['data'] as Map)
        : const <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> categories() async {
    final response = await _dio.get<Object?>('/stack/categories');
    final data = (response.data as Map?)?['data'];
    return data is List
        ? data
              .whereType<Map>()
              .map((v) => Map<String, dynamic>.from(v))
              .toList()
        : const [];
  }

  static String ensureQuestionMark(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return trimmed;
    if (trimmed.endsWith('?')) return trimmed;
    final cleaned = trimmed.replaceAll(RegExp(r'[\s.!]+$'), '');
    return cleaned.isEmpty ? trimmed : '$cleaned?';
  }

  Future<String> ask(
    String title,
    String body,
    String category, {
    List<String> tagIDs = const [],
  }) async {
    final normalizedTitle = ensureQuestionMark(title);
    final response = await _dio.post<Object?>(
      '/stack/questions',
      data: {
        'title': normalizedTitle,
        'body': body,
        'category_id': category,
        'tag_ids': tagIDs,
      },
    );
    return ((response.data as Map?)?['data'] as Map?)?['id']?.toString() ?? '';
  }

  Future<List<StackTag>> tags({String query = ''}) async {
    final response = await _dio.get<Object?>(
      '/stack/tags',
      queryParameters: {if (query.isNotEmpty) 'q': query},
    );
    final data = (response.data as Map?)?['data'];
    return data is List
        ? data
              .whereType<Map>()
              .map((v) => StackTag.fromJson(Map<String, dynamic>.from(v)))
              .toList()
        : const [];
  }

  Future<List<Map<String, dynamic>>> revisions({
    required String id,
    bool answer = false,
  }) async {
    final response = await _dio.get<Object?>(
      '/stack/${answer ? 'answers' : 'questions'}/$id/revisions',
    );
    final data = (response.data as Map?)?['data'];
    return data is List
        ? data
              .whereType<Map>()
              .map((v) => Map<String, dynamic>.from(v))
              .toList()
        : const [];
  }

  Future<List<Map<String, dynamic>>> similar(String title) async {
    final response = await _dio.post<Object?>(
      '/stack/questions/similar',
      data: {'title': title, 'limit': 5},
    );
    final data = ((response.data as Map?)?['data'] as Map?)?['matches'];
    return data is List
        ? data
              .whereType<Map>()
              .map((v) => Map<String, dynamic>.from(v))
              .toList()
        : const [];
  }

  Future<void> answer(String id, String body) async {
    await _dio.post<Object?>(
      '/stack/questions/$id/answers',
      data: {'body': body},
    );
  }

  Future<void> comment(String id, String body, {bool answer = false}) async {
    await _dio.post<Object?>(
      '/stack/${answer ? 'answers' : 'questions'}/$id/comments',
      data: {'body': body},
    );
  }

  Future<void> vote(String id, int desired, {bool answer = false}) async {
    final path = '/stack/${answer ? 'answers' : 'questions'}/$id/vote';
    if (desired == 0) {
      await _dio.delete<Object?>(path);
    } else {
      await _dio.put<Object?>(path, data: {'vote': desired});
    }
  }

  Future<void> accept(String questionID, String? answerID) async {
    final path = '/stack/questions/$questionID/accepted-answer';
    if (answerID == null) {
      await _dio.delete<Object?>(path);
    } else {
      await _dio.put<Object?>(path, data: {'answer_id': answerID});
    }
  }

  Future<void> report({
    required String targetType,
    required String targetID,
    required String reasonCode,
    String details = '',
  }) async {
    await _dio.post<Object?>(
      '/stack/reports',
      data: {
        'target_type': targetType,
        'target_id': targetID,
        'reason_code': reasonCode,
        'details': details,
      },
    );
  }

  Future<void> deleteComment(String id) async {
    await _dio.delete<Object?>('/stack/comments/$id');
  }

  Future<void> attachImage({
    required String targetType,
    required String targetID,
    required String mediaURL,
    required String fileName,
    required String contentType,
  }) async {
    await _dio.post<Object?>(
      '/stack/${targetType}s/$targetID/attachments',
      data: {
        'media_url': mediaURL,
        'file_name': fileName,
        'content_type': contentType,
      },
    );
  }

  Future<void> removeAttachment(String id) async {
    await _dio.delete<Object?>('/stack/attachments/$id');
  }

  Future<void> editQuestion(
    String id,
    String title,
    String body,
    int revision, {
    List<String> tagIDs = const [],
  }) async {
    await _dio.patch<Object?>(
      '/stack/questions/$id',
      data: {
        'title': title,
        'body': body,
        'revision': revision,
        'tag_ids': tagIDs,
      },
    );
  }

  Future<void> editAnswer(String id, String body, int revision) async {
    await _dio.patch<Object?>(
      '/stack/answers/$id',
      data: {'body': body, 'revision': revision},
    );
  }

  Future<void> remove(String id, {bool answer = false}) async {
    await _dio.delete<Object?>(
      '/stack/${answer ? 'answers' : 'questions'}/$id',
    );
  }

  Future<void> lockComments(String id, bool locked) async {
    await _dio.put<Object?>(
      '/stack/questions/$id/comments-lock',
      data: {'locked': locked},
    );
  }

  Future<void> rate(String id, int rating) async {
    await _dio.put<Object?>(
      '/stack/questions/$id/rating',
      data: {'rating': rating},
    );
  }

  Future<void> helpful(String id, bool helpful) async {
    await _dio.put<Object?>(
      '/stack/questions/$id/helpfulness',
      data: {'helpful': helpful},
    );
  }

  Future<void> restoreRevision({
    required String id,
    required int revision,
    bool answer = false,
  }) async {
    await _dio.post<Object?>(
      '/stack/${answer ? 'answers' : 'questions'}/$id/revisions/$revision/restore',
    );
  }

  Future<void> appeal({
    required String kind,
    required String id,
    required String reason,
  }) async {
    final path = switch (kind) {
      'question' => '/stack/questions/$id/appeal',
      'answer' => '/stack/answers/$id/appeal',
      _ => '/stack/comments/$id/appeal',
    };
    await _dio.post<Object?>(path, data: {'reason': reason});
  }

  Future<List<Map<String, dynamic>>> hiddenContributions() async {
    final response = await _dio.get<Object?>('/stack/hidden/mine');
    final data = (response.data as Map?)?['data'];
    return data is List
        ? data
              .whereType<Map>()
              .map((v) => Map<String, dynamic>.from(v))
              .toList()
        : const [];
  }
}

final stackRepositoryProvider = Provider(
  (ref) => StackRepository(ref.watch(safeDioProvider)),
);
final stackQuestionsProvider = FutureProvider.autoDispose
    .family<List<StackQuestion>, String>(
      (ref, query) =>
          ref.watch(stackRepositoryProvider).questions(query: query),
    );
final stackQuestionProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, id) {
      ref.watch(connectivityStateProvider.select((s) => s.recoveryTick));
      return ref.watch(stackRepositoryProvider).question(id);
    });
final stackDiscoverProvider = FutureProvider.autoDispose<List<StackQuestion>>((
  ref,
) {
  ref.watch(connectivityStateProvider.select((s) => s.recoveryTick));
  return ref.watch(stackRepositoryProvider).discover();
});
final stackContributorProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>(
      (ref, id) => ref.watch(stackRepositoryProvider).contributor(id),
    );
typedef StackListKey = ({String query, String filter, String tag});
final stackListingProvider = FutureProvider.autoDispose
    .family<StackPage, StackListKey>((ref, key) async {
      ref.watch(connectivityStateProvider.select((s) => s.recoveryTick));
      final repo = ref.watch(stackRepositoryProvider);
      if (key.filter == 'Discover' && key.query.isEmpty && key.tag.isEmpty) {
        return StackPage(await repo.discover(), null);
      }
      if (key.filter == 'Saved') return StackPage(await repo.bookmarks(), null);
      return repo.page(
        query: key.query,
        tag: key.tag,
        status: key.filter == 'Solved'
            ? 'solved'
            : key.filter == 'Unanswered'
            ? 'open'
            : '',
      );
    });
final stackCategoriesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>(
      (ref) => ref.watch(stackRepositoryProvider).categories(),
    );
final stackTagsProvider = FutureProvider.autoDispose<List<StackTag>>(
  (ref) => ref.watch(stackRepositoryProvider).tags(),
);
typedef StackRevisionKey = ({String id, bool answer});
final stackRevisionsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, StackRevisionKey>(
      (ref, key) => ref
          .watch(stackRepositoryProvider)
          .revisions(id: key.id, answer: key.answer),
    );

/// Shared read-only entry point. Professional contribution controls are enabled
/// by the API according to the signed-in role, so customers can safely browse.
class IspiloStackScreen extends ConsumerStatefulWidget {
  const IspiloStackScreen({super.key, this.initialTag});
  final String? initialTag;
  @override
  ConsumerState<IspiloStackScreen> createState() => _IspiloStackScreenState();
}

class StackQuestionDetailScreen extends ConsumerStatefulWidget {
  const StackQuestionDetailScreen({
    super.key,
    required this.questionID,
    this.answerID,
  });
  final String questionID;
  final String? answerID;

  @override
  ConsumerState<StackQuestionDetailScreen> createState() =>
      _StackQuestionDetailScreenState();
}

class _StackQuestionDetailScreenState
    extends ConsumerState<StackQuestionDetailScreen> {
  StackAnswerLive? _live;
  final _answerKey = GlobalKey();
  bool _focused = false;
  @override
  void initState() {
    super.initState();
    if (ref.read(hasSessionProvider).asData?.value == true) {
      _live = StackAnswerLive(ref.read(safeDioProvider), widget.questionID, () {
        if (mounted) ref.invalidate(stackQuestionProvider(widget.questionID));
      });
      unawaited(_live!.connect());
    }
  }

  @override
  void dispose() {
    unawaited(_live?.close());
    super.dispose();
  }

  Future<bool> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() operation,
  ) async {
    try {
      await operation();
      ref.invalidate(stackQuestionProvider(widget.questionID));
      ref.invalidate(stackListingProvider);
      ref.invalidate(stackQuestionsProvider);
      return true;
    } on DioException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_stackError(error))));
      }
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final questionID = widget.questionID;
    final result = ref.watch(stackQuestionProvider(questionID));
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;
    final role = signedIn ? ref.watch(sessionRoleProvider).asData?.value : null;
    final userID = signedIn
        ? ref.watch(currentProfileProvider).asData?.value.userId
        : null;
    final canWrite = stackCanWrite(role);
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('ISPilo Stack'),
      ),
      body: result.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(stackQuestionProvider(questionID)),
            child: const Text('Could not load discussion. Retry'),
          ),
        ),
        data: (item) {
          if (widget.answerID != null && !_focused) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || _focused) return;
              final target = _answerKey.currentContext;
              if (target != null) {
                _focused = true;
                Scrollable.ensureVisible(
                  target,
                  duration: const Duration(milliseconds: 350),
                  alignment: 0.15,
                );
              }
            });
          }
          return RefreshIndicator(
            onRefresh: () async =>
                ref.invalidate(stackQuestionProvider(questionID)),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.md,
                    AppSpacing.screen,
                    32,
                  ),
                  children: [
                    if (userID == item['author_id'] || role == 'admin')
                      Wrap(
                        children: [
                          TextButton.icon(
                            onPressed: () => context.push(
                              '/stack/questions/$questionID/edit',
                              extra: item,
                            ),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Edit'),
                          ),
                          TextButton.icon(
                            onPressed: () => context.push(
                              '/stack/questions/$questionID/history',
                              extra: {
                                'can_restore': true,
                                'current_revision': item['revision'],
                              },
                            ),
                            icon: const Icon(Icons.history),
                            label: const Text('History'),
                          ),
                          TextButton.icon(
                            onPressed: () => _run(
                              context,
                              ref,
                              () => ref
                                  .read(stackRepositoryProvider)
                                  .lockComments(
                                    questionID,
                                    item['comments_locked'] != true,
                                  ),
                            ),
                            icon: Icon(
                              item['comments_locked'] == true
                                  ? Icons.lock_open
                                  : Icons.lock_outline,
                            ),
                            label: Text(
                              item['comments_locked'] == true
                                  ? 'Unlock comments'
                                  : 'Lock comments',
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              if (await _pickStackImage(
                                    context,
                                    ref,
                                    'question',
                                    questionID,
                                  ) &&
                                  context.mounted) {
                                ref.invalidate(
                                  stackQuestionProvider(questionID),
                                );
                              }
                            },
                            icon: const Icon(Icons.attach_file),
                            label: const Text('Attach image'),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              if (await _confirmDelete(context) != true) return;
                              if (!context.mounted) return;
                              final deleted = await _run(
                                context,
                                ref,
                                () => ref
                                    .read(stackRepositoryProvider)
                                    .remove(questionID),
                              );
                              if (deleted && context.mounted) context.pop();
                            },
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Delete'),
                          ),
                        ],
                      ),
                    if (userID != null && userID != item['author_id'])
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => _reportContent(
                            context,
                            ref,
                            'question',
                            questionID,
                          ),
                          icon: const Icon(Icons.flag_outlined),
                          label: const Text('Report'),
                        ),
                      ),
                    Text(
                      '${item['title'] ?? ''}',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _VoteSummary(
                      likes: item['likes'],
                      dislikes: item['dislikes'],
                      viewerVote: item['viewer_vote'] as int? ?? 0,
                      enabled: canWrite && userID != item['author_id'],
                      onVote: (v) => _run(
                        context,
                        ref,
                        () => ref
                            .read(stackRepositoryProvider)
                            .vote(questionID, v),
                      ),
                    ),
                    if (!signedIn)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.sm),
                        child: Text(
                          'Read-only discussion · Sign in to vote, save, follow, or reply.',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.md),
                    Text('${item['body'] ?? ''}'),
                    if ((item['attachments'] as List? ?? const []).isNotEmpty)
                      _AttachmentStrip(
                        attachments: (item['attachments'] as List)
                            .whereType<Map>()
                            .map((v) => Map<String, dynamic>.from(v))
                            .toList(),
                      ),
                    if ((item['tags'] as List? ?? const []).isNotEmpty)
                      Wrap(
                        spacing: 4,
                        children: [
                          for (final raw in item['tags'] as List)
                            if (raw is Map)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  '${raw['name'] ?? raw['slug'] ?? ''}',
                                ),
                                onPressed: () => context.go(
                                  '/stack?tag=${Uri.encodeComponent('${raw['slug'] ?? ''}')}',
                                ),
                              ),
                        ],
                      ),
                    if (item['author_id'] != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => context.push(
                            '/stack/profile/${item['author_id']}',
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _StackAvatar(
                                  avatarUrl:
                                      '${item['author_avatar'] ?? item['avatar_url'] ?? item['profile_picture'] ?? ''}',
                                  label: _stackDisplayAuthor(
                                    item,
                                    fallback: 'Contributor',
                                  ),
                                  radius: 13,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_stackDisplayAuthor(item, fallback: 'Contributor')}'
                                  '${item['author_role'] != null ? ' · ${item['author_role']}' : ''}',
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if ((item['rating_count'] as int? ?? 0) > 0 ||
                        ((item['help_yes'] as int? ?? 0) +
                                (item['help_no'] as int? ?? 0)) >
                            0)
                      Wrap(
                        spacing: 8,
                        children: [
                          if ((item['rating_count'] as int? ?? 0) > 0)
                            Chip(
                              avatar: const Icon(Icons.star_outline, size: 18),
                              label: Text(
                                '${(item['rating_average'] as num?)?.toStringAsFixed(1) ?? '–'} · ${item['rating_count']} ratings',
                              ),
                            ),
                          if ((item['help_yes'] as int? ?? 0) +
                                  (item['help_no'] as int? ?? 0) >
                              0)
                            Chip(
                              avatar: const Icon(
                                Icons.thumb_up_outlined,
                                size: 18,
                              ),
                              label: Text(
                                '${(item['helpful_percentage'] as num?)?.toStringAsFixed(0) ?? '–'}% found this helpful',
                              ),
                            ),
                        ],
                      ),
                    if (signedIn)
                      Wrap(
                        spacing: 8,
                        children: [
                          ActionChip(
                            avatar: Icon(
                              item['bookmarked'] == true
                                  ? Icons.bookmark
                                  : Icons.bookmark_border,
                            ),
                            label: Text(
                              item['bookmarked'] == true ? 'Saved' : 'Save',
                            ),
                            onPressed: () => _run(
                              context,
                              ref,
                              () => ref
                                  .read(stackRepositoryProvider)
                                  .subscription(
                                    questionID,
                                    bookmark: true,
                                    active: item['bookmarked'] != true,
                                  ),
                            ),
                          ),
                          ActionChip(
                            avatar: Icon(
                              item['following'] == true
                                  ? Icons.notifications_active
                                  : Icons.notifications_none,
                            ),
                            label: Text(
                              item['following'] == true
                                  ? 'Following'
                                  : 'Follow',
                            ),
                            onPressed: () => _run(
                              context,
                              ref,
                              () => ref
                                  .read(stackRepositoryProvider)
                                  .subscription(
                                    questionID,
                                    bookmark: false,
                                    active: item['following'] != true,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    _Comments(
                      comments: item['comments'],
                      userID: userID,
                      admin: role == 'admin',
                      onDeleteComment: canWrite
                          ? (id) async {
                              await _run(
                                context,
                                ref,
                                () => ref
                                    .read(stackRepositoryProvider)
                                    .deleteComment(id),
                              );
                            }
                          : null,
                      onReportComment: userID == null
                          ? null
                          : (id) => _reportContent(context, ref, 'comment', id),
                      onReply: canWrite && item['comments_locked'] != true
                          ? () => _writeText(
                              context,
                              'Comment on question',
                              2000,
                              (text) => _run(
                                context,
                                ref,
                                () => ref
                                    .read(stackRepositoryProvider)
                                    .comment(questionID, text),
                              ),
                            )
                          : null,
                    ),
                    if (canWrite && userID != item['author_id'])
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: () => _run(
                              context,
                              ref,
                              () => ref
                                  .read(stackRepositoryProvider)
                                  .helpful(questionID, true),
                            ),
                            child: const Text('Helpful'),
                          ),
                          TextButton(
                            onPressed: () => _run(
                              context,
                              ref,
                              () => ref
                                  .read(stackRepositoryProvider)
                                  .helpful(questionID, false),
                            ),
                            child: const Text('Not helpful'),
                          ),
                          PopupMenuButton<int>(
                            tooltip: 'Rate discussion',
                            onSelected: (stars) => _run(
                              context,
                              ref,
                              () => ref
                                  .read(stackRepositoryProvider)
                                  .rate(questionID, stars),
                            ),
                            itemBuilder: (_) => [
                              for (var i = 1; i <= 5; i++)
                                PopupMenuItem(
                                  value: i,
                                  child: Text('$i stars'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    const Divider(height: 40),
                    Text(
                      '${item['answer_count'] ?? 0} answers',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (final raw in (item['answers'] as List? ?? const []))
                      if (raw is Map)
                        KeyedSubtree(
                          key: widget.answerID == '${raw['id']}'
                              ? _answerKey
                              : ValueKey('${raw['id']}'),
                          child: _AnswerCard(
                            answer: Map<String, dynamic>.from(raw),
                            questionID: questionID,
                            canWrite: canWrite,
                            userID: userID,
                            owner: userID == item['author_id'],
                            admin: role == 'admin',
                            locked: item['comments_locked'] == true,
                            onAction: (operation) =>
                                _run(context, ref, operation),
                            repository: ref.read(stackRepositoryProvider),
                            onReport: (type, id) =>
                                _reportContent(context, ref, type, id),
                            onAttachImage: () async {
                              if (await _pickStackImage(
                                    context,
                                    ref,
                                    'answer',
                                    '${raw['id']}',
                                  ) &&
                                  context.mounted) {
                                ref.invalidate(
                                  stackQuestionProvider(questionID),
                                );
                              }
                            },
                          ),
                        ),
                    if (canWrite)
                      FilledButton.icon(
                        onPressed: () =>
                            context.push('/stack/questions/$questionID/answer'),
                        icon: const Icon(Icons.edit_note),
                        label: const Text('Write an answer'),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AnswerCard extends StatelessWidget {
  const _AnswerCard({
    required this.answer,
    required this.questionID,
    required this.canWrite,
    required this.userID,
    required this.owner,
    required this.admin,
    required this.locked,
    required this.onAction,
    required this.repository,
    this.onReport,
    this.onAttachImage,
  });
  final Map<String, dynamic> answer;
  final String questionID;
  final bool canWrite, owner, admin, locked;
  final String? userID;
  final StackRepository repository;
  final Future<bool> Function(Future<void> Function()) onAction;
  final Future<void> Function(String targetType, String targetID)? onReport;
  final Future<void> Function()? onAttachImage;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (answer['accepted'] == true)
            const Chip(
              avatar: Icon(Icons.check_circle_outline, size: 18),
              label: Text('Accepted answer'),
            ),
          Text('${answer['body'] ?? ''}'),
          if ((answer['attachments'] as List? ?? const []).isNotEmpty)
            _AttachmentStrip(
              attachments: (answer['attachments'] as List)
                  .whereType<Map>()
                  .map((v) => Map<String, dynamic>.from(v))
                  .toList(),
            ),
          const SizedBox(height: AppSpacing.sm),
          _VoteSummary(
            likes: answer['likes'],
            dislikes: answer['dislikes'],
            viewerVote: answer['viewer_vote'] as int? ?? 0,
            enabled: canWrite && userID != answer['author_id'],
            onVote: (value) => onAction(
              () => repository.vote('${answer['id']}', value, answer: true),
            ),
          ),
          if (answer['author_id'] != null)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () =>
                  context.push('/stack/profile/${answer['author_id']}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _StackAvatar(
                      avatarUrl:
                          '${answer['author_avatar'] ?? answer['avatar_url'] ?? answer['profile_picture'] ?? ''}',
                      label: _stackDisplayAuthor(
                        answer,
                        fallback: 'Contributor',
                      ),
                      radius: 11,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _stackDisplayAuthor(answer, fallback: 'Contributor'),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () {
                  final rawBody = '${answer['body'] ?? ''}'.trim();
                  final snippet = rawBody.length > 120
                      ? '${rawBody.substring(0, 120)}...'
                      : rawBody;
                  IspiloShareSheet.show(
                    context,
                    category: 'ISPilo Stack Answer',
                    title: 'Engineering Answer on ISPilo Stack',
                    subtitle: snippet.isNotEmpty
                        ? snippet
                        : 'Read this networking answer on ISPilo Stack Kenya.',
                    badge: answer['accepted'] == true
                        ? 'Accepted'
                        : 'Stack Q&A',
                    url:
                        'https://ispilo.co.ke/stack/questions/${Uri.encodeComponent(questionID)}',
                  );
                },
                icon: const Icon(Icons.share_outlined, size: 18),
                label: const Text('Share'),
              ),
              if (onReport != null &&
                  userID != null &&
                  userID != answer['author_id'])
                TextButton.icon(
                  onPressed: () => onReport!('answer', '${answer['id']}'),
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: const Text('Report'),
                ),
            ],
          ),
          _Comments(
            comments: answer['comments'],
            userID: userID,
            admin: admin,
            onDeleteComment: canWrite
                ? (id) async {
                    await onAction(() => repository.deleteComment(id));
                  }
                : null,
            onReportComment: onReport == null
                ? null
                : (id) => onReport!('comment', id),
            onReply: canWrite && !locked
                ? () => _writeText(
                    context,
                    'Comment on answer',
                    2000,
                    (text) => onAction(
                      () => repository.comment(
                        '${answer['id']}',
                        text,
                        answer: true,
                      ),
                    ),
                  )
                : null,
          ),
          if (canWrite && owner && answer['accepted'] != true)
            TextButton.icon(
              onPressed: () => onAction(
                () => repository.accept(questionID, '${answer['id']}'),
              ),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Accept answer'),
            ),
          if (canWrite && owner && answer['accepted'] == true)
            TextButton(
              onPressed: () =>
                  onAction(() => repository.accept(questionID, null)),
              child: const Text('Remove acceptance'),
            ),
          if (canWrite && (userID == answer['author_id'] || admin))
            Wrap(
              children: [
                TextButton(
                  onPressed: () => context.push(
                    '/stack/questions/$questionID/answers/${answer['id']}/edit',
                    extra: answer,
                  ),
                  child: const Text('Edit answer'),
                ),
                TextButton(
                  onPressed: () => context.push(
                    '/stack/questions/$questionID/answers/${answer['id']}/history',
                    extra: {
                      'can_restore': true,
                      'current_revision': answer['revision'],
                    },
                  ),
                  child: const Text('History'),
                ),
                if (onAttachImage != null)
                  TextButton(
                    onPressed: onAttachImage,
                    child: const Text('Attach image'),
                  ),
                TextButton(
                  onPressed: () async {
                    if (await _confirmDelete(context) == true) {
                      await onAction(
                        () =>
                            repository.remove('${answer['id']}', answer: true),
                      );
                    }
                  },
                  child: const Text('Delete answer'),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}

class _VoteSummary extends StatelessWidget {
  const _VoteSummary({
    required this.likes,
    required this.dislikes,
    this.viewerVote = 0,
    this.enabled = false,
    this.onVote,
  });
  final Object? likes, dislikes;
  final int viewerVote;
  final bool enabled;
  final Future<Object?> Function(int)? onVote;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.sm,
    children: [
      ActionChip(
        avatar: Icon(
          viewerVote == 1 ? Icons.thumb_up : Icons.thumb_up_outlined,
          size: 16,
        ),
        label: Text('${likes ?? 0} likes'),
        onPressed: enabled ? () => onVote?.call(viewerVote == 1 ? 0 : 1) : null,
      ),
      ActionChip(
        avatar: Icon(
          viewerVote == -1 ? Icons.thumb_down : Icons.thumb_down_outlined,
          size: 16,
        ),
        label: Text('${dislikes ?? 0} dislikes'),
        onPressed: enabled
            ? () => onVote?.call(viewerVote == -1 ? 0 : -1)
            : null,
      ),
    ],
  );
}

class _Comments extends StatelessWidget {
  const _Comments({
    required this.comments,
    this.onReply,
    this.userID,
    this.admin = false,
    this.onDeleteComment,
    this.onReportComment,
  });
  final Object? comments;
  final VoidCallback? onReply;
  final String? userID;
  final bool admin;
  final Future<void> Function(String)? onDeleteComment;
  final Future<void> Function(String)? onReportComment;
  @override
  Widget build(BuildContext context) {
    final values = comments is List ? comments as List : const [];
    if (values.isEmpty && onReply == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Comments', style: Theme.of(context).textTheme.labelLarge),
          for (final raw in values)
            if (raw is Map)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant
                        .withValues(alpha: 0.55),
                  ),
                ),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: _StackAvatar(
                    avatarUrl:
                        '${raw['author_avatar'] ?? raw['avatar_url'] ?? ''}',
                    label: _stackDisplayAuthor(raw),
                    radius: 14,
                  ),
                  title: Text('${raw['body'] ?? ''}'),
                  subtitle: Text(_stackDisplayAuthor(raw)),
                  trailing: _commentMenu(raw),
                ),
              ),
          if (onReply != null)
            TextButton.icon(
              onPressed: onReply,
              icon: const Icon(Icons.reply),
              label: const Text('Add comment'),
            ),
        ],
      ),
    );
  }

  Widget? _commentMenu(Map raw) {
    final id = '${raw['id'] ?? ''}';
    if (id.isEmpty) return null;
    final canDelete =
        onDeleteComment != null && (admin || '${raw['author_id']}' == userID);
    final canReport = onReportComment != null;
    if (!canDelete && !canReport) return null;
    return PopupMenuButton<String>(
      tooltip: 'Comment actions',
      onSelected: (value) {
        if (value == 'delete') onDeleteComment?.call(id);
        if (value == 'report') onReportComment?.call(id);
      },
      itemBuilder: (context) => [
        if (canDelete)
          const PopupMenuItem(value: 'delete', child: Text('Delete comment')),
        if (canReport)
          const PopupMenuItem(value: 'report', child: Text('Report comment')),
      ],
    );
  }
}

class _IspiloStackScreenState extends ConsumerState<IspiloStackScreen> {
  String _query = '';
  Timer? _debounce;
  String _input = '';
  String _filter = 'Discover';
  String _tag = '';
  List<StackQuestion> _additional = [];
  String? _nextCursor;
  bool _hasAdvanced = false;
  bool _loadingMore = false;
  int _shuffleSeed = DateTime.now().microsecondsSinceEpoch & 0x7fffffff;

  void _reshuffle() =>
      _shuffleSeed = DateTime.now().microsecondsSinceEpoch & 0x7fffffff;
  @override
  void initState() {
    super.initState();
    _tag = widget.initialTag?.trim() ?? '';
    setPageSeoMeta(
      title:
          'ISPilo Stack — Networking & Fiber Q&A for Kenya ISPs & Technicians',
      description: 'Practical networking, MikroTik, PPPoE, fiber splicing, and Wi-Fi troubleshooting guides shared by verified ISPs and field technicians in Kenya.',
    );
  }

  @override
  void didUpdateWidget(covariant IspiloStackScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextTag = widget.initialTag?.trim() ?? '';
    if (nextTag != _tag) {
      setState(() {
        _tag = nextTag;
        _resetListing();
      });
    }
  }

  Future<void> _more(String? firstCursor) async {
    final cursor = _hasAdvanced ? _nextCursor : firstCursor;
    if (cursor == null || _loadingMore) return;
    final query = _query, filter = _filter, tag = _tag;
    setState(() => _loadingMore = true);
    try {
      final page = await ref
          .read(stackRepositoryProvider)
          .page(
            query: query,
            tag: tag,
            status: filter == 'Solved'
                ? 'solved'
                : filter == 'Unanswered'
                ? 'open'
                : '',
            cursor: cursor,
          );
      if (!mounted || query != _query || filter != _filter || tag != _tag) {
        return;
      }
      setState(() {
        final ids = _additional.map((q) => q.id).toSet();
        _additional.addAll(page.items.where((q) => ids.add(q.id)));
        _nextCursor = page.nextCursor;
        _hasAdvanced = true;
      });
    } on DioException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_stackError(e))));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _resetListing() {
    _additional = [];
    _nextCursor = null;
    _hasAdvanced = false;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final key = (query: _query, filter: _filter, tag: _tag);
    final questions = ref.watch(stackListingProvider(key));
    final categories = ref.watch(stackCategoriesProvider);
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;
    final canWrite = stackCanWrite(
      signedIn ? ref.watch(sessionRoleProvider).asData?.value : null,
    );
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('ISPilo Stack'),
        actions: [
          const ThemeModeToggleButton(),
          IconButton(
            onPressed: () => context.push('/stack/settings'),
            tooltip: 'Stack settings',
            icon: const Icon(Icons.settings_outlined),
          ),
          IconButton(
            tooltip: 'Ask the community',
            onPressed: canWrite
                ? () => context.push('/stack/questions/ask')
                : null,
            icon: const Icon(Icons.add_comment_outlined),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: RefreshIndicator(
            onRefresh: () async {
              setState(() {
                _resetListing();
                _reshuffle();
              });
              ref.invalidate(stackListingProvider(key));
            },
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.md,
                AppSpacing.screen,
                32,
              ),
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: SoftSurface.cardDecoration(
                    context,
                    radius: 20,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? scheme.primaryContainer.withValues(alpha: 0.28)
                        : scheme.primaryContainer.withValues(alpha: 0.55),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Solve it together.',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: scheme.onSurface,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Practical networking knowledge shared by ISPs and technicians.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextField(
                        onChanged: (v) {
                          _debounce?.cancel();
                          _input = v;
                          _debounce = Timer(
                            const Duration(milliseconds: 400),
                            () {
                              if (mounted) {
                                setState(() {
                                  _query = _input.trim();
                                  _resetListing();
                                });
                              }
                            },
                          );
                        },
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: 'Search PPPoE, fiber, MikroTik…',
                          filled: true,
                          fillColor: scheme.surface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 8,
                    children: [
                      for (final filter in const [
                        'Discover',
                        'Newest',
                        'Unanswered',
                        'Solved',
                        'Saved',
                      ])
                        if (filter != 'Saved' || signedIn)
                          ChoiceChip(
                            label: Text(filter),
                            selected: _filter == filter,
                            onSelected: (_) => setState(() {
                              _filter = filter;
                              _resetListing();
                            }),
                          ),
                    ],
                  ),
                ),
                if (_tag.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: InputChip(
                      label: Text('Tag: $_tag'),
                      onDeleted: () {
                        context.go('/stack');
                        setState(() {
                          _tag = '';
                          _resetListing();
                        });
                      },
                    ),
                  ),
                if (_filter == 'Discover' && _query.isEmpty && _tag.isEmpty)
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _resetListing();
                        _reshuffle();
                      });
                      ref.invalidate(stackListingProvider(key));
                    },
                    icon: const Icon(Icons.shuffle),
                    label: const Text('Show more questions'),
                  ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Categories',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                categories.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => TextButton(
                    onPressed: () => ref.invalidate(stackCategoriesProvider),
                    child: const Text('Retry categories'),
                  ),
                  data: (items) => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: 8,
                      children: [
                        for (final c in items)
                          ActionChip(
                            label: Text('${c['name']}'),
                            onPressed: () =>
                                context.push('/stack/categories/${c['id']}'),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  _query.isNotEmpty ? 'Search results' : '$_filter questions',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: AppSpacing.sm),
                questions.when(
                  loading: () => Column(
                    children: [
                      for (var i = 0; i < 3; i++)
                        Container(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: scheme.outlineVariant.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                          child: const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppSkeletonBox(
                                width: 110,
                                height: 14,
                                radius: 999,
                              ),
                              SizedBox(height: 10),
                              AppSkeletonBox(
                                width: double.infinity,
                                height: 18,
                              ),
                              SizedBox(height: 8),
                              AppSkeletonBox(width: 180, height: 12),
                            ],
                          ),
                        ),
                    ],
                  ),
                  error: (_, _) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Stack discussions could not load. Pull to retry.',
                    ),
                  ),
                  data: (page) {
                    final unique = <String, StackQuestion>{
                      for (final q in page.items) q.id: q,
                      for (final q in _additional) q.id: q,
                    };
                    final items = _filter == 'Discover'
                        ? FeedShuffler.seededShuffle<StackQuestion>(
                            unique.values,
                            (q) => q.id,
                            _shuffleSeed,
                          )
                        : unique.values.toList();
                    final stackAds =
                        ref
                            .watch(mallFeedAdsProvider('stack_feed'))
                            .asData
                            ?.value ??
                        const [];
                    return items.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'No questions yet. Be the first to start a technical discussion.',
                            ),
                          )
                        : Column(
                            children: [
                              for (var i = 0; i < items.length; i++) ...[
                                _StackQuestionCard(question: items[i]),
                                if (stackAds.isNotEmpty && (i + 1) % 5 == 0)
                                  MallInlineAdCard(
                                    ad:
                                        stackAds[((i + 1) ~/ 5 - 1) %
                                            stackAds.length],
                                  ),
                              ],
                              if (_filter != 'Discover' &&
                                  _filter != 'Saved' &&
                                  (_hasAdvanced
                                          ? _nextCursor
                                          : page.nextCursor) !=
                                      null)
                                TextButton(
                                  onPressed: _loadingMore
                                      ? null
                                      : () => _more(page.nextCursor),
                                  child: Text(
                                    _loadingMore
                                        ? 'Loading…'
                                        : 'Load more questions',
                                  ),
                                ),
                            ],
                          );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StackQuestionCard extends StatelessWidget {
  const _StackQuestionCard({required this.question});

  final StackQuestion question;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusColors = AppStatusColors.of(context);
    final handle = question.displayAuthor;
    final cleanInitial = handle.replaceFirst('@', '').trim();

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .65)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/stack/${Uri.encodeComponent(question.id)}'),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      question.category,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  if (question.solved) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColors.successContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            size: 13,
                            color: statusColors.onSuccessContainer,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Solved',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: statusColors.onSuccessContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Text(
                question.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                  height: 1.35,
                ),
              ),
              if (question.body.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  question.body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
              if (question.imageUrls.isNotEmpty) ...[
                const SizedBox(height: 10),
                if (question.imageUrls.length == 1)
                  GestureDetector(
                    onTap: () => MediaViewer.showPhoto(
                      context,
                      url: question.imageUrls.first,
                      title: question.title,
                      subtitle: handle,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: AspectRatio(
                          aspectRatio: 16 / 10,
                          child: SecureMediaImage(
                            url: question.imageUrls.first,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SizedBox(
                    height: 112,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: question.imageUrls.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, idx) {
                        final imgUrl = question.imageUrls[idx];
                        return GestureDetector(
                          onTap: () => MediaViewer.showPhoto(
                            context,
                            url: imgUrl,
                            title: question.title,
                            subtitle: handle,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 112,
                              height: 112,
                              child: SecureMediaImage(
                                url: imgUrl,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  _StackAvatar(
                    avatarUrl: question.authorAvatar,
                    label: cleanInitial,
                    radius: 12,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      handle,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  if (question.authorRole != null &&
                      question.authorRole!.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        question.authorRole!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (question.tags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final tag in question.tags)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(tag.name),
                        onPressed: () => context.go(
                          '/stack?tag=${Uri.encodeComponent(tag.slug)}',
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Divider(
                height: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.question_answer_outlined,
                    size: 15,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${question.answers} answers',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Icon(
                    Icons.thumb_up_outlined,
                    size: 15,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${question.score} votes',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (question.ratingCount > 0) ...[
                    Icon(Icons.star_rounded, size: 16, color: scheme.primary),
                    const SizedBox(width: 2),
                    Text(
                      '${question.ratingAverage?.toStringAsFixed(1) ?? '–'} (${question.ratingCount})',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _stackError(DioException error) {
  final data = error.response?.data;
  if (data is Map && data['message'] is String) {
    return data['message'] as String;
  }
  return error.response?.statusCode == 403
      ? 'This action requires an ISP or technician account.'
      : 'Could not save. Check your connection and retry.';
}

Future<bool?> _confirmDelete(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (dialog) => AlertDialog(
    title: const Text('Delete this contribution?'),
    content: const Text('It will be removed from public discussion.'),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(dialog, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(dialog, true),
        child: const Text('Delete'),
      ),
    ],
  ),
);

Future<bool> _pickStackImage(
  BuildContext context,
  WidgetRef ref,
  String targetType,
  String targetID,
) async {
  try {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2400,
      imageQuality: 85,
    );
    if (file == null) return false;
    final contentType = _stackImageType(file.mimeType, file.name);
    if (contentType == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Choose a JPEG, PNG, or WebP image.')),
        );
      }
      return false;
    }
    final mediaURL = await ref
        .read(mediaRepositoryProvider)
        .upload(file, MediaKind.stackAttachment);
    await ref
        .read(stackRepositoryProvider)
        .attachImage(
          targetType: targetType,
          targetID: targetID,
          mediaURL: mediaURL,
          fileName: file.name,
          contentType: contentType,
        );
    return true;
  } on MediaUploadFailure catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
    return false;
  } on DioException catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_stackError(error))));
    }
    return false;
  }
}

String? _stackImageType(String? mimeType, String fileName) {
  final mime = mimeType?.split(';').first.trim().toLowerCase() ?? '';
  if (const {
    'image/jpeg',
    'image/jpg',
    'image/png',
    'image/webp',
  }.contains(mime)) {
    return mime;
  }
  final name = fileName.toLowerCase();
  if (name.endsWith('.jpg') || name.endsWith('.jpeg')) return 'image/jpeg';
  if (name.endsWith('.png')) return 'image/png';
  if (name.endsWith('.webp')) return 'image/webp';
  return null;
}

class _AttachmentStrip extends StatelessWidget {
  const _AttachmentStrip({required this.attachments});
  final List<Map<String, dynamic>> attachments;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: SizedBox(
      height: 140,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: attachments.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final item = attachments[index];
          final rawUrl = '${item['media_url'] ?? ''}'.trim();
          final caption = '${item['caption'] ?? item['file_name'] ?? ''}'
              .trim();
          final contentType = '${item['content_type'] ?? ''}'.trim();
          return MediaPreviewCard(
            url: rawUrl,
            title: caption.isNotEmpty ? caption : 'Stack attachment',
            contentType: contentType.isNotEmpty ? contentType : null,
            width: 196,
            height: 140,
            allowDownload: true,
          );
        },
      ),
    ),
  );
}

Future<void> _reportContent(
  BuildContext context,
  WidgetRef ref,
  String targetType,
  String targetID,
) async {
  const reasons = <String, String>{
    'SPAM': 'Spam or promotional content',
    'ABUSE': 'Harassment or abusive language',
    'CREDENTIALS': 'Exposed credentials or secrets',
    'CUSTOMER_DATA': 'Customer or personal information',
    'OFF_TOPIC': 'Off-topic or low-quality',
    'OTHER': 'Other safety concern',
  };
  final reason = await showDialog<String>(
    context: context,
    builder: (dialog) => SimpleDialog(
      title: const Text('Report content'),
      children: [
        for (final entry in reasons.entries)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, entry.key),
            child: Text(entry.value),
          ),
      ],
    ),
  );
  if (reason == null) return;
  try {
    await ref
        .read(stackRepositoryProvider)
        .report(targetType: targetType, targetID: targetID, reasonCode: reason);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report submitted for moderator review.')),
      );
    }
  } on DioException catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_stackError(error))));
    }
  }
}

Future<void> _writeText(
  BuildContext context,
  String title,
  int maxLength,
  Future<bool> Function(String) submit, {
  String initial = '',
}) async {
  final controller = TextEditingController(text: initial);
  try {
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLength: maxLength,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'Write a helpful technical explanation',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              final saved = await submit(text);
              if (saved && dialog.mounted) Navigator.pop(dialog);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  } finally {
    controller.dispose();
  }
}

class StackCategoryScreen extends ConsumerWidget {
  const StackCategoryScreen({super.key, required this.categoryID});
  final String categoryID;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(stackCategoryQuestionsProvider(categoryID));
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Category questions'),
      ),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () =>
                ref.invalidate(stackCategoryQuestionsProvider(categoryID)),
            child: const Text('Retry'),
          ),
        ),
        data: (questions) => ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            for (final q in questions) _StackQuestionCard(question: q),
          ],
        ),
      ),
    );
  }
}

final stackCategoryQuestionsProvider = FutureProvider.autoDispose
    .family<List<StackQuestion>, String>(
      (ref, id) => ref.watch(stackRepositoryProvider).questions(category: id),
    );

class StackContributorScreen extends ConsumerWidget {
  const StackContributorScreen({super.key, required this.userID});
  final String userID;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contributor = ref.watch(stackContributorProvider(userID));
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Stack contributor'),
      ),
      body: contributor.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(stackContributorProvider(userID)),
            child: const Text('Retry contributor profile'),
          ),
        ),
        data: (profile) {
          final name = '${profile['name'] ?? 'Contributor'}';
          final avatarUrl = '${profile['avatar_url'] ?? ''}'.trim();
          final myId = ref.watch(currentProfileProvider).asData?.value.userId;
          final canMessage = userID.isNotEmpty && userID != myId;
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.screen),
            children: [
              Row(
                children: [
                  _StackAvatar(avatarUrl: avatarUrl, label: name, radius: 30),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        Text(
                          '${profile['role'] ?? ''} · ISPilo Stack community recognition',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (canMessage) ...[
                const SizedBox(height: AppSpacing.md),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () => context.push(
                      '/social/chat/${Uri.encodeComponent(userID)}?name=${Uri.encodeQueryComponent(name)}&avatar=${Uri.encodeQueryComponent(avatarUrl)}',
                    ),
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: const Text('Message'),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(label: Text('${profile['reputation'] ?? 0} reputation')),
                  Chip(label: Text('${profile['questions'] ?? 0} questions')),
                  Chip(label: Text('${profile['answers'] ?? 0} answers')),
                  Chip(
                    label: Text(
                      '${profile['accepted_solutions'] ?? 0} accepted solutions',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'Community reputation is separate from professional verification and service ratings.',
              ),
            ],
          );
        },
      ),
    );
  }
}

class StackSettingsScreen extends ConsumerStatefulWidget {
  const StackSettingsScreen({super.key});
  @override
  ConsumerState<StackSettingsScreen> createState() =>
      _StackSettingsScreenState();
}

class _StackSettingsScreenState extends ConsumerState<StackSettingsScreen> {
  bool? enabled;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final value = await ref
          .read(stackRepositoryProvider)
          .newAnswerNotifications();
      if (mounted) setState(() => enabled = value);
    } on DioException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load Stack preferences.')),
        );
      }
    }
  }

  Future<void> _save(bool value) async {
    setState(() => saving = true);
    try {
      await ref.read(stackRepositoryProvider).setNewAnswerNotifications(value);
      if (mounted) setState(() => enabled = value);
    } on DioException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update notification preference.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const AppBackButton(),
      title: const Text('Stack settings'),
    ),
    body: enabled == null
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            children: [
              SwitchListTile(
                title: const Text('New answer notifications'),
                subtitle: const Text(
                  'In-app alerts for questions you follow. Turn off any time.',
                ),
                value: enabled!,
                onChanged: saving ? null : _save,
              ),
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: const Text('Hidden contributions'),
                subtitle: const Text(
                  'Review moderation reasons and submit an appeal.',
                ),
                onTap: () => context.push('/stack/hidden'),
              ),
              if (ref.watch(sessionRoleProvider).asData?.value == 'admin')
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: const Text('Moderation queue'),
                  subtitle: const Text(
                    'Reports, hidden content, tags and delivery retries.',
                  ),
                  onTap: () => context.push('/stack/admin/moderation'),
                ),
            ],
          ),
  );
}

class StackComposerScreen extends ConsumerStatefulWidget {
  const StackComposerScreen({
    super.key,
    this.questionID,
    this.answerID,
    this.initial,
    this.answering = false,
  });
  final String? questionID, answerID;
  final Map<String, dynamic>? initial;
  final bool answering;
  @override
  ConsumerState<StackComposerScreen> createState() =>
      _StackComposerScreenState();
}

class _StackComposerScreenState extends ConsumerState<StackComposerScreen> {
  final title = TextEditingController(), body = TextEditingController();
  static const _draftStorage = FlutterSecureStorage();
  String? _draftKey;
  Timer? _draftTimer;
  String? category;
  bool saving = false;
  bool _published = false;
  Timer? timer;
  List<Map<String, dynamic>> matches = [];
  final Set<String> _tagIDs = {};
  XFile? _attachment;
  Uint8List? _attachmentPreview;
  String? _attachmentType;
  MediaTransferProgress? _uploadProgress;
  int sequence = 0;
  bool get isAnswer => widget.answering;
  bool get editAnswer => widget.answerID != null;
  bool get editQuestion =>
      widget.questionID != null && !widget.answering && widget.answerID == null;
  @override
  void initState() {
    super.initState();
    title.text = '${widget.initial?['title'] ?? ''}';
    body.text = '${widget.initial?['body'] ?? ''}';
    final initialTags = widget.initial?['tags'];
    if (initialTags is List) {
      for (final raw in initialTags) {
        if (raw is Map && raw['id'] != null) _tagIDs.add('${raw['id']}');
      }
    }
    if (widget.questionID == null) {
      title.addListener(_scheduleDraft);
      body.addListener(_scheduleDraft);
      unawaited(_loadDraft());
    }
  }

  Future<void> _loadDraft() async {
    try {
      final profile = await ref.read(currentProfileProvider.future);
      final userID = profile.userId;
      if (!mounted || userID.isEmpty) return;
      _draftKey = 'stack.draft.$userID';
      final raw = await _draftStorage.read(key: _draftKey!);
      if (!mounted ||
          raw == null ||
          title.text.isNotEmpty ||
          body.text.isNotEmpty) {
        return;
      }
      final data = jsonDecode(raw);
      if (data is Map) {
        title.text = '${data['title'] ?? ''}';
        body.text = '${data['body'] ?? ''}';
        category = data['category']?.toString();
        final savedTags = data['tag_ids'];
        if (savedTags is List) {
          _tagIDs
            ..clear()
            ..addAll(savedTags.map((value) => '$value'));
        }
        setState(() {});
      }
    } on Object {
      /* Draft remains in memory if secure storage is unavailable. */
    }
  }

  void _scheduleDraft() {
    if (_draftKey == null) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(
      const Duration(milliseconds: 500),
      () => unawaited(_saveDraft()),
    );
  }

  Future<void> _saveDraft() async {
    final key = _draftKey;
    if (key == null) return;
    try {
      await _draftStorage.write(
        key: key,
        value: jsonEncode({
          'title': title.text,
          'body': body.text,
          'category': category,
          'tag_ids': _tagIDs.toList(),
        }),
      );
    } on Object {
      /* Never fail publication because local storage is unavailable. */
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    _draftTimer?.cancel();
    if (widget.questionID == null && !_published) unawaited(_saveDraft());
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> suggest(String value) async {
    timer?.cancel();
    final current = ++sequence;
    if (value.trim().length < 3) {
      setState(() => matches = []);
      return;
    }
    timer = Timer(const Duration(milliseconds: 400), () async {
      try {
        final result = await ref
            .read(stackRepositoryProvider)
            .similar(value.trim());
        if (mounted && current == sequence) setState(() => matches = result);
      } catch (_) {
        if (mounted && current == sequence) setState(() => matches = []);
      }
    });
  }

  Future<void> _pickAttachment() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2400,
      imageQuality: 88,
    );
    if (file == null || !mounted) return;
    final type = _stackImageType(file.mimeType, file.name);
    if (type == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a JPEG, PNG, or WebP image.')),
      );
      return;
    }
    final length = await file.length();
    if (length <= 0 || length > 5 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Stack images must be 5 MB or smaller.'),
          ),
        );
      }
      return;
    }
    final preview = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _attachment = file;
      _attachmentType = type;
      _attachmentPreview = preview;
    });
  }

  Future<void> save() async {
    if (saving) return;
    final text = body.text.trim();
    if (text.length < 20) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please provide at least 20 characters.')),
      );
      return;
    }
    setState(() => saving = true);
    try {
      final repo = ref.read(stackRepositoryProvider);
      String id = widget.questionID ?? '';
      if (editAnswer) {
        await repo.editAnswer(
          widget.answerID!,
          text,
          widget.initial?['revision'] as int? ?? 1,
        );
      } else if (isAnswer) {
        await repo.answer(id, text);
      } else {
        final heading = title.text.trim();
        if (heading.length < 15) {
          throw StateError('Title must be at least 15 characters.');
        }
        if (editQuestion) {
          await repo.editQuestion(
            id,
            heading,
            text,
            widget.initial?['revision'] as int? ?? 1,
            tagIDs: _tagIDs.toList(),
          );
          final selected = _attachment;
          if (selected != null) {
            final mediaURL = await ref
                .read(mediaRepositoryProvider)
                .upload(
                  selected,
                  MediaKind.stackAttachment,
                  onTransferProgress: (progress) {
                    if (mounted) setState(() => _uploadProgress = progress);
                  },
                );
            await repo.attachImage(
              targetType: 'question',
              targetID: id,
              mediaURL: mediaURL,
              fileName: selected.name,
              contentType: _attachmentType ?? 'image/jpeg',
            );
          }
        } else {
          if (category == null) throw StateError('Choose a category.');
          final selected = _attachment;
          String? uploadedUrl;
          if (selected != null) {
            uploadedUrl = await ref
                .read(mediaRepositoryProvider)
                .upload(
                  selected,
                  MediaKind.stackAttachment,
                  onTransferProgress: (progress) {
                    if (mounted) setState(() => _uploadProgress = progress);
                  },
                );
          }
          id = await repo.ask(
            heading,
            text,
            category!,
            tagIDs: _tagIDs.toList(),
          );
          _published = true;
          if (selected != null && uploadedUrl != null) {
            var attached = false;
            Object? attachError;
            for (var attempt = 0; attempt < 2 && !attached; attempt++) {
              if (attempt > 0) {
                await Future<void>.delayed(const Duration(milliseconds: 350));
              }
              try {
                await repo.attachImage(
                  targetType: 'question',
                  targetID: id,
                  mediaURL: uploadedUrl,
                  fileName: selected.name,
                  contentType: _attachmentType ?? 'image/jpeg',
                );
                attached = true;
              } catch (err) {
                attachError = err;
              }
            }
            if (!attached && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    attachError is DioException
                        ? 'Question published, but image link failed: ${_stackError(attachError)}'
                        : 'Question published, but its image could not be linked. Open Edit to retry.',
                  ),
                ),
              );
            }
          }
          _draftTimer?.cancel();
          if (_draftKey != null) await _draftStorage.delete(key: _draftKey!);
        }
      }
      if (!mounted) return;
      ref.invalidate(stackQuestionsProvider(''));
      if (widget.questionID != null) {
        ref.invalidate(stackQuestionProvider(widget.questionID!));
      }
      context.go('/stack/$id');
    } on DioException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_stackError(e))));
      }
    } on StateError catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(stackCategoriesProvider);
    final tags = ref.watch(stackTagsProvider);
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(
          editQuestion
              ? 'Edit question'
              : editAnswer
              ? 'Edit answer'
              : isAnswer
              ? 'Write an answer'
              : 'Ask a question',
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.screen),
            children: [
              if (!isAnswer && !editAnswer)
                TextField(
                  controller: title,
                  maxLength: 180,
                  onChanged: widget.questionID == null ? suggest : null,
                  decoration: const InputDecoration(
                    labelText: 'Clear technical question title',
                  ),
                ),
              if (matches.isNotEmpty) ...[
                const Text('Possible existing solutions'),
                for (final m in matches)
                  ListTile(
                    title: Text('${m['title']}'),
                    onTap: () => context.push('/stack/${m['id']}'),
                  ),
              ],
              if (!isAnswer && !editQuestion && !editAnswer)
                categories.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => const Text('Categories unavailable. Retry.'),
                  data: (values) => DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(
                      labelText: 'Primary category',
                    ),
                    items: [
                      for (final c in values)
                        DropdownMenuItem(
                          value: '${c['id']}',
                          child: Text('${c['name']}'),
                        ),
                    ],
                    onChanged: (v) {
                      setState(() => category = v);
                      _scheduleDraft();
                    },
                  ),
                ),
              if (!isAnswer && !editAnswer) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Tags (up to 5)',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                tags.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => TextButton(
                    onPressed: () => ref.invalidate(stackTagsProvider),
                    child: const Text('Tags unavailable. Retry.'),
                  ),
                  data: (values) => Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tag in values)
                        FilterChip(
                          label: Text(tag.name),
                          selected: _tagIDs.contains(tag.id),
                          onSelected: (selected) {
                            if (selected && _tagIDs.length >= 5) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Choose up to five tags.'),
                                ),
                              );
                              return;
                            }
                            setState(() {
                              if (selected) {
                                _tagIDs.add(tag.id);
                              } else {
                                _tagIDs.remove(tag.id);
                              }
                            });
                            _scheduleDraft();
                          },
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: body,
                maxLength: 30000,
                maxLines: 12,
                decoration: InputDecoration(
                  labelText: isAnswer || editAnswer
                      ? 'Your technical solution'
                      : 'Problem, equipment, expected vs actual, attempted fixes',
                  alignLabelWithHint: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              const Text(
                'Remove passwords, PPPoE credentials, tokens and customer information before publishing.',
              ),
              if (!isAnswer && !editAnswer) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Question image',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Add an image now and publish it together with your question. One JPEG, PNG, or WebP image, up to 5 MB.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_attachmentPreview == null)
                  SizedBox(
                    height: 120,
                    child: OutlinedButton.icon(
                      onPressed: saving ? null : _pickAttachment,
                      icon: const Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 30,
                      ),
                      label: const Text('Choose question image'),
                    ),
                  )
                else
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          _attachmentPreview!,
                          height: 180,
                          width: double.infinity,
                          fit: BoxFit.contain,
                        ),
                      ),
                      Positioned(
                        right: 8,
                        top: 8,
                        child: IconButton.filled(
                          tooltip: 'Remove image',
                          onPressed: saving
                              ? null
                              : () => setState(() {
                                  _attachment = null;
                                  _attachmentPreview = null;
                                  _attachmentType = null;
                                }),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ),
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: FilledButton.tonal(
                          onPressed: saving ? null : _pickAttachment,
                          child: const Text('Replace'),
                        ),
                      ),
                      if (saving && _uploadProgress != null)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(12),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                LinearProgressIndicator(
                                  value: _uploadProgress!.totalBytes > 0
                                      ? _uploadProgress!.fraction
                                      : null,
                                  minHeight: 4,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Uploading image: ${_uploadProgress!.formatLabel(isUpload: true)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: saving ? null : save,
                child: Text(
                  saving
                      ? _attachment == null
                            ? 'Publishing…'
                            : 'Publishing question and image…'
                      : editQuestion || editAnswer
                      ? 'Save revision'
                      : 'Publish',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StackAvatar extends StatelessWidget {
  const _StackAvatar({
    required this.avatarUrl,
    required this.label,
    required this.radius,
  });

  final String avatarUrl;
  final String label;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final clean = label.replaceFirst('@', '').trim();
    final initial = clean.isEmpty ? '?' : clean[0].toUpperCase();
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: scheme.secondaryContainer,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: radius * 0.85,
          fontWeight: FontWeight.w800,
          color: scheme.onSecondaryContainer,
        ),
      ),
    );
    if (UrlAllowlist.parse(avatarUrl) == null) return fallback;
    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: SecureMediaImage(
          url: avatarUrl,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          loading: fallback,
          error: fallback,
        ),
      ),
    );
  }
}
