import 'dart:math' as math;

import '../models/goal.dart';
import '../models/macro_goal.dart';
import 'calendar_days.dart';
import 'macro_goal_calendar.dart';
import 'private_analytics.dart' show dateKey;

enum HabitGroup { active, archived, upcoming }

HabitGroup habitGroup(Goal habit, DateTime today) {
  if (habit.isActiveOn(today)) return HabitGroup.active;
  final end = habit.endDate;
  if (end != null && shiftDays(end, 0).isBefore(shiftDays(today, 0))) {
    return HabitGroup.archived;
  }
  return HabitGroup.upcoming;
}

enum Span { week, month, quarter, year, all, custom }

class ReportWindow {
  const ReportWindow(this.start, this.end);
  final DateTime start, end;

  static DateTime _utc(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day);
  int get length => _utc(end).difference(_utc(start)).inDays + 1;
  ReportWindow get previous =>
      ReportWindow(shiftDays(start, -length), shiftDays(start, -1));
  Iterable<DateTime> get days sync* {
    for (var d = start; !d.isAfter(end); d = shiftDays(d, 1)) {
      yield d;
    }
  }

  static ReportWindow resolve(
    Span span,
    DateTime today,
    DateTime earliest, [
    ReportWindow? custom,
  ]) {
    final end = shiftDays(today, 0);
    if (span == Span.custom && custom != null) return custom;
    return ReportWindow(switch (span) {
      Span.week => shiftDays(end, -6),
      Span.quarter => shiftDays(end, -89),
      Span.year => DateTime(end.year),
      Span.all => earliest.isBefore(end) ? shiftDays(earliest, 0) : end,
      _ => shiftDays(end, -29),
    }, end);
  }
}

enum Outcome { done, missed, unlogged, skipped, unknown, pending }

class Tally {
  int done = 0, missed = 0, unlogged = 0, skipped = 0, unknown = 0, pending = 0;
  int get total => done + missed + unlogged;
  int? get rate => total == 0 ? null : (100 * done / total).round();
  int? change(Tally previous) =>
      rate == null || previous.rate == null ? null : rate! - previous.rate!;
  void add(Outcome value) {
    switch (value) {
      case Outcome.done:
        done++;
      case Outcome.missed:
        missed++;
      case Outcome.unlogged:
        unlogged++;
      case Outcome.skipped:
        skipped++;
      case Outcome.unknown:
        unknown++;
      case Outcome.pending:
        pending++;
    }
  }

  void merge(Tally other) {
    done += other.done;
    missed += other.missed;
    unlogged += other.unlogged;
    skipped += other.skipped;
    unknown += other.unknown;
    pending += other.pending;
  }
}

class HabitResult {
  HabitResult(this.habit);
  final Goal habit;
  final current = Tally(), previous = Tally();
  final days = <DateTime, Outcome>{};
  int run = 0, best = 0, record = 0;
  int? get change => current.change(previous);
}

/// One source of truth for both data modes. Stored outcomes take precedence
/// over inferred weekday schedules (a schedule edit doesn't erase an old log).
class HabitReport {
  final ReportWindow window;
  final List<HabitResult> rows = [];
  final current = Tally(), previous = Tally();
  final daily = <DateTime, Tally>{};
  final weekdays = List.generate(7, (_) => Tally());
  HabitReport({
    required this.window,
    required DateTime today,
    required Iterable<Goal> habits,
    required Map<String, Map<String, String>> logs,
    Map<String, Set<DateTime>> unresolved = const {},
    bool compare = true,
    bool includeEarlierRun = false,
  }) {
    final now = shiftDays(today, 0);
    final first = compare ? window.previous.start : window.start;
    final keys = <DateTime, String>{};
    for (final day in window.days) {
      daily[day] = Tally();
    }
    for (final habit in habits) {
      final row = HabitResult(habit);
      rows.add(row);
      final start = shiftDays(habit.startDate, 0);
      final end = habit.endDate == null ? now : shiftDays(habit.endDate!, 0);
      int periodRun = 0;
      for (
        var d = includeEarlierRun || first.isBefore(start) ? start : first;
        !d.isAfter(window.end) && !d.isAfter(now) && !d.isAfter(end);
        d = shiftDays(d, 1)
      ) {
        final status = logs[keys.putIfAbsent(d, () => dateKey(d))]?[habit.id];
        if (status == null && !habit.isScheduledOn(d)) continue;
        final value = switch (status) {
          'done' => Outcome.done,
          'missed' => Outcome.missed,
          'skipped' => Outcome.skipped,
          _ when unresolved[habit.id]?.contains(d) == true => Outcome.unknown,
          _ when d == now => Outcome.pending,
          _ => Outcome.unlogged,
        };
        if (value == Outcome.done) {
          row.record = math.max(row.record, ++row.run);
        } else if (value == Outcome.missed || value == Outcome.unlogged) {
          row.run = 0;
        }
        if (d.isBefore(window.start)) {
          if (!d.isBefore(first)) row.previous.add(value);
          continue;
        }
        row.current.add(value);
        row.days[d] = value;
        daily[d]!.add(value);
        weekdays[d.weekday - 1].add(value);
        if (value == Outcome.done) {
          row.best = math.max(row.best, ++periodRun);
        } else if (value == Outcome.missed || value == Outcome.unlogged) {
          periodRun = 0;
        }
      }
      current.merge(row.current);
      previous.merge(row.previous);
    }
  }

  /// Combine counts before dividing so sparse days aren't given extra weight.
  List<({DateTime start, DateTime end, Tally counts})> buckets([
    int limit = 31,
  ]) {
    final days = daily.keys.toList();
    final size = math.max(1, (days.length / limit).ceil());
    return [
      for (var i = 0; i < days.length; i += size)
        (
          start: days[i],
          end: days[math.min(days.length, i + size) - 1],
          counts: daily.values
              .skip(i)
              .take(size)
              .fold(Tally(), (total, t) => total..merge(t)),
        ),
    ];
  }
}

enum GoalPhase { completed, active, overdue, failed, upcoming }

GoalPhase phaseOf(MacroGoal goal, DateTime today) {
  final day = DateTime.utc(today.year, today.month, today.day);
  final period = macroGoalPeriodRange(
    type: goal.type.name,
    year: goal.year,
    quarter: goal.quarter,
    month: goal.month,
    week: goal.weekNumber,
  );
  if (period != null && period.start.isAfter(day)) return GoalPhase.upcoming;
  return switch (goal.status) {
    GoalStatus.completed => GoalPhase.completed,
    GoalStatus.failed => GoalPhase.failed,
    GoalStatus.active when period != null && period.end.isBefore(day) =>
      GoalPhase.overdue,
    _ => GoalPhase.active,
  };
}

class GoalReport {
  final groups = {for (final p in GoalPhase.values) p: <MacroGoal>[]};
  final eligible = <MacroGoal>[];
  GoalReport(Iterable<MacroGoal> goals, DateTime today, {int? year}) {
    for (final g in goals) {
      if (year != null && g.year != year) continue;
      final phase = phaseOf(g, today);
      groups[phase]!.add(g);
      if (phase != GoalPhase.upcoming) eligible.add(g);
    }
  }
  int get completed => groups[GoalPhase.completed]!.length;
  int? get rate =>
      eligible.isEmpty ? null : (100 * completed / eligible.length).round();
}
