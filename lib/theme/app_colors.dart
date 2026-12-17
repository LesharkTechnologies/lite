import 'package:material_ui/material_ui.dart';

/// Color roles from `design/tokens.json`.
///
/// Widgets must read roles from `Theme.of(context).colorScheme` or
/// [AppStatusColors]. These values are only used to build the themes.
abstract final class AppColors {
  static const Color lightBackground = Color(0xFFF6F7F2);
  static const Color darkBackground = Color(0xFF0F1412);

  static final ColorScheme lightScheme =
      const ColorScheme(
        brightness: Brightness.light,
        primary: Color(0xFF4A7C0F),
        onPrimary: Color(0xFFFFFFFF),
        secondary: Color(0xFFF4B41A),
        onSecondary: Color(0xFF1F1B0A),
        error: Color(0xFFB3261E),
        onError: Color(0xFFFFFFFF),
        surface: Color(0xFFFCFEFA),
        onSurface: Color(0xFF14200F),
      ).copyWith(
        primaryContainer: const Color(0xFFE6F2D9),
        onPrimaryContainer: const Color(0xFF33540A),
        secondaryContainer: const Color(0xFFFFF3D1),
        onSecondaryContainer: const Color(0xFF6B4E00),
        tertiary: const Color(0xFF2F6F6B),
        onTertiary: const Color(0xFFFFFFFF),
        tertiaryContainer: const Color(0xFFD8EFEC),
        onTertiaryContainer: const Color(0xFF10403D),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: const Color(0xFFFBFDF9),
        surfaceContainer: const Color(0xFFF3F7EF),
        surfaceContainerHigh: const Color(0xFFEDF2E8),
        surfaceContainerHighest: const Color(0xFFEEF3E9),
        onSurfaceVariant: const Color(0xFF5C6B55),
        outline: const Color(0xFFC9D4C0),
        outlineVariant: const Color(0xFFDDE6D5),
        shadow: const Color(0xFF0B1408),
        scrim: const Color(0xFF0B1408),
        inverseSurface: const Color(0xFF1E2A1A),
        onInverseSurface: const Color(0xFFEAF1E4),
        inversePrimary: const Color(0xFF9ACD5A),
        errorContainer: const Color(0xFFFCE4E2),
        onErrorContainer: const Color(0xFF5F1712),
      );

  static final ColorScheme darkScheme =
      const ColorScheme(
        brightness: Brightness.dark,
        primary: Color(0xFF9ACD5A),
        onPrimary: Color(0xFF0B1408),
        secondary: Color(0xFFD9B85C),
        onSecondary: Color(0xFF241D07),
        error: Color(0xFFF2857C),
        onError: Color(0xFF2A0603),
        surface: Color(0xFF171D1A),
        onSurface: Color(0xFFF1F5F2),
      ).copyWith(
        primaryContainer: const Color(0xFF22360F),
        onPrimaryContainer: const Color(0xFFE6F4D7),
        secondaryContainer: const Color(0xFF3A2F10),
        onSecondaryContainer: const Color(0xFFF3DCA0),
        tertiary: const Color(0xFF7CC7C0),
        onTertiary: const Color(0xFF06201E),
        tertiaryContainer: const Color(0xFF17332F),
        onTertiaryContainer: const Color(0xFFBDE9E4),
        surfaceContainerLowest: const Color(0xFF0F1412),
        surfaceContainerLow: const Color(0xFF141A17),
        surfaceContainer: const Color(0xFF19201D),
        surfaceContainerHigh: const Color(0xFF202824),
        surfaceContainerHighest: const Color(0xFF26302B),
        onSurfaceVariant: const Color(0xFFA7B5AC),
        outline: const Color(0xFF3B4640),
        outlineVariant: const Color(0xFF2B342F),
        shadow: const Color(0xFF000000),
        scrim: const Color(0xFF000000),
        inverseSurface: const Color(0xFFEAF1E4),
        onInverseSurface: const Color(0xFF14200F),
        inversePrimary: const Color(0xFF4A7C0F),
        errorContainer: const Color(0xFF3D1512),
        onErrorContainer: const Color(0xFFF8C9C4),
      );
}
