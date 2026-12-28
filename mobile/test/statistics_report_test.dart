import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mattioli_os/core/statistics_report.dart';
import 'package:mattioli_os/core/private_analytics.dart' show dateKey;
import 'package:mattioli_os/models/goal.dart';
import 'package:mattioli_os/models/macro_goal.dart';

DateTime d(int day) => DateTime(2026, 1, day);
Goal habit({int start = 1, int? end, List<int>? weekdays}) => Goal(
  id: 'h',
  title: 'Reading',
  color: Colors.amber,
  startDate: d(start),
  endDate: end == null ? null : d(end),
  frequencyDays: weekdays,
);
HabitReport report(
  Goal goal,
  Map<int, String> events, {
  int start = 1,
  int today = 8,
  Set<int> errors = const {},
}) => HabitReport(
  window: ReportWindow(d(start), d(today)),
  today: d(today),
  habits: [goal],
  logs: {
    for (final e in events.entries) dateKey(d(e.key)): {'h': e.value},
  },
  unresolved: {'h': errors.map(d).toSet()},
  includeEarlierRun: true,
);

void main() {
  test('weekdays affect sessions, never active status', () {
    final monday = habit(weekdays: [1]);
    expect(habitGroup(monday, d(11)), HabitGroup.active);
    final r = report(monday, {5: 'done'}, start: 5, today: 11);
    expect(r.current.rate, 100);
    expect(r.daily[d(6)]!.rate, isNull);
    expect(r.current.total, 1);
    expect(r.weekdays.first.done, 1);
  });
  test('missed and unlogged remain separate, today stays pending', () {
    final t = report(habit(), {
      1: 'done',
      2: 'done',
      3: 'done',
      4: 'missed',
      6: 'done',
    }).current;
    expect([t.done, t.missed, t.unlogged, t.pending, t.rate], [4, 1, 2, 1, 57]);
  });
  test('skips and known verification gaps cannot dilute completion', () {
    final r = report(
      habit(),
      {1: 'done', 2: 'skipped', 4: 'done'},
      today: 5,
      errors: {3, 4},
    );
    expect([r.current.rate, r.current.unknown, r.current.skipped], [100, 1, 1]);
    expect(r.rows.single.run, 2);
    expect(r.daily[d(3)]!.rate, isNull);
  });
  test(
    'archived rate stops changing, end day counts, future dates excluded',
    () {
      final g = habit(end: 2);
      expect(habitGroup(g, d(2)), HabitGroup.active);
      expect(habitGroup(g, d(3)), HabitGroup.archived);
      expect(habitGroup(habit(start: 9), d(8)), HabitGroup.upcoming);
      expect(report(g, {2: 'done', 3: 'done'}, today: 25).current.rate, 50);
      expect(report(habit(start: 9), {}).current.rate, isNull);
    },
  );
  test(
    'old logs survive weekday edits and partial windows preserve streaks',
    () {
      final r = report(
        habit(weekdays: [1, 3]),
        {3: 'done', 5: 'done', 7: 'done'},
        start: 5,
        today: 8,
      );
      expect(r.previous.done, 1);
      expect(r.rows.single.run, 3);
      expect(r.rows.single.best, 2);
      expect(r.rows.single.record, 3);
      expect(r.current.total, 2);
    },
  );
  test('custom ranges and prior periods are consecutive across DST', () {
    final w = ReportWindow.resolve(Span.month, DateTime(2026, 4, 10), d(1));
    expect(w.length, 30);
    expect(w.previous.length, 30);
    expect(w.previous.end, DateTime(2026, 3, 11));
    expect(w.days.length, 30);
    expect(ReportWindow.resolve(Span.custom, d(25), d(1), w), same(w));
  });
  test('buckets use counts and leave fully empty periods unscored', () {
    final r = report(habit(start: 7), {7: 'done'}, today: 10);
    final b = r.buckets(2);
    expect(b.first.counts.rate, isNull);
    expect(b.last.counts.rate, 33);
    expect(b.last.end, d(10));
  });
  test(
    'planned periods classify overdue and upcoming without changing saved goals',
    () {
      MacroGoal make(int? month, GoalStatus status) => MacroGoal(
        id: '$month',
        title: 'Goal',
        status: status,
        type: month == null ? GoalType.lifetime : GoalType.monthly,
        month: month,
        year: month == null ? null : 2026,
        createdAt: d(1),
      );
      final goals = [
        make(1, GoalStatus.active),
        make(2, GoalStatus.active),
        make(3, GoalStatus.active),
        make(null, GoalStatus.completed),
        make(1, GoalStatus.failed),
      ];
      final r = GoalReport(goals, DateTime(2026, 2, 28));
      for (final phase in GoalPhase.values) {
        expect(r.groups[phase], hasLength(1));
      }
      expect(goals.first.status, GoalStatus.active);
      expect(r.rate, 25);
      expect(GoalReport(goals, DateTime(2026, 2, 28), year: 2026).rate, 0);
    },
  );
}
