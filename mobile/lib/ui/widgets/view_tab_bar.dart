import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/goal_provider.dart';
import '../../i18n/translations.g.dart';
import '../kit/evolve_header.dart';
import '../../core/haptics.dart';

class ViewTabBar extends ConsumerWidget {
  const ViewTabBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentView = ref.watch(calendarViewProvider);

    const views = [
      CalendarView.month,
      CalendarView.week,
      CalendarView.year,
      CalendarView.vita,
    ];
    final names = context.t.common.calendarView;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: EvolveTabs(
        labels: [names.month, names.week, names.year, names.life],
        index: views.indexOf(currentView),
        onTap: (i) {
          ref.hapticSelection();
          ref.read(calendarViewProvider.notifier).setView(views[i]);
        },
      ),
    );
  }
}
