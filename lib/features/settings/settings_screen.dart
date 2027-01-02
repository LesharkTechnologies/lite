import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/preferences/app_preferences.dart';
import '../../core/push/push_notification_service.dart';
import '../../core/security/admin_pin_lock.dart';
import '../../core/security/app_lock.dart';
import '../../core/utils/session_route_memory.dart';
import '../../features/auth/providers.dart';
import '../../features/profile/providers.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import 'active_sessions_sheet.dart';
import 'data/content_repository.dart';
import 'providers.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final themeMode = ref.watch(themeModeProvider);
    final textSize = ref.watch(textSizeProvider);
    final appLocale = ref.watch(appLocaleProvider);
    final strings = ref.strings;
    final appLock = ref.watch(appLockProvider);
    final privacyShield = ref.watch(privacyShieldProvider);
    final role = ref.watch(sessionRoleProvider).asData?.value;
    final isAdmin = role == 'admin';

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(strings.settings),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.sm,
              AppSpacing.screen,
              AppSpacing.xxl,
            ),
            children: [
              const _SettingsSectionTitle('Account'),
              const SizedBox(height: AppSpacing.sm),
              RaisedPanel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    TactileActionTile(
                      icon: Icons.person_outline_rounded,
                      title: 'Profile and identity',
                      subtitle:
                          'Your name, photo, phone number and verification.',
                      onTap: () => context.push(
                        role == 'technician'
                            ? '/technician?tab=profile'
                            : '/profile',
                      ),
                    ),
                    Divider(height: 1, color: scheme.outlineVariant),
                    TactileActionTile(
                      icon: Icons.notifications_none_rounded,
                      title: 'Notifications',
                      subtitle: 'Job updates, quotations, messages and account notices.',
                      onTap: () => context.push('/notifications'),
                    ),
                    if (role == 'isp' || role == 'technician') ...[
                      Divider(height: 1, color: scheme.outlineVariant),
                      TactileActionTile(
                        icon: Icons.storefront_outlined,
                        title: 'Provider portal',
                        subtitle:
                            'Manage products, members, claims and protection.',
                        onTap: () => context.push('/provider-portal'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const _SettingsSectionTitle('Appearance'),
              const SizedBox(height: AppSpacing.sm),
              RaisedPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Theme',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            icon: Icon(Icons.brightness_auto_outlined),
                            label: Text('System'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            icon: Icon(Icons.light_mode_outlined),
                            label: Text('Light'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            icon: Icon(Icons.dark_mode_outlined),
                            label: Text('Dark'),
                          ),
                        ],
                        selected: {themeMode},
                        onSelectionChanged: (selection) {
                          ref
                              .read(themeModeProvider.notifier)
                              .setMode(selection.first);
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      strings.language,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<AppLocaleOption>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: AppLocaleOption.enKe,
                            icon: Icon(Icons.translate_rounded),
                            label: Text('English'),
                          ),
                          ButtonSegment(
                            value: AppLocaleOption.swKe,
                            icon: Icon(Icons.language_rounded),
                            label: Text('Kiswahili'),
                          ),
                        ],
                        selected: {appLocale},
                        onSelectionChanged: (selection) {
                          ref
                              .read(appLocaleProvider.notifier)
                              .setLocale(selection.first);
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Text size',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<TextSizeOption>(
                        showSelectedIcon: false,
                        segments: TextSizeOption.values
                            .map(
                              (option) => ButtonSegment(
                                value: option,
                                label: Text(option.label),
                              ),
                            )
                            .toList(growable: false),
                        selected: {textSize},
                        onSelectionChanged: (selection) {
                          ref
                              .read(textSizeProvider.notifier)
                              .setSize(selection.first);
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Text(
                        'This is how your job updates will read.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const _SettingsSectionTitle('Notifications'),
              const SizedBox(height: AppSpacing.sm),
              RaisedPanel(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'In-app notification popups',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'Show a compact preview modal while using the app. Unread badges always stay active.',
                      ),
                      value: ref.watch(inAppNotificationsProvider),
                      onChanged: (value) => ref
                          .read(inAppNotificationsProvider.notifier)
                          .setEnabled(value),
                    ),
                    const Divider(height: 16),
                    Text(
                      'Notification categories',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Choose which updates appear as popup previews.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final entry in const [
                          ('messages', 'Messages'),
                          ('jobs', 'Jobs'),
                          ('quotations', 'Quotations'),
                          ('social', 'Social & Stack'),
                          ('system', 'System'),
                        ])
                          FilterChip(
                            label: Text(entry.$2),
                            selected: ref
                                .watch(notificationCategoriesProvider)
                                .contains(entry.$1),
                            onSelected: (selected) => ref
                                .read(notificationCategoriesProvider.notifier)
                                .toggle(entry.$1, selected),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const _SettingsSectionTitle('Security'),
              const SizedBox(height: AppSpacing.sm),
              RaisedPanel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    TactileActionTile(
                      icon: Icons.fingerprint_rounded,
                      title: 'App lock',
                      subtitle: 'Lock on app start and after 5 minutes away. Your session stays saved.',
                      trailing: Switch.adaptive(
                        value: appLock,
                        onChanged: (value) => _setAppLock(context, ref, value),
                      ),
                      onTap: () => _setAppLock(context, ref, !appLock),
                    ),
                    Divider(height: 1, color: scheme.outlineVariant),
                    TactileActionTile(
                      icon: Icons.visibility_off_outlined,
                      title: 'Privacy shield',
                      subtitle: 'Hide app preview in recent apps switcher. Off by default.',
                      trailing: Switch.adaptive(
                        value: privacyShield,
                        onChanged: (value) => ref
                            .read(privacyShieldProvider.notifier)
                            .setEnabled(value),
                      ),
                      onTap: () => ref
                          .read(privacyShieldProvider.notifier)
                          .setEnabled(!privacyShield),
                    ),
                    Divider(height: 1, color: scheme.outlineVariant),
                    TactileActionTile(
                      icon: Icons.devices_rounded,
                      title: 'Active sessions & devices',
                      subtitle: 'View signed-in devices, revoke sessions, or log out everywhere.',
                      onTap: () => ActiveSessionsSheet.show(context),
                    ),
                    Divider(height: 1, color: scheme.outlineVariant),
                    TactileActionTile(
                      icon: Icons.password_outlined,
                      title: 'Change password',
                      subtitle: 'Update your password securely.',
                      onTap: () => context.push('/change-password'),
                    ),
                    Divider(height: 1, color: scheme.outlineVariant),
                    TactileActionTile(
                      icon: Icons.screenshot_monitor_outlined,
                      title: 'Protected screen preview',
                      subtitle: 'See how screenshots and app-switcher previews are handled.',
                      onTap: () => context.push('/secure-preview'),
                    ),
                    if (isAdmin && !kIsWeb) ...[
                      Divider(height: 1, color: scheme.outlineVariant),
                      TactileActionTile(
                        icon: Icons.pin_outlined,
                        title: 'Admin Quick PIN',
                        subtitle: 'Set or reset your device-local PIN for Admin soft-lock.',
                        onTap: () => _manageAdminPin(context, ref),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const _SettingsSectionTitle('Help and legal'),
              const SizedBox(height: AppSpacing.sm),
              const _LegalPagesSection(),
              const SizedBox(height: AppSpacing.md),
              RaisedPanel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    TactileActionTile(
                      icon: Icons.bug_report_outlined,
                      title: 'Report a bug',
                      subtitle: 'Tell us what is not working.',
                      onTap: () => context.push('/support/report/bug'),
                    ),
                    Divider(height: 1, color: scheme.outlineVariant),
                    TactileActionTile(
                      icon: Icons.gpp_bad_outlined,
                      title: 'Report fraud',
                      subtitle: 'Report suspicious accounts or phone numbers.',
                      onTap: () => context.push('/support/report/fraud'),
                    ),
                    Divider(height: 1, color: scheme.outlineVariant),
                    TactileActionTile(
                      icon: Icons.lightbulb_outline,
                      title: 'Request a feature',
                      subtitle: 'Suggest an improvement for Ispilo.',
                      onTap: () => context.push('/support/report/feature'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const _SettingsSectionTitle('App'),
              const SizedBox(height: AppSpacing.sm),
              const _AppVersionSection(),
              if (isAdmin) ...[
                const SizedBox(height: AppSpacing.md),
                RaisedPanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      TactileActionTile(
                        icon: Icons.admin_panel_settings_outlined,
                        title: 'IspiloTeam Admin Console',
                        subtitle: 'Users, verifications, disputes, flags, SMS & audit.',
                        onTap: () => context.push('/admin'),
                      ),
                      Divider(height: 1, color: scheme.outlineVariant),
                      TactileActionTile(
                        icon: Icons.upload_file_rounded,
                        title: 'App releases and content',
                        subtitle:
                            'Upload APKs to R2 and edit in-app legal pages.',
                        onTap: () => context.push('/admin/content'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              const _SettingsSectionTitle('Storage & account'),
              const SizedBox(height: AppSpacing.sm),
              RaisedPanel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    TactileActionTile(
                      icon: Icons.cleaning_services_outlined,
                      title: 'Clear cache',
                      subtitle:
                          'Remove temporary data and sign out of this phone.',
                      enabled: !_busy,
                      onTap: () => _clearCache(context, ref),
                    ),
                    Divider(height: 1, color: scheme.outlineVariant),
                    TactileActionTile(
                      icon: Icons.logout_rounded,
                      title: 'Log out',
                      subtitle: 'End your session on this phone.',
                      enabled: !_busy,
                      destructive: true,
                      onTap: () => _logout(context, ref),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandMark(size: 20),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      'Ispilo',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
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

  Future<void> _setAppLock(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    if (!value) {
      final ok = await AppLock().authenticate(
        reason: 'Disable Ispilo app lock',
      );
      if (!ok) return;
      await ref.read(appLockProvider.notifier).setEnabled(false);
      return;
    }

    final lock = AppLock();
    if (!await lock.isAvailable()) {
      if (!context.mounted) return;
      _message(context, 'Set a screen lock on this device first.');
      return;
    }

    final ok = await lock.authenticate(reason: 'Enable app lock for Ispilo');
    if (!context.mounted) return;
    if (!ok) {
      _message(context, 'App lock was not enabled.');
      return;
    }
    await ref.read(appLockProvider.notifier).setEnabled(true);
  }

  Future<void> _clearCache(BuildContext context, WidgetRef ref) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear cache?'),
        content: const Text(
          'Temporary images and cached data will be removed, and you will be signed out of this phone. You can sign in again or create an account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    setState(() => _busy = true);
    try {
      final preferences = ref.read(appPreferencesProvider).sharedPreferences;
      final cacheKeys = preferences
          .getKeys()
          .where((key) => key.startsWith('cache.'))
          .toList(growable: false);
      for (final key in cacheKeys) {
        await preferences.remove(key);
      }
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      await ref.read(authRepositoryProvider).signOut();
      try {
        await ref.read(appLockProvider.notifier).setEnabled(false);
      } catch (_) {}
      SessionRouteMemory.clear();
      ref.read(guestBrowseApprovedProvider.notifier).reset();
      ref.read(sessionRevisionProvider.notifier).changed();
      ref.invalidate(hasSessionProvider);
      await ref.read(hasSessionProvider.future);
      ref.invalidate(sessionRoleProvider);
      ref.invalidate(currentProfileProvider);
      ref.invalidate(safeDioProvider);
      if (!context.mounted) return;
      context.go('/register');
    } on Object {
      if (context.mounted) {
        _message(context, 'Could not clear the cache. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out of Ispilo?'),
        content: const Text(
          'Your saved login will be removed from this phone. Your account and service requests will not be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    setState(() => _busy = true);
    try {
      try {
        await PushNotificationService.unregisterOnLogout(
          ref.read(safeDioProvider),
        );
      } catch (_) {
        // Push token cleanup must never block signing out.
      }
      final auth = ref.read(authRepositoryProvider);
      await auth.signOut();
      final logoutResult = auth.lastLogoutResult;
      try {
        await ref.read(appLockProvider.notifier).setEnabled(false);
      } catch (_) {}
      SessionRouteMemory.clear();
      ref.read(guestBrowseApprovedProvider.notifier).reset();
      ref.read(sessionRevisionProvider.notifier).changed();
      ref.invalidate(hasSessionProvider);
      await ref.read(hasSessionProvider.future);
      ref.invalidate(sessionRoleProvider);
      ref.invalidate(currentProfileProvider);
      ref.invalidate(safeDioProvider);
      if (context.mounted) {
        context.go('/register');
        if (logoutResult != null && !logoutResult.remoteRevocationConfirmed) {
          _message(
            context,
            'Signed out on this device. Server revocation could not be confirmed; reconnect before signing in again.',
          );
        }
      }
    } on Object {
      if (context.mounted) {
        _message(context, 'Could not log out securely. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _manageAdminPin(BuildContext context, WidgetRef ref) async {
    final profile = ref.read(currentProfileProvider).asData?.value;
    final userId = profile?.userId ?? '';
    if (userId.isEmpty) return;
    final pinLock = AdminPinLock();
    final hasPin = await pinLock.hasPin(userId);
    if (!context.mounted) return;
    final pinCtrl = TextEditingController();
    final action = await showDialog<String>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text(hasPin ? 'Change or Reset Admin PIN' : 'Set Admin PIN'),
        content: TextField(
          controller: pinCtrl,
          obscureText: true,
          maxLength: 6,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'New 4–6 digit PIN',
            counterText: '',
          ),
        ),
        actions: [
          if (hasPin)
            TextButton(
              onPressed: () => Navigator.pop(dCtx, 'clear'),
              child: const Text('Remove PIN'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dCtx, 'cancel'),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, 'save'),
            child: const Text('Save PIN'),
          ),
        ],
      ),
    );
    if (action == 'clear') {
      await pinLock.clearPin(userId);
      if (context.mounted) _message(context, 'Admin PIN removed.');
    } else if (action == 'save') {
      final pin = pinCtrl.text.trim();
      if (pin.length < 4 || pin.length > 6 || int.tryParse(pin) == null) {
        if (context.mounted) {
          _message(context, 'Enter a valid 4 to 6 digit numeric PIN.');
        }
      } else {
        await pinLock.setPin(userId, pin);
        if (context.mounted) _message(context, 'Admin PIN saved.');
      }
    }
    pinCtrl.dispose();
  }
}

class _SettingsSectionTitle extends StatelessWidget {
  const _SettingsSectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Text(
        label,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _LegalPagesSection extends ConsumerWidget {
  const _LegalPagesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pages = ref.watch(contentPagesProvider);
    final scheme = Theme.of(context).colorScheme;
    return pages.when(
      loading: () => RaisedPanel(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var index = 0; index < 4; index++) ...[
              const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                child: Row(
                  children: [
                    SkeletonBox(width: 38, height: 38, radius: 11),
                    SizedBox(width: AppSpacing.md),
                    Expanded(child: SkeletonBox(height: 14)),
                  ],
                ),
              ),
              if (index != 3) Divider(height: 1, color: scheme.outlineVariant),
            ],
          ],
        ),
      ),
      error: (_, _) => RaisedPanel(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            TactileActionTile(
              icon: Icons.article_outlined,
              title: 'About us',
              subtitle: 'Who Ispilo is and why we built it.',
              onTap: () => context.push('/content/about-us'),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            TactileActionTile(
              icon: Icons.gavel_outlined,
              title: 'Terms & conditions',
              subtitle: 'The rules for using Ispilo.',
              onTap: () => context.push('/content/terms'),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            TactileActionTile(
              icon: Icons.lock_outline_rounded,
              title: 'Privacy and security',
              subtitle: 'How Ispilo protects your information.',
              onTap: () => context.push('/content/security'),
            ),
          ],
        ),
      ),
      data: (items) {
        final about = _find(items, 'about-us');
        final others = items
            .where((page) => page.slug != 'about-us')
            .toList(growable: false);
        return RaisedPanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              if (about != null)
                TactileActionTile(
                  icon: Icons.info_outline_rounded,
                  title: about.title,
                  subtitle: about.summary.isEmpty
                      ? 'Who Ispilo is and why we built it.'
                      : about.summary,
                  onTap: () => context.push(
                    '/content/${Uri.encodeComponent(about.slug)}',
                    extra: about.title,
                  ),
                ),
              if (about != null && others.isNotEmpty)
                Divider(height: 1, color: scheme.outlineVariant),
              for (var index = 0; index < others.length; index++) ...[
                TactileActionTile(
                  icon: _iconFor(others[index].category),
                  title: others[index].title,
                  subtitle: others[index].summary.isEmpty
                      ? _fallbackSummary(others[index])
                      : others[index].summary,
                  onTap: () => context.push(
                    '/content/${Uri.encodeComponent(others[index].slug)}',
                    extra: others[index].title,
                  ),
                ),
                if (index != others.length - 1)
                  Divider(height: 1, color: scheme.outlineVariant),
              ],
            ],
          ),
        );
      },
    );
  }

  ContentPage? _find(List<ContentPage> items, String slug) {
    for (final item in items) {
      if (item.slug == slug) return item;
    }
    return null;
  }

  String _fallbackSummary(ContentPage page) => switch (page.category) {
    'privacy' => 'How Ispilo handles your information.',
    'security' => 'Keeping your account and device safe.',
    'about' => 'About Ispilo.',
    'help' => 'Help and guidance.',
    _ => 'Ispilo policy and guidance.',
  };

  IconData _iconFor(String category) => switch (category) {
    'about' => Icons.info_outline_rounded,
    'privacy' => Icons.privacy_tip_outlined,
    'security' => Icons.shield_outlined,
    'help' => Icons.help_outline_rounded,
    _ => Icons.gavel_outlined,
  };
}

class _AppVersionSection extends ConsumerWidget {
  const _AppVersionSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final local = ref.watch(localAppVersionProvider);
    final status = ref.watch(appReleaseStatusProvider);
    final update = status.asData?.value;
    final available = update?.updateAvailable == true;
    final required = update?.updateRequired == true;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final versionSubtitle = local.when(
      loading: () => 'Checking installed version…',
      error: (_, _) => 'Version information unavailable',
      data: (version) =>
          '${version.label} · build ${version.versionCode}'
          '${version.platform == 'web' ? ' · Web' : ''}',
    );

    return Column(
      children: [
        if (available)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: RaisedPanel(
              color: scheme.surfaceContainerLow,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Icon(
                      required
                          ? Icons.priority_high_rounded
                          : Icons.system_update_alt_rounded,
                      size: 19,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          required
                              ? 'An update is required'
                              : 'A new Ispilo version is ready',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Version ${update?.release?.versionName ?? ''} is available. '
                          'Updating keeps your account and history on this device.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        FilledButton.tonal(
                          onPressed: () => context.push('/app-updates'),
                          child: const Text('View update'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        RaisedPanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              TactileActionTile(
                icon: Icons.phone_android_rounded,
                title: 'App version',
                subtitle: versionSubtitle,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (available) ...[
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(required ? 'Required' : 'Update'),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                    ],
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
                onTap: () => context.push('/app-updates'),
              ),
              Divider(height: 1, color: scheme.outlineVariant),
              TactileActionTile(
                icon: Icons.history_rounded,
                title: 'Version history',
                subtitle: 'Current and previous app releases.',
                onTap: () => context.push('/app-updates'),
              ),
            ],
          ),
        ),
        if (kDebugMode) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Debug build · update install checks still apply',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
