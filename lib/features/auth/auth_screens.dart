import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sms_autofill/sms_autofill.dart';

import '../../app/app_providers.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/security/input_validators.dart';
import '../../core/system/app_runtime_status.dart';
import '../../core/utils/seo_meta.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/theme_mode_toggle_button.dart';
import '../../widgets/county_picker_sheet.dart';
import '../profile/providers.dart';
import 'data/auth_repository.dart';
import 'providers.dart';
import 'widgets/auth_submit_button.dart';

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
      title: 'Create your ISPilo Account — Internet Providers & Technicians in Kenya',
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
      context.push('/sign-in/verify', extra: pending);
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure.safeMessage;
          _isAlreadyRegistered = failure.isAlreadyExists;
        });
      }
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
    final isSplitLayout = MediaQuery.sizeOf(context).width >= 800;

    final registerForm = _Elevated3DFormBox(
      compact: !isSplitLayout,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const BrandMark(size: 48),
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LanguageToggleButton(),
                    SizedBox(width: 6),
                    ThemeModeToggleButton(),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              strings.createIspiloAccount,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.brightness == Brightness.dark
                    ? Colors.white
                    : scheme.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              strings.joinSubtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // ROLE SELECTOR TABS
            Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              padding: const EdgeInsets.all(4),
              child: TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                labelColor: scheme.primary,
                unselectedLabelColor: scheme.onSurfaceVariant,
                labelStyle: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                tabs: const [
                  Tab(
                    text: 'Customer',
                    icon: Icon(Icons.person_rounded, size: 20),
                  ),
                  Tab(
                    text: 'Technician',
                    icon: Icon(Icons.handyman_rounded, size: 20),
                  ),
                  Tab(
                    text: 'ISP Provider',
                    icon: Icon(Icons.business_rounded, size: 20),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            if (_isAlreadyRegistered) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(AppRadius.md),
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
                          size: 22,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'Account already exists',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: scheme.onPrimaryContainer,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'This phone number is already registered on Ispilo. You can log in directly using your password.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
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
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      label: const Text('Log in with your password'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ] else if (_error != null) ...[
              _InlineNotice(message: _error!, isError: true),
              const SizedBox(height: AppSpacing.md),
            ],

            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.name],
              maxLength: 80,
              validator: AppValidators.name,
              decoration: InputDecoration(
                labelText: _activeTab == 2
                    ? 'Company / ISP Legal Name'
                    : 'Full Name',
                hintText: _activeTab == 2
                    ? 'e.g. SwiftNet Fiber Ltd'
                    : 'e.g. Jane Kamau',
                prefixIcon: const Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              validator: AppValidators.phone,
              decoration: const InputDecoration(
                labelText: 'Mobile number (receives SMS code)',
                hintText: '712 345 678',
                prefixText: '+254  ',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
            ),
            const SizedBox(height: AppSpacing.md),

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
              decoration: InputDecoration(
                labelText: _activeTab == 2
                    ? 'Official ISP Email'
                    : 'Email address (optional)',
                hintText: 'name@example.com',
                prefixIcon: const Icon(Icons.email_outlined),
              ),
            ),

            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _usernameController,
              autofillHints: const [AutofillHints.username],
              validator: (v) {
                final value = v?.trim() ?? '';
                if (value.isEmpty) {
                  return _activeTab == 0
                      ? null
                      : 'Username is required for technicians and providers';
                }
                return AppValidators.username(value);
              },
              decoration: InputDecoration(
                labelText: _activeTab == 0 ? 'Username (optional)' : 'Username',
                hintText: 'e.g. jkamau',
                prefixIcon: const Icon(Icons.alternate_email_rounded),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              autofillHints: const [AutofillHints.newPassword],
              validator: (v) => v == null || v.length < 8
                  ? 'Password must be at least 8 characters'
                  : null,
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
            ),

            if (_activeTab != 0) ...[
              const SizedBox(height: AppSpacing.md),
              CountyFormField(controller: _countyController),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _townController,
                textCapitalization: TextCapitalization.words,
                validator: (value) =>
                    AppValidators.requiredText(value, max: 100),
                decoration: const InputDecoration(
                  labelText: 'Town / service area',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),

            if (!registrationEnabled) ...[
              const _InlineNotice(
                message:
                    'New account registrations are temporarily paused. Existing members can still sign in below.',
                isError: true,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            AuthSubmitButton(
              height: AppSizes.primaryButton,
              label: strings.createAccountVerify,
              loadingLabel: strings.creatingAccount,
              isLoading: _busy,
              disabled: !registrationEnabled,
              onPressed: _submit,
            ),

            const SizedBox(height: AppSpacing.md),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),

            // SIGN IN LINK
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Already registered?',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                TextButton(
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
                    context.push(
                      '/sign-in',
                      extra: normalized.isNotEmpty ? normalized : null,
                    );
                  },
                  child: const Text('Sign In'),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: isSplitLayout
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1160),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Expanded(
                        flex: 11,
                        child: SingleChildScrollView(
                          padding: EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: AppSpacing.lg,
                          ),
                          child: _IspiloWebsiteOverviewPanel(compact: false),
                        ),
                      ),
                      VerticalDivider(
                        width: 1,
                        color: scheme.outlineVariant.withValues(alpha: 0.45),
                      ),
                      Expanded(
                        flex: 10,
                        child: SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: AppSpacing.lg,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 480),
                              child: registerForm,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.md,
                  AppSpacing.screen,
                  AppSpacing.xxl,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        registerForm,
                        const SizedBox(height: AppSpacing.lg),
                        const _IspiloWebsiteOverviewPanel(compact: true),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _Elevated3DFormBox extends StatelessWidget {
  const _Elevated3DFormBox({required this.child, this.compact = false});

  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final innerPad = width < 380
        ? AppSpacing.md
        : (compact ? AppSpacing.lg : AppSpacing.xl);

    return Container(
      padding: EdgeInsets.all(innerPad),
      decoration: BoxDecoration(
        color: isDark ? scheme.surfaceContainer : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: isDark ? 0.85 : 0.9),
          width: 1.15,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.42)
                : scheme.shadow.withValues(alpha: 0.08),
            blurRadius: isDark ? 24 : 22,
            offset: const Offset(0, 10),
          ),
          if (!isDark)
            BoxShadow(
              color: scheme.shadow.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      child: child,
    );
  }
}

class _IspiloWebsiteOverviewPanel extends StatelessWidget {
  const _IspiloWebsiteOverviewPanel({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    const tiles = [
      _OverviewFeatureTileData(
        icon: Icons.wifi_rounded,
        title: 'Home & Business Wi-Fi',
        description:
            'Compare real speeds, monthly pricing, and verified ISP coverage.',
      ),
      _OverviewFeatureTileData(
        icon: Icons.handyman_rounded,
        title: 'Vetted Field Technicians',
        description:
            'Book fiber splicers & router engineers with live GPS sharing.',
      ),
      _OverviewFeatureTileData(
        icon: Icons.request_quote_outlined,
        title: 'Branded Quotations',
        description:
            'Get instant PDF quotes, direct chat, and live job tracking.',
      ),
      _OverviewFeatureTileData(
        icon: Icons.forum_outlined,
        title: 'Stack, Briefings & Social',
        description:
            'Q&A guides, Kenya ISP Briefings, and real field installations.',
      ),
    ];

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!compact) ...[
          Row(
            children: [
              const BrandMark(size: 40),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'ISPilo Kenya · 47 Counties · Verified Network',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ] else ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'About ISPilo Kenya · 47 Counties',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        Text(
          "Kenya's Hub for Verified ISPs & Field Technicians",
          style:
              (compact
                      ? theme.textTheme.titleMedium
                      : theme.textTheme.headlineMedium)
                  ?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                    height: 1.18,
                  ),
        ),
        const SizedBox(height: 6),
        Text(
          'Compare fiber & wireless Wi-Fi packages, hire vetted field technicians with live GPS tracking, and manage installations across all 47 Kenyan counties.',
          style:
              (compact ? theme.textTheme.bodySmall : theme.textTheme.bodyMedium)
                  ?.copyWith(color: scheme.onSurfaceVariant, height: 1.45),
        ),
        SizedBox(height: compact ? AppSpacing.sm : AppSpacing.md),
        if (!compact) ...[
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _OverviewFeatureTile(
                    icon: tiles[0].icon,
                    title: tiles[0].title,
                    description: tiles[0].description,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _OverviewFeatureTile(
                    icon: tiles[1].icon,
                    title: tiles[1].title,
                    description: tiles[1].description,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _OverviewFeatureTile(
                    icon: tiles[2].icon,
                    title: tiles[2].title,
                    description: tiles[2].description,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _OverviewFeatureTile(
                    icon: tiles[3].icon,
                    title: tiles[3].title,
                    description: tiles[3].description,
                  ),
                ),
              ],
            ),
          ),
        ] else
          Column(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                _OverviewFeatureTile(
                  icon: tiles[i].icon,
                  title: tiles[i].title,
                  description: tiles[i].description,
                  compact: true,
                ),
                if (i < tiles.length - 1) const SizedBox(height: 6),
              ],
            ],
          ),
        SizedBox(height: compact ? AppSpacing.sm : AppSpacing.md),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? AppSpacing.sm : AppSpacing.md,
            vertical: AppSpacing.xs + 2,
          ),
          decoration: BoxDecoration(
            color: scheme.secondaryContainer.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(
                Icons.person_add_alt_1_rounded,
                size: compact ? 16 : 18,
                color: scheme.onSecondaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Create a free account as a Customer, Technician, or ISP Provider — or explore publicly below.',
                  style:
                      (compact
                              ? theme.textTheme.labelMedium
                              : theme.textTheme.labelLarge)
                          ?.copyWith(
                            color: scheme.onSecondaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: compact ? AppSpacing.xs + 2 : AppSpacing.sm),
        if (!compact)
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => context.push('/marketplace'),
                icon: const Icon(Icons.explore_outlined, size: 18),
                label: const Text('Browse ISPs & Techs'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.push('/stack'),
                icon: const Icon(Icons.forum_outlined, size: 18),
                label: const Text('ISPilo Stack'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.push('/briefings'),
                icon: const Icon(Icons.newspaper_rounded, size: 18),
                label: const Text('ISP Briefings'),
              ),
            ],
          )
        else
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              ActionChip(
                avatar: const Icon(Icons.explore_outlined, size: 16),
                label: const Text('Explore ISPs & Techs'),
                onPressed: () => context.push('/marketplace'),
              ),
              ActionChip(
                avatar: const Icon(Icons.forum_outlined, size: 16),
                label: const Text('ISPilo Stack'),
                onPressed: () => context.push('/stack'),
              ),
              ActionChip(
                avatar: const Icon(Icons.newspaper_rounded, size: 16),
                label: const Text('ISP Briefings'),
                onPressed: () => context.push('/briefings'),
              ),
            ],
          ),
      ],
    );

    if (!compact) return content;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: content,
    );
  }
}

class _OverviewFeatureTileData {
  const _OverviewFeatureTileData({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;
}

class _OverviewFeatureTile extends StatelessWidget {
  const _OverviewFeatureTile({
    required this.icon,
    required this.title,
    required this.description,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : AppSpacing.sm + 2,
        vertical: compact ? 8 : AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: compact ? scheme.surface : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(compact ? 12 : 14),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: compact ? 32 : 36,
            height: compact ? 32 : 36,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(compact ? 10 : 11),
            ),
            child: Icon(
              icon,
              size: compact ? 17 : 18,
              color: scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: AppSpacing.xs + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: compact ? 13 : null,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  maxLines: compact ? 1 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: compact ? 11.5 : null,
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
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
  bool _busy = false;
  String? _error;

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
    _identifierController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final input = _identifierController.text.trim();
    ref.read(forgotPasswordDraftProvider.notifier).save(input);
    final normalizedPhone = AppValidators.normalizeKenyanPhone(input);
    final target = normalizedPhone ?? input;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final repository = ref.read(authRepositoryProvider);
      final pending = await repository.forgotPassword(target);
      if (!mounted) return;
      context.push('/reset-password', extra: pending);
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

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.xl,
              AppSpacing.screen,
              AppSpacing.xxl,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: const BrandMark(size: 56)),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Reset your password',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Enter your registered mobile number or username and we will text you a 6-digit code.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // RESET CARD
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.7),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: scheme.shadow.withValues(alpha: 0.06),
                            blurRadius: 28,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_error != null) ...[
                            _InlineNotice(message: _error!, isError: true),
                            const SizedBox(height: AppSpacing.md),
                          ],

                          TextFormField(
                            controller: _identifierController,
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'Enter phone number or username'
                                : null,
                            onChanged: (_) {
                              if (_error != null) setState(() => _error = null);
                            },
                            decoration: const InputDecoration(
                              labelText: 'Phone number or username',
                              hintText: 'e.g. 0712345678 or jkamau',
                              prefixIcon: Icon(Icons.person_search_rounded),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),

                          AuthSubmitButton(
                            height: AppSizes.primaryButton,
                            label: 'Send Reset Code',
                            loadingLabel: 'Sending code...',
                            isLoading: _busy,
                            leadingIcon: Icons.sms_outlined,
                            onPressed: _submit,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: AppSpacing.md),
                    const Divider(),
                    const SizedBox(height: AppSpacing.md),

                    Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Remembered it?',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          TextButton(
                            onPressed: () => context.pop(),
                            child: const Text('Sign In'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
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
        _notice = 'A new verification code was sent to ${_maskPhone(refreshed.phone)}.';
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
      ref.invalidate(hasSessionProvider);
      await ref.read(hasSessionProvider.future);
      ref.invalidate(sessionRoleProvider);
      ref.invalidate(currentProfileProvider);
      if (mounted) {
        final continuation = ref.read(authContinuationProvider.notifier).take();
        context.go(switch (session.role.toLowerCase()) {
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

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.xl,
              AppSpacing.screen,
              AppSpacing.xxl,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: const BrandMark(size: 56)),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Enter your 6-digit code',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'We sent a verification SMS to ${_maskPhone(_pending.phone)}.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // VERIFICATION CARD
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.7),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: scheme.shadow.withValues(alpha: 0.06),
                          blurRadius: 28,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 18,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              _secondsLeft > 0
                                  ? 'Code expires in $_timeLeft'
                                  : 'Code expired',
                              style: theme.textTheme.labelLarge,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        TextField(
                          controller: _code,
                          keyboardType: TextInputType.number,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          maxLength: 6,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            letterSpacing: 10,
                            fontWeight: FontWeight.w700,
                          ),
                          onChanged: (value) {
                            if (_error != null) setState(() => _error = null);
                            if (value.length == 6) _verify();
                          },
                          decoration: const InputDecoration(
                            hintText: '• • • • • •',
                            counterText: '',
                          ),
                        ),
                        if (_notice != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          _InlineNotice(message: _notice!, isError: false),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          _InlineNotice(message: _error!, isError: true),
                        ],
                        const SizedBox(height: AppSpacing.lg),
                        AuthSubmitButton(
                          height: AppSizes.primaryButton,
                          label: 'Verify and continue',
                          loadingLabel: 'Verifying code...',
                          isLoading: _busy,
                          disabled: _resending,
                          onPressed: _verify,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: [
                            TextButton.icon(
                              onPressed:
                                  _busy || _resending || _resendCooldown > 0
                                      ? null
                                      : _resendCode,
                              icon: _resending
                                  ? const SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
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
                              onPressed:
                                  _busy || _resending ? null : _editPhoneNumber,
                              icon: const Icon(Icons.edit_outlined, size: 17),
                              label: const Text('Edit phone number'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: AppSpacing.md),
                  const Divider(),
                  const SizedBox(height: AppSpacing.md),

                  Center(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Already verified?',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.go('/sign-in'),
                          child: const Text('Sign In'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _maskPhone(String phone) {
    if (phone.length < 7) return phone;
    return '${phone.substring(0, 6)} ••• ${phone.substring(phone.length - 2)}';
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
        _notice = 'A new reset code was sent to ${refreshed.phone}.';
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
      ref.invalidate(hasSessionProvider);
      await ref.read(hasSessionProvider.future);
      ref.invalidate(sessionRoleProvider);
      ref.invalidate(currentProfileProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password updated successfully! Welcome back.'),
          backgroundColor: Colors.green,
        ),
      );
      context.go(switch (session.role.toLowerCase()) {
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

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.xl,
              AppSpacing.screen,
              AppSpacing.xxl,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: const BrandMark(size: 56)),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Choose a new password',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Enter the 6-digit SMS code sent to ${_pending.phone} and choose a strong password.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // NEW PASSWORD CARD
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.7),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: scheme.shadow.withValues(alpha: 0.06),
                            blurRadius: 28,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_notice != null) ...[
                            _InlineNotice(message: _notice!, isError: false),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          if (_error != null) ...[
                            _InlineNotice(message: _error!, isError: true),
                            const SizedBox(height: AppSpacing.md),
                          ],

                          TextFormField(
                            controller: _codeController,
                            keyboardType: TextInputType.number,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            maxLength: 6,
                            validator: AppValidators.otp,
                            decoration: const InputDecoration(
                              labelText: '6-digit SMS Code',
                              hintText: '123456',
                              prefixIcon: Icon(Icons.sms_outlined),
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),

                          TextFormField(
                            controller: _newPasswordController,
                            obscureText: _obscureNew,
                            validator: (v) => v == null || v.length < 8
                                ? 'Password must be at least 8 characters'
                                : null,
                            decoration: InputDecoration(
                              labelText: 'New Password',
                              prefixIcon: const Icon(
                                Icons.lock_outline_rounded,
                              ),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscureNew
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () =>
                                    setState(() => _obscureNew = !_obscureNew),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),

                          TextFormField(
                            controller: _confirmPasswordController,
                            obscureText: _obscureConfirm,
                            validator: (v) => v == null || v.isEmpty
                                ? 'Confirm your new password'
                                : null,
                            decoration: InputDecoration(
                              labelText: 'Confirm New Password',
                              prefixIcon: const Icon(Icons.lock_clock_outlined),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscureConfirm
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () => setState(
                                  () => _obscureConfirm = !_obscureConfirm,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),

                          AuthSubmitButton(
                            height: AppSizes.primaryButton,
                            label: 'Update Password & Sign In',
                            loadingLabel: 'Updating password...',
                            isLoading: _busy,
                            disabled: _resending,
                            onPressed: _submit,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            children: [
                              TextButton.icon(
                                onPressed:
                                    _busy || _resending || _resendCooldown > 0
                                        ? null
                                        : _resendCode,
                                icon: _resending
                                    ? const SizedBox.square(
                                        dimension: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.refresh_rounded,
                                        size: 18,
                                      ),
                                label: Text(
                                  _resending
                                      ? 'Resending...'
                                      : _resendCooldown > 0
                                      ? 'Resend code (${_resendCooldown}s)'
                                      : 'Resend code',
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _busy || _resending
                                    ? null
                                    : _editPhoneNumber,
                                icon: const Icon(Icons.edit_outlined, size: 17),
                                label: const Text('Edit phone number'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: AppSpacing.md),
                    const Divider(),
                    const SizedBox(height: AppSpacing.md),

                    Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Remembered it?',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          TextButton(
                            onPressed: () => context.go('/sign-in'),
                            child: const Text('Sign In'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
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
