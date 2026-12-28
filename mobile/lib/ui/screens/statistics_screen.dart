import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/haptics.dart';
import '../../core/theme.dart';
import '../../i18n/translations.g.dart';
import '../../providers/tutorial_provider.dart';
import '../kit/evolve_header.dart';
import '../kit/evolve_surface.dart';
import '../widgets/statistics/habit_dashboard.dart';
import '../widgets/statistics/goal_dashboard.dart';
import '../widgets/tutorial_overlay.dart';

class StatisticsScreen extends ConsumerStatefulWidget {
  final bool isActive, goals;
  final ValueChanged<bool>? onSection;
  final DateTime? today;
  final VoidCallback? onFinishTutorial, onSkipTutorial;
  const StatisticsScreen({
    super.key,
    required this.isActive,
    this.goals = false,
    this.onSection,
    this.today,
    this.onFinishTutorial,
    this.onSkipTutorial,
  });
  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen>
    with AutomaticKeepAliveClientMixin {
  final switchKey = GlobalKey(), periodKey = GlobalKey();
  late bool goals = widget.goals;
  @override
  bool get wantKeepAlive => true;
  @override
  void didUpdateWidget(StatisticsScreen old) {
    super.didUpdateWidget(old);
    if (old.goals != widget.goals) goals = widget.goals;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tour =
        widget.isActive &&
        ref.watch(goalsTutorialProvider) &&
        !ref.watch(statsTutorialProvider);
    final copy = context.t.tutorial;
    final colors = context.appColors;
    final today = widget.today ?? DateUtils.dateOnly(DateTime.now());
    final showGoals = !tour && goals;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          AbsorbPointer(
            absorbing: tour,
            child: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: colors.foreground),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxHeight < 280;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (!compact) _Heading(goals: showGoals),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                              child: _SectionSwitch(
                                key: switchKey,
                                goals: showGoals,
                                onChanged: (value) {
                                  ref.hapticSelection();
                                  setState(() => goals = value);
                                  widget.onSection?.call(value);
                                },
                              ),
                            ),
                            Expanded(
                              child: showGoals
                                  ? GoalDashboard(today: today)
                                  : HabitDashboard(
                                      today: today,
                                      periodKey: periodKey,
                                      tour: tour,
                                    ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (tour)
            TutorialOverlay(
              section: context.t.statistics.statistics,
              steps: [
                TutorialStep(
                  switchKey,
                  copy.filterByHabit,
                  copy.filterHabitDesc,
                ),
                TutorialStep(
                  periodKey,
                  copy.statisticsSections,
                  copy.statsSectionsDesc,
                ),
              ],
              lastLabel: copy.finish,
              onSkip: widget.onSkipTutorial ?? () => skipTutorial(ref),
              onFinish: () {
                unawaited(
                  ref
                      .read(statsTutorialProvider.notifier)
                      .setTutorialSeen(true),
                );
                widget.onFinishTutorial?.call();
              },
            ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.goals});
  final bool goals;
  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 0, 0),
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          Positioned.fill(
            child: ShaderMask(
              shaderCallback: (bounds) => const LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  Colors.transparent,
                  Colors.transparent,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0, .42, .83, 1],
              ).createShader(bounds, textDirection: rtl),
              blendMode: BlendMode.dstIn,
              child: ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.white,
                    Colors.white,
                    Colors.transparent,
                  ],
                  stops: [0, .22, .78, 1],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: EvolveField(
                  shape: goals ? FieldShape.summit : FieldShape.pulse,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(0, 6, 24, 6),
            child: Semantics(
              header: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  context.t.statistics.statistics,
                  style: TextStyle(
                    fontSize: MediaQuery.sizeOf(context).height < 680 ? 28 : 36,
                    height: 1.15,
                    color: context.appColors.foreground,
                    fontWeight: FontWeight.w600,
                    letterSpacing: rtl == TextDirection.rtl ? 0 : -1.35,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionSwitch extends StatelessWidget {
  const _SectionSwitch({
    super.key,
    required this.goals,
    required this.onChanged,
  });
  final bool goals;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    Widget option(bool value) {
      final selected = value == goals;
      final ink = selected ? context.signal : colors.mutedForeground;
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          child: AnimatedContainer(
            duration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180,
            ),
            decoration: selected
                ? context.panel(radius: 14)
                : BoxDecoration(borderRadius: BorderRadius.circular(14)),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onChanged(value),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 11,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        value ? LucideIcons.flag : LucideIcons.repeat2,
                        size: 16,
                        color: ink,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            value
                                ? context.t.common.goals
                                : context.t.common.habits,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.foreground.withValues(alpha: .065),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(children: [option(false), option(true)]),
    );
  }
}
