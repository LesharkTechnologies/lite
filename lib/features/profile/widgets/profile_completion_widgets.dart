import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_status_colors.dart';
import '../../../theme/app_tokens.dart';
import '../../../widgets/county_picker_sheet.dart';
import '../../../widgets/soft_surface.dart';
import '../../auth/providers.dart';
import '../data/profile_repository.dart';
import '../providers.dart';
import '../../technician/providers.dart';
import '../../media/media_repository.dart';

/// Interactive modal sheet that forces a user switching to a professional role
/// (technician or ISP) to provide credentials (password & username), location,
/// and professional details (rates, bio, skills, company info) before switching.
class UpgradeRoleSheet extends ConsumerStatefulWidget {
  const UpgradeRoleSheet({
    super.key,
    required this.targetRole,
    this.initialName = '',
  });

  final String targetRole;
  final String initialName;

  static Future<bool?> show(
    BuildContext context, {
    required String targetRole,
    String initialName = '',
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (context) =>
          UpgradeRoleSheet(targetRole: targetRole, initialName: initialName),
    );
  }

  @override
  ConsumerState<UpgradeRoleSheet> createState() => _UpgradeRoleSheetState();
}

class _UpgradeRoleSheetState extends ConsumerState<UpgradeRoleSheet> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _passwordController;
  late final TextEditingController _confirmPasswordController;
  late final TextEditingController _usernameController;
  late final TextEditingController _displayNameController;
  late final TextEditingController _countyController;
  late final TextEditingController _townController;

  // Technician controllers
  late final TextEditingController _bioController;
  late final TextEditingController _rateController;
  late final TextEditingController _experienceController;
  late final TextEditingController _customSkillController;

  // ISP controllers
  late final TextEditingController _companyNameController;
  late final TextEditingController _careNumberController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _logoUrlController;

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  String? _errorMessage;

  final Set<String> _selectedSkills = <String>{
    'Fiber Splicing',
    'WiFi & Router Config',
  };

  static const List<String> _suggestedSkills = [
    'Fiber Splicing',
    'WiFi & Router Config',
    'CCTV Installation',
    'Ethernet & LAN',
    'Optical Power Meter (OPM)',
    'Network Troubleshooting',
    'GPON / EPON',
    'Microwave Links',
    'Cable Pulling & Trunking',
  ];

  @override
  void initState() {
    super.initState();
    final currentProfile = ref.read(currentProfileProvider).asData?.value;
    final initialCounty = (currentProfile?.county.isNotEmpty == true) ? currentProfile!.county : 'Nairobi';
    final initialTown = (currentProfile?.town.isNotEmpty == true) ? currentProfile!.town : 'CBD';
    final initialCare = (currentProfile?.customerCareNumber.isNotEmpty == true)
        ? currentProfile!.customerCareNumber
        : (currentProfile?.phone.isNotEmpty == true ? currentProfile!.phone : '');

    _passwordController = TextEditingController();
    _confirmPasswordController = TextEditingController();
    _usernameController = TextEditingController();
    _displayNameController = TextEditingController(text: widget.initialName);
    _countyController = TextEditingController(text: initialCounty);
    _townController = TextEditingController(text: initialTown);

    _bioController = TextEditingController(text: currentProfile?.description ?? '');
    _rateController = TextEditingController(text: '1000');
    _experienceController = TextEditingController(text: '3');
    _customSkillController = TextEditingController();

    _companyNameController = TextEditingController(text: widget.initialName);
    _careNumberController = TextEditingController(text: initialCare);
    _descriptionController = TextEditingController(text: currentProfile?.description ?? '');
    _logoUrlController = TextEditingController(text: currentProfile?.avatarUrl ?? '');
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _usernameController.dispose();
    _displayNameController.dispose();
    _countyController.dispose();
    _townController.dispose();
    _bioController.dispose();
    _rateController.dispose();
    _experienceController.dispose();
    _customSkillController.dispose();
    _companyNameController.dispose();
    _careNumberController.dispose();
    _descriptionController.dispose();
    _logoUrlController.dispose();
    super.dispose();
  }

  bool get _isTech => widget.targetRole.toLowerCase() == 'technician';
  bool get _isIsp => widget.targetRole.toLowerCase() == 'isp';

  String get _roleTitle => _isTech
      ? 'Field Technician'
      : _isIsp
      ? 'Internet Service Provider'
      : widget.targetRole;

  Future<void> _submit() async {
    setState(() => _errorMessage = null);
    if (!_formKey.currentState!.validate()) {
      return;
    }
    if (_isTech && _selectedSkills.isEmpty) {
      setState(() {
        _errorMessage = 'Please select at least one technical skill.';
      });
      return;
    }

    setState(() => _submitting = true);

    try {
      final authRepo = ref.read(authRepositoryProvider);
      final password = _passwordController.text.trim();
      final username = _usernameController.text.trim();
      final displayName = _displayNameController.text.trim();
      final county = _countyController.text.trim();
      final town = _townController.text.trim();

      if (_isTech) {
        final rate = double.tryParse(_rateController.text.trim()) ?? 0.0;
        final exp = int.tryParse(_experienceController.text.trim()) ?? 0;
        await authRepo.switchAccountType(
          'technician',
          password: password,
          username: username,
          displayName: displayName,
          county: county,
          town: town,
          bio: _bioController.text.trim(),
          pricePerHour: rate,
          experienceYears: exp,
          skills: _selectedSkills.toList(),
        );
      } else if (_isIsp) {
        await authRepo.switchAccountType(
          'isp',
          password: password,
          username: username,
          displayName: displayName,
          county: county,
          town: town,
          companyName: _companyNameController.text.trim(),
          customerCareNumber: _careNumberController.text.trim(),
          description: _descriptionController.text.trim(),
          logoUrl: _logoUrlController.text.trim(),
        );
      } else {
        await authRepo.switchAccountType(widget.targetRole);
      }

      ref.invalidate(currentProfileProvider);
      ref.invalidate(profileCompletionProvider);
      ref.invalidate(hasSessionProvider);
      ref.invalidate(technicianProfileProvider);

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _addCustomSkill() {
    final skill = _customSkillController.text.trim();
    if (skill.isNotEmpty) {
      setState(() {
        _selectedSkills.add(skill);
        _customSkillController.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xxl,
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.sm,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      _isTech ? Icons.handyman_rounded : Icons.business_rounded,
                      color: scheme.onPrimaryContainer,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Upgrade to $_roleTitle',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Set your required credentials & professional profile',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline_rounded, color: scheme.error),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],

              // Section: Staff Credentials
              Text(
                '1. Sign-in Credentials',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'You will use this username and password to log in to your staff portal.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _usernameController,
                decoration: const InputDecoration(
                  labelText: 'Username *',
                  hintText: 'e.g. collins_tech',
                  prefixIcon: Icon(Icons.alternate_email_rounded),
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  final text = val?.trim() ?? '';
                  if (text.isEmpty) return 'Username is required';
                  if (text.length < 3) {
                    return 'Username must be at least 3 characters';
                  }
                  if (RegExp(r'\s').hasMatch(text)) {
                    return 'Username cannot contain spaces';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: 'Password *',
                  hintText: 'Min 8 characters',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                  border: const OutlineInputBorder(),
                ),
                validator: (val) {
                  final text = val?.trim() ?? '';
                  if (text.isEmpty) return 'Password is required';
                  if (text.length < 8) {
                    return 'Password must be at least 8 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _confirmPasswordController,
                obscureText: _obscureConfirm,
                decoration: InputDecoration(
                  labelText: 'Confirm Password *',
                  hintText: 'Re-enter your password',
                  prefixIcon: const Icon(Icons.lock_clock_outlined),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureConfirm ? Icons.visibility_off : Icons.visibility,
                    ),
                    onPressed: () =>
                        setState(() => _obscureConfirm = !_obscureConfirm),
                  ),
                  border: const OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val != _passwordController.text) {
                    return 'Passwords do not match';
                  }
                  return null;
                },
              ),

              const SizedBox(height: AppSpacing.xl),
              // Section: Profile & Location
              Text(
                '2. Location & Identity',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _displayNameController,
                decoration: const InputDecoration(
                  labelText: 'Full / Display Name *',
                  hintText: 'e.g. Collins Muthomi',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                  border: OutlineInputBorder(),
                ),
                validator: (val) => (val?.trim().isEmpty ?? true)
                    ? 'Display name is required'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _countyController,
                      decoration: const InputDecoration(
                        labelText: 'County *',
                        hintText: 'e.g. Nairobi',
                        prefixIcon: Icon(Icons.location_on_outlined),
                        border: OutlineInputBorder(),
                      ),
                      validator: (val) => (val?.trim().isEmpty ?? true)
                          ? 'County required'
                          : null,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      controller: _townController,
                      decoration: const InputDecoration(
                        labelText: 'Town / Area *',
                        hintText: 'e.g. Westlands',
                        prefixIcon: Icon(Icons.apartment_rounded),
                        border: OutlineInputBorder(),
                      ),
                      validator: (val) => (val?.trim().isEmpty ?? true)
                          ? 'Town required'
                          : null,
                    ),
                  ),
                ],
              ),

              if (_isTech) ...[
                const SizedBox(height: AppSpacing.xl),
                Text(
                  '3. Technician Work Profile',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Provide your rates, years of experience, and technical specializations.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _rateController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Rate per Day Job (KES) *',
                          prefixText: 'KES ',
                          border: OutlineInputBorder(),
                        ),
                        validator: (val) {
                          final num = double.tryParse(val?.trim() ?? '');
                          if (num == null || num <= 0) {
                            return 'Valid rate required';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: TextFormField(
                        controller: _experienceController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Experience (Years)',
                          suffixText: 'years',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _bioController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Professional Bio & Experience *',
                    hintText: 'Summarize your installation, splicing, and cabling experience...',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  validator: (val) {
                    final text = val?.trim() ?? '';
                    if (text.isEmpty) return 'Bio description is required';
                    if (text.length < 10) {
                      return 'Please write at least 10 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Technical Skills *',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: _suggestedSkills.map((skill) {
                    final isSelected = _selectedSkills.contains(skill);
                    return FilterChip(
                      label: Text(skill),
                      selected: isSelected,
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            _selectedSkills.add(skill);
                          } else {
                            _selectedSkills.remove(skill);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _customSkillController,
                        decoration: const InputDecoration(
                          hintText: 'Add another skill...',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _addCustomSkill(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    IconButton.filledTonal(
                      onPressed: _addCustomSkill,
                      icon: const Icon(Icons.add),
                      tooltip: 'Add skill',
                    ),
                  ],
                ),
              ],

              if (_isIsp) ...[
                const SizedBox(height: AppSpacing.xl),
                Text(
                  '3. ISP Organization Details',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _companyNameController,
                  decoration: const InputDecoration(
                    labelText: 'Company / ISP Name *',
                    hintText: 'e.g. FastFiber ISP Ltd',
                    prefixIcon: Icon(Icons.business_rounded),
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) => (val?.trim().isEmpty ?? true)
                      ? 'Company name required'
                      : null,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _careNumberController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Customer Care Helpline *',
                    hintText: '+2547XXXXXXXX',
                    prefixIcon: Icon(Icons.support_agent_rounded),
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) => (val?.trim().isEmpty ?? true)
                      ? 'Support helpline required'
                      : null,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Company Description *',
                    hintText:
                        'High-speed broadband internet provider covering...',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  validator: (val) => (val?.trim().isEmpty ?? true)
                      ? 'Description required'
                      : null,
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    MediaUploadAvatar(
                      url: _logoUrlController.text,
                      kind: MediaKind.ispLogo,
                      fallbackIcon: Icons.business_outlined,
                      semanticLabel: 'Upload ISP logo',
                      onUploaded: (url) => setState(() {
                        _logoUrlController.text = url;
                      }),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    const Expanded(
                      child: Text(
                        'Tap the image placeholder to upload your company logo.',
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: AppSpacing.xxl),
              FilledButton(
                onPressed: _submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppSizes.primaryButton),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Activate $_roleTitle Account',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dynamic profile completion card placed on Profile and Technician screens.
/// Avoids hardcoded percentages or static statuses. Derives directly from backend report.
class DynamicProfileCompletionCard extends ConsumerWidget {
  const DynamicProfileCompletionCard({super.key, required this.role});

  final String role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = ref.watch(profileCompletionProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return reportAsync.when(
      loading: () => Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: const Center(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (report) {
        final percent = report.completionPercentage.clamp(0, 100);
        final isComplete = report.isComplete || percent >= 100;
        final statusColors = AppStatusColors.of(context);

        if (isComplete) {
          return Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: statusColors.successContainer,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: statusColors.success),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: statusColors.success,
                  size: 28,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Profile 100% Complete',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: statusColors.onSuccessContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'All required technician information is verified and active on marketplace.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: statusColors.onSuccessContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Update Profile Details',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => CompleteProfileSheet.show(context, report),
                ),
              ],
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: SoftSurface.cardDecoration(
            context,
            radius: AppRadius.lg,
            borderColor: statusColors.warning,
            borderWidth: 1.5,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: statusColors.warningContainer,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Icon(
                      Icons.warning_amber_rounded,
                      color: statusColors.warning,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Profile $percent% Complete',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${report.filledCount} of ${report.totalRequired} required sections completed. Update remaining info to receive jobs.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: LinearProgressIndicator(
                  value: percent / 100.0,
                  minHeight: 8,
                  backgroundColor: scheme.surfaceContainerHighest,
                  color: percent < 50 ? scheme.error : statusColors.warning,
                ),
              ),
              if (report.missingFields.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Missing details:',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: report.missingFields.map((field) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 14,
                            color: scheme.error,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            field.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              FilledButton.icon(
                onPressed: () => CompleteProfileSheet.show(context, report),
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text('Complete Missing Information'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(42),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Persistent dynamic profile completion banner placed in TechnicianWorkspaceScreen.
/// Keeps reminding the technician until all mandatory fields are updated.
class TechnicianWorkspaceProfileAlert extends ConsumerWidget {
  const TechnicianWorkspaceProfileAlert({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = ref.watch(profileCompletionProvider);
    final theme = Theme.of(context);
    final statusColors = AppStatusColors.of(context);

    return reportAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (report) {
        if (report.isComplete || report.completionPercentage >= 100) {
          return const SizedBox.shrink();
        }

        final percent = report.completionPercentage.clamp(0, 100);
        final missingLabels = report.missingFields
            .map((f) => f.label)
            .join(' · ');

        return Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: statusColors.warningContainer,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: statusColors.warning),
          ),
          child: Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: statusColors.warning,
                size: 26,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Action Required: Profile is $percent% Complete',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: statusColors.onWarningContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Missing: $missingLabels',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: statusColors.onWarningContainer,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              FilledButton(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: statusColors.warning,
                  foregroundColor: statusColors.onWarning,
                ),
                onPressed: () => CompleteProfileSheet.show(context, report),
                child: const Text('Complete Now'),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Interactive sheet to fill any missing profile fields in one consolidated interface.
class CompleteProfileSheet extends ConsumerStatefulWidget {
  const CompleteProfileSheet({super.key, required this.report});

  final ProfileCompletionReport report;

  static Future<bool?> show(
    BuildContext context,
    ProfileCompletionReport report,
  ) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (context) => CompleteProfileSheet(report: report),
    );
  }

  @override
  ConsumerState<CompleteProfileSheet> createState() =>
      _CompleteProfileSheetState();
}

class _CompleteProfileSheetState extends ConsumerState<CompleteProfileSheet> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _displayNameController;
  late final TextEditingController _bioController;
  late final TextEditingController _rateController;
  late final TextEditingController _experienceController;
  late final TextEditingController _countyController;
  late final TextEditingController _townController;
  late final TextEditingController _villageController;
  late final TextEditingController _customSkillController;

  final Set<String> _selectedSkills = <String>{};
  bool _saving = false;
  String? _error;

  static const List<String> _suggestedSkills = [
    'Fiber Splicing',
    'WiFi & Router Config',
    'CCTV Installation',
    'Ethernet & LAN',
    'Optical Power Meter (OPM)',
    'Network Troubleshooting',
    'GPON / EPON',
    'Microwave Links',
  ];

  @override
  void initState() {
    super.initState();
    final currentProfile = ref.read(currentProfileProvider).asData?.value;
    final initialName = (currentProfile?.displayName.isNotEmpty == true)
        ? currentProfile!.displayName
        : (currentProfile?.name.isNotEmpty == true ? currentProfile!.name : '');
    _displayNameController = TextEditingController(text: initialName);
    _bioController = TextEditingController(text: currentProfile?.description ?? '');
    _rateController = TextEditingController();
    _experienceController = TextEditingController();
    _countyController = TextEditingController(text: currentProfile?.county ?? '');
    _townController = TextEditingController(text: currentProfile?.town ?? '');
    _villageController = TextEditingController();
    _customSkillController = TextEditingController();

    final techProfile = ref.read(technicianProfileProvider).asData?.value;
    if (techProfile != null) {
      if (techProfile.bio.isNotEmpty && _bioController.text.isEmpty) {
        _bioController.text = techProfile.bio;
      }
      if (techProfile.pricePerHour > 0 && _rateController.text.isEmpty) {
        _rateController.text = techProfile.pricePerHour.toStringAsFixed(0);
      }
      if (techProfile.experienceYears > 0 && _experienceController.text.isEmpty) {
        _experienceController.text = techProfile.experienceYears.toString();
      }
      if (techProfile.county.isNotEmpty && _countyController.text.isEmpty) {
        _countyController.text = techProfile.county;
      }
      if (techProfile.town.isNotEmpty && _townController.text.isEmpty) {
        _townController.text = techProfile.town;
      }
      if (techProfile.village.isNotEmpty && _villageController.text.isEmpty) {
        _villageController.text = techProfile.village;
      }
      _selectedSkills.addAll(techProfile.skills);
    }
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _bioController.dispose();
    _rateController.dispose();
    _experienceController.dispose();
    _countyController.dispose();
    _townController.dispose();
    _villageController.dispose();
    _customSkillController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    try {
      final fields = <String, dynamic>{};
      if (_displayNameController.text.trim().isNotEmpty) {
        fields['display_name'] = _displayNameController.text.trim();
      }
      if (_bioController.text.trim().isNotEmpty) {
        fields['bio'] = _bioController.text.trim();
      }
      final rate = double.tryParse(_rateController.text.trim());
      if (rate != null && rate > 0) {
        fields['price_per_hour'] = rate;
      }
      final exp = int.tryParse(_experienceController.text.trim());
      if (exp != null && exp > 0) {
        fields['experience_years'] = exp;
      }
      if (_countyController.text.trim().isNotEmpty) {
        fields['county'] = _countyController.text.trim();
      }
      if (_townController.text.trim().isNotEmpty) {
        fields['town'] = _townController.text.trim();
      }
      if (_villageController.text.trim().isNotEmpty) {
        fields['village'] = _villageController.text.trim();
      }
      if (_selectedSkills.isNotEmpty) {
        fields['skills'] = _selectedSkills.toList();
      }

      await ref.read(profileRepositoryProvider).fillMissingProfile(fields);

      ref.invalidate(profileCompletionProvider);
      ref.invalidate(technicianProfileProvider);
      ref.invalidate(currentProfileProvider);

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile updated successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _addCustomSkill() {
    final skill = _customSkillController.text.trim();
    if (skill.isNotEmpty) {
      setState(() {
        _selectedSkills.add(skill);
        _customSkillController.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final missingFields = widget.report.missingFields;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xxl,
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.sm,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Complete Missing Profile Information',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Fill in the following details to achieve 100% profile completion.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],

              // Bio
              TextFormField(
                controller: _bioController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Technician Bio / Experience',
                  hintText: 'e.g. Certified fiber technician with 5+ years...',
                  border: const OutlineInputBorder(),
                  helperText: missingFields.any((f) => f.field == 'bio')
                      ? 'Required for marketplace profile'
                      : null,
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Daily job rate & Exp
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _rateController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Rate per Day Job (KES)',
                        prefixText: 'KES ',
                        border: const OutlineInputBorder(),
                        helperText:
                            missingFields.any(
                              (f) => f.field == 'price_per_hour',
                            )
                            ? 'Required'
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      controller: _experienceController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Experience (Years)',
                        suffixText: 'years',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // Location
              Row(
                children: [
                  Expanded(
                    child: CountyFormField(
                      controller: _countyController,
                      validator: (value) =>
                          missingFields.any((f) => f.field == 'location') &&
                                  (value == null || value.trim().isEmpty)
                              ? 'County required'
                              : null,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      controller: _townController,
                      decoration: const InputDecoration(
                        labelText: 'Town / Area',
                        hintText: 'e.g. Westlands',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // Skills
              Text(
                'Technical Skills',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: _suggestedSkills.map((skill) {
                  final isSelected = _selectedSkills.contains(skill);
                  return FilterChip(
                    label: Text(skill),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedSkills.add(skill);
                        } else {
                          _selectedSkills.remove(skill);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customSkillController,
                      decoration: const InputDecoration(
                        hintText: 'Add custom skill...',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _addCustomSkill(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  IconButton.filledTonal(
                    onPressed: _addCustomSkill,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.xxl),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppSizes.primaryButton),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Save & Update Profile',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
