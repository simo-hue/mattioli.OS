import 'package:flutter/material.dart';
import 'theme.dart';

class _Colors {
  // --- DARK MODE (Original) ---
  static const Color background = Color(0xFF050608);
  static const Color card = Color(0xFF090A0F);
  static const Color cardElevated = Color(0xFF0D0E14);
  static const Color border = Color(0xFF272730);
  static const Color borderSubtle = Color(0x0DFFFFFF);
  static const Color borderHover = Color(0x1AFFFFFF);
  static const Color borderActive = Color(0x33FFFFFF);
  static const Color foreground = Color(0xFFFAFAFA);
  static const Color mutedForeground = Color(0xFFA1A1AA);
  static const Color muted = Color(0xFF272730);
  static const Color primary = Color(0xFFFAFAFA);
  static const Color success = Color(0xFF26C252);
  static const Color destructive = Color(0xFFEF4444);
  static const Color primaryTint = Color(0x33FAFAFA);

  // --- LIGHT MODE ---
  static const Color lightBackground = Color(0xFFF9FAFB); // Slate 50
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightCardElevated = Color(0xFFF3F4F6); // Gray 100
  static const Color lightBorder = Color(0xFFE5E7EB); // Gray 200
  static const Color lightBorderSubtle = Color(0x0F000000); // black/6
  static const Color lightBorderHover = Color(0x1A000000); // black/10
  static const Color lightBorderActive = Color(0x33000000); // black/20
  static const Color lightForeground = Color(0xFF0F172A); // Slate 900
  static const Color lightMutedForeground = Color(0xFF64748B); // Slate 500
  static const Color lightMuted = Color(0xFFF1F5F9); // Slate 100
  static const Color lightPrimary = Color(0xFF0F172A);
  static const Color lightPrimaryTint = Color(0x1A0F172A);
}

class ClassicTheme {
  static const AppColorsExtension darkColors = AppColorsExtension(
    isClassic: true,
    background: _Colors.background,
    card: _Colors.card,
    cardElevated: _Colors.cardElevated,
    border: _Colors.border,
    borderSubtle: _Colors.borderSubtle,
    borderHover: _Colors.borderHover,
    borderActive: _Colors.borderActive,
    foreground: _Colors.foreground,
    mutedForeground: _Colors.mutedForeground,
    muted: _Colors.muted,
    primary: _Colors.primary,
    success: _Colors.success,
    destructive: _Colors.destructive,
    primaryTint: _Colors.primaryTint,
  );

  static const AppColorsExtension lightColors = AppColorsExtension(
    isClassic: true,
    background: _Colors.lightBackground,
    card: _Colors.lightCard,
    cardElevated: _Colors.lightCardElevated,
    border: _Colors.lightBorder,
    borderSubtle: _Colors.lightBorderSubtle,
    borderHover: _Colors.lightBorderHover,
    borderActive: _Colors.lightBorderActive,
    foreground: _Colors.lightForeground,
    mutedForeground: _Colors.lightMutedForeground,
    muted: _Colors.lightMuted,
    primary: _Colors.lightPrimary,
    success: _Colors.success,
    destructive: _Colors.destructive,
    primaryTint: _Colors.lightPrimaryTint,
  );

  static ThemeData lightTheme(Color? accentColor) {
    final Color primaryColor = accentColor ?? _Colors.lightPrimary;
    // Inter is bundled (see pubspec `fonts:`), so this is a plain family
    // application — no package, no download. See core/fonts.dart.
    final baseTextTheme = ThemeData.light().textTheme.apply(
      fontFamily: 'Inter',
    );

    return ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: _Colors.lightBackground,
      primaryColor: primaryColor,
      extensions: [lightColors],
      fontFamily: 'Inter',
      colorScheme: ColorScheme.light(
        onPrimary: foregroundOn(primaryColor),
        primary: primaryColor,
        secondary: primaryColor,
        surface: _Colors.lightCard,
        onSurface: _Colors.lightForeground,
        error: _Colors.destructive,
        outline: _Colors.lightBorder,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: _Colors.lightBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: _Colors.lightForeground),
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          color: _Colors.lightForeground,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.5,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return _Colors.success;
          return _Colors.lightMutedForeground;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return _Colors.success.withValues(alpha: 0.5);
          }
          return _Colors.lightBorder;
        }),
      ),
      cardTheme: CardThemeData(
        color: _Colors.lightCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: _Colors.lightBorder, width: 1),
        ),
      ),
      dividerColor: _Colors.lightBorder,
      textTheme: baseTextTheme.copyWith(
        displayLarge: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.lightForeground,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.0,
        ),
        headlineLarge: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.lightForeground,
          fontWeight: FontWeight.w700,
          fontSize: 28,
          letterSpacing: -0.5,
        ),
        headlineMedium: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.lightForeground,
          fontWeight: FontWeight.w600,
          fontSize: 22,
          letterSpacing: -0.3,
        ),
        titleLarge: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.lightForeground,
          fontWeight: FontWeight.w600,
          fontSize: 18,
          letterSpacing: -0.2,
        ),
        titleMedium: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.lightForeground,
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
        bodyLarge: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.lightForeground,
          fontSize: 15,
        ),
        bodyMedium: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.lightMutedForeground,
          fontSize: 13,
        ),
        bodySmall: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.lightMutedForeground,
          fontSize: 11,
        ),
        labelSmall: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.lightMutedForeground,
          fontSize: 10,
          letterSpacing: 0.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  static ThemeData darkTheme(Color? accentColor) {
    final Color primaryColor = accentColor ?? _Colors.primary;
    // Inter is bundled (see pubspec `fonts:`), so this is a plain family
    // application — no package, no download. See core/fonts.dart.
    final baseTextTheme = ThemeData.dark().textTheme.apply(fontFamily: 'Inter');

    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: _Colors.background,
      primaryColor: primaryColor,
      extensions: [darkColors],
      fontFamily: 'Inter',
      colorScheme: ColorScheme.dark(
        onPrimary: foregroundOn(primaryColor),
        primary: primaryColor,
        secondary: primaryColor,
        surface: _Colors.card,
        onSurface: _Colors.foreground,
        error: _Colors.destructive,
        outline: _Colors.border,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: _Colors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: _Colors.foreground),
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          color: _Colors.foreground,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.5,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return _Colors.success;
          return _Colors.mutedForeground;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return _Colors.success.withValues(alpha: 0.5);
          }
          return _Colors.border;
        }),
      ),
      cardTheme: CardThemeData(
        color: _Colors.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: _Colors.border, width: 1),
        ),
      ),
      dividerColor: _Colors.border,
      textTheme: baseTextTheme.copyWith(
        displayLarge: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.foreground,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.0,
        ),
        headlineLarge: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.foreground,
          fontWeight: FontWeight.w700,
          fontSize: 28,
          letterSpacing: -0.5,
        ),
        headlineMedium: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.foreground,
          fontWeight: FontWeight.w600,
          fontSize: 22,
          letterSpacing: -0.3,
        ),
        titleLarge: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.foreground,
          fontWeight: FontWeight.w600,
          fontSize: 18,
          letterSpacing: -0.2,
        ),
        titleMedium: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.foreground,
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
        bodyLarge: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.foreground,
          fontSize: 15,
        ),
        bodyMedium: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.mutedForeground,
          fontSize: 13,
        ),
        bodySmall: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.mutedForeground,
          fontSize: 11,
        ),
        labelSmall: const TextStyle(
          fontFamily: 'Inter',
          color: _Colors.mutedForeground,
          fontSize: 10,
          letterSpacing: 0.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
