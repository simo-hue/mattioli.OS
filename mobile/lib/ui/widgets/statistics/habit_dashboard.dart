import 'package:evolve_targets/evolve_targets.dart' show TargetPeriod;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/calendar_days.dart';
import '../../../core/data_mode.dart';
import '../../../core/private_analytics.dart' show dateKey;
import '../../../core/statistics_report.dart';
import '../../../core/theme.dart';
import '../../../core/verification_wiring.dart';
import '../../../i18n/translations.g.dart';
import '../../../models/goal.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/goal_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../kit/evolve_spinner.dart';
import '../../kit/evolve_surface.dart';
import '../pro_features_modal.dart';
import '../target_ring.dart';
import 'habit_patterns.dart';
import 'report_components.dart';

enum HabitPage { overview, compare, archive, detail, history, insights }

typedef _Range = ({Span span, ReportWindow? custom});

/// A single range for the whole session, including shortcuts and pushed
/// reports. Archive browsing has its own lifetime range and never resets Today.
class _Period extends Notifier<_Range> {
  _Period(this.initial);
  final Span initial;
  @override
  _Range build() {
    ref.watch(activeDataModeProvider);
    ref.watch(authProvider.select((a) => a.userId));
    return (span: initial, custom: null);
  }

  void select(Span value, ReportWindow? range) {
    state = (span: value, custom: range);
  }
}

final _activePeriod = NotifierProvider<_Period, _Range>(
  () => _Period(Span.month),
);
final _archivePeriod = NotifierProvider.autoDispose<_Period, _Range>(
  () => _Period(Span.all),
);

void openHabitStatistics(
  BuildContext context,
  Goal habit,
  bool pro,
  DateTime today,
) {
  if (!pro) {
    ProFeaturesModal.show(context);
    return;
  }
  openReport(
    context,
    habit.title,
    HabitDashboard(
      today: today,
      page: HabitPage.detail,
      id: habit.id,
      archiveScope: habitGroup(habit, today) == HabitGroup.archived,
    ),
  );
}

// An unresolved fetch must never turn a user's entire history into misses.
final _loaded = FutureProvider.autoDispose<bool>((ref) async {
  ref.watch(activeDataModeProvider);
  ref.watch(authProvider.select((a) => a.userId));
  ref.watch(habitLogsProvider.select((logs) => logs.isEmpty));
  final habits = ref.watch(goalsProvider.notifier);
  final logs = ref.watch(habitLogsProvider.notifier);
  final loaded = await Future.wait([
    habits.ensureLoaded(),
    logs.ensureLoaded(),
  ]);
  return loaded.every((ok) => ok);
});

class HabitDashboard extends ConsumerStatefulWidget {
  const HabitDashboard({
    super.key,
    required this.today,
    this.id,
    this.periodKey,
    this.page = HabitPage.overview,
    this.archiveScope = false,
    this.tour = false,
  });
  final DateTime today;
  final String? id;
  final Key? periodKey;
  final HabitPage page;
  final bool archiveScope;
  final bool tour;
  @override
  ConsumerState<HabitDashboard> createState() => _HabitDashboardState();
}

class _HabitDashboardState extends ConsumerState<HabitDashboard> {
  NotifierProvider<_Period, _Range> get period =>
      widget.archiveScope ? _archivePeriod : _activePeriod;
  bool includeArchive = false;
  late final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(HabitDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tour && !oldWidget.tour && scroll.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients) scroll.jumpTo(0);
      });
    }
  }

  Map<Span, String> labels(BuildContext context) {
    final r = context.t.reports;
    return {
      Span.week: r.days(n: 7),
      Span.month: r.days(n: 30),
      Span.quarter: r.days(n: 90),
      Span.year: r.year,
      Span.all: r.all,
      Span.custom: r.custom,
    };
  }

  Future<void> choosePeriod(DateTime earliest, ReportWindow window) async {
    final choice = await selectionSheet(
      context,
      context.t.reports.period,
      labels(context),
      ref.read(period).span,
    );
    if (!mounted || choice == null) return;
    ReportWindow? custom;
    if (choice == Span.custom) {
      final selected = await showDateRangePicker(
        context: context,
        firstDate: earliest.isBefore(window.start) ? earliest : window.start,
        lastDate: widget.today,
        initialDateRange: DateTimeRange(start: window.start, end: window.end),
      );
      if (selected == null || !mounted) return;
      custom = ReportWindow(selected.start, selected.end);
    }
    ref.read(period.notifier).select(choice, custom);
  }

  void open(HabitPage page, String title) {
    openReport(
      context,
      title,
      HabitDashboard(
        today: widget.today,
        page: page,
        archiveScope: page == HabitPage.archive || widget.archiveScope,
        id: widget.id,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.t.reports;
    final s = context.t.statistics;
    final isPro = ref.watch(settingsProvider.select((s) => s.isPro));
    final today = widget.today;
    final (:span, :custom) = ref.watch(period);
    final page = widget.page;
    final all = ref.watch(goalsProvider);
    final logs = ref.watch(habitLogsProvider);
    final load = ref.watch(_loaded);
    final unresolved = ref.watch(couldNotVerifyDaysProvider);
    final archive = all
        .where((g) => habitGroup(g, today) == HabitGroup.archived)
        .toList();
    final upcoming = all
        .where((g) => habitGroup(g, today) == HabitGroup.upcoming)
        .toList();
    final active = all
        .where((g) => habitGroup(g, today) == HabitGroup.active)
        .toList();
    final history = page == HabitPage.history;
    final detail = widget.id != null;
    final selected = detail
        ? all.where((g) => g.id == widget.id).toList()
        : page == HabitPage.archive
        ? archive
        : history && includeArchive
        ? [...active, ...archive]
        : active;
    final earliest = (history ? all : selected).fold<DateTime>(
      today,
      (first, g) =>
          g.startDate.isBefore(first) ? shiftDays(g.startDate, 0) : first,
    );
    final archiveEnd =
        detail &&
            selected.isNotEmpty &&
            habitGroup(selected.first, today) == HabitGroup.archived
        ? selected.first.endDate
        : null;
    final window = ReportWindow.resolve(
      span,
      span == Span.all ? archiveEnd ?? today : today,
      earliest,
      custom,
    );
    final color = detail && selected.isNotEmpty
        ? Color.lerp(
            selected.first.color,
            context.legibleTint(selected.first.color),
            .32,
          )!
        : context.signal;
    final label = span == Span.custom
        ? '${shortDate(context, window.start, year: true)} – ${shortDate(context, window.end, year: true)}'
        : labels(context)[span]!;
    final picker = PeriodButton(
      label,
      () => choosePeriod(earliest, window),
      key: widget.periodKey,
    );
    if (detail && !isPro) {
      return Center(
        child: TextButton(
          onPressed: () => ProFeaturesModal.show(context),
          child: const Text('Evolve Pro'),
        ),
      );
    }
    final ready = load.asData?.value;
    final error = load.hasError || ready == false || unresolved.hasError;
    if (error || ready != true || unresolved.isLoading) {
      return ListView(
        children: [
          picker,
          if (error) ...[
            Text(context.t.genericErrorRetry),
            TextButton(
              onPressed: () async {
                await ref.read(goalsProvider.notifier).refresh();
                if (!context.mounted) return;
                ref.invalidate(habitLogsProvider);
                ref.invalidate(_loaded);
                ref.invalidate(couldNotVerifyDaysProvider);
              },
              child: Text(context.t.habits.retry),
            ),
          ] else
            const EvolveSpinner(),
        ],
      );
    }
    final report = HabitReport(
      window: window,
      today: today,
      habits: selected,
      logs: logs,
      unresolved: unresolved.requireValue,
      compare: span != Span.all,
      includeEarlierRun: detail,
    );
    final rows = report.rows;
    final overview = page == HabitPage.overview;
    final row = rows.firstOrNull;
    final archived =
        detail &&
        row != null &&
        habitGroup(row.habit, today) == HabitGroup.archived;
    final elements = <Widget>[];
    if (overview || page == HabitPage.detail) {
      elements.add(
        Panel([
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  r.consistency,
                  style: note(
                    context,
                  ).copyWith(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              Flexible(
                flex: 2,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: picker,
                ),
              ),
            ],
          ),
          if (report.current.total > 0) ...[
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  percent(report.current.rate),
                  style: const TextStyle(
                    fontSize: 52,
                    letterSpacing: -2.3,
                    height: 1.12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (report.current.change(report.previous) case final change?)
                  ChangePill(change),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              r.ofTotal(done: report.current.done, total: report.current.total),
              style: note(context),
            ),
            const SizedBox(height: 22),
            ConsistencyChart(report, tint: color),
          ] else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(r.noActivity),
            ),
          const SizedBox(height: 10),
          _Breakdown(report),
        ], tint: color),
      );
    } else {
      elements.add(
        Align(alignment: AlignmentDirectional.centerStart, child: picker),
      );
    }
    if (page == HabitPage.compare || page == HabitPage.archive || overview) {
      final sorted = rows.toList()
        ..sort(
          (a, b) => (b.current.rate ?? -1).compareTo(a.current.rate ?? -1),
        );
      final list = overview ? rows.take(3) : sorted;
      if (rows.isNotEmpty) {
        if (overview) {
          elements.add(
            section(
              context,
              r.active,
              link: r.seeAll,
              onTap: () => open(HabitPage.compare, r.compare),
            ),
          );
        }
        elements.add(
          Panel([
            for (final (i, result) in list.indexed) ...[
              if (i > 0)
                Divider(height: 1, color: context.appColors.borderSubtle),
              _HabitRow(
                result,
                pro: isPro,
                archived: page == HabitPage.archive,
                onTap: () =>
                    openHabitStatistics(context, result.habit, isPro, today),
              ),
            ],
          ], inset: 4),
        );
      } else if (!overview) {
        elements.add(Text(s.noHabitsFound));
      }
    }
    if (overview || page == HabitPage.detail) {
      if (detail && row != null) {
        final goal = row.habit;
        final target = goal.target;
        final progress = target == null
            ? null
            : ref.watch(habitProgressProvider);
        final effective = shiftDays(
          goal.targetEffectiveFrom ?? goal.startDate,
          0,
        );
        final amounts = <DateTime, double>{
          if (progress != null)
            for (final day in window.days)
              if (!day.isBefore(effective) && goal.isActiveOn(day))
                day: ?progress[dateKey(day)]?[goal.id],
        };
        final unit = target == null
            ? ''
            : targetUnitShortLabel(context.t, target.unit);
        final amount = amounts.values.fold(0.0, (a, b) => a + b);
        final targetPeriod = switch (target?.period) {
          TargetPeriod.day => r.perDay,
          TargetPeriod.week => context.t.macroGoals.types.weekly,
          TargetPeriod.month => context.t.macroGoals.types.monthly,
          null => '',
        };
        elements.add(
          section(context, archived ? r.archive : s.performanceEvolution),
        );
        elements.add(
          Panel([
            Text(
              '${shortDate(context, goal.startDate, year: true)}${goal.endDate == null ? "" : " – ${shortDate(context, goal.endDate!, year: true)}"}',
              style: note(context),
            ),
            if (!archived)
              statLine(
                context,
                window.end == today ? s.currentStreak2 : r.run,
                row.run,
              ),
            statLine(context, r.best, row.best),
            if (window.start.isAfter(shiftDays(goal.startDate, 0)))
              statLine(context, r.record, row.record),
            if (target != null) ...[
              statLine(
                context,
                '${r.target} · $targetPeriod',
                '${target.isLimit ? "≤" : "≥"} ${formatTargetAmount(target.amount)} $unit',
              ),
              statLine(
                context,
                goal.targetEffectiveFrom != null &&
                        effective.isAfter(window.start)
                    ? r.periodAmount
                    : r.amount,
                amounts.isEmpty
                    ? '—'
                    : '${formatTargetAmount((amount * 100).round() / 100)} $unit',
              ),
            ],
          ]),
        );
        elements.add(section(context, r.history));
        elements.add(ActivityCalendar(report, amounts: amounts, unit: unit));
        elements.add(section(context, r.weekday));
        elements.add(WeekdayBars(report));
      }
      if (!archived && rows.isNotEmpty) {
        elements.add(
          section(
            context,
            r.insights,
            link: r.seeAll,
            onTap: () => open(HabitPage.insights, r.insights),
          ),
        );
        elements.add(HabitPatterns(report));
      }
      if (overview) {
        elements.add(const SizedBox(height: 18));
        elements.add(
          Panel([
            ReportLink(
              LucideIcons.calendarDays,
              r.history,
              () => open(HabitPage.history, r.history),
            ),
            if (archive.isNotEmpty)
              ReportLink(
                LucideIcons.archive,
                r.archive,
                () => open(HabitPage.archive, r.archive),
                value: '${archive.length}',
              ),
            if (upcoming.isNotEmpty)
              ExpansionTile(
                title: Text(r.upcoming),
                children: [
                  for (final g in upcoming)
                    statLine(
                      context,
                      g.title,
                      shortDate(context, g.startDate, year: true),
                    ),
                ],
              ),
          ], inset: 6),
        );
      }
    }
    if (history) {
      if (archive.isNotEmpty) {
        elements.add(
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(r.past),
            value: includeArchive,
            onChanged: (v) => setState(() => includeArchive = v),
          ),
        );
      }
      elements.add(ActivityCalendar(report));
      elements.add(_Breakdown(report));
    }
    if (page == HabitPage.insights) {
      elements.add(HabitPatterns(report, full: true));
    }
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 36),
      children: elements,
    );
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown(this.report);
  final HabitReport report;
  @override
  Widget build(BuildContext context) {
    final t = report.current;
    final s = context.t.statistics;
    final r = context.t.reports;
    final prev = report.window.previous;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      minTileHeight: 40,
      shape: const Border(),
      collapsedShape: const Border(),
      title: Text(
        s.habitDetails,
        style: note(
          context,
        ).copyWith(color: context.signal, fontWeight: FontWeight.w600),
      ),
      children: [
        statLine(context, s.completed, t.done),
        statLine(context, s.missed, t.missed),
        statLine(context, r.unlogged, t.unlogged),
        statLine(context, s.skipped, t.skipped),
        if (t.unknown > 0) statLine(context, r.unknown, t.unknown),
        if (t.pending > 0)
          statLine(context, context.t.a11y.statusPending, t.pending),
        if (report.previous.total > 0)
          statLine(
            context,
            '${r.previous}\n${shortDate(context, prev.start)} – ${shortDate(context, prev.end)}',
            percent(report.previous.rate),
          ),
        const SizedBox(height: 8),
        Text(r.explain, style: note(context)),
        const SizedBox(height: 8),
        Text(r.schedule, style: note(context)),
      ],
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow(
    this.result, {
    required this.onTap,
    required this.pro,
    required this.archived,
  });
  final HabitResult result;
  final VoidCallback onTap;
  final bool pro, archived;
  @override
  Widget build(BuildContext context) {
    final goal = result.habit;
    final ink = Color.lerp(goal.color, context.legibleTint(goal.color), .32)!;
    final count = result.current;
    final change = result.change;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 33,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: CircularProgressIndicator(
                        value: count.total == 0 ? 0 : count.done / count.total,
                        strokeCap: StrokeCap.round,
                        strokeWidth: 3.5,
                        color: ink,
                        backgroundColor: ink.withValues(alpha: .13),
                      ),
                    ),
                    Icon(
                      archived
                          ? LucideIcons.archive
                          : count.total == 0
                          ? LucideIcons.minus
                          : LucideIcons.check,
                      size: 15,
                      color: ink,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.appColors.foreground,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      archived
                          ? '${shortDate(context, goal.startDate, year: true)} – ${shortDate(context, goal.endDate!, year: true)}'
                          : count.total == 0
                          ? context.t.macroGoals.noData
                          : context.t.reports.ofTotal(
                              done: count.done,
                              total: count.total,
                            ),
                      style: note(context).copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    percent(count.rate),
                    style: TextStyle(
                      color: context.appColors.foreground,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  if (change != null && !archived)
                    Text(
                      context.t.reports.delta(
                        n: '${change > 0 ? "+" : ""}$change',
                      ),
                      style: note(context).copyWith(
                        fontSize: 12,
                        color: change == 0
                            ? null
                            : context.legibleTint(
                                change > 0
                                    ? context.appColors.success
                                    : context.appColors.destructive,
                              ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 5),
              Icon(
                pro ? Icons.chevron_right_rounded : LucideIcons.lock,
                size: pro ? 19 : 14,
                color: context.appColors.mutedForeground,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
