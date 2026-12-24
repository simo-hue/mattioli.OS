import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme.dart';
import '../../core/haptics.dart';
import '../../i18n/translations.g.dart';

class AppBottomNavBar extends ConsumerWidget {
  final int currentIndex;
  final Function(int) onTap;
  final List<GlobalKey>? navKeys;
  final bool navigationEnabled;

  const AppBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.navKeys,
    this.navigationEnabled = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final primaryColor = Theme.of(context).colorScheme.primary;

    final items = [
      _NavItem(icon: LucideIcons.activity, label: context.t.habits.statistics),
      _NavItem(icon: LucideIcons.house, label: context.t.habits.home),
      _NavItem(icon: LucideIcons.target, label: context.t.common.goals),
    ];

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8, top: 4),
      child: GestureDetector(
        onHorizontalDragEnd: (details) {
          if (!navigationEnabled) return;
          final velocity = details.primaryVelocity ?? 0;
          if (velocity == 0) return;
          final forward =
              (velocity < 0) ==
              (Directionality.of(context) == TextDirection.ltr);
          final next = currentIndex + (forward ? 1 : -1);
          if (next >= 0 && next < items.length) onTap(next);
        },
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final (index, item) in items.indexed)
              Semantics(
                key: navKeys?[index],
                selected: currentIndex == index,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: IconButton(
                    tooltip: item.label,
                    onPressed: !navigationEnabled
                        ? null
                        : () {
                            ref.hapticSelection();
                            onTap(index);
                          },
                    style: IconButton.styleFrom(
                      minimumSize: const Size(72, 48),
                      backgroundColor: currentIndex == index
                          ? colors.cardElevated
                          : Colors.transparent,
                      foregroundColor: currentIndex == index
                          ? primaryColor
                          : colors.mutedForeground,
                      shape: const StadiumBorder(),
                    ),
                    icon: Icon(item.icon, size: 23),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  _NavItem({required this.icon, required this.label});
}
