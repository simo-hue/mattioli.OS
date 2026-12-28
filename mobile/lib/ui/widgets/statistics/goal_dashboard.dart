import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/macro_goal_calendar.dart';
import '../../../core/private_local_database.dart' show computeMacroGoalsStats;
import '../../../core/statistics_report.dart';
import '../../../core/theme.dart';
import '../../../i18n/translations.g.dart';
import '../../../models/macro_goal.dart';
import '../../../providers/macro_goal_categories_provider.dart';
import '../../../providers/macro_goals_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../kit/evolve_header.dart';
import '../../kit/evolve_spinner.dart';
import '../../kit/evolve_surface.dart';
import '../macro_goals/macro_goals_stats_view.dart';
import '../pro_features_modal.dart';
import 'report_components.dart';

class GoalDashboard extends ConsumerStatefulWidget {
  const GoalDashboard({super.key, required this.today});
  final DateTime today;
  @override
  ConsumerState<GoalDashboard> createState() => _GoalDashboardState();
}

class _GoalDashboardState extends ConsumerState<GoalDashboard> {
  int? year;
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(macroGoalsProvider);
    final pro = ref.watch(settingsProvider.select((s) => s.isPro));
    final categories =
        ref.watch(macroGoalCategoriesProvider).value ?? <GoalCategory>[];
    final years = {
      widget.today.year,
      ...state.goals.map((g) => g.year).whereType<int>(),
    }.toList()..sort((a, b) => b.compareTo(a));
    final selected = pro && years.contains(year) ? year : null;
    final report = GoalReport(state.goals, widget.today, year: selected);
    final r = context.t.reports;
    final m = context.t.macroGoals;
    final colors = context.appColors;
    final phases = {
      GoalPhase.completed: (context.t.common.completed, colors.success),
      GoalPhase.active: (r.ongoing, context.signal),
      GoalPhase.overdue: (r.overdue, const Color(0xffe69030)),
      GoalPhase.failed: (r.failed, colors.destructive),
      GoalPhase.upcoming: (r.upcoming, colors.mutedForeground),
    };
    final period = PeriodButton(selected?.toString() ?? m.allYears, () async {
      final choice = await selectionSheet(
        context,
        r.period,
        {'all': m.allYears, for (final y in years) '$y': '$y'},
        selected?.toString() ?? 'all',
        locked: (id) => id != 'all' && !pro,
      );
      if (!context.mounted || choice == null) return;
      if (choice != 'all' && !pro) {
        await ProFeaturesModal.show(context);
        return;
      }
      setState(() => year = int.tryParse(choice));
    });
    if (state.isLoading && state.goals.isEmpty) {
      return const Center(child: EvolveSpinner());
    }
    if (state.error != null && state.goals.isEmpty) {
      return Center(
        child: TextButton(
          onPressed: () => ref.invalidate(macroGoalsProvider),
          child: Text(context.t.genericErrorRetry),
        ),
      );
    }
    final legend = Column(
      children: [
        for (final entry in phases.entries)
          if (entry.key != GoalPhase.upcoming)
            statLine(
              context,
              entry.value.$1,
              report.groups[entry.key]!.length,
              color: entry.value.$2,
            ),
      ],
    );
    final byCategory = <String, List<MacroGoal>>{};
    final byPeriod = <int, List<MacroGoal>>{};
    for (final goal in report.eligible) {
      byCategory.putIfAbsent(goal.categoryGroupKey, () => []).add(goal);
      final bucket = selected == null
          ? goal.year
          : goal.quarter ??
                (goal.month == null ? null : (goal.month! - 1) ~/ 3 + 1);
      if (bucket != null) byPeriod.putIfAbsent(bucket, () => []).add(goal);
    }
    final ordered = byPeriod.keys.toList()..sort();
    final count = report.eligible.length;
    final categoryRows = <Widget>[];
    for (final goals in byCategory.values) {
      final g = goals.first;
      final key = g.categoryId ?? g.categoryKey;
      final cat = categories.where((c) => c.key == key).firstOrNull;
      final done = goals.where((g) => g.status == GoalStatus.completed).length;
      categoryRows.add(
        MetricBar(
          cat?.label ?? categoryLabel(g.categoryKey) ?? r.other,
          '$done / ${goals.length}',
          done / goals.length,
          cat?.color ?? context.signal,
        ),
      );
    }
    String plannedPeriod(MacroGoal g) {
      final period = macroGoalPeriodRange(
        type: g.type.name,
        year: g.year,
        quarter: g.quarter,
        month: g.month,
        week: g.weekNumber,
      );
      if (period == null) return m.types.lifetime;
      return switch (g.type) {
        GoalType.lifetime => m.types.lifetime,
        GoalType.annual => '${g.year}',
        GoalType.quarterly =>
          '${m.quarterNumber(quarter: g.quarter!)} · ${g.year}',
        GoalType.monthly => DateFormat.yMMM(
          Localizations.localeOf(context).languageCode,
        ).format(period.start),
        GoalType.weekly =>
          '${shortDate(context, period.start)} – ${shortDate(context, period.end, year: true)}',
      };
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 36),
      children: [
        Panel([
          Row(
            children: [
              Expanded(
                child: Text(
                  r.goals,
                  style: note(
                    context,
                  ).copyWith(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              Flexible(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: period,
                ),
              ),
            ],
          ),
          if (count > 0) ...[
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, c) {
                final dial = EvolveDial(
                  value: report.completed / count,
                  diameter: 128,
                );
                if (c.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(14) > 18) {
                  return Column(children: [dial, legend]);
                }
                return Row(
                  children: [
                    dial,
                    const SizedBox(width: 20),
                    Expanded(child: legend),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            Text(
              r.ofTotal(done: report.completed, total: count),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
          ] else
            Text(m.noData),
          Text(r.planned, style: note(context)),
        ], tint: context.signal),
        if (count > 0 || report.groups[GoalPhase.upcoming]!.isNotEmpty) ...[
          section(context, m.myGoals),
          Panel([
            for (final e in phases.entries)
              if (report.groups[e.key]!.isNotEmpty)
                ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: Icon(Icons.circle, color: e.value.$2, size: 10),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          e.value.$1,
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Text(
                        '${report.groups[e.key]!.length}',
                        style: note(context),
                      ),
                    ],
                  ),
                  children: [
                    for (final g in report.groups[e.key]!)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: statLine(context, g.title, plannedPeriod(g)),
                      ),
                  ],
                ),
          ], inset: 5),
        ],
        if (count > 0) ...[
          if (ordered.isNotEmpty) ...[
            section(context, r.timeline),
            Panel([
              for (final key in ordered)
                MetricBar(
                  selected == null ? '$key' : m.quarterNumber(quarter: key),
                  '${byPeriod[key]!.where((g) => g.status == GoalStatus.completed).length} / ${byPeriod[key]!.length}',
                  byPeriod[key]!
                          .where((g) => g.status == GoalStatus.completed)
                          .length /
                      byPeriod[key]!.length,
                  context.signal,
                ),
            ]),
          ],
          section(context, r.categories),
          Panel(categoryRows),
          const SizedBox(height: 18),
          Panel([
            ReportLink(
              LucideIcons.chartNoAxesCombined,
              r.performance,
              () => openReport(
                context,
                r.performance,
                _History(selected, widget.today),
              ),
            ),
          ], inset: 4),
        ],
      ],
    );
  }
}

class _History extends ConsumerWidget {
  const _History(this.year, this.today);
  final int? year;
  final DateTime today;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pro = ref.watch(settingsProvider.select((s) => s.isPro));
    final selected = pro ? year : null;
    final report = GoalReport(
      ref.watch(macroGoalsProvider).goals,
      today,
      year: selected,
    );
    if (report.eligible.isEmpty) {
      return Center(child: Text(context.t.macroGoals.noData));
    }
    return MacroGoalsStatsView(
      stats: computeMacroGoalsStats(
        report.eligible,
        selected?.toString() ?? 'all',
      ),
      year: selected,
    );
  }
}
