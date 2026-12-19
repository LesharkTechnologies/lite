import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../widgets/brand_mark.dart';
import '../../../widgets/theme_mode_toggle_button.dart';

/// Shared responsive split-screen shell inspired by the clean TalkSasa login
/// layout while preserving ISPilo's own color scheme and brand identity.
///
/// - **Desktop / Wide (`>= 900px`)**: full-bleed dark brand hero panel on the
///   left + light canvas with a centered, top-accented form card on the right.
/// - **Mobile / App (`< 900px`)**: compact brand header + the same clean
///   top-accented card, maintaining exact visual consistency across views.
class AuthSplitShell extends StatelessWidget {
  const AuthSplitShell({
    super.key,
    required this.cardTitle,
    required this.child,
    this.cardSubtitle,
    this.footer,
    this.cardMaxWidth = 430,
    this.showHeroTitle = 'ISPILO',
    this.showBackButton = false,
    this.onBack,
  });

  final String cardTitle;
  final String? cardSubtitle;
  final Widget child;
  final Widget? footer;
  final double cardMaxWidth;
  final String showHeroTitle;
  final bool showBackButton;
  final VoidCallback? onBack;

  static const double splitBreakpoint = 900;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= splitBreakpoint;
    final rightBg = isDark
        ? scheme.surfaceContainerLowest
        : const Color(0xFFF6F8FA);

    final gradientStart = scheme.primary;
    final gradientEnd =
        Color.lerp(scheme.primary, scheme.tertiary, 0.55) ?? scheme.primary;

    final card = _AuthFormCard(
      title: cardTitle,
      subtitle: cardSubtitle,
      maxWidth: cardMaxWidth,
      accentStart: gradientStart,
      accentEnd: gradientEnd,
      footer: footer,
      child: child,
    );

    if (isWide) {
      return Scaffold(
        backgroundColor: rightBg,
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 12,
              child: _DarkBrandHeroPanel(
                title: showHeroTitle,
                showGlassBars: width >= 1120,
              ),
            ),
            Expanded(
              flex: 10,
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 20, 0),
                      child: Row(
                        children: [
                          if (showBackButton && onBack != null)
                            IconButton(
                              tooltip: 'Back',
                              onPressed: onBack,
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                          const Spacer(),
                          const LanguageToggleButton(),
                          const SizedBox(width: 6),
                          const ThemeModeToggleButton(),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 28,
                            vertical: 20,
                          ),
                          child: card,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Mobile / App view
    return Scaffold(
      backgroundColor: rightBg,
      body: SafeArea(
        child: Column(
          children: [
            // Compact brand header bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  if (showBackButton && onBack != null) ...[
                    IconButton(
                      tooltip: 'Back',
                      onPressed: onBack,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 4),
                  ],
                  const BrandMark(size: 32),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ISPilo',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  const LanguageToggleButton(),
                  const SizedBox(width: 4),
                  const ThemeModeToggleButton(),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: card,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthFormCard extends StatelessWidget {
  const _AuthFormCard({
    required this.title,
    required this.child,
    required this.maxWidth,
    required this.accentStart,
    required this.accentEnd,
    this.subtitle,
    this.footer,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? footer;
  final double maxWidth;
  final Color accentStart;
  final Color accentEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark ? scheme.surfaceContainerLow : Colors.white;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark
                ? scheme.outlineVariant.withValues(alpha: 0.35)
                : const Color(0xFFE6EAF0),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.06),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Thin top gradient accent bar (matching reference screenshot)
            Container(
              height: 4,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [accentStart, accentEnd],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 26, 26, 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  child,
                  if (footer != null) ...[
                    const SizedBox(height: 18),
                    footer!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DarkBrandHeroPanel extends StatelessWidget {
  const _DarkBrandHeroPanel({
    required this.title,
    required this.showGlassBars,
  });

  final String title;
  final bool showGlassBars;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final primaryGlow = scheme.primary;
    final secondaryGlow =
        Color.lerp(scheme.primary, scheme.tertiary, 0.5) ?? scheme.tertiary;

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Deep dark brand background base (preserves ISPilo color identity)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(const Color(0xFF0A1412), primaryGlow, 0.14)!,
                  const Color(0xFF070F0E),
                  Color.lerp(const Color(0xFF081414), secondaryGlow, 0.18)!,
                ],
              ),
            ),
          ),
          // Soft top-center ambient glow
          Positioned(
            top: -120,
            left: -40,
            child: IgnorePointer(
              child: Container(
                width: 440,
                height: 440,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      primaryGlow.withValues(alpha: 0.24),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Soft bottom-right ambient glow
          Positioned(
            bottom: -140,
            right: -60,
            child: IgnorePointer(
              child: Container(
                width: 420,
                height: 420,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      secondaryGlow.withValues(alpha: 0.22),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Foreground content
          SafeArea(
            right: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 44, vertical: 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top-left brand mark + wordmark
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const BrandMark(size: 40),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ISPILO',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.6,
                            ),
                          ),
                          Text(
                            'CONNECT · TRADE · INSTALL',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.55),
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 2.0,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const Spacer(),
                  // Middle row: Features on left, subtle glass status bars on right
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 6,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 28),
                            _HeroFeatureRow(
                              icon: Icons.bolt_rounded,
                              title: 'Instant connection',
                              subtitle:
                                  'Reach verified ISPs & technicians in minutes',
                              accent: primaryGlow,
                            ),
                            const SizedBox(height: 18),
                            _HeroFeatureRow(
                              icon: Icons.show_chart_rounded,
                              title: 'Live marketplace',
                              subtitle:
                                  'Browse Mall gear, quotes, and real-time prices',
                              accent: secondaryGlow,
                            ),
                            const SizedBox(height: 18),
                            _HeroFeatureRow(
                              icon: Icons.shield_outlined,
                              title: 'Secure by design',
                              subtitle:
                                  'Role-based access for customers, techs, and ISPs',
                              accent: primaryGlow,
                            ),
                          ],
                        ),
                      ),
                      if (showGlassBars) ...[
                        const SizedBox(width: 28),
                        Expanded(
                          flex: 4,
                          child: _DecorativeStatusBars(
                            primaryColor: primaryGlow,
                            secondaryColor: secondaryGlow,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const Spacer(),
                  // Bottom copyright
                  Text(
                    '© 2026 ISPilo',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.48),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroFeatureRow extends StatelessWidget {
  const _HeroFeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.14),
            ),
          ),
          child: Icon(icon, color: Colors.white.withValues(alpha: 0.88), size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.62),
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DecorativeStatusBars extends StatelessWidget {
  const _DecorativeStatusBars({
    required this.primaryColor,
    required this.secondaryColor,
  });

  final Color primaryColor;
  final Color secondaryColor;

  @override
  Widget build(BuildContext context) {
    Widget bar({
      required Color dotColor,
      required double leftInset,
      required double widthFactor,
    }) {
      return Padding(
        padding: EdgeInsets.only(left: leftInset, bottom: 14),
        child: FractionallySizedBox(
          widthFactor: widthFactor,
          alignment: Alignment.centerLeft,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.10),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: dotColor.withValues(alpha: 0.7),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        bar(dotColor: secondaryColor, leftInset: 0, widthFactor: 0.96),
        bar(dotColor: primaryColor, leftInset: 24, widthFactor: 0.88),
        bar(dotColor: secondaryColor, leftInset: 8, widthFactor: 0.92),
        bar(dotColor: const Color(0xFF25D366), leftInset: 16, widthFactor: 0.78),
      ],
    );
  }
}

/// Label row placed directly above each input field (matching TalkSasa form style).
class AuthFieldLabel extends StatelessWidget {
  const AuthFieldLabel({
    super.key,
    required this.label,
    this.trailing,
  });

  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: scheme.onSurface,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Clean outlined input decoration matching the reference card inputs while
/// honoring ISPilo's theme colors.
InputDecoration authInputDecoration(
  BuildContext context, {
  required String hintText,
  IconData? prefixIcon,
  String? prefixText,
  Widget? suffixIcon,
}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final borderColor = isDark
      ? scheme.outlineVariant.withValues(alpha: 0.6)
      : const Color(0xFFD9E0E8);

  return InputDecoration(
    hintText: hintText,
    hintStyle: TextStyle(
      color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
      fontSize: 14,
    ),
    filled: true,
    fillColor: isDark ? scheme.surfaceContainerHighest.withValues(alpha: 0.35) : Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    prefixText: prefixText,
    prefixIcon: prefixIcon == null
        ? null
        : Icon(prefixIcon, size: 19, color: scheme.onSurfaceVariant),
    suffixIcon: suffixIcon,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: borderColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: borderColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: scheme.primary, width: 1.6),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: scheme.error),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: scheme.error, width: 1.6),
    ),
  );
}

/// Full-width ISPilo-colored gradient submit button matching the reference card.
class AuthGradientButton extends StatelessWidget {
  const AuthGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loadingLabel = 'Please wait...',
    this.isLoading = false,
    this.disabled = false,
    this.trailingIcon = Icons.arrow_forward_rounded,
    this.height = 48,
  });

  final String label;
  final String loadingLabel;
  final bool isLoading;
  final bool disabled;
  final IconData? trailingIcon;
  final double height;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final interactive = !disabled && !isLoading && onPressed != null;
    final start = scheme.primary;
    final end =
        Color.lerp(scheme.primary, scheme.tertiary, 0.45) ?? scheme.primary;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: disabled ? 0.55 : (isLoading ? 0.85 : 1.0),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          gradient: LinearGradient(
            colors: [start, end],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          boxShadow: interactive
              ? [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.25),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: interactive ? onPressed : null,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: isLoading
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.onPrimary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              loadingLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: scheme.onPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: scheme.onPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (trailingIcon != null) ...[
                            const SizedBox(width: 8),
                            Icon(trailingIcon, color: scheme.onPrimary, size: 18),
                          ],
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
