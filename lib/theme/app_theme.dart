import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_status_colors.dart';

abstract final class AppTheme {
  static ThemeData get light => _build(
    scheme: AppColors.lightScheme,
    background: AppColors.lightBackground,
    status: AppStatusColors.light,
    brightness: Brightness.light,
  );

  static ThemeData get dark => _build(
    scheme: AppColors.darkScheme,
    background: AppColors.darkBackground,
    status: AppStatusColors.dark,
    brightness: Brightness.dark,
  );

  static ThemeData _build({
    required ColorScheme scheme,
    required Color background,
    required AppStatusColors status,
    required Brightness brightness,
  }) {
    final base = ThemeData(
      brightness: brightness,
      useMaterial3: true,
      fontFamily: 'PlusJakartaSans',
    );
    final isDark = brightness == Brightness.dark;
    final textColor = isDark ? const Color(0xFFF1F5F2) : scheme.onSurface;
    final mutedTextColor = isDark
        ? const Color(0xFFA7B5AC)
        : scheme.onSurfaceVariant;

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      iconTheme: IconThemeData(color: textColor),
      textTheme: _textTheme(base.textTheme).apply(
        fontFamily: 'PlusJakartaSans',
        bodyColor: textColor,
        displayColor: textColor,
      ),
      primaryTextTheme: base.primaryTextTheme.apply(
        fontFamily: 'PlusJakartaSans',
        bodyColor: scheme.onPrimary,
        displayColor: scheme.onPrimary,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.35),
        selectionHandleColor: scheme.primary,
      ),
      extensions: <ThemeExtension<dynamic>>[status],
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: textColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.primary,
        unselectedLabelColor: isDark ? mutedTextColor : scheme.onSurfaceVariant,
        indicatorColor: scheme.primary,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: isDark ? 0.85 : 0.9),
            width: 1.1,
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        textColor: textColor,
        iconColor: isDark ? scheme.primary : scheme.onSurfaceVariant,
        titleTextStyle: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
        subtitleTextStyle: TextStyle(
          color: mutedTextColor,
          fontSize: 13,
        ),
        leadingAndTrailingTextStyle: TextStyle(color: textColor),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: textColor,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(color: textColor, fontSize: 14),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        labelStyle: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: TextStyle(color: textColor),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        actionTextColor: scheme.inversePrimary,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        textStyle: TextStyle(color: textColor),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        hintStyle: TextStyle(color: mutedTextColor),
        labelStyle: TextStyle(color: mutedTextColor),
        floatingLabelStyle: TextStyle(color: scheme.primary),
        prefixStyle: TextStyle(color: textColor),
        suffixStyle: TextStyle(color: textColor),
        helperStyle: TextStyle(color: mutedTextColor),
        counterStyle: TextStyle(color: mutedTextColor),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 20,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: .65),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: scheme.error),
        ),
        prefixIconColor: scheme.primary,
        suffixIconColor: scheme.primary,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          elevation: 3,
          shadowColor: scheme.primary.withValues(alpha: .25),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }

  static TextTheme _textTheme(TextTheme base) {
    TextStyle style(
      double size,
      double lineHeight,
      FontWeight weight, {
      double letterSpacing = 0,
    }) {
      return TextStyle(
        fontSize: size,
        height: lineHeight / size,
        fontWeight: weight,
        letterSpacing: letterSpacing,
      );
    }

    return base.copyWith(
      displayLarge: style(32, 40, FontWeight.w800, letterSpacing: -0.5),
      displayMedium: style(28, 36, FontWeight.w800, letterSpacing: -0.4),
      headlineLarge: style(24, 32, FontWeight.w700, letterSpacing: -0.3),
      headlineMedium: style(22, 30, FontWeight.w700, letterSpacing: -0.2),
      headlineSmall: style(20, 28, FontWeight.w700, letterSpacing: -0.2),
      titleLarge: style(18, 26, FontWeight.w600),
      titleMedium: style(16, 24, FontWeight.w600),
      titleSmall: style(15, 22, FontWeight.w600),
      bodyLarge: style(16, 24, FontWeight.w400),
      bodyMedium: style(14, 22, FontWeight.w400),
      bodySmall: style(13, 20, FontWeight.w400),
      labelLarge: style(14, 20, FontWeight.w600, letterSpacing: 0.1),
      labelMedium: style(12, 16, FontWeight.w600, letterSpacing: 0.2),
      labelSmall: style(12, 16, FontWeight.w500, letterSpacing: 0.2),
    );
  }
}
