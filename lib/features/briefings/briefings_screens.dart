import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../auth/providers.dart';
import 'data/briefing_repository.dart';

class IspBriefingsHistoryScreen extends ConsumerStatefulWidget {
  const IspBriefingsHistoryScreen({super.key, this.openComposer = false});

  final bool openComposer;

  @override
  ConsumerState<IspBriefingsHistoryScreen> createState() =>
      _IspBriefingsHistoryScreenState();
}

class _IspBriefingsHistoryScreenState
    extends ConsumerState<IspBriefingsHistoryScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  bool _showMine = false;

  @override
  void initState() {
    super.initState();
    if (widget.openComposer) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openSubmitSheet());
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openSubmitSheet() async {
    final hasSession = ref.read(hasSessionProvider).asData?.value == true;
    if (!hasSession) {
      if (mounted) context.push('/sign-in');
      return;
    }
    final titleCtrl = TextEditingController();
    final subjectCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.lg,
          MediaQuery.viewInsetsOf(ctx).bottom + AppSpacing.lg,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add ISP Briefing',
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Submitted briefings record your account & phone and go live or merge into the weekly summary once approved by Admin.',
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Title (e.g. Kenya ISP briefing · KPLC Fibre)',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: subjectCtrl,
                decoration: const InputDecoration(
                  labelText: 'Subject (e.g. Regulation, MikroTik, KPLC Fibre)',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: bodyCtrl,
                minLines: 4,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'Briefing details / paragraphs',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                onPressed: () async {
                  if (titleCtrl.text.trim().isEmpty ||
                      bodyCtrl.text.trim().isEmpty) {
                    return;
                  }
                  await ref
                      .read(briefingRepositoryProvider)
                      .submit(
                        title: titleCtrl.text,
                        subject: subjectCtrl.text,
                        body: bodyCtrl.text,
                      );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                },
                icon: const Icon(Icons.send_rounded),
                label: const Text('Submit Briefing'),
              ),
            ],
          ),
        ),
      ),
    );
    titleCtrl.dispose();
    subjectCtrl.dispose();
    bodyCtrl.dispose();

    if (sent == true && mounted) {
      ref.invalidate(publicBriefingsProvider(_query));
      ref.invalidate(myBriefingsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Briefing submitted! Track status under My Submissions.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasSession = ref.watch(hasSessionProvider).asData?.value == true;
    final publicAsync = ref.watch(publicBriefingsProvider(_query));
    final mineAsync = hasSession ? ref.watch(myBriefingsProvider) : null;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/'),
        title: const Text('Kenya ISP Briefings'),
        actions: [
          FilledButton.tonalIcon(
            onPressed: _openSubmitSheet,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add Briefing'),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _query = v.trim()),
                      decoration: InputDecoration(
                        hintText: 'Search briefings (e.g. kplc fibre, mikrotik, 2026)...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _query = '');
                                },
                              )
                            : null,
                      ),
                    ),
                    if (hasSession) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          ChoiceChip(
                            label: const Text('Published History'),
                            selected: !_showMine,
                            onSelected: (_) => setState(() => _showMine = false),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          ChoiceChip(
                            label: const Text('My Submissions'),
                            selected: _showMine,
                            onSelected: (_) => setState(() => _showMine = true),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: _showMine && mineAsync != null
                    ? mineAsync.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (e, _) =>
                            Center(child: Text('Could not load submissions: $e')),
                        data: (items) {
                          if (items.isEmpty) {
                            return const Center(
                              child: Text('You have not submitted any briefings yet.'),
                            );
                          }
                          return ListView.separated(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AppSpacing.sm),
                            itemBuilder: (_, i) => _BriefingHistoryBubble(
                              briefing: items[i],
                              showStatus: true,
                              onTap: items[i].status == 'approved'
                                  ? () => context.push(
                                      '/briefings/${Uri.encodeComponent(items[i].id)}',
                                    )
                                  : null,
                            ),
                          );
                        },
                      )
                    : publicAsync.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (e, _) =>
                            Center(child: Text('Could not load briefings: $e')),
                        data: (items) {
                          if (items.isEmpty) {
                            return const Center(
                              child: Text('No matching briefings found.'),
                            );
                          }
                          return ListView.separated(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AppSpacing.sm),
                            itemBuilder: (_, i) => _BriefingHistoryBubble(
                              briefing: items[i],
                              onTap: () => context.push(
                                '/briefings/${Uri.encodeComponent(items[i].id)}',
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BriefingHistoryBubble extends StatelessWidget {
  const _BriefingHistoryBubble({
    required this.briefing,
    this.showStatus = false,
    this.onTap,
  });

  final IspBriefing briefing;
  final bool showStatus;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = briefing.displayDate == null
        ? ''
        : DateFormat('yyyy / MMMM d').format(briefing.displayDate!.toLocal());

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (date.isNotEmpty)
                  Text(
                    date,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (briefing.subject.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(
                    '· ${briefing.subject}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const Spacer(),
                if (showStatus)
                  Chip(
                    label: Text(
                      briefing.status.replaceAll('_', ' '),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              briefing.title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontStyle: FontStyle.italic,
                fontFamilyFallback: const ['Georgia', 'serif'],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              briefing.firstParagraph,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.5,
                fontStyle: FontStyle.italic,
                fontFamilyFallback: const ['Georgia', 'serif'],
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(height: 8),
              Text(
                'Read full notice →',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class IspBriefingDetailScreen extends ConsumerWidget {
  const IspBriefingDetailScreen({super.key, required this.briefingId});

  final String briefingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(briefingDetailProvider(briefingId));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/briefings'),
        title: const Text('Kenya ISP Briefing'),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Briefing unavailable: $e')),
        data: (briefing) {
          final dateLabel = briefing.displayDate == null
              ? ''
              : DateFormat('d MMMM yyyy').format(briefing.displayDate!.toLocal());
          final paragraphs = briefing.body
              .replaceAll('\r\n', '\n')
              .split('\n\n')
              .map((p) => p.trim())
              .where((p) => p.isNotEmpty)
              .toList();

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (dateLabel.isNotEmpty || briefing.subject.isNotEmpty)
                          Text(
                            [
                              if (dateLabel.isNotEmpty) dateLabel,
                              if (briefing.subject.isNotEmpty) briefing.subject,
                            ].join(' · '),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          briefing.title,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontStyle: FontStyle.italic,
                            fontFamilyFallback: const ['Georgia', 'serif'],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        for (final p in paragraphs) ...[
                          _RichBriefingParagraph(text: p),
                          const SizedBox(height: AppSpacing.md),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RichBriefingParagraph extends StatelessWidget {
  const _RichBriefingParagraph({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final linkPattern = RegExp(r'\[([^\]]+)\]\((https?://[^\s)]+)\)');
    final spans = <InlineSpan>[];
    var start = 0;

    for (final match in linkPattern.allMatches(text)) {
      if (match.start > start) {
        spans.add(TextSpan(text: text.substring(start, match.start)));
      }
      final label = match.group(1)!;
      final url = match.group(2)!;
      spans.add(
        TextSpan(
          text: label,
          style: TextStyle(
            color: scheme.primary,
            decoration: TextDecoration.underline,
            fontWeight: FontWeight.w700,
          ),
          recognizer: TapGestureRecognizer()
            ..onTap = () async {
              await Clipboard.setData(ClipboardData(text: url));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Copied link: $url')),
                );
              }
            },
        ),
      );
      start = match.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start)));
    }

    return SelectableText.rich(
      TextSpan(
        style: theme.textTheme.bodyLarge?.copyWith(
          height: 1.65,
          fontStyle: FontStyle.italic,
          fontFamilyFallback: const ['Georgia', 'serif'],
          color: scheme.onSurface,
        ),
        children: spans,
      ),
    );
  }
}
