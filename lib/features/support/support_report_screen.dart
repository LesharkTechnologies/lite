import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../support_issues/widgets/support_floating_chat.dart';
import 'data/support_report_repository.dart';

class SupportReportScreen extends ConsumerStatefulWidget {
  const SupportReportScreen({
    super.key,
    required this.initialType,
    this.targetUserId = '',
  });
  final String initialType;
  final String targetUserId;
  @override
  ConsumerState<SupportReportScreen> createState() =>
      _SupportReportScreenState();
}

class _SupportReportScreenState extends ConsumerState<SupportReportScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  late final _targetUser = TextEditingController(text: widget.targetUserId);
  final _targetPhone = TextEditingController();
  final List<String> _evidence = [];
  late String _type = widget.initialType;
  bool _busy = false;
  bool _uploading = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _targetUser.dispose();
    _targetPhone.dispose();
    super.dispose();
  }

  Future<void> _addEvidence() async {
    if (_uploading || _evidence.length >= 5) return;
    final images = await ImagePicker().pickMultiImage(
      imageQuality: 85,
      maxWidth: 1800,
    );
    if (images.isEmpty) return;
    setState(() => _uploading = true);
    try {
      for (final image in images.take(5 - _evidence.length)) {
        final url = await ref
            .read(mediaRepositoryProvider)
            .upload(image, MediaKind.document);
        if (mounted) setState(() => _evidence.add(url));
      }
    } on MediaUploadFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _submit() async {
    if (_title.text.trim().length < 5 || _description.text.trim().length < 10) {
      setState(
        () =>
            _error = 'Add a clear title and at least 10 characters of detail.',
      );
      return;
    }
    if (_type == 'fraud' &&
        _targetUser.text.trim().isEmpty &&
        _targetPhone.text.trim().isEmpty) {
      setState(() => _error = 'Enter the reported account ID or phone number.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(supportReportRepositoryProvider)
          .create(
            type: _type,
            title: _title.text,
            description: _description.text,
            targetUserId: _targetUser.text,
            targetPhone: _targetPhone.text,
            evidenceUrls: _evidence,
            appContext: {'platform': defaultTargetPlatform.name, 'web': kIsWeb},
          );
      ref.invalidate(mySupportReportsProvider);
      if (!mounted) return;
      _title.clear();
      _description.clear();
      _targetUser.clear();
      _targetPhone.clear();
      setState(() {
        _evidence.clear();
        _busy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report submitted to the Ispilo team.')),
      );
    } on SupportReportFailure catch (failure) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = failure.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(mySupportReportsProvider);
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Support and feedback'),
      ),
      floatingActionButton: const SupportFloatingChatButton(),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'bug',
                    label: Text('Bug'),
                    icon: Icon(Icons.bug_report_outlined),
                  ),
                  ButtonSegment(
                    value: 'fraud',
                    label: Text('Fraud'),
                    icon: Icon(Icons.gpp_bad_outlined),
                  ),
                  ButtonSegment(
                    value: 'feature',
                    label: Text('Feature'),
                    icon: Icon(Icons.lightbulb_outline),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (value) =>
                    setState(() => _type = value.first),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: _title,
                maxLength: 160,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _description,
                minLines: 4,
                maxLines: 8,
                maxLength: 5000,
                decoration: InputDecoration(
                  labelText: _type == 'feature'
                      ? 'Describe the feature and why it helps'
                      : 'What happened?',
                  border: const OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              if (_type == 'fraud') ...[
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _targetUser,
                  decoration: const InputDecoration(
                    labelText: 'Reported account ID (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _targetPhone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Reported phone (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: _uploading ? null : _addEvidence,
                icon: _uploading
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_photo_alternate_outlined),
                label: Text('Add evidence (${_evidence.length}/5)'),
              ),
              if (_evidence.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  height: 72,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _evidence.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, index) => Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SecureMediaImage(
                            url: _evidence[index],
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          right: 0,
                          child: IconButton.filled(
                            onPressed: () =>
                                setState(() => _evidence.removeAt(index)),
                            icon: const Icon(Icons.close, size: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              FilledButton.icon(
                onPressed: _busy ? null : _submit,
                icon: const Icon(Icons.send_outlined),
                label: Text(_busy ? 'Submitting…' : 'Submit'),
              ),
              const SizedBox(height: AppSpacing.xxl),
              Text(
                'Your reports',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              reports.when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) =>
                    const Text('Could not load your report history.'),
                data: (items) => items.isEmpty
                    ? const Text('No reports submitted yet.')
                    : Column(
                        children: [
                          for (final item in items.take(20))
                            Card(
                              child: ListTile(
                                leading: Icon(
                                  _icon(item['type']?.toString() ?? ''),
                                ),
                                title: Text(item['title']?.toString() ?? ''),
                                subtitle: Text(
                                  '${item['status'] ?? 'submitted'} · ${item['admin_action'] ?? 'none'}${(item['admin_note']?.toString().isNotEmpty ?? false) ? '\n${item['admin_note']}' : ''}',
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _icon(String type) => switch (type) {
    'bug' => Icons.bug_report_outlined,
    'fraud' => Icons.gpp_bad_outlined,
    _ => Icons.lightbulb_outline,
  };
}
