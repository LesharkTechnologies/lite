import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../chat/widgets/unified_chat_widgets.dart';
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../../widgets/app_back_button.dart';
import 'data/chat_rooms_repository.dart';

class CreateChatRoomScreen extends ConsumerStatefulWidget {
  const CreateChatRoomScreen({super.key});

  @override
  ConsumerState<CreateChatRoomScreen> createState() =>
      _CreateChatRoomScreenState();
}

class _CreateChatRoomScreenState extends ConsumerState<CreateChatRoomScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _picker = ImagePicker();
  String _imageUrl = '';
  bool _uploadingImage = false;
  String _category = 'Networking';
  String _visibility = 'public';
  String _joinPolicy = 'open';
  bool _submitting = false;

  Future<void> _pickRoomImage() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1024,
    );
    if (file == null || !mounted) return;
    setState(() => _uploadingImage = true);
    try {
      final url = await ref
          .read(mediaRepositoryProvider)
          .upload(file, MediaKind.profile);
      if (mounted) setState(() => _imageUrl = url);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Image upload failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _submitting) return;
    setState(() => _submitting = true);
    try {
      final room = await ref
          .read(chatRoomsRepositoryProvider)
          .createRoom(
            name: _nameCtrl.text,
            description: _descCtrl.text,
            imageUrl: _imageUrl,
            category: _category,
            visibility: _visibility,
            joinPolicy: _visibility == 'private' ? 'invite_only' : _joinPolicy,
          );
      if (!mounted) return;
      context.pushReplacement('/rooms/${room.id}');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not create room: $e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Create Chat Room'),
      ),
      body: UnifiedChatContainer(
        child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: GestureDetector(
                onTap: _uploadingImage ? null : _pickRoomImage,
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    ClipOval(
                      child: SizedBox(
                        width: 84,
                        height: 84,
                        child: _imageUrl.isNotEmpty
                            ? SecureMediaImage(
                                url: _imageUrl,
                                width: 84,
                                height: 84,
                                fit: BoxFit.cover,
                              )
                            : Container(
                                color: cs.primaryContainer,
                                alignment: Alignment.center,
                                child: _uploadingImage
                                    ? const CircularProgressIndicator(
                                        strokeWidth: 2,
                                      )
                                    : Icon(
                                        Icons.groups_rounded,
                                        size: 38,
                                        color: cs.onPrimaryContainer,
                                      ),
                              ),
                      ),
                    ),
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: cs.primary,
                      child: Icon(
                        Icons.camera_alt_rounded,
                        size: 15,
                        color: cs.onPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameCtrl,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Room name',
                hintText: 'e.g. MikroTik Kenya',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final s = (v ?? '').trim();
                if (s.length < 3) return 'Enter at least 3 characters';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                hintText: 'What is this room about?',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(
                labelText: 'Category',
                border: OutlineInputBorder(),
              ),
              items: kChatRoomCategories
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(growable: false),
              onChanged: (v) {
                if (v != null) setState(() => _category = v);
              },
            ),
            const SizedBox(height: 16),
            Text('Visibility', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'public',
                  label: Text('Public'),
                  icon: Icon(Icons.public_rounded),
                ),
                ButtonSegment(
                  value: 'private',
                  label: Text('Private'),
                  icon: Icon(Icons.lock_rounded),
                ),
              ],
              selected: {_visibility},
              onSelectionChanged: (s) {
                final next = s.first;
                setState(() {
                  _visibility = next;
                  if (next == 'private') _joinPolicy = 'invite_only';
                });
              },
            ),
            const SizedBox(height: 8),
            Text(
              _visibility == 'public'
                  ? 'Discoverable in ISPilo search. Only joined members can read messages.'
                  : 'Hidden from search and non-members. Accessible only via invitation link.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (_visibility == 'public') ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _joinPolicy,
                decoration: const InputDecoration(
                  labelText: 'Join policy',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'open', child: Text('Open join')),
                  DropdownMenuItem(
                    value: 'approval',
                    child: Text('Admin approval required'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _joinPolicy = v);
                },
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _submitting ? null : _submit,
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_comment_rounded),
              label: const Text('Create Room'),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
