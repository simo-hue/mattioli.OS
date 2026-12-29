import 'dart:async';
import 'package:evolve_targets/evolve_targets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/macro_targets_config.dart';
import '../../../core/theme.dart';
import '../../kit/evolve_surface.dart';
import '../../../models/macro_goal.dart';
import '../../../providers/goal_provider.dart';
import '../../../providers/macro_goals_provider.dart';
import '../../../providers/macro_goal_progress_provider.dart';
import '../../../providers/macro_goal_categories_provider.dart';
import '../../../core/haptics.dart';
import '../../../providers/settings_provider.dart';
import '../target_ring.dart';
import 'category_picker_sheet.dart';
import 'macro_target_field.dart';
import '../pro_features_modal.dart';
import '../../../i18n/translations.g.dart';
import '../../kit/evolve_dialog.dart';
import '../../kit/row_actions.dart';
import '../../kit/evolve_sheet.dart';

part '../../classic/widgets/macro_goals/goal_item_widget.dart';

class GoalItemWidget extends ConsumerStatefulWidget {
  final MacroGoal goal;
  final GlobalKey? checkboxKey;
  final GlobalKey? actionsKey;
  // Classic highlights each action individually in its guided tour.
  final GlobalKey? categoryKey;
  final GlobalKey? rescheduleKey;
  final GlobalKey? editKey;
  final GlobalKey? deleteKey;

  const GoalItemWidget({
    super.key,
    required this.goal,
    this.checkboxKey,
    this.actionsKey,
    this.categoryKey,
    this.rescheduleKey,
    this.editKey,
    this.deleteKey,
  });

  @override
  ConsumerState<GoalItemWidget> createState() => _GoalItemWidgetState();
}

class _GoalItemWidgetState extends ConsumerState<GoalItemWidget>
    with SingleTickerProviderStateMixin {
  bool _isPressed = false;
  GoalStatus? _visualStatusOverride;
  static const _commitDelay = Duration(milliseconds: 800);
  Timer? _debounceTimer;
  late final _departure = AnimationController(
    vsync: this,
    duration: _commitDelay,
  );

  ProviderContainer? _container;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Captured for dispose(): `ref` throws once the element is unmounted, but
    // the container outlives this widget.
    _container = ProviderScope.containerOf(context, listen: false);
  }

  // ── Status cycle: active → completed → failed → active ──────────────────
  GoalStatus get _nextStatus {
    final currentStatus = _visualStatusOverride ?? widget.goal.status;
    switch (currentStatus) {
      case GoalStatus.active:
        return GoalStatus.completed;
      case GoalStatus.completed:
        return GoalStatus.failed;
      case GoalStatus.failed:
        return GoalStatus.active;
    }
  }

  void _setPressed(bool value) => setState(() => _isPressed = value);

  void _cycleStatus() {
    // Start by giving haptic feedback
    ref.hapticAction();

    // Immediate visual feedback (Optimistic Update)
    setState(() {
      _visualStatusOverride = _nextStatus;
    });

    // Debounce the actual provider update and reorder animation
    _debounceTimer?.cancel();
    if (widget.goal.status == GoalStatus.active &&
        _visualStatusOverride != GoalStatus.active &&
        !MediaQuery.disableAnimationsOf(context)) {
      _departure.forward(from: 0);
    } else {
      _departure.reset();
    }
    _debounceTimer = Timer(_commitDelay, () {
      if (!mounted) return;

      _departure.reset();
      // Actually update the status in the provider (triggers reorder)
      ref
          .read(macroGoalsProvider.notifier)
          .updateStatus(widget.goal.id, _visualStatusOverride!);

      setState(() {
        _visualStatusOverride = null;
      });
    });
  }

  @override
  void dispose() {
    // The debounced timer is the only persistence path for a status tap, so a
    // teardown inside the window must flush it rather than drop it: the user
    // already got haptic + visual confirmation that the change applied.
    final pendingStatus = _visualStatusOverride;
    final container = _container;
    if ((_debounceTimer?.isActive ?? false) &&
        pendingStatus != null &&
        container != null) {
      container
          .read(macroGoalsProvider.notifier)
          .updateStatus(widget.goal.id, pendingStatus);
    }
    _debounceTimer?.cancel();
    _departure.dispose();
    super.dispose();
  }

  void _delete() {
    ref.read(macroGoalsProvider.notifier).deleteGoal(widget.goal.id);
    ref.hapticMedium();
  }

  void _reschedule() {
    final settings = ref.read(settingsProvider);
    final isPro = settings.isPro;
    final currentGoalsCount = ref.read(macroGoalsProvider).goals.length;

    if (!isPro && currentGoalsCount >= 100) {
      ref.hapticHeavy();
      ProFeaturesModal.show(context);
      return;
    }

    ref.read(macroGoalsProvider.notifier).rescheduleGoal(widget.goal);
    ref.hapticSuccess();
  }

  void _showEditDialog() {
    final ctrl = TextEditingController(text: widget.goal.title);
    // Seed the target editor from the goal's current numeric target (null ⇒ a
    // plain boolean goal). Only used behind the flag.
    MacroTargetDraft? draft = widget.goal.hasNumericTarget
        ? MacroTargetDraft(
            amount: widget.goal.targetAmount!,
            unit:
                TargetUnit.fromWire(widget.goal.targetUnit) ?? TargetUnit.count,
            linkedGoalId: widget.goal.linkedGoalId,
          )
        : null;
    final hadTarget = widget.goal.hasNumericTarget;

    showEvolveFormSheet<void>(
      context: context,
      title: context.t.macroGoals.editGoal,
      leading: EvolveTextAction(
        label: context.t.common.actions.cancel,
        onPressed: () => Navigator.pop(context),
      ),
      trailing: EvolveTextAction(
        label: context.t.common.actions.save,
        emphasized: true,
        onPressed: () {
          final t = ctrl.text.trim();
          final notifier = ref.read(macroGoalsProvider.notifier);
          if (t.isNotEmpty) {
            notifier.updateTitle(widget.goal.id, t);
          }
          if (MacroTargetsConfig.enabled) {
            if (draft == null) {
              // Reverted to a plain boolean goal (no-op if it never had one).
              if (hadTarget) {
                notifier.updateGoalTarget(widget.goal.id, clearTarget: true);
              }
            } else {
              notifier.updateGoalTarget(
                widget.goal.id,
                targetAmount: draft!.amount,
                targetUnit: draft!.unit.wireName,
                linkedGoalId: draft!.linkedGoalId,
                // A null link on the draft means "manual": force the link off so
                // switching linked → manual actually detaches (copyWith keeps a
                // null unless clearLink is set).
                clearLink: draft!.linkedGoalId == null,
              );
            }
          }
          Navigator.pop(context);
        },
      ),
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: context.appColors.cardElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.appColors.border),
                ),
                child: TextField(
                  controller: ctrl,
                  autofocus: true,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    color: context.appColors.foreground,
                  ),
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    border: InputBorder.none,
                    hintText: context.t.macroGoals.goalTitle,
                    hintStyle: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      color: context.appColors.mutedForeground,
                    ),
                  ),
                ),
              ),
              if (MacroTargetsConfig.enabled) ...[
                const SizedBox(height: 18),
                StatefulBuilder(
                  builder: (context, setSheetState) => MacroTargetField(
                    value: draft,
                    habits: [
                      for (final habit in ref.read(goalsProvider))
                        MacroHabitOption(id: habit.id, title: habit.title),
                    ],
                    onChanged: (d) => setSheetState(() => draft = d),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _showDeleteConfirm() async {
    final confirmed = await showEvolveConfirm(
      context: context,
      title: context.t.macroGoals.deleteGoal,
      message: context.t.macroGoals.thisActionCannotBeUndone,
      confirmLabel: context.t.common.actions.delete,
      isDestructive: true,
      ref: ref,
    );
    if (confirmed && mounted) _delete();
  }

  void _showCategorySheet() {
    showMacroGoalCategoryPicker(
      context: context,
      ref: ref,
      title: context.t.macroGoals.changeCategory,
      noneLabel: context.t.macroGoals.none,
      noneSelected:
          widget.goal.categoryId == null && widget.goal.categoryKey == null,
      selectedCategoryId: widget.goal.categoryId,
      onSelected: (categoryId) {
        ref
            .read(macroGoalsProvider.notifier)
            .updateCategory(widget.goal.id, categoryId);
        ref.hapticSelection();
      },
    );
  }

  /// The accumulated-progress bar + "320 / 500 km" label for a NUMERIC macro
  /// goal. The effective amount is resolved by [macroGoalProgressProvider]
  /// (stored for manual goals, summed from the linked habit for linked ones);
  /// the fraction/complete state come from [evaluateMacroGoalProgress] so every
  /// surface reads the same numbers. Returns an empty box for a boolean goal.
  Widget _buildProgressBar(
    BuildContext context,
    MacroGoal goal,
    Color? catColor, {
    required bool isCompleted,
  }) {
    final colors = context.appColors;
    final t = context.t;
    final resolvedMap = ref.watch(macroGoalProgressProvider).value ?? const {};
    // Fall back to the stored value while the async resolve is in flight so the
    // bar never flashes empty for a manual goal.
    final amount = resolvedMap[goal.id] ?? goal.progressAmount ?? 0;
    final progress = evaluateMacroGoalProgress(
      targetAmount: goal.targetAmount,
      unit: TargetUnit.fromWire(goal.targetUnit),
      isLinked: goal.isLinked,
      storedAmount: amount,
      linkedSum: amount,
    );
    if (progress == null) return const SizedBox.shrink();

    final unitShort = progress.unit == null
        ? ''
        : targetUnitShortLabel(t, progress.unit!);
    final label = unitShort.isEmpty
        ? '${formatTargetAmount(progress.amount)} / '
              '${formatTargetAmount(progress.target)}'
        : '${formatTargetAmount(progress.amount)} / '
              '${formatTargetAmount(progress.target)} $unitShort';
    final barColor = progress.isComplete
        ? colors.success
        : (catColor ?? context.signal);

    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 10, start: 32, end: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress.fraction,
              minHeight: 6,
              backgroundColor: colors.muted,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: colors.mutedForeground,
                ),
              ),
              if (progress.isComplete && !isCompleted)
                Text(
                  t.macroTargets.reached,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: colors.success,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final row = _buildRow(context);
    if (widget.goal.status != GoalStatus.active) return row;
    return AnimatedBuilder(
      animation: _departure,
      child: row,
      builder: (context, child) {
        final exit = const Interval(
          .74,
          1,
          curve: Curves.easeInOutCubic,
        ).transform(_departure.value);
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1 - exit,
            child: Opacity(opacity: 1 - exit, child: child),
          ),
        );
      },
    );
  }

  Widget _revealCheck(Widget check) {
    if (_visualStatusOverride == null ||
        MediaQuery.disableAnimationsOf(context)) {
      return check;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 230),
      curve: Curves.easeOut,
      child: check,
      builder: (_, value, child) =>
          ClipRect(clipper: _CheckClip(value), child: child),
    );
  }

  Widget _buildRow(BuildContext context) {
    final goal = widget.goal;
    final status = _visualStatusOverride ?? goal.status;
    final categoriesAsync = ref.watch(macroGoalCategoriesProvider);
    final categories = categoriesAsync.value ?? [];

    Color? catColor;
    if (goal.categoryId != null) {
      try {
        catColor = categories.firstWhere((c) => c.key == goal.categoryId).color;
      } catch (_) {
        // Fallback
      }
    } else if (goal.categoryKey != null) {
      catColor = categoryColor(goal.categoryKey);
    }

    if (context.appColors.isClassic) {
      return _buildClassic(context, status, catColor);
    }
    final isCompleted = status == GoalStatus.completed;
    final isFailed = status == GoalStatus.failed;

    // ── Checkbox appearance ────────────────────────────────────────────────
    Widget checkbox() {
      Color checkBg;
      Color checkBorder;
      Widget? icon;

      if (isCompleted) {
        checkBg = context.appColors.success;
        checkBorder = checkBg;
        icon = _revealCheck(
          Icon(
            Icons.check_rounded,
            color: context.appColors.background,
            size: 19,
          ),
        );
      } else if (isFailed) {
        checkBg = context.appColors.destructive;
        checkBorder = context.appColors.destructive;
        icon = const Icon(Icons.close, color: Colors.white, size: 12);
      } else {
        checkBg = Colors.transparent;
        checkBorder = context.appColors.mutedForeground;
        icon = null;
      }

      return AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 25,
        height: 25,
        decoration: BoxDecoration(
          color: checkBg,
          shape: BoxShape.circle,
          border: Border.all(color: checkBorder, width: 1.5),
        ),
        child: icon != null ? Center(child: icon) : null,
      );
    }

    final a11yStatus = isCompleted
        ? context.t.a11y.statusCompleted
        : isFailed
        ? context.t.a11y.statusFailed
        : context.t.a11y.statusActive;

    final row = AnimatedScale(
      duration: const Duration(milliseconds: 300),
      scale: _isPressed ? 0.98 : 1.0,
      curve: Curves.easeOutBack,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 8),
        child: Semantics(
          button: true,
          container: true,
          excludeSemantics: true,
          label: '${goal.title}, $a11yStatus',
          hint: context.t.a11y.toggleHint,
          onTap: _cycleStatus,
          child: GestureDetector(
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: _cycleStatus,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
              color: Colors.transparent,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // Checkbox
                      Container(key: widget.checkboxKey, child: checkbox()),
                      const SizedBox(width: 12),

                      // Title
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              goal.title,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                letterSpacing: -.36,
                                fontWeight: isCompleted
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: isFailed
                                    ? context.appColors.destructive
                                    : context.appColors.foreground,
                                decoration: isFailed
                                    ? TextDecoration.lineThrough
                                    : TextDecoration.none,
                                decorationColor: context.appColors.destructive,
                              ),
                            ),
                            if (isCompleted) const _GoalReachedBadge(),
                          ],
                        ),
                      ),

                      const SizedBox(width: 8),
                    ],
                  ),
                  // ── Numeric-target progress bar (dark until the flag flips) ─
                  if (MacroTargetsConfig.enabled && goal.hasNumericTarget)
                    _buildProgressBar(
                      context,
                      goal,
                      catColor,
                      isCompleted: isCompleted,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      decoration: context
          .panel(radius: 17)
          .copyWith(
            color: catColor == null ? null : context.categoryFill(catColor),
          ),
      child: RowActions(
        handleKey: widget.actionsKey,
        onOpen: _showActions,
        child: row,
      ),
    );
  }

  void _showActions() {
    ref.hapticLight();
    showEvolveSheet<void>(
      context: context,
      title: widget.goal.title,
      initialChildSize:
          ((322 + MediaQuery.paddingOf(context).bottom) /
                  MediaQuery.sizeOf(context).height)
              .clamp(.4, .92),
      itemsBuilder: (sheet) {
        Widget action(IconData icon, String label, VoidCallback callback) =>
            EvolveListRow(
              leading: Icon(icon, size: 20),
              title: label,
              titleColor: icon == LucideIcons.trash2
                  ? context.appColors.destructive
                  : null,
              onTap: () {
                Navigator.pop(sheet);
                callback();
              },
            );
        return [
          action(
            LucideIcons.pencil,
            context.t.macroGoals.editGoal,
            _showEditDialog,
          ),
          action(
            LucideIcons.tag,
            context.t.macroGoals.changeCategory,
            _showCategorySheet,
          ),
          action(
            LucideIcons.calendarClock,
            context.t.tutorial.reschedule,
            _reschedule,
          ),
          action(
            LucideIcons.trash2,
            context.t.common.actions.delete,
            _showDeleteConfirm,
          ),
        ];
      },
    );
  }
}

class _GoalReachedBadge extends StatelessWidget {
  const _GoalReachedBadge();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: Color.alphaBlend(
            colors.success.withValues(alpha: .09),
            colors.card,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.trophy, size: 14, color: colors.success),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  context.t.verification.celebrationTitle,
                  style: TextStyle(
                    color: colors.success,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckClip extends CustomClipper<Rect> {
  const _CheckClip(this.fraction);
  final double fraction;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction, size.height);
  @override
  bool shouldReclip(_CheckClip oldClipper) => fraction != oldClipper.fraction;
}
