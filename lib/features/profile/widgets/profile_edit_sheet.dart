import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../../widgets/media_viewer_sheet.dart';
import '../../auth/widgets/realtime_username_field.dart';
import '../../media/media_repository.dart';
import '../data/profile_repository.dart';
import '../providers.dart';

class ProfileEditSheet extends ConsumerStatefulWidget {
  const ProfileEditSheet({super.key, required this.profile});

  final CurrentProfile profile;

  static Future<bool?> show(BuildContext context, CurrentProfile profile) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (_) => ProfileEditSheet(profile: profile),
    );
  }

  @override
  ConsumerState<ProfileEditSheet> createState() => _ProfileEditSheetState();
}

class _ProfileEditSheetState extends ConsumerState<ProfileEditSheet> {
  late final _name = TextEditingController(
    text: widget.profile.legalName.isNotEmpty
        ? widget.profile.legalName
        : widget.profile.name,
  );
  late final _username = TextEditingController(text: widget.profile.username);
  late final _displayName = TextEditingController(
    text: widget.profile.displayName.isNotEmpty
        ? widget.profile.displayName
        : widget.profile.name,
  );
  late final _email = TextEditingController(text: widget.profile.email);
  late final _description = TextEditingController(
    text: widget.profile.description,
  );
  late final _care = TextEditingController(
    text: widget.profile.customerCareNumber,
  );
  late final _county = TextEditingController(text: widget.profile.county);
  late final _town = TextEditingController(text: widget.profile.town);
  late String _avatarUrl = widget.profile.avatarUrl;
  bool _saving = false;
  String? _error;

  bool get _isIsp => widget.profile.role.toLowerCase() == 'isp';

  @override
  void dispose() {
    for (final c in [
      _name,
      _username,
      _displayName,
      _email,
      _description,
      _care,
      _county,
      _town,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final username = _username.text.trim();
    if (username.isNotEmpty &&
        (username.length < 3 ||
            username.length > 40 ||
            RegExp(r'\s').hasMatch(username))) {
      setState(
        () => _error = 'Username must be 3–40 characters without spaces.',
      );
      return;
    }
    if (_name.text.trim().isEmpty || _displayName.text.trim().isEmpty) {
      setState(() => _error = 'Name and display name are required.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(profileRepositoryProvider)
          .updateProfile(
            role: widget.profile.role,
            name: _name.text,
            username: username,
            displayName: _displayName.text,
            email: _email.text,
            description: _description.text,
            customerCareNumber: _isIsp ? _care.text : null,
            avatarUrl: _avatarUrl,
            county: _county.text,
            town: _town.text,
          );
      ref.invalidate(currentProfileProvider);
      ref.invalidate(profileCompletionProvider);
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isIsp ? 'Edit ISP profile' : 'Edit account profile',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Center(
              child: Column(
                children: [
                  MediaUploadAvatar(
                    url: _avatarUrl,
                    kind: _isIsp ? MediaKind.ispLogo : MediaKind.profile,
                    fallbackIcon: _isIsp
                        ? Icons.business_outlined
                        : Icons.person_outline_rounded,
                    onUploaded: (url) => setState(() => _avatarUrl = url),
                  ),
                  if (_avatarUrl.trim().isNotEmpty)
                    TextButton.icon(
                      onPressed: () => MediaViewer.showProfilePhoto(
                        context,
                        url: _avatarUrl,
                        displayName: _displayName.text.trim().isEmpty
                            ? widget.profile.name
                            : _displayName.text.trim(),
                        isOwner: true,
                      ),
                      icon: const Icon(Icons.visibility_outlined, size: 17),
                      label: const Text('Preview current photo'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Full / legal name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            RealtimeUsernameField(
              controller: _username,
              useAuthDecoration: false,
              currentUsername: widget.profile.username,
              labelText: 'Username',
              hintText: 'e.g. collins',
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _displayName,
              decoration: const InputDecoration(
                labelText: 'Display name',
                hintText: 'Shown on cards',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                border: OutlineInputBorder(),
              ),
            ),
            if (_isIsp) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _care,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Customer care number',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _description,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Company description',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _county,
                    decoration: const InputDecoration(
                      labelText: 'County',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TextField(
                    controller: _town,
                    decoration: const InputDecoration(
                      labelText: 'Town / area',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(_error!, style: TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const CircularProgressIndicator()
                  : const Text('Save profile'),
            ),
          ],
        ),
      ),
    );
  }
}
