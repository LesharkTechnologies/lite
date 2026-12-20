import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/preferences/app_preferences.dart';
import '../../core/security/input_validators.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../discovery/providers.dart';
import '../../widgets/county_picker_sheet.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../../widgets/media_viewer_sheet.dart';
import 'data/technician_repository.dart';
import 'providers.dart';
import '../media/media_repository.dart';
import '../profile/providers.dart';
import '../profile/widgets/profile_edit_sheet.dart';
import '../showcase/widgets/showcase_feed_view.dart';

class TechnicianProfileTab extends ConsumerWidget {
  const TechnicianProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(technicianProfileProvider);
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width >= 600
        ? AppSpacing.screenTablet
        : AppSpacing.screen;

    return result.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => SystemStateView(
        variant: SystemStateVariant.offline,
        statusLabel: 'Profile unavailable',
        title: 'We can’t load your technician profile',
        body: 'Check your connection and try again.',
        primaryLabel: 'Try again',
        onPrimary: () => ref.invalidate(technicianProfileProvider),
      ),
      data: (profile) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Material(
            color: Colors.transparent,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                horizontal,
                AppSpacing.lg,
                horizontal,
                AppSpacing.xxl,
              ),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Your profile',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Full account & role options',
                      onPressed: () => context.push('/profile'),
                      icon: const Icon(Icons.manage_accounts_outlined),
                    ),
                    IconButton(
                      tooltip: 'Settings',
                      onPressed: () => context.push('/settings'),
                      icon: const Icon(Icons.settings_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                _TechnicianIdentityCard(
                  profile: profile,
                  onEdit: () => _editProfile(context, ref, profile),
                ),
                const SizedBox(height: AppSpacing.md),
                const _PublicProfileShareCard(),
                const SizedBox(height: AppSpacing.lg),
                _TechnicianDocumentsCard(profile: profile),
                const SizedBox(height: AppSpacing.lg),
                ShowcaseFeedView(
                  userId:
                      ref.watch(currentProfileProvider).asData?.value.userId ??
                      '',
                  title: 'Work Portfolio & Projects',
                  subtitle: 'Share real installations with customers to win more jobs',
                  canAddPost: true,
                ),
                const SizedBox(height: AppSpacing.lg),
                _AvailabilityCard(profile: profile),
                const SizedBox(height: AppSpacing.lg),
                _TechnicianAccountCard(profile: profile),
                const SizedBox(height: AppSpacing.lg),
                _SkillsCard(profile: profile),
                const SizedBox(height: AppSpacing.md),
                RaisedPanel(
                  padding: EdgeInsets.zero,
                  child: TactileActionTile(
                    icon: Icons.support_agent_rounded,
                    title: 'Customer Support (Live Chat)',
                    subtitle: 'Chat directly with an Ispilo Agent',
                    onTap: () => context.push('/support/chat'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editProfile(
    BuildContext context,
    WidgetRef ref,
    TechnicianProfileData profile,
  ) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (context) => _EditTechnicianProfileSheet(profile: profile),
    );
    if (saved == true) {
      ref.invalidate(technicianProfileProvider);
      ref.invalidate(technicianAvailableJobsProvider);
      ref.invalidate(currentProfileProvider);
      ref.invalidate(allTechniciansProvider);
      ref.invalidate(technicianDirectoryProvider);
    }
  }
}

class _PublicProfileShareCard extends ConsumerWidget {
  const _PublicProfileShareCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return RaisedPanel(
      padding: EdgeInsets.zero,
      child: TactileActionTile(
        icon: Icons.share_outlined,
        title: 'Copy Public Profile Link',
        subtitle: 'Share your public ISPilo profile URL with customers',
        trailing: Icon(
          Icons.copy_rounded,
          size: 18,
          color: scheme.onSurfaceVariant,
        ),
        onTap: () async {
          final userId =
              ref.read(currentProfileProvider).asData?.value.userId ?? '';
          if (userId.isEmpty) return;
          final url =
              'https://ispilo.co.ke/technicians/${Uri.encodeComponent(userId)}';
          await Clipboard.setData(ClipboardData(text: url));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Copied public profile link: $url')),
            );
          }
        },
      ),
    );
  }
}

class _TechnicianIdentityCard extends ConsumerWidget {
  const _TechnicianIdentityCard({required this.profile, required this.onEdit});

  final TechnicianProfileData profile;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final status = AppStatusColors.of(context);
    final theme = Theme.of(context);
    final location = <String>{
      profile.town,
      profile.county,
    }.where((value) => value.isNotEmpty).join(', ');
    final verified =
        profile.identityStatus.toLowerCase().contains('verified') ||
        profile.identityStatus.toLowerCase() == 'both';

    return RaisedPanel(
      color: scheme.surfaceContainerLow,
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stack(
                children: [
                  MediaUploadAvatar(
                    url: profile.avatarUrl,
                    kind: MediaKind.profile,
                    size: 68,
                    semanticLabel: 'Upload technician profile picture',
                    onUploaded: (url) async {
                      try {
                        await ref
                            .read(technicianRepositoryProvider)
                            .updateAvatar(url);
                        ref.invalidate(technicianProfileProvider);
                        ref.invalidate(currentProfileProvider);
                      } on TechnicianFailure catch (failure) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(failure.safeMessage)),
                          );
                        }
                      }
                    },
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: scheme.outlineVariant,
                          width: 1.5,
                        ),
                      ),
                      child: Icon(
                        Icons.camera_alt_rounded,
                        size: 14,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.publicName.isEmpty
                          ? 'Technician'
                          : profile.publicName,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    if (location.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        location,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            verified
                                ? Icons.verified_rounded
                                : Icons.handyman_outlined,
                            size: 14,
                            color: verified ? status.success : scheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            verified
                                ? 'Verified technician'
                                : 'Field technician',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (profile.avatarUrl.trim().isNotEmpty)
                IconButton(
                  tooltip: 'View profile photo',
                  onPressed: () => MediaViewer.showProfilePhoto(
                    context,
                    url: profile.avatarUrl,
                    displayName: profile.publicName,
                    isOwner: true,
                  ),
                  icon: const Icon(Icons.visibility_outlined, size: 19),
                ),
              IconButton.outlined(
                tooltip: 'Edit work profile',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            profile.avatarUrl.trim().isEmpty
                ? 'Tap avatar to add a profile photo'
                : 'Use the eye to preview or tap the avatar to replace the photo',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _TechnicianDocumentsCard extends ConsumerWidget {
  const _TechnicianDocumentsCard({required this.profile});

  final TechnicianProfileData profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = AppStatusColors.of(context);
    final verified =
        profile.identityStatus.toLowerCase().contains('verified') ||
        profile.identityStatus.toLowerCase() == 'both' ||
        profile.identityStatus.toLowerCase() == 'approved';

    return RaisedPanel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: verified
                      ? status.success.withValues(alpha: 0.12)
                      : scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  verified ? Icons.verified_user_rounded : Icons.badge_outlined,
                  color: verified ? status.success : scheme.onPrimaryContainer,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Verification documents',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      verified
                          ? 'Identity verified & approved'
                          : 'National ID, certificates & proof of work',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: verified
                      ? status.success.withValues(alpha: 0.12)
                      : scheme.errorContainer.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  verified ? 'Verified' : 'Upload Needed',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: verified ? status.success : scheme.error,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Upload clear copies of your National ID, telecom certification, or business permit. Verified technicians receive up to 3x more installation requests.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => context.push('/profile/identity'),
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: Text(
                  verified ? 'Update documents' : 'Upload National ID / Certs',
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _uploadCertification(context, ref),
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: const Text('Add certification doc'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _uploadCertification(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (sheetContext) => Material(
        color: Theme.of(context).colorScheme.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Upload technical certificate / license',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                'Fiber optic splicing, networking, electrical installation or OSHA certifications.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              MediaUploadPlaceholder(
                url: null,
                kind: MediaKind.identityDocument,
                label: 'Take photo or upload document image',
                onUploaded: (url) {
                  Navigator.of(sheetContext).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Certification uploaded and submitted for review.',
                      ),
                    ),
                  );
                  ref.invalidate(technicianProfileProvider);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AvailabilityCard extends ConsumerWidget {
  const _AvailabilityCard({required this.profile});

  final TechnicianProfileData profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final status = AppStatusColors.of(context);
    final theme = Theme.of(context);
    final tone = profile.isAvailable ? status.success : scheme.onSurfaceVariant;
    return RaisedPanel(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Icon(
            profile.isAvailable
                ? Icons.bolt_rounded
                : Icons.pause_circle_outline,
            color: tone,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.isAvailable ? 'Available for work' : 'Not available',
                  style: theme.textTheme.titleSmall?.copyWith(color: tone),
                ),
                Text(
                  profile.isAvailable
                      ? 'Eligible for matching nearby jobs.'
                      : 'You won’t appear in available technician matches.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: profile.isAvailable,
            onChanged: (value) async {
              final next = value
                  ? TechnicianAvailabilityStatus.available
                  : TechnicianAvailabilityStatus.offDuty;
              final ok = await ref
                  .read(technicianAvailabilityProvider.notifier)
                  .setStatus(next);
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Could not update availability status. Check your connection and try again.',
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}

class _TechnicianAccountCard extends ConsumerWidget {
  const _TechnicianAccountCard({required this.profile});

  final TechnicianProfileData profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final account = ref.watch(currentProfileProvider).asData?.value;
    final phone = account == null
        ? profile.maskedPhone
        : (account.phone.isNotEmpty ? account.phone : account.maskedPhone);
    final email = account?.email.isNotEmpty == true
        ? account!.email
        : profile.maskedEmail;
    final location = account == null
        ? ''
        : [
            if (account.town.isNotEmpty) account.town,
            if (account.county.isNotEmpty) account.county,
          ].join(', ');
    return RaisedPanel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Personal account',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              IconButton(
                tooltip: 'Edit account details',
                onPressed: () {
                  final account = ref
                      .read(currentProfileProvider)
                      .asData
                      ?.value;
                  if (account != null) ProfileEditSheet.show(context, account);
                },
                icon: const Icon(Icons.edit_outlined, size: 18),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (account?.username.isNotEmpty == true)
            _ContactDetail(
              icon: Icons.alternate_email_rounded,
              label: 'Username',
              value: account!.username,
            ),
          if (phone.isNotEmpty) ...[
            if (account?.username.isNotEmpty == true)
              const SizedBox(height: AppSpacing.sm),
            _ContactDetail(
              icon: Icons.phone_outlined,
              label: 'Phone',
              value: phone,
            ),
          ],
          if (email.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _ContactDetail(
              icon: Icons.mail_outline_rounded,
              label: 'Email',
              value: email,
            ),
          ],
          if (location.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _ContactDetail(
              icon: Icons.location_on_outlined,
              label: 'Location',
              value: location,
            ),
          ],
          if (account?.description.isNotEmpty == true) ...[
            const SizedBox(height: AppSpacing.sm),
            _ContactDetail(
              icon: Icons.notes_rounded,
              label: 'Bio',
              value: account!.description,
            ),
          ],
          if ((account?.username.isEmpty ?? true) &&
              phone.isEmpty &&
              email.isEmpty &&
              location.isEmpty)
            Text(
              'No contact details are available on this account.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _ContactDetail extends StatelessWidget {
  const _ContactDetail({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: AppSizes.iconSmall, color: scheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.sm),
        Text(
          '$label · ',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        Expanded(
          child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    );
  }
}

class _SkillsCard extends ConsumerWidget {
  const _SkillsCard({required this.profile});

  final TechnicianProfileData profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return RaisedPanel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Your skills', style: theme.textTheme.titleSmall),
              ),
              IconButton(
                tooltip: 'Add a skill',
                onPressed: () => _addSkill(context, ref),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          if (profile.skills.isEmpty)
            Text(
              'Add skills so providers can match you to the right work.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final skill in profile.skills)
                  InputChip(
                    label: Text(_humanize(skill)),
                    onDeleted: () async {
                      try {
                        await ref
                            .read(technicianRepositoryProvider)
                            .removeSkill(skill);
                        ref.invalidate(technicianProfileProvider);
                      } on TechnicianFailure catch (failure) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(failure.safeMessage)),
                          );
                        }
                      }
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _addSkill(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final skill = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add a skill'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Skill',
            hintText: 'e.g. Fiber splicing',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Add skill'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (skill == null || skill.trim().isEmpty || !context.mounted) return;
    final validation = AppValidators.requiredText(skill, max: 60);
    if (validation != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(validation)));
      return;
    }
    try {
      await ref.read(technicianRepositoryProvider).addSkill(skill);
      ref.invalidate(technicianProfileProvider);
    } on TechnicianFailure catch (failure) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.safeMessage)));
      }
    }
  }

  String _humanize(String skill) => skill
      .replaceAll('_', ' ')
      .split(' ')
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
      .join(' ');
}

class _EditTechnicianProfileSheet extends ConsumerStatefulWidget {
  const _EditTechnicianProfileSheet({required this.profile});

  final TechnicianProfileData profile;

  @override
  ConsumerState<_EditTechnicianProfileSheet> createState() =>
      _EditTechnicianProfileSheetState();
}

class _EditTechnicianProfileSheetState
    extends ConsumerState<_EditTechnicianProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _bio = TextEditingController(text: widget.profile.bio);
  late final _experience = TextEditingController(
    text: widget.profile.experienceYears.toString(),
  );
  late final _price = TextEditingController(
    text: widget.profile.pricePerHour > 0
        ? widget.profile.pricePerHour.toStringAsFixed(0)
        : '',
  );
  late final _county = TextEditingController(text: widget.profile.county);
  late final _town = TextEditingController(text: widget.profile.town);
  late final _village = TextEditingController(text: widget.profile.village);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _bio.dispose();
    _experience.dispose();
    _price.dispose();
    _county.dispose();
    _town.dispose();
    _village.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(technicianRepositoryProvider)
          .updateProfile(
            TechnicianProfileData(
              userId: widget.profile.userId,
              name: widget.profile.name,
              displayName: widget.profile.displayName,
              maskedPhone: widget.profile.maskedPhone,
              maskedEmail: widget.profile.maskedEmail,
              bio: _bio.text.trim(),
              experienceYears: int.parse(_experience.text),
              pricePerHour: double.parse(_price.text.replaceAll(',', '')),
              isAvailable: widget.profile.isAvailable,
              county: _county.text.trim(),
              town: _town.text.trim(),
              village: _village.text.trim(),
              skills: widget.profile.skills,
              identityStatus: widget.profile.identityStatus,
              avatarUrl: widget.profile.avatarUrl,
            ),
          );
      if (mounted) Navigator.of(context).pop(true);
    } on TechnicianFailure catch (failure) {
      if (mounted) setState(() => _error = failure.safeMessage);
    } on FormatException {
      if (mounted) setState(() => _error = 'Check experience and rate values.');
    } finally {
      if (mounted) setState(() => _busy = false);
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
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Edit work profile', style: theme.textTheme.headlineSmall),
              const SizedBox(height: AppSpacing.lg),
              TextFormField(
                controller: _bio,
                maxLines: 3,
                maxLength: 1000,
                validator: (value) =>
                    AppValidators.description(value, max: 1000),
                decoration: const InputDecoration(labelText: 'About your work'),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _experience,
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        final years = int.tryParse(value ?? '');
                        return years == null || years < 0 || years > 80
                            ? 'Enter 0–80 years'
                            : null;
                      },
                      decoration: const InputDecoration(
                        labelText: 'Years experience',
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TextFormField(
                      controller: _price,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: AppValidators.money,
                      decoration: const InputDecoration(
                        labelText: 'Rate per day job',
                        prefixText: 'KES ',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              CountyFormField(controller: _county),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _town,
                validator: (value) =>
                    AppValidators.requiredText(value, max: 100),
                decoration: const InputDecoration(labelText: 'Town'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _village,
                validator: (value) =>
                    AppValidators.description(value, max: 120),
                decoration: const InputDecoration(
                  labelText: 'Estate (optional)',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _TechnicianInlineError(message: _error!),
              ],
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TechnicianInlineError extends StatelessWidget {
  const _TechnicianInlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: scheme.onErrorContainer),
      ),
    );
  }
}
