import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../media/media_repository.dart';
import '../providers.dart';

class CreateWorkPostSheet extends ConsumerStatefulWidget {
  const CreateWorkPostSheet({super.key, required this.userId});

  final String userId;

  static Future<bool?> show(BuildContext context, {required String userId}) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => CreateWorkPostSheet(userId: userId),
    );
  }

  @override
  ConsumerState<CreateWorkPostSheet> createState() => _CreateWorkPostSheetState();
}

class _CreateWorkPostSheetState extends ConsumerState<CreateWorkPostSheet> {
  final _descriptionController = TextEditingController();
  final _selectedImages = <XFile>[];
  bool _submitting = false;
  String? _uploadStatusText;
  String? _error;

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  int get _wordCount {
    final text = _descriptionController.text.trim();
    if (text.isEmpty) return 0;
    return text.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).length;
  }

  Future<void> _pickImage() async {
    if (_selectedImages.length >= 3) {
      setState(() => _error = 'You can add up to 3 pictures maximum per post.');
      return;
    }

    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked != null) {
        setState(() {
          _error = null;
          _selectedImages.add(picked);
        });
      }
    } catch (_) {
      setState(() => _error = 'Could not select image.');
    }
  }

  void _removeImage(int index) {
    setState(() {
      _selectedImages.removeAt(index);
      _error = null;
    });
  }

  Future<void> _publish() async {
    final desc = _descriptionController.text.trim();
    if (desc.isEmpty && _selectedImages.isEmpty) {
      setState(() => _error = 'Please enter a description or add at least one picture.');
      return;
    }

    if (_wordCount > 500) {
      setState(() => _error = 'Description cannot exceed 500 words.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
      _uploadStatusText = 'Uploading photos to cloud storage...';
    });

    try {
      final mediaRepo = ref.read(mediaRepositoryProvider);
      final uploadedUrls = <String>[];

      for (var i = 0; i < _selectedImages.length; i++) {
        setState(() {
          _uploadStatusText = 'Uploading picture ${i + 1} of ${_selectedImages.length}...';
        });
        final url = await mediaRepo.upload(_selectedImages[i], MediaKind.portfolio);
        uploadedUrls.add(url);
      }

      setState(() => _uploadStatusText = 'Publishing showcase post...');

      await ref.read(showcaseRepositoryProvider).createPost(
        description: desc,
        mediaUrls: uploadedUrls,
      );

      // Invalidate to refresh feed
      ref.invalidate(userShowcasePostsProvider(widget.userId));

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('ShowcaseFailure: ', '');
          _submitting = false;
          _uploadStatusText = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final wordCount = _wordCount;
    final isWordCountExceeded = wordCount > 500;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.add_photo_alternate_outlined, color: scheme.primary, size: 28),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  'Add Work Showcase',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Showcase your recent projects, installations, or field work (up to 3 photos).',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Description input
            TextField(
              controller: _descriptionController,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Project Description',
                hintText: 'Describe the installation, location, equipment used, or service done...',
                alignLabelWithHint: true,
                helperText: '$wordCount / 500 words',
                helperStyle: TextStyle(
                  color: isWordCountExceeded ? scheme.error : scheme.onSurfaceVariant,
                  fontWeight: isWordCountExceeded ? FontWeight.bold : FontWeight.normal,
                ),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Picture preview row
            if (_selectedImages.isNotEmpty) ...[
              SizedBox(
                height: 100,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _selectedImages.length,
                  separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
                  itemBuilder: (ctx, i) {
                    return Stack(
                      children: [
                        Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: FutureBuilder<List<int>>(
                            future: _selectedImages[i].readAsBytes(),
                            builder: (ctx, snap) {
                              if (!snap.hasData) {
                                return const Center(child: CircularProgressIndicator(strokeWidth: 2));
                              }
                              return Image.memory(
                                snap.data as dynamic,
                                fit: BoxFit.cover,
                              );
                            },
                          ),
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: GestureDetector(
                            onTap: () => _removeImage(i),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: Colors.black87,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            // Add Photos Button (up to 3)
            if (_selectedImages.length < 3)
              OutlinedButton.icon(
                onPressed: _submitting ? null : _pickImage,
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: Text(
                  _selectedImages.isEmpty
                      ? 'Add photos (up to 3)'
                      : 'Add another photo (${_selectedImages.length}/3)',
                ),
              ),

            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        _error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_uploadStatusText != null) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: AppSpacing.sm),
                  Text(_uploadStatusText!, style: theme.textTheme.bodySmall),
                ],
              ),
            ],

            const SizedBox(height: AppSpacing.lg),

            // Submit Button
            SizedBox(
              height: AppSizes.primaryButton,
              child: FilledButton(
                onPressed: _submitting || isWordCountExceeded ? null : _publish,
                child: _submitting
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : const Text('Publish Showcase Post'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
