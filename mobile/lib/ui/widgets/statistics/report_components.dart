import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/statistics_report.dart';
import '../../../core/theme.dart';
import '../../../i18n/translations.g.dart';
import '../../kit/evolve_sheet.dart';
import '../../kit/evolve_surface.dart';

String shortDate(BuildContext context, DateTime date, {bool year = false}) {
  final lang = Localizations.localeOf(context).languageCode;
  return (year ? DateFormat.yMMMd(lang) : DateFormat.MMMd(lang)).format(date);
}

String percent(int? value) => value == null ? '—' : '$value%';

TextStyle note(BuildContext context) => TextStyle(
  color: context.appColors.mutedForeground,
  fontSize: 13,
  height: 1.35,
  fontWeight: FontWeight.w500,
);

Widget section(
  BuildContext context,
  String title, {
  String? link,
  VoidCallback? onTap,
}) {
  return Padding(
    padding: const EdgeInsets.only(top: 21, bottom: 9),
    child: Row(
      children: [
        Expanded(
          flex: 2,
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                color: context.appColors.foreground,
                fontWeight: FontWeight.w600,
                fontSize: 20,
                letterSpacing: -.6,
              ),
            ),
          ),
        ),
        if (link != null)
          Flexible(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: onTap,
                style: TextButton.styleFrom(
                  foregroundColor: context.signal,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(link),
              ),
            ),
          ),
      ],
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel(this.children, {super.key, this.inset = 16, this.tint});
  final List<Widget> children;
  final double inset;
  final Color? tint;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: context.panel(tint: tint),
    padding: EdgeInsets.all(inset),
    child: Material(
      type: MaterialType.transparency,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: context.appColors.foreground),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

class ReportLink extends StatelessWidget {
  const ReportLink(
    this.icon,
    this.label,
    this.onTap, {
    this.value,
    this.color,
    super.key,
  });
  final IconData icon;
  final String label;
  final String? value;
  final Color? color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      horizontalTitleGap: 10,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      leading: Icon(icon, color: color ?? context.signal, size: 20),
      title: Text(
        label,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value != null) Text(value!, style: note(context)),
          const SizedBox(width: 5),
          Icon(
            Icons.chevron_right_rounded,
            size: 21,
            color: context.appColors.mutedForeground,
          ),
        ],
      ),
      onTap: onTap,
    ),
  );
}

class PeriodButton extends StatelessWidget {
  const PeriodButton(this.label, this.onTap, {super.key});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: context.signal,
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 6),
    ),
    onPressed: onTap,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(LucideIcons.calendarDays, size: 16),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 5),
        const Icon(LucideIcons.chevronDown, size: 15),
      ],
    ),
  );
}

Future<T?> selectionSheet<T>(
  BuildContext context,
  String title,
  Map<T, String> values,
  T selected, {
  bool Function(T)? locked,
}) {
  return showEvolveSheet<T>(
    context: context,
    title: title,
    itemsBuilder: (sheet) => [
      EvolveListSection(
        children: [
          for (final option in values.entries)
            EvolveListRow(
              leading: Icon(
                LucideIcons.calendarDays,
                size: 19,
                color: context.signal,
              ),
              title: option.value,
              selected: option.key == selected,
              trailing: locked?.call(option.key) == true
                  ? Icon(
                      LucideIcons.lock,
                      size: 16,
                      color: context.appColors.mutedForeground,
                    )
                  : null,
              onTap: () => Navigator.pop(sheet, option.key),
            ),
        ],
      ),
    ],
  );
}

class ChangePill extends StatelessWidget {
  const ChangePill(this.change, {super.key});
  final int change;
  @override
  Widget build(BuildContext context) {
    final color = context.legibleTint(
      change > 0
          ? context.appColors.success
          : change < 0
          ? context.appColors.destructive
          : context.appColors.mutedForeground,
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: color.withValues(alpha: .11),
      ),
      child: Text(
        context.t.reports.delta(n: '${change > 0 ? "+" : ""}$change'),
        style: TextStyle(
          color: color,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class MetricBar extends StatelessWidget {
  const MetricBar(
    this.label,
    this.value,
    this.fraction,
    this.color, {
    super.key,
  });
  final String label, value;
  final double? fraction;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        LinearProgressIndicator(
          value: fraction ?? 0,
          minHeight: 6,
          color: color,
          backgroundColor: context.appColors.borderSubtle,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    ),
  );
}

Widget statLine(
  BuildContext context,
  String label,
  Object value, {
  Color? color,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        if (color != null) ...[
          Icon(Icons.circle, size: 9, color: color),
          const SizedBox(width: 9),
        ],
        Expanded(flex: 3, child: Text(label, style: note(context))),
        const SizedBox(width: 8),
        Flexible(
          flex: 2,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Text(
              '$value',
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    ),
  );
}

class ReportPage extends StatelessWidget {
  const ReportPage(this.title, this.child, {super.key});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: child,
        ),
      ),
    ),
  );
}

void openReport(BuildContext context, String title, Widget child) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => ReportPage(title, child)));
}

/// Interactive equal-time buckets. Blank dates and measured zero have
/// different marks. Directional rows keep chronology intact in RTL.
class ConsistencyChart extends StatefulWidget {
  const ConsistencyChart(this.report, {super.key, required this.tint});
  final HabitReport report;
  final Color tint;
  @override
  State<ConsistencyChart> createState() => _ConsistencyChartState();
}

class _ConsistencyChartState extends State<ConsistencyChart> {
  int? selected;
  @override
  void didUpdateWidget(ConsistencyChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report.window.start != widget.report.window.start ||
        oldWidget.report.window.end != widget.report.window.end) {
      selected = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final buckets = widget.report.buckets();
    final ink = widget.tint;
    final muted = context.appColors.mutedForeground;
    final longRange = widget.report.window.length > 365;
    String caption(int i) {
      final b = buckets[i];
      final dates = b.start == b.end
          ? shortDate(context, b.start, year: longRange)
          : '${shortDate(context, b.start, year: longRange)} – ${shortDate(context, b.end, year: longRange)}';
      return '$dates · ${percent(b.counts.rate)}${b.counts.total > 0 ? "  (${b.counts.done}/${b.counts.total})" : ""}';
    }

    return Column(
      children: [
        SizedBox(
          height: 108,
          child: LayoutBuilder(
            builder: (context, bounds) => GestureDetector(
              onHorizontalDragUpdate: (event) {
                final x = event.localPosition.dx / bounds.maxWidth;
                final position = Directionality.of(context) == TextDirection.rtl
                    ? 1 - x
                    : x;
                final i = (position * buckets.length).floor().clamp(
                  0,
                  buckets.length - 1,
                );
                if (i != selected) setState(() => selected = i);
              },
              child: Stack(
                children: [
                  for (final y in [-1.0, 0.0, 1.0])
                    Align(
                      alignment: Alignment(0, y),
                      child: Container(
                        height: 1,
                        color: muted.withValues(alpha: .12),
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (i, b) in buckets.indexed)
                        Expanded(
                          child: Semantics(
                            label: caption(i),
                            selected: selected == i,
                            button: true,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(
                                () => selected = selected == i ? null : i,
                              ),
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                  margin: EdgeInsets.symmetric(
                                    horizontal: buckets.length <= 10 ? 4 : 1.5,
                                  ),
                                  height: b.counts.rate == null
                                      ? 3
                                      : 5 + 1.02 * b.counts.rate!,
                                  constraints: const BoxConstraints(
                                    maxWidth: 32,
                                  ),
                                  decoration: BoxDecoration(
                                    color: b.counts.rate == null
                                        ? muted.withValues(alpha: .24)
                                        : b.counts.rate == 0
                                        ? context.appColors.destructive
                                        : null,
                                    gradient: b.counts.done == 0
                                        ? null
                                        : LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              ink.withValues(
                                                alpha:
                                                    selected == null ||
                                                        selected == i
                                                    ? 1
                                                    : .32,
                                              ),
                                              ink.withValues(
                                                alpha: selected == i
                                                    ? .95
                                                    : selected == null
                                                    ? .51
                                                    : .15,
                                              ),
                                            ],
                                          ),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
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
        ),
        const SizedBox(height: 9),
        if (selected != null)
          Text(
            caption(selected!),
            style: note(context).copyWith(color: ink),
            textAlign: TextAlign.center,
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final i in {
                0,
                if (buckets.length > 3) buckets.length ~/ 2,
                buckets.length - 1,
              })
                Flexible(
                  child: Text(
                    shortDate(
                      context,
                      i == buckets.length - 1
                          ? buckets.last.end
                          : buckets[i].start,
                      year: longRange,
                    ),
                    style: note(context).copyWith(fontSize: 11.5),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
