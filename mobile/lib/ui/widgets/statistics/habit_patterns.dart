import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/calendar_days.dart';
import '../../../core/private_analytics.dart' show dateKey;
import '../../../core/statistics_report.dart';
import '../../../core/theme.dart';
import '../../../i18n/translations.g.dart';
import '../../../providers/mood_provider.dart';
import '../../kit/evolve_surface.dart';
import 'report_components.dart';
import '../target_ring.dart';

String weekdayName(BuildContext context, int index) => DateFormat.EEEE(
  Localizations.localeOf(context).languageCode,
).format(DateTime(2024, 1, 1 + index));

/// Patterns are descriptive. Compare only observed groups with enough days
/// on both sides. Never compare a scheduled day to a day off.
class HabitPatterns extends ConsumerWidget {
  const HabitPatterns(this.report, {super.key, this.full = false});
  final HabitReport report;
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = context.t.reports;
    final s = context.t.statistics;
    final days = report.weekdays;
    final messages = <String>[];
    final candidates = [
      for (var i = 0; i < 7; i++)
        if (report.daily.entries
                .where((e) => e.key.weekday == i + 1 && e.value.total > 0)
                .length >=
            3)
          i,
    ]..sort((a, b) => days[b].rate!.compareTo(days[a].rate!));
    final changes =
        report.rows
            .where(
              (row) =>
                  row.current.total >= 5 &&
                  row.previous.total >= 5 &&
                  row.change!.abs() >= 10,
            )
            .toList()
          ..sort((a, b) => b.change!.abs().compareTo(a.change!.abs()));
    for (final row in changes.take(3)) {
      messages.add(
        r.change(
          name: row.habit.title,
          before: row.previous.rate!,
          after: row.current.rate!,
        ),
      );
    }
    if (candidates.length >= 2 &&
        days[candidates.first].rate! - days[candidates.last].rate! >= 10) {
      for (final i in [candidates.first, candidates.last]) {
        messages.add(
          '${i == candidates.first ? s.strongestDay : s.weakestDay} · ${r.pattern(day: weekdayName(context, i), rate: days[i].rate!, n: days[i].total)}',
        );
      }
    }
    Widget message(String text, IconData icon) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: context.signal, size: 19),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                height: 1.42,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
    final overview = Panel([
      if (messages.isEmpty)
        Text(
          report.current.total < 10 ? r.moreData : r.stable,
          style: note(context),
        ),
      for (final m in messages.take(full ? 5 : 2))
        message(m, LucideIcons.sparkles),
      if (full &&
          changes.any(
            (row) =>
                row.change! < 0 &&
                row.habit.reminderTime == null &&
                !row.habit.isVerified,
          ))
        message(r.tip, LucideIcons.bell),
    ], tint: context.signal);
    if (!full) return overview;
    final moods = ref.watch(dailyMoodsProvider);
    final associations = <String>[];
    for (final energy in [false, true]) {
      final high = Tally(), low = Tally();
      int a = 0, b = 0;
      for (final e in report.daily.entries) {
        final mood = moods[dateKey(e.key)];
        if (mood == null || e.value.total == 0) continue;
        final score = energy ? mood.energyScore : mood.moodScore;
        if (score >= 6) {
          high.merge(e.value);
          a++;
        }
        if (score < 4) {
          low.merge(e.value);
          b++;
        }
      }
      if (a >= 5 && b >= 5) {
        associations.add(
          r.mood(
            label: energy ? s.energy : s.mood,
            high: high.rate!,
            a: a,
            low: low.rate!,
            b: b,
          ),
        );
      }
    }
    final pairs = <String>[];
    for (final (i, row) in report.rows.indexed) {
      if (pairs.length >= 3) break;
      if (row.current.total < 10) continue;
      for (final other in report.rows.skip(i + 1)) {
        if (other.current.total < 10) continue;
        final withOther = Tally(), withoutOther = Tally();
        for (final e in row.days.entries) {
          final status = other.days[e.key];
          if (status == Outcome.done) {
            withOther.add(e.value);
          } else if (status == Outcome.missed || status == Outcome.unlogged) {
            withoutOther.add(e.value);
          }
        }
        if (withOther.total >= 5 &&
            withoutOther.total >= 5 &&
            withOther.change(withoutOther)!.abs() >= 20) {
          pairs.add(
            r.pair(
              name: row.habit.title,
              both: withOther.done,
              count: withOther.total,
              other: other.habit.title,
              baseline: withoutOther.rate!,
            ),
          );
          break;
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (messages.isNotEmpty) overview,
        section(context, r.weekday),
        WeekdayBars(report),
        section(context, s.moodEnergy),
        Panel([
          for (final m in associations) message(m, LucideIcons.heartPulse),
          if (associations.isEmpty)
            Text(s.notEnoughDataForCorrelationAnalysis, style: note(context)),
          const SizedBox(height: 8),
          Text(r.evidence, style: note(context)),
        ]),
        if (pairs.isNotEmpty) ...[
          section(context, s.correlationAnalysis),
          Panel([
            for (final m in pairs) message(m, LucideIcons.link2),
            Text(r.evidence, style: note(context)),
          ]),
        ],
      ],
    );
  }
}

class WeekdayBars extends StatelessWidget {
  const WeekdayBars(this.report, {super.key});
  final HabitReport report;
  @override
  Widget build(BuildContext context) => Panel([
    for (final (i, count) in report.weekdays.indexed)
      MetricBar(
        weekdayName(context, i),
        count.total == 0
            ? '—'
            : '${count.done}/${count.total}   ${percent(count.rate)}',
        count.total == 0 ? null : count.done / count.total,
        context.signal,
      ),
  ]);
}

/// Month paging keeps all-time history bounded even after years of use.
class ActivityCalendar extends StatefulWidget {
  const ActivityCalendar(
    this.report, {
    super.key,
    this.amounts = const {},
    this.unit = '',
  });
  final Map<DateTime, double> amounts;
  final String unit;
  final HabitReport report;
  @override
  State<ActivityCalendar> createState() => _ActivityCalendarState();
}

class _ActivityCalendarState extends State<ActivityCalendar> {
  late DateTime day = widget.report.window.end;
  @override
  void didUpdateWidget(ActivityCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final w = widget.report.window;
    if (day.isAfter(w.end) || day.isBefore(w.start)) day = w.end;
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.report.window;
    final first = DateTime(day.year, day.month);
    final next = DateTime(day.year, day.month + 1);
    final offset = first.weekday - 1;
    final lang = Localizations.localeOf(context).languageCode;
    final muted = context.appColors.mutedForeground;
    final text = context.t.statistics;
    final r = context.t.reports;
    String describe(Tally t) {
      if (widget.report.rows.length == 1) {
        if (t.done == 1) return text.completed;
        if (t.missed == 1) return text.missed;
        if (t.unlogged == 1) return r.unlogged;
        if (t.unknown == 1) return r.unknown;
        if (t.skipped == 1) return text.skipped;
        if (t.pending == 1) return context.t.a11y.statusPending;
      }
      return [
        if (t.total != 0) '${text.completed} ${t.done}',
        if (t.missed > 0) '${text.missed} ${t.missed}',
        if (t.unlogged > 0) '${r.unlogged} ${t.unlogged}',
        if (t.skipped > 0) '${text.skipped} ${t.skipped}',
        if (t.unknown > 0) '${r.unknown} ${t.unknown}',
        if (t.pending > 0) '${t.pending} ${context.t.a11y.statusPending}',
      ].join(' · ');
    }

    Widget cell(DateTime d) {
      final t = widget.report.daily[d];
      if (d.month != day.month) return const SizedBox.shrink();
      if (t == null) {
        return ExcludeSemantics(
          child: Center(
            child: FittedBox(
              child: Text(
                '${d.day}',
                style: note(
                  context,
                ).copyWith(color: muted.withValues(alpha: .5)),
              ),
            ),
          ),
        );
      }
      final desc = describe(t);
      final tint = t.done > 0
          ? context.signal
          : t.missed > 0
          ? context.appColors.destructive
          : t.unlogged > 0
          ? muted
          : context.signal;
      final bg = Color.alphaBlend(
        tint.withValues(
          alpha: t.total == 0
              ? 0
              : t.done == 0
              ? .14
              : .18 + .82 * t.done / t.total,
        ),
        context.appColors.card,
      );
      return Semantics(
        label: '${shortDate(context, d)} $desc',
        selected: day == d,
        button: true,
        child: GestureDetector(
          onTap: () => setState(() => day = d),
          child: Container(
            margin: const EdgeInsets.all(2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(9),
              border: day == d
                  ? Border.all(color: context.appColors.foreground, width: 2)
                  : null,
            ),
            child: FittedBox(
              child: Text(
                '${d.day}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: desc.isEmpty
                      ? muted
                      : bg.computeLuminance() > .18
                      ? Colors.black
                      : Colors.white,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final selected = describe(widget.report.daily[day]!);
    final amount = widget.amounts[day];
    return Panel([
      Row(
        children: [
          IconButton(
            tooltip: MaterialLocalizations.of(context).previousMonthTooltip,
            onPressed: first.isAfter(w.start)
                ? () => setState(() => day = shiftDays(first, -1))
                : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              DateFormat.yMMMM(lang).format(day),
              style: const TextStyle(fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            tooltip: MaterialLocalizations.of(context).nextMonthTooltip,
            onPressed: next.isAfter(w.end)
                ? null
                : () => setState(() => day = next),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Center(
                child: Text(
                  DateFormat.E(lang).format(DateTime(2024, 1, i + 1)),
                  style: note(context).copyWith(fontSize: 10),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 6),
      for (var i = 0; i < offset + shiftDays(next, -1).day; i += 7)
        Row(
          children: [
            for (var j = 0; j < 7; j++)
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: cell(shiftDays(first, i + j - offset)),
                ),
              ),
          ],
        ),
      const SizedBox(height: 12),
      Text(
        '${shortDate(context, day)} · ${selected.isEmpty ? "—" : selected}'
        '${amount == null ? "" : " · ${formatTargetAmount(amount)} ${widget.unit}"}',
        style: note(context),
        textAlign: TextAlign.center,
      ),
    ]);
  }
}
