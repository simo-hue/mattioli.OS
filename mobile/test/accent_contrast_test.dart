import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mattioli_os/core/theme.dart';
import 'package:mattioli_os/providers/settings_provider.dart';

void main() {
  test('accent fills use the more legible foreground in both themes', () {
    for (final fill in [
      ...AppSettingsNotifier.premiumAccentColors,
      AppTheme.darkColors.destructive,
      AppTheme.lightColors.destructive,
      Colors.black,
      Colors.white,
    ]) {
      final luminance = fill.computeLuminance();
      final black = (luminance + 0.05) / 0.05;
      final white = 1.05 / (luminance + 0.05);
      final foreground = foregroundOn(fill);
      expect(foreground, black > white ? Colors.black : Colors.white);
      expect(
        foreground == Colors.black ? black : white,
        greaterThanOrEqualTo(4.5),
      );
      expect(AppTheme.lightTheme(fill).colorScheme.onPrimary, foreground);
      expect(AppTheme.darkTheme(fill).colorScheme.onPrimary, foreground);
    }
  });
}
