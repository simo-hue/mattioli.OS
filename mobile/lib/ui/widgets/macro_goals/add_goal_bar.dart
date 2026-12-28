import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme.dart';
import '../../../core/haptics.dart';
import '../../../core/macro_targets_config.dart';
import '../../../models/macro_goal.dart';
import '../../../providers/goal_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/macro_goals_provider.dart';
import '../../../providers/macro_goal_categories_provider.dart';
import '../../../providers/settings_provider.dart';
import 'category_picker_sheet.dart';
import 'macro_target_field.dart';
import '../pro_features_modal.dart';
import '../../../i18n/translations.g.dart';

/// Kept alive by InterfaceHome while the user changes layouts. A different
/// account or data mode always gets a fresh draft.
final goalDraftProvider = Provider.autoDispose((ref) {
  ref.watch(authProvider.select((s) => (s.dataMode, s.user?.id)));
  final draft = GoalDraft();
  ref.onDispose(draft.title.dispose);
  return draft;
});

class GoalDraft {
  final title = TextEditingController();
  String? category;
  MacroTargetDraft? target;
}

class AddGoalBar extends ConsumerStatefulWidget {
  final MacroGoalsViewState viewState;

  const AddGoalBar({super.key, required this.viewState});

  @override
  ConsumerState<AddGoalBar> createState() => _AddGoalBarState();
}

class _AddGoalBarState extends ConsumerState<AddGoalBar> {
  GoalDraft get _draft => ref.read(goalDraftProvider);

  String get _placeholder {
    switch (widget.viewState.selectedType) {
      case GoalType.lifetime:
        return context.t.macroGoals.addLifetimeGoal;
      case GoalType.annual:
        return context.t.macroGoals.addAnnualGoal;
      case GoalType.quarterly:
        return context.t.macroGoals.addQuarterlyGoal;
      case GoalType.monthly:
        return context.t.macroGoals.addMonthlyGoal;
      case GoalType.weekly:
        return context.t.macroGoals.addWeeklyGoal;
    }
  }

  void _submit() {
    final settings = ref.read(settingsProvider);
    final isPro = settings.isPro;
    final currentGoalsCount = ref.read(macroGoalsProvider).goals.length;

    if (!isPro && currentGoalsCount >= 100) {
      FocusScope.of(context).unfocus();
      ref.hapticHeavy();
      ProFeaturesModal.show(context);
      return;
    }

    final title = _draft.title.text.trim();
    if (title.isEmpty) return;

    final vs = widget.viewState;
    final id =
        '${vs.selectedType.name}-${DateTime.now().millisecondsSinceEpoch}';

    // Attach the numeric target only when the feature is live AND one was
    // configured; otherwise the goal is exactly the boolean goal shipped today.
    final draft = MacroTargetsConfig.enabled ? _draft.target : null;
    final goal = MacroGoal(
      id: id,
      title: title,
      status: GoalStatus.active,
      type: vs.selectedType,
      year: vs.selectedType == GoalType.lifetime ? null : vs.selectedYear,
      quarter: vs.selectedType == GoalType.quarterly
          ? vs.selectedQuarter
          : null,
      month:
          (vs.selectedType == GoalType.monthly ||
              vs.selectedType == GoalType.weekly)
          ? vs.selectedMonth
          : null,
      weekNumber: vs.selectedType == GoalType.weekly ? vs.selectedWeek : null,
      categoryId: _draft.category,
      createdAt: DateTime.now(),
      targetAmount: draft?.amount,
      targetUnit: draft?.unit.wireName,
      linkedGoalId: draft?.linkedGoalId,
    );

    ref.read(macroGoalsProvider.notifier).addGoal(goal);
    _draft.title.clear();
    setState(() {
      _draft.category = null;
      _draft.target = null;
    });
    ref.hapticMedium();
  }

  void _showCategoryPicker() {
    showMacroGoalCategoryPicker(
      context: context,
      ref: ref,
      title: context.t.macroGoals.chooseCategory,
      noneLabel: 'Default',
      noneSelected: _draft.category == null,
      selectedCategoryId: _draft.category,
      clearSelectionOnArchive: true,
      onSelected: (categoryId) {
        setState(() => _draft.category = categoryId);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(goalDraftProvider);
    // Watch categories to ensure they are fetched
    final categoriesAsync = ref.watch(macroGoalCategoriesProvider);
    final categories = categoriesAsync.value ?? [];

    // Find selected category to get color
    Color? catColor;
    if (_draft.category != null) {
      try {
        catColor = categories.firstWhere((c) => c.key == _draft.category).color;
      } catch (_) {
        catColor = categoryColor(_draft.category); // Fallback to default
      }
    }

    final settings = ref.watch(settingsProvider);
    final isPro = settings.isPro;
    final currentGoalsCount = ref.watch(macroGoalsProvider).goals.length;
    final classic = context.appColors.isClassic;
    final isLimitReached = !isPro && currentGoalsCount >= 100;

    final fieldDecoration = classic
        ? BoxDecoration(
            color: context.appColors.card.withValues(alpha: .5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: context.appColors.border),
          )
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: classic ? EdgeInsets.zero : const EdgeInsets.all(4),
            decoration: classic
                ? null
                : BoxDecoration(
                    color: context.appColors.card,
                    border: Border.all(
                      color: context.appColors.foreground.withValues(
                        alpha: .09,
                      ),
                    ),
                    borderRadius: BorderRadius.circular(28),
                  ),
            child: Row(
              children: [
                // ── Text field ─────────────────────────────────────────────────
                Expanded(
                  child: Container(
                    decoration: fieldDecoration,
                    height: 44,

                    child: TextField(
                      controller: _draft.title,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: classic ? 13 : 15,
                        color: context.appColors.foreground,
                      ),
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: InputBorder.none,
                        hintText: isLimitReached
                            ? context.t.macroGoals.limitOf100GoalsReached
                            : _placeholder,
                        hintStyle: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: classic ? 13 : 15,
                          color: isLimitReached
                              ? context.appColors.gold
                              : context.appColors.mutedForeground,
                        ),
                      ),
                      onSubmitted: (_) => _submit(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // ── Category picker ─────────────────────────────────────────
                if (classic) ...[
                  Container(
                    width: 44,
                    height: 44,
                    decoration: fieldDecoration,
                    child: IconButton(
                      tooltip: context.t.macroGoals.chooseCategory,
                      onPressed: _showCategoryPicker,
                      icon: Icon(
                        catColor == null ? Icons.circle_outlined : Icons.circle,
                        size: 16,
                        color: catColor ?? context.appColors.border,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ] else
                  IconButton(
                    tooltip: context.t.macroGoals.chooseCategory,
                    onPressed: _showCategoryPicker,
                    icon: Icon(
                      LucideIcons.tag,
                      color: catColor ?? context.appColors.mutedForeground,
                      size: 18,
                    ),
                  ),
                // ── Submit button ───────────────────────────────────────────────
                IconButton.filled(
                  tooltip: context.t.common.actions.save,
                  onPressed: _submit,
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(44),
                    shape: classic
                        ? RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          )
                        : null,
                    backgroundColor: isLimitReached
                        ? const Color(0xFFEAB308)
                        : Theme.of(context).colorScheme.primary,
                    foregroundColor: isLimitReached
                        ? Colors.black
                        : Theme.of(context).colorScheme.onPrimary,
                  ),
                  icon: Icon(
                    isLimitReached ? LucideIcons.sparkles : LucideIcons.plus,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
          // ── Optional numeric target (dark until MacroTargetsConfig.enabled) ─
          if (MacroTargetsConfig.enabled) ...[
            const SizedBox(height: 14),
            MacroTargetField(
              value: _draft.target,
              habits: [
                for (final habit in ref.watch(goalsProvider))
                  MacroHabitOption(id: habit.id, title: habit.title),
              ],
              onChanged: (draft) => setState(() => _draft.target = draft),
            ),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}
