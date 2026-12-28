import 'package:flutter/material.dart';
import '../../core/theme.dart';

/// The data ink follows the user's accent. For monochrome profiles use
/// glacier blue for visualizations and keep the neutral primary for buttons.
extension EvolvePalette on BuildContext {
  bool get isNight => Theme.of(this).brightness == Brightness.dark;

  Color get signal {
    final accent = Theme.of(this).colorScheme.primary;
    if (appColors.isClassic) return accent;
    if (HSVColor.fromColor(accent).saturation < .09) {
      return isNight ? const Color(0xff83dbff) : const Color(0xff225fcb);
    }
    return legibleTint(accent);
  }

  /// Lift deep colors on graphite and darken pastels on pearl. Keep the
  /// original hue where possible, including on user-defined habit markers.
  Color legibleTint(Color color) {
    final background = appColors.card.computeLuminance();
    Color tint = color;
    for (var i = 1; i <= 10; i++) {
      final ratio = (tint.computeLuminance() + .05) / (background + .05);
      if (ratio >= 4.5 || ratio <= 1 / 4.5) break;
      tint = Color.lerp(color, appColors.foreground, i / 10)!;
    }
    return tint;
  }

  /// Uniform fill so the category stays visible across the entire row.
  Color categoryFill(Color color) => Color.alphaBlend(
    color.withValues(alpha: isNight ? .22 : .18),
    appColors.card,
  );

  BoxDecoration get subscriptionButton => appColors.isClassic
      ? BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.amber.shade400, Colors.amber.shade700],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.amber.withValues(alpha: .3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        )
      : BoxDecoration(
          color: Theme.of(this).colorScheme.primary,
          borderRadius: BorderRadius.circular(28),
        );

  Color get subscriptionButtonInk =>
      appColors.isClassic ? Colors.black : Theme.of(this).colorScheme.onPrimary;

  BoxDecoration panel({double radius = 22, Color? tint}) {
    final colors = appColors;
    if (colors.isClassic) {
      return AppTheme.glassPanelDecoration(this, radius: radius);
    }
    return BoxDecoration(
      color: colors.card,
      gradient: tint == null
          ? null
          : LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                Color.alphaBlend(
                  tint.withValues(alpha: isNight ? .105 : .075),
                  colors.card,
                ),
                colors.card,
              ],
            ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: colors.borderSubtle),
      boxShadow: isNight
          ? null
          : const [
              BoxShadow(
                color: Color(0x070c1e49),
                blurRadius: 16,
                offset: Offset(0, 5),
              ),
            ],
    );
  }
}
