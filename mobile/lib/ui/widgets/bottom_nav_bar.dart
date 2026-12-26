import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme.dart';
import '../kit/evolve_surface.dart';
import 'habit_management_modal.dart';
import '../../core/haptics.dart';
import '../../i18n/translations.g.dart';

class AppBottomNavBar extends ConsumerWidget {
  static const _curve = Curves.easeInOutCubic;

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
    final scheme = Theme.of(context).colorScheme;
    final home = currentIndex == 1;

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
                      curve: _curve,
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
                          _tab(context, index, item, compact, motion),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Collapse the gap and the action together, so the centered
            // pill moves continuously even when a swipe reverses midway.
            TweenAnimationBuilder<double>(
              tween: Tween(end: home ? 1.0 : 0.0),
              duration: motion,
              curve: _curve,
              builder: (context, amount, child) {
                if (amount == 0) return const SizedBox.shrink();
                final inactive = !home || amount < .8 || !navigationEnabled;
                return Align(
                  widthFactor: amount,
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 12),
                    child: ExcludeSemantics(
                      excluding: inactive,
                      child: ExcludeFocus(
                        excluding: inactive,
                        child: IgnorePointer(
                          ignoring: inactive,
                          child: Opacity(
                            opacity: amount,
                            child: Transform.scale(scale: amount, child: child),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: IconButton.filled(
                key: manageKey,
                onPressed: () {
                  ref.hapticLight();
                  HabitManagementModal.show(context, startAtForm: true);
                },
                tooltip: context.t.habits.addHabit,
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(58),
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                ),
                icon: const Icon(LucideIcons.plus, size: 26),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tab(
    BuildContext context,
    int index,
    _NavItem item,
    bool compact,
    Duration motion,
  ) {
    final colors = context.appColors;
    final selected = currentIndex == index;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: selected && !compact ? 1.0 : 0.0),
      duration: motion,
      curve: _curve,
      builder: (context, amount, label) => Expanded(
        // Interpolate the 1:2 width ratio with the label reveal.
        flex: 1000 + (1000 * amount).round(),
        child: Semantics(
          key: navKeys?[index],
          label: item.label,
          selected: selected,
          child: Tooltip(
            message: item.label,
            excludeFromSemantics: true,
            child: TextButton(
              onPressed: navigationEnabled ? () => onTap(index) : null,
              style: TextButton.styleFrom(
                disabledForegroundColor: colors.foreground,
                foregroundColor: selected
                    ? context.signal
                    : colors.mutedForeground,
                minimumSize: const Size.square(48),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(item.icon, size: 21),
                  if (amount > 0)
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          widthFactor: amount,
                          heightFactor: 1,
                          child: Opacity(
                            opacity: amount * amount,
                            child: Transform.scale(
                              scale: amount,
                              alignment: AlignmentDirectional.centerStart,
                              child: label,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 7),
          child: Text(
            item.label,
            maxLines: 1,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              letterSpacing: -.3,
            ),
          ),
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
