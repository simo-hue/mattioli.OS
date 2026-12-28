import 'package:flutter/material.dart';

/// Black and white have equal contrast at sqrt(0.05 * 1.05) - 0.05.
/// Use the higher contrast foreground for an opaque fill.
Color foregroundOn(Color fill) =>
    fill.computeLuminance() > 0.17912878475 ? Colors.black : Colors.white;

class AppColors {
  // --- DARK MODE ---
  static const Color background = Color(0xFF090B11);
  static const Color card = Color(0xFF161922);
  static const Color cardElevated = Color(0xFF212632);
  static const Color border = Color(0xFF303644);
  static const Color borderSubtle = Color(0x0DFFFFFF);
  static const Color borderHover = Color(0x1AFFFFFF);
  static const Color borderActive = Color(0x33FFFFFF);
  static const Color foreground = Color(0xFFF5F7FF);
  static const Color mutedForeground = Color(0xFFA6ADBF);
  static const Color muted = Color(0xFF303644);
  static const Color primary = Color(0xFFF5F7FF);
  static const Color success = Color(0xFF51DBAC);
  static const Color destructive = Color(0xFFFF6579);
  static const Color primaryTint = Color(0x33FAFAFA);

  // --- LIGHT MODE ---
  static const Color lightBackground = Color(0xFFF3F5FA);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightCardElevated = Color(0xFFE8ECF5);
  static const Color lightBorder = Color(0xFFDCE1EC);
  static const Color lightBorderSubtle = Color(0x0F000000); // black/6
  static const Color lightBorderHover = Color(0x1A000000); // black/10
  static const Color lightBorderActive = Color(0x33000000); // black/20
  static const Color lightForeground = Color(0xFF161922);
  static const Color lightMutedForeground = Color(0xFF60697D);
  static const Color lightMuted = Color(0xFFE5EAF3);
  static const Color lightPrimary = Color(0xFF161922);
  static const Color lightPrimaryTint = Color(0x1A151515);
}

/// Custom Theme Extension for professional color management
class AppColorsExtension extends ThemeExtension<AppColorsExtension> {
  final bool isClassic;
  final Color background;
  final Color card;
  final Color cardElevated;
  final Color border;
  final Color borderSubtle;
  final Color borderHover;
  final Color borderActive;
  final Color foreground;
  final Color mutedForeground;
  final Color muted;
  final Color primary;
  final Color success;
  final Color destructive;
  final Color primaryTint;

  /// Gold text and icons on the active card surface.
  Color get gold => card.computeLuminance() > .5
      ? const Color(0xFF815000)
      : const Color(0xFFFBBF24);

  const AppColorsExtension({
    this.isClassic = false,
    required this.background,
    required this.card,
    required this.cardElevated,
    required this.border,
    required this.borderSubtle,
    required this.borderHover,
    required this.borderActive,
    required this.foreground,
    required this.mutedForeground,
    required this.muted,
    required this.primary,
    required this.success,
    required this.destructive,
    required this.primaryTint,
  });

  @override
  AppColorsExtension copyWith({
    Color? background,
    Color? card,
    Color? cardElevated,
    Color? border,
    Color? borderSubtle,
    Color? borderHover,
    Color? borderActive,
    Color? foreground,
    Color? mutedForeground,
    Color? muted,
    Color? primary,
    Color? success,
    Color? destructive,
    Color? primaryTint,
  }) {
    return AppColorsExtension(
      isClassic: isClassic,
      background: background ?? this.background,
      card: card ?? this.card,
      cardElevated: cardElevated ?? this.cardElevated,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      borderHover: borderHover ?? this.borderHover,
      borderActive: borderActive ?? this.borderActive,
      foreground: foreground ?? this.foreground,
      mutedForeground: mutedForeground ?? this.mutedForeground,
      muted: muted ?? this.muted,
      primary: primary ?? this.primary,
      success: success ?? this.success,
      destructive: destructive ?? this.destructive,
      primaryTint: primaryTint ?? this.primaryTint,
    );
  }

  @override
  AppColorsExtension lerp(ThemeExtension<AppColorsExtension>? other, double t) {
    if (other is! AppColorsExtension) return this;
    return AppColorsExtension(
      isClassic: t < .5 ? isClassic : other.isClassic,
      background: Color.lerp(background, other.background, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardElevated: Color.lerp(cardElevated, other.cardElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      borderHover: Color.lerp(borderHover, other.borderHover, t)!,
      borderActive: Color.lerp(borderActive, other.borderActive, t)!,
      foreground: Color.lerp(foreground, other.foreground, t)!,
      mutedForeground: Color.lerp(mutedForeground, other.mutedForeground, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      success: Color.lerp(success, other.success, t)!,
      destructive: Color.lerp(destructive, other.destructive, t)!,
      primaryTint: Color.lerp(primaryTint, other.primaryTint, t)!,
    );
  }
}

extension AppThemeX on BuildContext {
  AppColorsExtension get appColors =>
      Theme.of(this).extension<AppColorsExtension>()!;
}

class AppTheme {
  static const AppColorsExtension darkColors = AppColorsExtension(
    background: AppColors.background,
    card: AppColors.card,
    cardElevated: AppColors.cardElevated,
    border: AppColors.border,
    borderSubtle: AppColors.borderSubtle,
    borderHover: AppColors.borderHover,
    borderActive: AppColors.borderActive,
    foreground: AppColors.foreground,
    mutedForeground: AppColors.mutedForeground,
    muted: AppColors.muted,
    primary: AppColors.primary,
    success: AppColors.success,
    destructive: AppColors.destructive,
    primaryTint: AppColors.primaryTint,
  );

  static const AppColorsExtension lightColors = AppColorsExtension(
    background: AppColors.lightBackground,
    card: AppColors.lightCard,
    cardElevated: AppColors.lightCardElevated,
    border: AppColors.lightBorder,
    borderSubtle: AppColors.lightBorderSubtle,
    borderHover: AppColors.lightBorderHover,
    borderActive: AppColors.lightBorderActive,
    foreground: AppColors.lightForeground,
    mutedForeground: AppColors.lightMutedForeground,
    muted: AppColors.lightMuted,
    primary: AppColors.lightPrimary,
    success: Color(0xFF087943),
    destructive: Color(0xFFC63838),
    primaryTint: AppColors.lightPrimaryTint,
  );

  static ThemeData lightTheme(Color? accentColor) {
    final Color primaryColor = accentColor ?? AppColors.lightPrimary;
    // Inter is bundled (see pubspec `fonts:`), so this is a plain family
    // application — no package, no download. See core/fonts.dart.
    final baseTextTheme = ThemeData.light().textTheme.apply(
      fontFamily: 'Inter',
    );

    return ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.lightBackground,
      primaryColor: primaryColor,
      extensions: [lightColors],
      fontFamily: 'Inter',
      splashFactory: NoSplash.splashFactory,
      dialogTheme: DialogThemeData(
        backgroundColor: lightColors.card,
        elevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: lightColors.card,
        surfaceTintColor: Colors.transparent,
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: lightColors.background,
        elevation: 0,
        shape: const RoundedRectangleBorder(),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: lightColors.foreground),
      ),
      dividerTheme: DividerThemeData(thickness: 0.5, color: lightColors.border),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: TextStyle(color: lightColors.mutedForeground),
      ),

      colorScheme: ColorScheme.light(
        onPrimary: foregroundOn(primaryColor),
        surfaceTint: Colors.transparent,
        surfaceContainerHighest: lightColors.cardElevated,
        surfaceContainer: lightColors.card,
        onSurfaceVariant: lightColors.mutedForeground,
        primary: primaryColor,
        secondary: primaryColor,
        surface: AppColors.lightCard,
        onSurface: AppColors.lightForeground,
        error: lightColors.destructive,
        outline: AppColors.lightBorder,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.lightBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: AppColors.lightForeground),
        titleTextStyle: TextStyle(
          color: AppColors.lightForeground,
          fontFamily: 'Inter',
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.5,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.success;
          return AppColors.lightMutedForeground;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.success.withValues(alpha: 0.5);
          }
          return AppColors.lightBorder;
        }),
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightCard,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dividerColor: AppColors.lightBorder,
      textTheme: baseTextTheme.copyWith(
        displayLarge: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.lightForeground,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.0,
        ),
        headlineLarge: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.lightForeground,
          fontWeight: FontWeight.w700,
          fontSize: 31,
          letterSpacing: -1,
        ),
        headlineMedium: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.lightForeground,
          fontWeight: FontWeight.w600,
          fontSize: 22,
          letterSpacing: -0.3,
        ),
        titleLarge: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.lightForeground,
          fontWeight: FontWeight.w600,
          fontSize: 18,
          letterSpacing: -0.2,
        ),
        titleMedium: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.lightForeground,
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
        bodyLarge: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.lightForeground,
          fontSize: 15,
        ),
        bodyMedium: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.lightMutedForeground,
          fontSize: 13,
        ),
        bodySmall: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.lightMutedForeground,
          fontSize: 11,
        ),
        labelSmall: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.lightMutedForeground,
          fontSize: 10,
          letterSpacing: 0.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  static ThemeData darkTheme(Color? accentColor) {
    final Color primaryColor = accentColor ?? AppColors.primary;
    // Inter is bundled (see pubspec `fonts:`), so this is a plain family
    // application — no package, no download. See core/fonts.dart.
    final baseTextTheme = ThemeData.dark().textTheme.apply(fontFamily: 'Inter');

    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.background,
      primaryColor: primaryColor,
      extensions: [darkColors],
      fontFamily: 'Inter',
      splashFactory: NoSplash.splashFactory,
      dialogTheme: DialogThemeData(
        backgroundColor: darkColors.card,
        elevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: darkColors.card,
        surfaceTintColor: Colors.transparent,
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: darkColors.background,
        elevation: 0,
        shape: const RoundedRectangleBorder(),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: darkColors.foreground),
      ),
      dividerTheme: DividerThemeData(thickness: 0.5, color: darkColors.border),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: TextStyle(color: darkColors.mutedForeground),
      ),

      colorScheme: ColorScheme.dark(
        onPrimary: foregroundOn(primaryColor),
        surfaceTint: Colors.transparent,
        surfaceContainerHighest: darkColors.cardElevated,
        surfaceContainer: darkColors.card,
        onSurfaceVariant: darkColors.mutedForeground,
        primary: primaryColor,
        secondary: primaryColor,
        surface: AppColors.card,
        onSurface: AppColors.foreground,
        error: AppColors.destructive,
        outline: AppColors.border,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: AppColors.foreground),
        titleTextStyle: TextStyle(
          color: AppColors.foreground,
          fontFamily: 'Inter',
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.5,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.success;
          return AppColors.mutedForeground;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.success.withValues(alpha: 0.5);
          }
          return AppColors.border;
        }),
      ),
      cardTheme: CardThemeData(
        color: AppColors.card,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dividerColor: AppColors.border,
      textTheme: baseTextTheme.copyWith(
        displayLarge: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.foreground,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.0,
        ),
        headlineLarge: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.foreground,
          fontWeight: FontWeight.w700,
          fontSize: 31,
          letterSpacing: -1,
        ),
        headlineMedium: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.foreground,
          fontWeight: FontWeight.w600,
          fontSize: 22,
          letterSpacing: -0.3,
        ),
        titleLarge: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.foreground,
          fontWeight: FontWeight.w600,
          fontSize: 18,
          letterSpacing: -0.2,
        ),
        titleMedium: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.foreground,
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
        bodyLarge: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.foreground,
          fontSize: 15,
        ),
        bodyMedium: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.mutedForeground,
          fontSize: 13,
        ),
        bodySmall: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.mutedForeground,
          fontSize: 11,
        ),
        labelSmall: const TextStyle(
          fontFamily: 'Inter',
          color: AppColors.mutedForeground,
          fontSize: 10,
          letterSpacing: 0.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  // Glass panel decoration
  static BoxDecoration glassPanelDecoration(
    BuildContext context, {
    double radius = 16,
  }) {
    final colors = context.appColors;
    return BoxDecoration(
      color: colors.isClassic ? colors.card.withValues(alpha: .9) : colors.card,
      border: colors.isClassic ? Border.all(color: colors.borderHover) : null,
      borderRadius: BorderRadius.circular(radius),
    );
  }

  // Inner card decoration
  static BoxDecoration glassCardDecoration(
    BuildContext context, {
    double radius = 12,
  }) {
    final colors = context.appColors;
    return BoxDecoration(
      color: colors.isClassic ? colors.card.withValues(alpha: .4) : colors.card,
      border: colors.isClassic ? Border.all(color: colors.borderHover) : null,
      borderRadius: BorderRadius.circular(radius),
    );
  }
}
