import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/haptics.dart';
import '../../../core/theme.dart';
import '../../../i18n/translations.g.dart';
import '../../../models/macro_goal.dart';
import '../../../providers/macro_goal_categories_provider.dart';
import '../../../providers/macro_goals_provider.dart';
import '../../kit/evolve_sheet.dart';
import 'goal_item_widget.dart';
import 'goal_vault_card.dart';

/// The parent still has the full period for statistics and the progress dial.
class GoalVaultList extends ConsumerWidget {
  const GoalVaultList({
    super.key,
    required this.goals,
    required this.period,
    required this.rowBuilder,
  });

  final List<MacroGoal> goals;
  final MacroGoalsViewState period;
  final Widget Function(MacroGoal) rowBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t.macroGoals;
    final colors = context.appColors;
    final categories =
        ref.watch(macroGoalCategoriesProvider).value ?? const <GoalCategory>[];
    final labels = {
      for (final category in categories) category.key: category.label,
    };
    final active = goals.where((g) => g.status == GoalStatus.active).toList();
    final completed = goals
        .where((g) => g.status == GoalStatus.completed)
        .length;
    final counts = <String, int>{};
    for (final goal in active) {
      counts.update(goal.categoryGroupKey, (n) => n + 1, ifAbsent: () => 1);
    }
    final rows = <Widget>[];
    if (active.length < goals.length) {
      rows.add(
        GoalVaultCard(
          key: const ValueKey('goal-history'),
          completed: completed,
          onOpen: (source) {
            ref.hapticLight();
            FocusScope.of(context).unfocus();
            _openHistory(context, source, period);
          },
        ),
      );
    }
    if (active.isEmpty) {
      rows.add(
        Padding(
          key: const ValueKey('no-pending'),
          padding: const EdgeInsets.symmetric(vertical: 44),
          child: Column(
            children: [
              Icon(
                completed == goals.length
                    ? LucideIcons.trophy
                    : LucideIcons.listChecks,
                size: 34,
                color: colors.success,
              ),
              const SizedBox(height: 12),
              Text(
                t.noPending,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: colors.foreground,
                ),
              ),
            ],
          ),
        ),
      );
    }
    String? lastGroup;
    for (final goal in active) {
      final group = goal.categoryGroupKey;
      if (group != lastGroup &&
          goal.id != 'tutorial_fake_goal' &&
          (group.isNotEmpty || counts.length > 1)) {
        final label =
            labels[goal.categoryId] ??
            categoryLabel(goal.categoryKey) ??
            t.otherGroup;
        rows.add(
          Padding(
            key: ValueKey('group-$group'),
            padding: EdgeInsets.fromLTRB(5, lastGroup == null ? 3 : 8, 5, 6),
            child: Semantics(
              header: true,
              child: Row(
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * .60,
                    ),
                    child: Text(
                      label.toUpperCase(),
                      style: TextStyle(
                        color: colors.mutedForeground,
                        fontSize: 11,
                        letterSpacing: 1.15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Divider(color: colors.border, height: 1)),
                  const SizedBox(width: 8),
                  Text(
                    '${counts[group]}',
                    style: TextStyle(
                      color: colors.mutedForeground,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      lastGroup = group;
      rows.add(rowBuilder(goal));
    }
    // Preserve in-flight status taps when a sibling moves into history.
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      physics: const BouncingScrollPhysics(),
      children: rows,
    );
  }
}

const _initialHeight = .78;

void _openHistory(
  BuildContext context,
  Rect source,
  MacroGoalsViewState period,
) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  var heightFraction = _initialHeight;
  showGeneralDialog<void>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black54,
    transitionDuration: Duration(milliseconds: reduced ? 0 : 360),
    pageBuilder: (context, animation, _) => Align(
      alignment: Alignment.bottomCenter,
      child: NotificationListener<DraggableScrollableNotification>(
        onNotification: (notification) {
          heightFraction = notification.extent;
          if (notification.extent <= notification.minExtent &&
              ModalRoute.of(context)?.isCurrent == true) {
            Navigator.pop(context);
          }
          return false;
        },
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: _initialHeight,
          minChildSize: .32,
          maxChildSize: .92,
          builder: (_, controller) =>
              _HistorySheet(period: period, controller: controller),
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
      // Reveal the sheet from the actual card, even after scrolling.
      final size = MediaQuery.sizeOf(context);
      final destination = Rect.fromLTWH(
        0,
        size.height * (1 - heightFraction),
        size.width,
        size.height * heightFraction,
      );
      if (animation.status == AnimationStatus.reverse &&
          heightFraction <= .32) {
        return FractionalTranslation(
          translation: Offset(0, heightFraction * (1 - animation.value)),
          child: child,
        );
      }
      final progress = Curves.easeOutCubic.transform(animation.value);
      final rect = Rect.lerp(source, destination, progress)!;
      if (progress == 1) return child;
      return ClipPath(
        clipper: _RevealClip(rect),
        child: Transform.translate(
          offset: rect.topCenter - destination.topCenter,
          child: child,
        ),
      );
    },
  );
}

class _RevealClip extends CustomClipper<Path> {
  const _RevealClip(this.rect);
  final Rect rect;
  @override
  Path getClip(Size size) =>
      Path()
        ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(22)));
  @override
  bool shouldReclip(_RevealClip oldClipper) => oldClipper.rect != rect;
}

class _HistorySheet extends ConsumerStatefulWidget {
  const _HistorySheet({required this.period, required this.controller});
  final MacroGoalsViewState period;
  final ScrollController controller;
  @override
  ConsumerState<_HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends ConsumerState<_HistorySheet> {
  GoalStatus? filter;

  @override
  Widget build(BuildContext context) {
    final view = widget.period;
    final colors = context.appColors;
    final t = context.t.macroGoals;
    ref.watch(macroGoalsProvider);
    final history = ref
        .read(macroGoalsProvider.notifier)
        .getFilteredGoals(
          type: view.selectedType,
          year: view.selectedYear,
          quarter: view.selectedQuarter,
          month: view.selectedMonth,
          weekNumber: view.selectedWeek,
        )
        .where((goal) => goal.status != GoalStatus.active)
        .toList();
    final done = history
        .where((goal) => goal.status == GoalStatus.completed)
        .length;
    final failed = history.length - done;
    final selected = (done == 0 || failed == 0) ? null : filter;
    final visible = history
        .where((goal) => selected == null || goal.status == selected)
        .toList();

    Widget chip(GoalStatus? value, String label) {
      final chosen = value == selected;
      return Semantics(
        selected: chosen,
        child: TextButton(
          style: TextButton.styleFrom(
            backgroundColor: chosen ? colors.foreground : colors.card,
            foregroundColor: chosen ? colors.background : colors.foreground,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          onPressed: () {
            ref.hapticSelection();
            setState(() => filter = value);
          },
          child: Text(label),
        ),
      );
    }

    return Material(
      color: colors.background,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: ListView(
        controller: widget.controller,
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          const Center(child: EvolveGrabber()),
          Row(
            children: [
              Expanded(
                child: Text(
                  t.goalHistory,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.8,
                    color: colors.foreground,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(LucideIcons.x, size: 20),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              ),
            ],
          ),
          if (history.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 36),
              child: Center(child: Text(t.emptyHistory)),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 14),
              child: Wrap(
                spacing: 6,
                children: [
                  if (done > 0 && failed > 0) chip(null, context.t.all),
                  if (done > 0)
                    chip(
                      failed == 0 ? null : GoalStatus.completed,
                      '${t.historyCompleted}  $done',
                    ),
                  if (failed > 0)
                    chip(
                      done == 0 ? null : GoalStatus.failed,
                      '${t.historyFailed}  $failed',
                    ),
                ],
              ),
            ),
          for (final goal in visible)
            GoalItemWidget(key: ValueKey(goal.id), goal: goal),
        ],
      ),
    );
  }
}
