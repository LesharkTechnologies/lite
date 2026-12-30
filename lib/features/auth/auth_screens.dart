import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sms_autofill/sms_autofill.dart';

import '../../app/app_providers.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/security/input_validators.dart';
import '../../core/system/app_runtime_status.dart';
import '../../core/update/app_update.dart';
import '../../core/utils/seo_meta.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/county_picker_sheet.dart';
import '../profile/providers.dart';
import '../settings/providers.dart';
import '../market_summary/widgets/platform_stats_strip.dart';
import 'data/auth_repository.dart';
import 'providers.dart';
import 'widgets/auth_split_shell.dart';
import 'widgets/realtime_username_field.dart';

// =============================================================================
// SCREEN 2: UNIFIED REGISTRATION SCREEN (/register)
// Roles: Customer, Technician, ISP Provider
// =============================================================================

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({
    super.key,
    this.initialRoleIndex = 0,
    this.referralCode,
  });

  final int initialRoleIndex;
  final String? referralCode;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _countyController = TextEditingController();
  final _townController = TextEditingController();
  bool _obscurePassword = true;

  bool _busy = false;
  String? _error;
  bool _isAlreadyRegistered = false;
  int _activeTab = 0;

  @override
  void initState() {
    super.initState();
    setPageSeoMeta(
      title: 'Create your ISPilo Account â€” Internet Providers & Technicians in Kenya',
      description: 'Join ISPilo as a customer, technician, or ISP provider across Kenya. Compare fiber and Wi-Fi plans, book technicians, and track installations.',
    );
    final draft = ref.read(registerDraftProvider);
    final handoff = ref.read(authCredentialsHandoffProvider);
    final startTab = (draft?.roleIndex ?? widget.initialRoleIndex).clamp(0, 2);
    if (draft != null) {
      _nameController.text = draft.name;
      _phoneController.text = draft.phone;
      _emailController.text = draft.email;
      _usernameController.text = draft.username;
      _passwordController.text = draft.password;
      _countyController.text = draft.county;
      _townController.text = draft.town;
    }
    if (handoff != null && !handoff.isEmpty) {
      final id = handoff.identifier.trim();
      if (id.isNotEmpty) {
        final normalized = AppValidators.normalizeKenyanPhone(id);
        final looksLikePhone =
            normalized != null || RegExp(r'^[+0-9\s()-]{7,}$').hasMatch(id);
        if (looksLikePhone) {
          if (_phoneController.text.trim().isEmpty || draft == null) {
            // Strip +254 / 254 / leading 0 to match the "+254  " prefix nicely.
            var localPhone = normalized ?? id.replaceAll(RegExp(r'[\s()-]'), '');
            if (localPhone.startsWith('+254')) {
              localPhone = localPhone.substring(4);
            } else if (localPhone.startsWith('254') && localPhone.length == 12) {
              localPhone = localPhone.substring(3);
            } else if (localPhone.startsWith('0') && localPhone.length == 10) {
              localPhone = localPhone.substring(1);
            }
            _phoneController.text = localPhone;
          }
        } else if (_usernameController.text.trim().isEmpty || draft == null) {
          _usernameController.text = id;
        }
      }
      if (handoff.password.isNotEmpty &&
          (_passwordController.text.isEmpty || draft == null)) {
        _passwordController.text = handoff.password;
      }
    }
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: startTab,
    );
    _activeTab = _tabController.index;
    _tabController.addListener(() {
      if (_tabController.indexIsChanging && _error != null) {
        setState(() {
          _error = null;
          _isAlreadyRegistered = false;
        });
      }
      if (_activeTab != _tabController.index) {
        setState(() => _activeTab = _tabController.index);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _countyController.dispose();
    _townController.dispose();
    super.dispose();
  }

  String get _currentRole {
    return switch (_activeTab) {
      1 => 'technician',
      2 => 'isp',
      _ => 'customer',
    };
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    final phone = AppValidators.normalizeKenyanPhone(_phoneController.text);
    if (phone == null) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _busy = true;
      _error = null;
    });

    final targetRole = _currentRole;
    ref.read(registerDraftProvider.notifier).save(
          RegisterDraft(
            roleIndex: _activeTab,
            name: _nameController.text,
            phone: _phoneController.text,
            email: _emailController.text,
            username: _usernameController.text,
            password: _passwordController.text,
            county: _countyController.text,
            town: _townController.text,
          ),
        );
    final repository = ref.read(authRepositoryProvider);

    try {
      final pending = await repository.register(
        name: _nameController.text.trim(),
        phone: phone,
        email: _emailController.text.trim().isNotEmpty
            ? _emailController.text.trim()
            : null,
        username: _usernameController.text.trim().isNotEmpty
            ? _usernameController.text.trim()
            : null,
        password: _passwordController.text.isNotEmpty
            ? _passwordController.text
            : null,
        targetRole: targetRole,
        county: _countyController.text,
        town: _townController.text,
        locale: ref.read(appLocaleProvider).code,
        referralCode: widget.referralCode,
      );
      if (!mounted) return;
      TextInput.finishAutofillContext(shouldSave: true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('OTP sent to $phone')),
      );
      context.push('/sign-in/verify', extra: pending);
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      if (failure.isAlreadyExists) {
        final rawPhone = _phoneController.text.trim();
        final normalized =
            AppValidators.normalizeKenyanPhone(rawPhone) ??
            (rawPhone.isNotEmpty
                ? rawPhone
                : _usernameController.text.trim());
        ref.read(authCredentialsHandoffProvider.notifier).save(
              identifier: normalized,
              password: _passwordController.text,
            );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Account already registered. Please log in.'),
          ),
        );
        context.go('/sign-in', extra: normalized);
        return;
      }
      setState(() {
        _error = failure.safeMessage;
        _isAlreadyRegistered = false;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = ref.strings;
    final registrationEnabled = ref
        .watch(appRuntimeStatusProvider)
        .isFeatureEnabled(AppCapability.newRegistration);
    final registerForm = AutofillGroup(
      key: const ValueKey('ispilo-register-autofill'),
      child: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PlatformStatsStrip(compact: true),
          const SizedBox(height: 14),
          // ROLE SELECTOR TABS
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.all(3),
            child: TabBar(
              controller: _tabController,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              indicator: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              labelColor: scheme.primary,
              unselectedLabelColor: scheme.onSurfaceVariant,
              labelStyle: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              tabs: const [
                Tab(text: 'Customer', height: 38),
                Tab(text: 'Technician', height: 38),
                Tab(text: 'ISP Provider', height: 38),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_isAlreadyRegistered) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: scheme.primary.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.account_circle_outlined,
                        color: scheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Account already exists',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: scheme.onPrimaryContainer,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'This phone number is already registered on ISPilo. You can log in directly using your password.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.primary,
                      foregroundColor: scheme.onPrimary,
                    ),
                    onPressed: () {
                      final rawPhone = _phoneController.text.trim();
                      final normalized =
                          AppValidators.normalizeKenyanPhone(rawPhone) ??
                          (rawPhone.isNotEmpty
                              ? rawPhone
                              : _usernameController.text.trim());
                      ref.read(authCredentialsHandoffProvider.notifier).save(
                            identifier: normalized,
                            password: _passwordController.text,
                          );
                      context.push('/sign-in', extra: normalized);
                    },
                    icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                    label: const Text('Log in with your password'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ] else if (_error != null) ...[
            _InlineNotice(message: _error!, isError: true),
            const SizedBox(height: 14),
          ],

          AuthFieldLabel(
            label: _activeTab == 2 ? 'Company / ISP Legal Name' : 'Full Name',
          ),
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            maxLength: 80,
            validator: AppValidators.name,
            decoration: authInputDecoration(
              context,
              hintText: _activeTab == 2
                  ? 'e.g. SwiftNet Fiber Ltd'
                  : 'e.g. Jane Kamau',
              prefixIcon: Icons.badge_outlined,
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 14),

          const AuthFieldLabel(label: 'Mobile Number'),
          TextFormField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            validator: AppValidators.phone,
            decoration: authInputDecoration(
              context,
              hintText: '712 345 678',
              prefixText: '+254  ',
              prefixIcon: Icons.phone_outlined,
            ),
          ),
          const SizedBox(height: 14),

          AuthFieldLabel(
            label: _activeTab == 2 ? 'Official ISP Email' : 'Email (optional)',
          ),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            validator: (v) =>
                _activeTab == 2 && (v == null || v.trim().isEmpty)
                ? 'Official email is required for ISPs'
                : (v != null && v.trim().isNotEmpty
                      ? AppValidators.email(v)
                      : null),
            decoration: authInputDecoration(
              context,
              hintText: 'you@company.com',
              prefixIcon: Icons.email_outlined,
            ),
          ),
          const SizedBox(height: 14),

          AuthFieldLabel(
            label: _activeTab == 0 ? 'Username (optional)' : 'Username',
          ),
          RealtimeUsernameField(
            controller: _usernameController,
            isRequired: _activeTab != 0,
            useAuthDecoration: true,
            hintText: 'e.g. jkamau',
          ),
          const SizedBox(height: 14),

          const AuthFieldLabel(label: 'Password'),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            autofillHints: const [AutofillHints.newPassword],
            autocorrect: false,
            enableSuggestions: false,
            validator: (v) => v == null || v.length < 8
                ? 'Password must be at least 8 characters'
                : null,
            decoration: authInputDecoration(
              context,
              hintText: 'At least 8 characters',
              prefixIcon: Icons.lock_outline_rounded,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 19,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),

          if (_activeTab != 0) ...[
            const SizedBox(height: 14),
            const AuthFieldLabel(label: 'County'),
            CountyFormField(controller: _countyController),
            const SizedBox(height: 14),
            const AuthFieldLabel(label: 'Town / Service Area'),
            TextFormField(
              controller: _townController,
              textCapitalization: TextCapitalization.words,
              validator: (value) =>
                  AppValidators.requiredText(value, max: 100),
              decoration: authInputDecoration(
                context,
                hintText: 'e.g. Westlands, Nairobi',
                prefixIcon: Icons.place_outlined,
              ),
            ),
          ],
          const SizedBox(height: 18),

          if (!registrationEnabled) ...[
            const _InlineNotice(
              message:
                  'New account registrations are temporarily paused. Existing members can still sign in below.',
              isError: true,
            ),
            const SizedBox(height: 14),
          ],
          AuthGradientButton(
            label: strings.createAccountVerify,
            loadingLabel: strings.creatingAccount,
            isLoading: _busy,
            disabled: !registrationEnabled,
            onPressed: _submit,
          ),
          const SizedBox(height: 14),
          const _OfficialAndroidCheckCard(),
        ],
      ),
      ),
    );

    return AuthSplitShell(
      cardTitle: 'CREATE ACCOUNT',
      cardSubtitle: strings.joinSubtitle,
      cardMaxWidth: 460,
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Already have an account? ',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 13.5,
            ),
          ),
          GestureDetector(
            onTap: _busy
                ? null
                : () {
                    final rawPhone = _phoneController.text.trim();
                    final normalized =
                        AppValidators.normalizeKenyanPhone(rawPhone) ??
                        (rawPhone.isNotEmpty
                            ? rawPhone
                            : _usernameController.text.trim());
                    ref.read(authCredentialsHandoffProvider.notifier).save(
                          identifier: normalized,
                          password: _passwordController.text,
                        );
                    context.push(
                      '/sign-in',
                      extra: normalized.isNotEmpty ? normalized : null,
                    );
                  },
            child: Text(
              'Login',
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
      child: registerForm,
    );
  }
}

class _OfficialAndroidCheckCard extends ConsumerWidget {
  const _OfficialAndroidCheckCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (isAndroid) {
      final status = ref.watch(appReleaseStatusProvider).asData?.value;
      if (status == null || status.release == null) {
        return const SizedBox.shrink();
      }
      final available = status.updateAvailable;
      final version = status.release!.versionName;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: available
                ? scheme.primary.withValues(alpha: 0.45)
                : scheme.outlineVariant,
          ),
        ),
        child: Row(
          children: [
            Icon(
              available
                  ? Icons.system_update_alt_rounded
                  : Icons.verified_outlined,
              size: 18,
              color: scheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                available
                    ? 'Official Android App · Update v$version available'
                    : 'Official Android App · Up to date (v$version)',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (available)
              TextButton(
                onPressed: () => context.push('/app-updates'),
                child: const Text('Update'),
              ),
          ],
        ),
      );
    }

    final releases = ref.watch(appReleasesProvider).asData?.value;
    if (releases == null || releases.isEmpty) {
      return const SizedBox.shrink();
    }
    final latest = releases.first;
    if (latest.downloadUrl.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.android_rounded, size: 20, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Official Android App (v${latest.versionName})',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Verified APK release',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          FilledButton.tonal(
            onPressed: () => openAppDownload(latest.downloadUrl),
            child: const Text('Download APK'),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// SCREEN 3: FORGOT PASSWORD SCREEN (/forgot-password)
// =============================================================================

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  Timer? _cooldownTimer;
  int _resendCooldown = 0;
  bool _busy = false;
  bool _editing = true;
  bool _codeSent = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    final cached = ref.read(forgotPasswordDraftProvider);
    if (cached != null && cached.isNotEmpty) {
      _identifierController.text = cached;
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _identifierController.dispose();
    super.dispose();
  }

  void _startCooldown([int seconds = 30]) {
    _cooldownTimer?.cancel();
    _resendCooldown = seconds;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        _cooldownTimer?.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        _cooldownTimer?.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  Future<void> _submit({bool isResend = false}) async {
    if (_busy || !_formKey.currentState!.validate()) return;
    if (isResend && _resendCooldown > 0) return;
    FocusScope.of(context).unfocus();
    final input = _identifierController.text.trim();
    ref.read(forgotPasswordDraftProvider.notifier).save(input);
    final normalizedPhone = AppValidators.normalizeKenyanPhone(input);
    final target = normalizedPhone ?? input;

    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });

    try {
      final repository = ref.read(authRepositoryProvider);
      final pending = await repository.forgotPassword(target);
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _editing = false;
        _notice = isResend
            ? 'OTP sent again to $target.'
            : 'OTP sent to $target.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isResend ? 'OTP sent again to $target' : 'OTP sent to $target'),
        ),
      );
      _startCooldown(30);
      context.push('/reset-password', extra: pending);
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure.safeMessage;
          if (failure.kind == AuthFailureKind.rateLimited &&
              failure.retryAfterSeconds != null) {
            _startCooldown(failure.retryAfterSeconds!.clamp(5, 300));
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AuthSplitShell(
      cardTitle: 'FORGOT PASSWORD',
      cardSubtitle:
          'Enter your registered phone number or username and we will text you a 6-digit reset code.',
      cardMaxWidth: 420,
      showBackButton: true,
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/sign-in');
        }
      },
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Remembered it? ',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13.5),
          ),
          GestureDetector(
            onTap: _busy ? null : () => context.go('/sign-in'),
            child: Text(
              'Login',
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_notice != null) ...[
              _InlineNotice(message: _notice!, isError: false),
              const SizedBox(height: 14),
            ],
            if (_error != null) ...[
              _InlineNotice(message: _error!, isError: true),
              const SizedBox(height: 14),
            ],

            AuthFieldLabel(
              label: 'Phone or Username',
              trailing: _codeSent
                  ? GestureDetector(
                      onTap: _busy
                          ? null
                          : () => setState(() => _editing = !_editing),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _editing ? Icons.check_rounded : Icons.edit_outlined,
                            size: 14,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _editing ? 'Done' : 'Edit phone',
                            style: TextStyle(
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    )
                  : null,
            ),
            TextFormField(
              controller: _identifierController,
              enabled: _editing && !_busy,
              validator: (v) => v == null || v.trim().isEmpty
                  ? 'Enter phone number or username'
                  : null,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: authInputDecoration(
                context,
                hintText: 'e.g. 0712345678 or jkamau',
                prefixIcon: Icons.person_search_rounded,
                suffixIcon: IconButton(
                  tooltip: _resendCooldown > 0
                      ? 'Resend available in ${_resendCooldown}s'
                      : 'Resend reset code',
                  onPressed: _busy || _resendCooldown > 0
                      ? null
                      : () => _submit(isResend: true),
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 20),
                ),
              ),
            ),
            const SizedBox(height: 18),

            AuthGradientButton(
              label: _codeSent ? 'Send Reset Code Again' : 'Send Reset Code',
              loadingLabel: 'Sending code...',
              isLoading: _busy,
              trailingIcon: Icons.sms_outlined,
              onPressed: () => _submit(isResend: _codeSent),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: _busy || _resendCooldown > 0
                      ? null
                      : () => _submit(isResend: true),
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: Text(
                    _resendCooldown > 0
                        ? 'Resend (${_resendCooldown}s)'
                        : 'Resend code',
                  ),
                ),
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _editing = true;
                            _error = null;
                          }),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit phone number'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// SCREEN 4: UNIFIED OTP VERIFICATION SCREEN (/sign-in/verify)
// =============================================================================

class OtpVerificationScreen extends ConsumerStatefulWidget {
  const OtpVerificationScreen({super.key, required this.pending});

  final PendingOtp pending;

  @override
  ConsumerState<OtpVerificationScreen> createState() =>
      _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends ConsumerState<OtpVerificationScreen>
    with CodeAutoFill {
  final _code = TextEditingController();
  Timer? _timer;
  late PendingOtp _pending;
  late int _secondsLeft;
  int _resendCooldown = 30;
  bool _busy = false;
  bool _resending = false;
  String? _error;
  String? _notice;

  @override
  void codeUpdated() {
    final digits = code?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (digits.length < 6 || !mounted) return;
    final value = digits.substring(0, 6);
    _code.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    if (_error != null) setState(() => _error = null);
    _verify();
  }

  @override
  void initState() {
    super.initState();
    _pending = widget.pending;
    _secondsLeft = _pending.expiresInSeconds.clamp(0, 600).toInt();
    _notice = _pending.otpSent
        ? 'OTP sent to ${_maskPhone(_pending.phone)}. Enter the 6-digit code below.'
        : null;
    // Run SMS autofill listening silently in the background
    listenForCode();
    _startTicker();
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        _timer?.cancel();
        return;
      }
      if (_secondsLeft <= 0 && _resendCooldown <= 0) {
        _timer?.cancel();
        return;
      }
      setState(() {
        if (_secondsLeft > 0) _secondsLeft--;
        if (_resendCooldown > 0) _resendCooldown--;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _resendCode() async {
    if (_busy || _resending || _resendCooldown > 0) return;
    setState(() {
      _resending = true;
      _error = null;
      _notice = null;
    });
    try {
      final refreshed = await ref.read(authRepositoryProvider).resendOtp(
            userId: _pending.userId,
            phone: _pending.phone,
            registration: _pending.registration,
            targetRole: _pending.targetRole,
          );
      if (!mounted) return;
      setState(() {
        _pending = refreshed;
        _secondsLeft = refreshed.expiresInSeconds.clamp(0, 600).toInt();
        _resendCooldown = 30;
        _notice = 'OTP sent again to ${_maskPhone(refreshed.phone)}.';
      });
      _startTicker();
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure.safeMessage;
          if (failure.kind == AuthFailureKind.rateLimited &&
              failure.retryAfterSeconds != null) {
            _resendCooldown = failure.retryAfterSeconds!.clamp(5, 300);
            _startTicker();
          }
        });
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  void _editPhoneNumber() {
    if (_busy || _resending) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(_pending.registration ? '/register' : '/forgot-password');
    }
  }

  Future<void> _verify() async {
    if (_busy || _resending) return;
    if (AppValidators.otp(_code.text) != null) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = await ref
          .read(authRepositoryProvider)
          .verifyOtp(
            userId: _pending.userId,
            code: _code.text.trim(),
            targetRole: _pending.targetRole,
          );
      ref.read(registerDraftProvider.notifier).clear();
      await ref.read(hasSessionProvider.future);
      await ref.read(sessionRoleProvider.future);
      ref.invalidate(currentProfileProvider);
      if (mounted) {
        final continuation = ref.read(authContinuationProvider.notifier).take();
        context.go(switch (session.role.toLowerCase()) {
          'admin' => '/admin',
          'technician' => '/technician',
          'isp' => '/isp',
          _ => continuation,
        });
      }
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.safeMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _timeLeft {
    final minutes = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final seconds = (_secondsLeft % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AuthSplitShell(
      cardTitle: 'VERIFY PHONE',
      cardSubtitle:
          'We sent a 6-digit verification SMS to ${_maskPhone(_pending.phone)}.',
      cardMaxWidth: 420,
      showBackButton: true,
      onBack: _editPhoneNumber,
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Already verified? ',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13.5),
          ),
          GestureDetector(
            onTap: _busy ? null : () => context.go('/sign-in'),
            child: Text(
              'Login',
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_notice != null) ...[
            _InlineNotice(message: _notice!, isError: false),
            const SizedBox(height: 14),
          ],
          if (_error != null) ...[
            _InlineNotice(message: _error!, isError: true),
            const SizedBox(height: 14),
          ],
          AuthFieldLabel(
            label: '6-Digit Code',
            trailing: Text(
              _secondsLeft > 0 ? 'Expires in $_timeLeft' : 'Expired',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _secondsLeft > 0
                    ? scheme.onSurfaceVariant
                    : scheme.error,
              ),
            ),
          ),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 6,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              letterSpacing: 10,
              fontWeight: FontWeight.w700,
            ),
            onChanged: (value) {
              if (_error != null) setState(() => _error = null);
              if (value.length == 6) _verify();
            },
            decoration: authInputDecoration(
              context,
              hintText: 'â€¢ â€¢ â€¢ â€¢ â€¢ â€¢',
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 18),
          AuthGradientButton(
            label: 'Verify and continue',
            loadingLabel: 'Verifying code...',
            isLoading: _busy,
            disabled: _resending,
            onPressed: _verify,
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: _busy || _resending || _resendCooldown > 0
                    ? null
                    : _resendCode,
                icon: _resending
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  _resending
                      ? 'Resending...'
                      : _resendCooldown > 0
                      ? 'Resend code (${_resendCooldown}s)'
                      : 'Resend code',
                ),
              ),
              TextButton.icon(
                onPressed: _busy || _resending ? null : _editPhoneNumber,
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: const Text('Edit phone number'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _maskPhone(String phone) {
    if (phone.length < 7) return phone;
    return '${phone.substring(0, 6)} â€¢â€¢â€¢ ${phone.substring(phone.length - 2)}';
  }
}

// =============================================================================
// SCREEN 5: RESET PASSWORD SCREEN (/reset-password)
// =============================================================================

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, required this.pending});

  final PendingOtp pending;

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen>
    with CodeAutoFill {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  Timer? _cooldownTimer;
  late PendingOtp _pending;
  int _resendCooldown = 30;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _busy = false;
  bool _resending = false;
  String? _error;
  String? _notice;

  @override
  void codeUpdated() {
    final digits = code?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (digits.length < 6 || !mounted) return;
    _codeController.value = TextEditingValue(
      text: digits.substring(0, 6),
      selection: const TextSelection.collapsed(offset: 6),
    );
    if (_error != null) setState(() => _error = null);
  }

  @override
  void initState() {
    super.initState();
    _pending = widget.pending;
    _notice = _pending.otpSent
        ? 'OTP sent to ${_pending.phone}. Enter the 6-digit code below.'
        : null;
    // Run SMS autofill listening silently in the background
    listenForCode();
    _startCooldown();
  }

  void _startCooldown([int seconds = 30]) {
    _cooldownTimer?.cancel();
    _resendCooldown = seconds;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        _cooldownTimer?.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        _cooldownTimer?.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeController.dispose();
    cancel();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _resendCode() async {
    if (_busy || _resending || _resendCooldown > 0) return;
    setState(() {
      _resending = true;
      _error = null;
      _notice = null;
    });
    try {
      final refreshed = await ref.read(authRepositoryProvider).resendOtp(
            userId: _pending.userId,
            phone: _pending.phone,
            registration: false,
          );
      if (!mounted) return;
      setState(() {
        _pending = refreshed;
        _notice = 'OTP sent again to ${refreshed.phone}.';
      });
      _startCooldown(30);
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure.safeMessage;
          if (failure.kind == AuthFailureKind.rateLimited &&
              failure.retryAfterSeconds != null) {
            _startCooldown(failure.retryAfterSeconds!.clamp(5, 300));
          }
        });
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  void _editPhoneNumber() {
    if (_busy || _resending) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/forgot-password');
    }
  }

  Future<void> _submit() async {
    if (_busy || _resending || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (_newPasswordController.text != _confirmPasswordController.text) {
      setState(() => _error = 'Passwords do not match');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final repository = ref.read(authRepositoryProvider);
      final session = await repository.resetPassword(
        userId: _pending.userId,
        phone: _pending.phone,
        code: _codeController.text.trim(),
        newPassword: _newPasswordController.text,
      );
      ref.read(forgotPasswordDraftProvider.notifier).clear();
      await ref.read(hasSessionProvider.future);
      await ref.read(sessionRoleProvider.future);
      ref.invalidate(currentProfileProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password updated successfully! Welcome back.'),
          backgroundColor: Colors.green,
        ),
      );
      context.go(switch (session.role.toLowerCase()) {
        'admin' => '/admin',
        'technician' => '/technician',
        'isp' => '/isp',
        _ => '/',
      });
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.safeMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AuthSplitShell(
      cardTitle: 'RESET PASSWORD',
      cardSubtitle:
          'Enter the 6-digit SMS code sent to ${_pending.phone} and choose a strong password.',
      cardMaxWidth: 430,
      showBackButton: true,
      onBack: _editPhoneNumber,
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Remembered it? ',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13.5),
          ),
          GestureDetector(
            onTap: _busy ? null : () => context.go('/sign-in'),
            child: Text(
              'Login',
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_notice != null) ...[
              _InlineNotice(message: _notice!, isError: false),
              const SizedBox(height: 14),
            ],
            if (_error != null) ...[
              _InlineNotice(message: _error!, isError: true),
              const SizedBox(height: 14),
            ],

            const AuthFieldLabel(label: '6-Digit SMS Code'),
            TextFormField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 6,
              validator: AppValidators.otp,
              decoration: authInputDecoration(
                context,
                hintText: '123456',
                prefixIcon: Icons.sms_outlined,
                suffixIcon: IconButton(
                  tooltip: _resendCooldown > 0
                      ? 'Resend available in ${_resendCooldown}s'
                      : 'Resend reset code',
                  onPressed: _busy || _resending || _resendCooldown > 0
                      ? null
                      : _resendCode,
                  icon: _resending
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 19),
                ),
              ).copyWith(counterText: ''),
            ),
            const SizedBox(height: 14),

            const AuthFieldLabel(label: 'New Password'),
            TextFormField(
              controller: _newPasswordController,
              obscureText: _obscureNew,
              validator: (v) => v == null || v.length < 8
                  ? 'Password must be at least 8 characters'
                  : null,
              decoration: authInputDecoration(
                context,
                hintText: 'At least 8 characters',
                prefixIcon: Icons.lock_outline_rounded,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureNew
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                  ),
                  onPressed: () => setState(() => _obscureNew = !_obscureNew),
                ),
              ),
            ),
            const SizedBox(height: 14),

            const AuthFieldLabel(label: 'Confirm New Password'),
            TextFormField(
              controller: _confirmPasswordController,
              obscureText: _obscureConfirm,
              validator: (v) => v == null || v.isEmpty
                  ? 'Confirm your new password'
                  : null,
              decoration: authInputDecoration(
                context,
                hintText: 'Re-enter new password',
                prefixIcon: Icons.lock_clock_outlined,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureConfirm
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                  ),
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                ),
              ),
            ),
            const SizedBox(height: 18),

            AuthGradientButton(
              label: 'Update Password & Login',
              loadingLabel: 'Updating password...',
              isLoading: _busy,
              disabled: _resending,
              onPressed: _submit,
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: _busy || _resending || _resendCooldown > 0
                      ? null
                      : _resendCode,
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: Text(
                    _resendCooldown > 0
                        ? 'Resend (${_resendCooldown}s)'
                        : 'Resend code',
                  ),
                ),
                TextButton.icon(
                  onPressed: _busy || _resending ? null : _editPhoneNumber,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit phone number'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// SHARED WIDGETS & BACKWARD-COMPATIBILITY ALIASES
// =============================================================================

class _InlineNotice extends StatelessWidget {
  const _InlineNotice({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: isError ? scheme.errorContainer : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: isError ? scheme.onErrorContainer : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
