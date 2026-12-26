import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme.dart';
import '../kit/evolve_surface.dart';
import 'habit_management_modal.dart';
import '../../core/haptics.dart';
import '../../i18n/translations.g.dart';

class AppBottomNavBar extends ConsumerWidget {
  final int currentIndex;
  final Key? manageKey;
  final ValueChanged<int> onTap;
  final List<GlobalKey>? navKeys;
  final bool navigationEnabled;

  const AppBottomNavBar({
    super.key,
    required this.currentIndex,
    this.manageKey,
    required this.onTap,
    this.navKeys,
    this.navigationEnabled = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final primaryColor = Theme.of(context).colorScheme.primary;

    final items = [
      _NavItem(
        icon: LucideIcons.chartNoAxesColumn,
        label: context.t.habits.statistics,
      ),
      _NavItem(icon: LucideIcons.house, label: context.t.habits.home),
      _NavItem(icon: LucideIcons.flag, label: context.t.common.goals),
    ];

    final compact =
        MediaQuery.sizeOf(context).width < 350 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 280);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 14),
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
            Flexible(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 288, maxHeight: 60),
                padding: const EdgeInsets.all(5),
                decoration: context
                    .panel(radius: 36)
                    .copyWith(
                      border: Border.all(
                        color: colors.foreground.withValues(alpha: .09),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: context.isNight ? .22 : .07,
                          ),
                          blurRadius: 16,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedAlign(
                      alignment: AlignmentDirectional(
                        currentIndex.toDouble() - 1,
                        0,
                      ),
                      duration: motion,
                      curve: Curves.easeOutCubic,
                      child: FractionallySizedBox(
                        widthFactor: compact ? 1 / 3 : .5,
                        child: Container(
                          height: 48,
                          decoration: BoxDecoration(
                            color: context.signal.withValues(alpha: .14),
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final (index, item) in items.indexed)
                          Expanded(
                            flex: currentIndex == index && !compact ? 2 : 1,
                            child: Semantics(
                              key: navKeys?[index],
                              label: item.label,
                              selected: currentIndex == index,
                              child: Tooltip(
                                message: item.label,
                                excludeFromSemantics: true,
                                child: TextButton(
                                  onPressed: !navigationEnabled
                                      ? null
                                      : () => onTap(index),
                                  style: TextButton.styleFrom(
                                    // The tour blocks taps but still highlights these icons.
                                    disabledForegroundColor: colors.foreground,
                                    foregroundColor: currentIndex == index
                                        ? context.signal
                                        : colors.mutedForeground,
                                    minimumSize: const Size.square(48),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(item.icon, size: 21),
                                      if (currentIndex == index &&
                                          !compact) ...[
                                        const SizedBox(width: 7),
                                        Flexible(
                                          child: ExcludeSemantics(
                                            child: Text(
                                              item.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 14,
                                                letterSpacing: -.3,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (currentIndex == 1) ...[
              const SizedBox(width: 12),
              IconButton.filled(
                key: manageKey,
                onPressed: () {
                  ref.hapticLight();
                  HabitManagementModal.show(context, startAtForm: true);
                },
                tooltip: context.t.habits.addHabit,
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(58),
                  backgroundColor: primaryColor,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                ),
                icon: const Icon(LucideIcons.plus, size: 26),
              ),
            ],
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
