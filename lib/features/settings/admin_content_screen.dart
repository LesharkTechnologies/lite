import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/update/app_update.dart';
import '../../core/update/app_update_models.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import 'data/content_repository.dart';
import 'providers.dart';

class AdminContentScreen extends ConsumerStatefulWidget {
  const AdminContentScreen({super.key});

  @override
  ConsumerState<AdminContentScreen> createState() => _AdminContentScreenState();
}

class _AdminContentScreenState extends ConsumerState<AdminContentScreen> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(fallback: '/settings'),
          title: const Text('App & content'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'App releases'),
              Tab(text: 'Content pages'),
            ],
          ),
        ),
        body: const ResponsivePageFrame(
          maxWidth: 960,
          child: TabBarView(children: [_ReleasesTab(), _PagesTab()]),
        ),
      ),
    );
  }
}

class _ReleasesTab extends ConsumerWidget {
  const _ReleasesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final releases = ref.watch(adminAppReleasesProvider);
    return Scaffold(
      body: releases.when(
        loading: () => const _AdminSkeleton(),
        error: (_, _) =>
            const _AdminError(message: 'We could not load app releases.'),
        data: (items) => RefreshIndicator(
          onRefresh: () => ref.refresh(adminAppReleasesProvider.future),
          child: items.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(AppSpacing.screen),
                  children: const [
                    SoftSurface(
                      child: Text(
                        'No builds have been registered. Upload an APK to publish the first release.',
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.md,
                    AppSpacing.screen,
                    100,
                  ),
                  itemCount: items.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) => _ReleaseTile(
                    release: items[index],
                    onEdit: () => _editRelease(context, ref, items[index]),
                    onPublish: () => _publish(context, ref, items[index]),
                    onArchive: () => _archive(context, ref, items[index]),
                  ),
                ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createRelease(context, ref),
        icon: const Icon(Icons.upload_file_rounded),
        label: const Text('New release'),
      ),
    );
  }

  Future<void> _publish(
    BuildContext context,
    WidgetRef ref,
    AppRelease release,
  ) async {
    try {
      await ref.read(contentRepositoryProvider).adminPublishRelease(release.id);
      ref.invalidate(adminAppReleasesProvider);
      ref.invalidate(appReleaseStatusProvider);
      ref.invalidate(appReleasesProvider);
    } on ContentFailure catch (error) {
      if (context.mounted) _message(context, error.message);
    }
  }

  Future<void> _editRelease(
    BuildContext context,
    WidgetRef ref,
    AppRelease release,
  ) async {
    final description = TextEditingController(text: release.description);
    var forceUpdate = release.forceUpdate;
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Edit ${release.versionName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: description,
                maxLines: 5,
                maxLength: 4000,
                decoration: const InputDecoration(
                  labelText: 'Update description',
                  border: OutlineInputBorder(),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Force update'),
                value: forceUpdate,
                onChanged: (value) => setDialogState(() => forceUpdate = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (save == true) {
      try {
        await ref
            .read(contentRepositoryProvider)
            .adminUpdateRelease(
              id: release.id,
              description: description.text,
              forceUpdate: forceUpdate,
            );
        ref.invalidate(adminAppReleasesProvider);
        ref.invalidate(appReleaseStatusProvider);
        ref.invalidate(appReleasesProvider);
      } on ContentFailure catch (error) {
        if (context.mounted) _message(context, error.message);
      }
    }
    description.dispose();
  }

  Future<void> _archive(
    BuildContext context,
    WidgetRef ref,
    AppRelease release,
  ) async {
    try {
      await ref.read(contentRepositoryProvider).adminArchiveRelease(release.id);
      ref.invalidate(adminAppReleasesProvider);
      ref.invalidate(appReleaseStatusProvider);
      ref.invalidate(appReleasesProvider);
    } on ContentFailure catch (error) {
      if (context.mounted) _message(context, error.message);
    }
  }

  Future<void> _createRelease(BuildContext context, WidgetRef ref) async {
    final versionName = TextEditingController();
    final versionCode = TextEditingController();
    final description = TextEditingController();
    final downloadUrl = TextEditingController();
    var platform = 'android';
    var forceUpdate = false;
    var publish = false;
    PickedReleaseFile? pickedFile;
    var busy = false;
    String? error;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Register app release'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: platform,
                    decoration: const InputDecoration(labelText: 'Platform'),
                    items: const [
                      DropdownMenuItem(
                        value: 'android',
                        child: Text('Android (APK)'),
                      ),
                      DropdownMenuItem(value: 'ios', child: Text('iOS (IPA)')),
                      DropdownMenuItem(value: 'web', child: Text('Web (ZIP)')),
                    ],
                    onChanged: (value) =>
                        setState(() => platform = value ?? platform),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: versionName,
                    decoration: const InputDecoration(
                      labelText: 'Version name',
                      hintText: '0.2.0',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: versionCode,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Version code',
                      hintText: '2',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: description,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Update description',
                      hintText: 'What changed in this build?',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        final picked = await pickReleaseFile();
                        if (picked != null) {
                          setState(() {
                            pickedFile = picked;
                            error = null;
                          });
                        } else {
                          setState(
                            () => error =
                                'No file selected. On desktop, paste an R2 URL or upload from Web/Android.',
                          );
                        }
                      } on AppUpdateFailure catch (failure) {
                        setState(() => error = failure.message);
                      }
                    },
                    icon: const Icon(Icons.attach_file_rounded),
                    label: Text(
                      pickedFile == null
                          ? 'Choose build file'
                          : pickedFile!.name,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Or paste an existing R2 download URL:',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  TextField(
                    controller: downloadUrl,
                    decoration: const InputDecoration(
                      hintText: 'https://media.ispilo.co.ke/...',
                    ),
                    enabled: pickedFile == null,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: forceUpdate,
                    onChanged: (value) => setState(() => forceUpdate = value),
                    title: const Text('Require this update'),
                    subtitle: const Text(
                      'Older builds see a blocking update prompt.',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: publish,
                    onChanged: (value) => setState(() => publish = value),
                    title: const Text('Publish immediately'),
                    subtitle: const Text(
                      'The previous current build stops being offered.',
                    ),
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final code = int.tryParse(versionCode.text.trim()) ?? 0;
                      if (versionName.text.trim().isEmpty || code <= 0) {
                        setState(
                          () => error = 'Enter a version name and code.',
                        );
                        return;
                      }
                      if (pickedFile == null && downloadUrl.text.trim().isEmpty) {
                        setState(
                          () =>
                              error = 'Choose a build file or paste an R2 URL.',
                        );
                        return;
                      }
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await ref
                            .read(contentRepositoryProvider)
                            .adminCreateRelease(
                              platform: platform,
                              versionName: versionName.text,
                              versionCode: code,
                              description: description.text,
                              forceUpdate: forceUpdate,
                              publish: publish,
                              releaseFile: pickedFile,
                              downloadUrl: downloadUrl.text,
                            );
                        ref.invalidate(adminAppReleasesProvider);
                        ref.invalidate(appReleaseStatusProvider);
                        ref.invalidate(appReleasesProvider);
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                      } on ContentFailure catch (failure) {
                        setState(() {
                          busy = false;
                          error = failure.message;
                        });
                      }
                    },
              child: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save release'),
            ),
          ],
        ),
      ),
    );
    versionName.dispose();
    versionCode.dispose();
    description.dispose();
    downloadUrl.dispose();
  }
}

class _ReleaseTile extends StatelessWidget {
  const _ReleaseTile({
    required this.release,
    required this.onEdit,
    required this.onPublish,
    required this.onArchive,
  });

  final AppRelease release;
  final VoidCallback onEdit;
  final VoidCallback onPublish;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = release.publishedAt == null
        ? ''
        : DateFormat('d MMM yyyy').format(release.publishedAt!.toLocal());
    return SoftSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${release.versionName} · build ${release.versionCode}',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  release.current
                      ? 'Current'
                      : release.status == 'archived'
                      ? 'Archived'
                      : release.status == 'draft'
                      ? 'Draft'
                      : 'Published',
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            [
              release.platform.toUpperCase(),
              if (release.sizeLabel.isNotEmpty) release.sizeLabel,
              if (date.isNotEmpty) date,
            ].join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (release.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(release.description, style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit details'),
              ),
              if (!release.current)
                TextButton.icon(
                  onPressed: onPublish,
                  icon: const Icon(Icons.publish_rounded, size: 18),
                  label: const Text('Make current'),
                ),
              if (release.status != 'archived')
                TextButton.icon(
                  onPressed: onArchive,
                  icon: const Icon(Icons.archive_outlined, size: 18),
                  label: const Text('Archive'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PagesTab extends ConsumerWidget {
  const _PagesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pages = ref.watch(adminContentPagesProvider);
    return Scaffold(
      body: pages.when(
        loading: () => const _AdminSkeleton(),
        error: (_, _) =>
            const _AdminError(message: 'We could not load content pages.'),
        data: (items) => RefreshIndicator(
          onRefresh: () => ref.refresh(adminContentPagesProvider.future),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.md,
              AppSpacing.screen,
              100,
            ),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) => _PageTile(
              page: items[index],
              onEdit: () => _editPage(context, ref, items[index]),
              onDelete: () => _deletePage(context, ref, items[index]),
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editPage(context, ref, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New page'),
      ),
    );
  }

  Future<void> _deletePage(
    BuildContext context,
    WidgetRef ref,
    ContentPage page,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete ${page.title}?'),
        content: const Text(
          'The page disappears from the app immediately. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(contentRepositoryProvider).deletePage(page.id);
      ref.invalidate(adminContentPagesProvider);
      ref.invalidate(contentPagesProvider);
    } on ContentFailure catch (error) {
      if (context.mounted) _message(context, error.message);
    }
  }

  Future<void> _editPage(
    BuildContext context,
    WidgetRef ref,
    ContentPage? page,
  ) async {
    final slug = TextEditingController(text: page?.slug ?? '');
    final title = TextEditingController(text: page?.title ?? '');
    final summary = TextEditingController(text: page?.summary ?? '');
    final body = TextEditingController(text: page?.body ?? '');
    final sort = TextEditingController(text: '${page?.sortOrder ?? 10}');
    var category = page?.category ?? 'legal';
    var published = page?.published ?? true;
    var showInApp = page?.showInApp ?? true;
    var busy = false;
    String? error;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(page == null ? 'New content page' : 'Edit page'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: title,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      hintText: 'Refund policy',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: slug,
                    decoration: const InputDecoration(
                      labelText: 'Slug',
                      hintText: 'refund-policy',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: summary,
                    decoration: const InputDecoration(
                      labelText: 'Short summary',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: const [
                      DropdownMenuItem(value: 'about', child: Text('About')),
                      DropdownMenuItem(value: 'legal', child: Text('Legal')),
                      DropdownMenuItem(
                        value: 'privacy',
                        child: Text('Privacy'),
                      ),
                      DropdownMenuItem(
                        value: 'security',
                        child: Text('Security'),
                      ),
                      DropdownMenuItem(value: 'help', child: Text('Help')),
                    ],
                    onChanged: (value) =>
                        setState(() => category = value ?? category),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: body,
                    maxLines: 10,
                    minLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'Body',
                      hintText: 'Plain text. Use # heading and - bullet line prefixes.',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: sort,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Sort order'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: published,
                    onChanged: (value) => setState(() => published = value),
                    title: const Text('Published'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: showInApp,
                    onChanged: (value) => setState(() => showInApp = value),
                    title: const Text('Show in app settings'),
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await ref
                            .read(contentRepositoryProvider)
                            .savePage(
                              id: page?.id,
                              slug: slug.text,
                              title: title.text,
                              summary: summary.text,
                              body: body.text,
                              category: category,
                              sortOrder: int.tryParse(sort.text.trim()) ?? 0,
                              published: published,
                              showInApp: showInApp,
                            );
                        ref.invalidate(adminContentPagesProvider);
                        ref.invalidate(contentPagesProvider);
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                      } on ContentFailure catch (failure) {
                        setState(() {
                          busy = false;
                          error = failure.message;
                        });
                      }
                    },
              child: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save page'),
            ),
          ],
        ),
      ),
    );
    slug.dispose();
    title.dispose();
    summary.dispose();
    body.dispose();
    sort.dispose();
  }
}

class _PageTile extends StatelessWidget {
  const _PageTile({
    required this.page,
    required this.onEdit,
    required this.onDelete,
  });

  final ContentPage page;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SoftSurface(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(page.title, style: theme.textTheme.titleMedium),
                Text(
                  '/${page.slug} · ${page.category}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (page.summary.isNotEmpty)
                  Text(page.summary, style: theme.textTheme.bodySmall),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  children: [
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(page.published ? 'Published' : 'Hidden'),
                    ),
                    if (page.showInApp)
                      const Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('In settings'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Edit page',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete page',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _AdminSkeleton extends StatelessWidget {
  const _AdminSkeleton();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(AppSpacing.screen),
    children: const [
      SkeletonBox(height: 110, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.sm),
      SkeletonBox(height: 110, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.sm),
      SkeletonBox(height: 110, radius: AppRadius.lg),
    ],
  );
}

class _AdminError extends StatelessWidget {
  const _AdminError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.screen),
      child: SoftSurface(child: Text(message)),
    ),
  );
}

void _message(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
