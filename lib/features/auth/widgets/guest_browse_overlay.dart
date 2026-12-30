import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/guest_browse_policy.dart';
import '../../../core/config/api_config.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../theme/app_tokens.dart';
import '../../../widgets/brand_mark.dart';
import '../providers.dart';

/// Result of the in-app guest browsing overlay.
enum GuestBrowseChoice { continueInApp, openInBrowser, signIn, createAccount }

/// Shows ISPilo's own guest-browsing overlay on native apps. On the web this
/// returns `null` because browsing continues directly in the current tab.
Future<GuestBrowseChoice?> showGuestBrowseOverlay(
  BuildContext context, {
  String? reason,
}) {
  if (kIsWeb) return Future<GuestBrowseChoice?>.value(null);
  return showGeneralDialog<GuestBrowseChoice>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Browse as guest',
    barrierColor: Colors.black.withValues(alpha: 0.58),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, animation, secondaryAnimation) =>
        _GuestBrowseOverlay(reason: reason),
    transitionBuilder: _overlayTransition,
  );
}

/// Shows our own in-app prompt when a guest taps a write action. Returns the
/// chosen path, or `null` when they keep browsing without an account.
Future<GuestBrowseChoice?> showSignInRequiredOverlay(
  BuildContext context, {
  String? reason,
}) {
  if (kIsWeb) return Future<GuestBrowseChoice?>.value(null);
  return showGeneralDialog<GuestBrowseChoice>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Sign in required',
    barrierColor: Colors.black.withValues(alpha: 0.58),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, animation, secondaryAnimation) =>
        _SignInRequiredOverlay(reason: reason),
    transitionBuilder: _overlayTransition,
  );
}

Widget _overlayTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  final curved = CurvedAnimation(
    parent: animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  return FadeTransition(
    opacity: curved,
    child: SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 0.06),
        end: Offset.zero,
      ).animate(curved),
      child: child,
    ),
  );
}

/// Gates a write action behind a real phone-verified account.
///
/// - Web/browser: opens the sign-in page with `next` preserved.
/// - Native app: shows our own sign-in overlay with Sign in, Create account,
///   and Keep browsing choices, preserving the exact item for the return trip.
///
/// Returns `true` only when the caller was already signed in.
Future<bool> requireSignedIn(
  BuildContext context,
  WidgetRef ref, {
  String? next,
  String? reason,
}) async {
  final signedIn = await ref.read(hasSessionProvider.future);
  if (signedIn) return true;
  if (!context.mounted) return false;

  final safeNext = safePostAuthDestination(next);
  final query = safeNext == null
      ? ''
      : '?next=${Uri.encodeQueryComponent(safeNext)}';

  if (kIsWeb) {
    ref.read(authContinuationProvider.notifier).rememberAfterSignIn(safeNext);
    context.push('/sign-in$query');
    return false;
  }

  final choice = await showSignInRequiredOverlay(context, reason: reason);
  if (!context.mounted || choice == null) return false;
  ref.read(authContinuationProvider.notifier).rememberAfterSignIn(safeNext);
  if (choice == GuestBrowseChoice.signIn) {
    context.push('/sign-in$query');
  } else if (choice == GuestBrowseChoice.createAccount) {
    context.push('/register$query');
  }
  return false;
}

/// Handles the "Keep browsing as guest" action on both web and native.
///
/// - Browser/web: continues directly to the safe public destination in the
///   current tab (no app switch).
/// - Native app: shows our own branded overlay with an in-app continue action,
///   an option to open the public site in the phone browser, and sign-in /
///   account-creation shortcuts.
Future<void> continueBrowsingAsGuest(
  BuildContext context,
  WidgetRef ref, {
  String? next,
  bool alreadyOnSignIn = false,
  String? reason,
}) async {
  final destination = safeGuestBrowseDestination(next) ?? '/';
  if (kIsWeb) {
    ref.read(authContinuationProvider.notifier).clear();
    ref.read(guestBrowseApprovedProvider.notifier).approve();
    if (context.mounted) context.go(destination);
    return;
  }

  final choice = await showGuestBrowseOverlay(context, reason: reason);
  if (!context.mounted || choice == null) return;

  switch (choice) {
    case GuestBrowseChoice.continueInApp:
      ref.read(authContinuationProvider.notifier).clear();
      ref.read(guestBrowseApprovedProvider.notifier).approve();
      context.go(destination);
    case GuestBrowseChoice.openInBrowser:
      await _openGuestSiteInBrowser(context, destination);
    case GuestBrowseChoice.signIn:
      if (!alreadyOnSignIn) context.push('/sign-in');
    case GuestBrowseChoice.createAccount:
      context.push('/register');
  }
}

Uri guestBrowserUri(String destination) {
  final base = Uri.parse(ApiConfig.publicBaseUrl);
  final dest = Uri.tryParse(destination);
  final destPath = dest == null || dest.path.isEmpty ? '/' : dest.path;
  final basePath = base.path.endsWith('/')
      ? base.path.substring(0, base.path.length - 1)
      : base.path;
  final path = destPath == '/'
      ? (base.path.isEmpty ? '/' : base.path)
      : '$basePath${destPath.startsWith('/') ? destPath : '/$destPath'}';
  return Uri(
    scheme: base.scheme,
    host: base.host,
    port: base.hasPort ? base.port : null,
    path: path,
    query: dest != null && dest.hasQuery ? dest.query : null,
  );
}

Future<void> _openGuestSiteInBrowser(
  BuildContext context,
  String destination,
) async {
  final uri = guestBrowserUri(destination);
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Could not open a browser. Visit ${uri.host} to keep browsing.',
        ),
      ),
    );
  }
}

class _GuestBrowseOverlay extends ConsumerWidget {
  const _GuestBrowseOverlay({this.reason});

  final String? reason;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = ref.strings;
    final width = MediaQuery.sizeOf(context).width;
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    final browserLabel = isAndroid ? 'Open in Chrome' : 'Open in browser';
    final description = reason?.trim().isNotEmpty == true
        ? reason!.trim()
        : (strings.isSw
              ? 'Gundua watoa huduma, mafundi, bidhaa za Mall, ISPilo Social na Stack bila akaunti. Ingia tu ukitaka kuchapisha, kutuma ujumbe, kuomba huduma, kuhifadhi, au kulipa.'
              : 'Browse providers, technicians, Mall products, shops, ISPilo Social, and Stack read-only without an account. Sign in only when you want to post, chat, save, follow, or pay.');

    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.md,
            width >= 700 ? AppSpacing.xl : AppSpacing.md,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Material(
              color: scheme.surface,
              elevation: 18,
              shadowColor: scheme.shadow.withValues(alpha: 0.24),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
                side: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.75),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.md,
                  AppSpacing.xl,
                  AppSpacing.xl,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer.withValues(
                              alpha: 0.75,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.explore_outlined,
                                size: 15,
                                color: scheme.onPrimaryContainer,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                strings.isSw
                                    ? '${strings.keepBrowsingGuest} · Mgeni'
                                    : 'Guest browsing',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: scheme.onPrimaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: MaterialLocalizations.of(context)
                              .closeButtonTooltip,
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const BrandMark(size: 46),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                strings.isSw
                                    ? 'Endelea kama mgeni'
                                    : 'Browse as a guest',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                description,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      children: [
                        _GuestPerk(
                          icon: Icons.public_rounded,
                          label: 'Public pages',
                        ),
                        const SizedBox(width: 8),
                        _GuestPerk(
                          icon: Icons.visibility_outlined,
                          label: 'Read-only',
                        ),
                        const SizedBox(width: 8),
                        _GuestPerk(
                          icon: Icons.verified_user_outlined,
                          label: 'Sign in to act',
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    FilledButton.icon(
                      onPressed: () =>
                          Navigator.of(context)
                              .pop(GuestBrowseChoice.continueInApp),
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: const Text('Continue in app'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.of(context)
                              .pop(GuestBrowseChoice.openInBrowser),
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: Text(browserLabel),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 2,
                      children: [
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () =>
                              Navigator.of(context)
                                  .pop(GuestBrowseChoice.signIn),
                          child: const Text('Sign in'),
                        ),
                        Text('·', style: TextStyle(color: scheme.outline)),
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () =>
                              Navigator.of(context)
                                  .pop(GuestBrowseChoice.createAccount),
                          child: Text(strings.createAccount),
                        ),
                      ],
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

class _SignInRequiredOverlay extends ConsumerWidget {
  const _SignInRequiredOverlay({this.reason});

  final String? reason;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = ref.strings;
    final width = MediaQuery.sizeOf(context).width;
    final description = reason?.trim().isNotEmpty == true
        ? reason!.trim()
        : (strings.isSw
              ? 'Ingia kwa akaunti halisi ya ISPilo ili kuchapisha, kupenda, kutoa maoni, kuhifadhi, au kutuma ujumbe. Unaweza kuendelea kusoma bila akaunti.'
              : 'Use your phone-verified ISPilo account to post, like, comment, save, chat, or request. You can keep reading without an account.');

    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.md,
            width >= 700 ? AppSpacing.xl : AppSpacing.md,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Material(
              color: scheme.surface,
              elevation: 18,
              shadowColor: scheme.shadow.withValues(alpha: 0.24),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
                side: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.75),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.md,
                  AppSpacing.xl,
                  AppSpacing.xl,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer.withValues(
                              alpha: 0.78,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_outline_rounded,
                                size: 14,
                                color: scheme.onSecondaryContainer,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                strings.isSw
                                    ? 'Akaunti inahitajika'
                                    : 'Account required',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: scheme.onSecondaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: MaterialLocalizations.of(context)
                              .closeButtonTooltip,
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const BrandMark(size: 46),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                strings.isSw
                                    ? 'Ingia ili kuendelea'
                                    : 'Sign in to continue',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                description,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      children: const [
                        _GuestPerk(
                          icon: Icons.verified_user_outlined,
                          label: 'Phone verified',
                        ),
                        SizedBox(width: 8),
                        _GuestPerk(
                          icon: Icons.undo_rounded,
                          label: 'Back to this page',
                        ),
                        SizedBox(width: 8),
                        _GuestPerk(
                          icon: Icons.visibility_outlined,
                          label: 'Read-only for now',
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    FilledButton.icon(
                      onPressed: () =>
                          Navigator.of(context).pop(GuestBrowseChoice.signIn),
                      icon: const Icon(Icons.login_rounded),
                      label: Text(strings.signIn),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.of(context)
                              .pop(GuestBrowseChoice.createAccount),
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: Text(strings.createAccount),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        strings.isSw ? 'Endelea kama mgeni' : 'Keep browsing',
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

class _GuestPerk extends StatelessWidget {
  const _GuestPerk({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.65),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: scheme.primary),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
