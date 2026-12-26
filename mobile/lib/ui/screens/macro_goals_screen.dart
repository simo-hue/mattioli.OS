import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/macro_goal_calendar.dart';
import '../../core/macro_goal_range_label.dart';
import '../../core/theme.dart';
import '../kit/evolve_header.dart';
import '../kit/evolve_surface.dart';
import '../../core/rtl.dart';
import '../../models/macro_goal.dart';
import '../../providers/macro_goals_provider.dart';
import '../../providers/macro_goal_categories_provider.dart';
import '../widgets/macro_goals/goal_item_widget.dart';
import '../widgets/macro_goals/add_goal_bar.dart';
import '../widgets/macro_goals/macro_goals_stats_view.dart';
import '../../core/haptics.dart';
import '../../providers/tutorial_provider.dart';
import '../widgets/tutorial_overlay.dart';
import '../../i18n/translations.g.dart';

class MacroGoalsScreen extends ConsumerStatefulWidget {
  final bool isActive;
  final VoidCallback? onFinishTutorial;
  final VoidCallback? onSkipTutorial;
  final GlobalKey? statsNavKey;
  const MacroGoalsScreen({
    super.key,
    required this.isActive,
    this.onFinishTutorial,
    this.onSkipTutorial,
    this.statsNavKey,
  });

  @override
  ConsumerState<MacroGoalsScreen> createState() => _MacroGoalsScreenState();
}

class _MacroGoalsScreenState extends ConsumerState<MacroGoalsScreen>
    with AutomaticKeepAliveClientMixin {
  bool _showStats = false;

  static const int _basePage = 4000;
  late PageController _pageController;
  int _currentPageIndex = _basePage;
  bool _isInternalChange = false;
  MacroGoalsViewState? _anchorState;

  final GlobalKey _planSelectorKey = GlobalKey();
  final GlobalKey _addGoalKey = GlobalKey();
  final GlobalKey _goalsListKey = GlobalKey();
  final GlobalKey _performanceToggleKey = GlobalKey();
  final GlobalKey _tutorialCheckboxKey = GlobalKey();
  final GlobalKey _tutorialActionsKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _basePage);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    final delta = index - _currentPageIndex;
    if (delta == 0) return;
    _currentPageIndex = index;

    _isInternalChange = true;
    final notifier = ref.read(macroGoalsViewProvider.notifier);
    if (delta > 0) {
      for (int i = 0; i < delta; i++) {
        notifier.nextPeriod();
      }
    } else {
      for (int i = 0; i < -delta; i++) {
        notifier.prevPeriod();
      }
    }

    Future.microtask(() {
      if (mounted) _isInternalChange = false;
    });
  }

  void _goToNextPeriod() {
    if (_pageController.hasClients) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    } else {
      ref.read(macroGoalsViewProvider.notifier).nextPeriod();
    }
    ref.hapticLight();
  }

  void _goToPrevPeriod() {
    if (_pageController.hasClients) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    } else {
      ref.read(macroGoalsViewProvider.notifier).prevPeriod();
    }
    ref.hapticLight();
  }

  MacroGoalsViewState _getStateForIndex(MacroGoalsViewState base, int index) {
    final delta = index - _basePage;
    MacroGoalsViewState s = base;
    if (delta > 0) {
      for (int i = 0; i < delta; i++) {
        s = s.getNextPeriod();
      }
    } else if (delta < 0) {
      for (int i = 0; i < -delta; i++) {
        s = s.getPrevPeriod();
      }
    }
    return s;
  }

  Widget _buildGoalsTutorialOverlay() {
    final t = context.t.tutorial;
    return TutorialOverlay(
      section: context.t.common.goals,
      steps: [
        TutorialStep(_planSelectorKey, t.planningType, t.planningDesc),
        TutorialStep(_addGoalKey, t.newGoal, t.newGoalDesc),
        TutorialStep(_tutorialCheckboxKey, t.completeOrFail, t.markGoalDesc),
        TutorialStep(_tutorialActionsKey, t.goalActions, t.goalActionsDesc),
        TutorialStep(
          _performanceToggleKey,
          t.analysisStats,
          t.analyticsTabDesc,
        ),
        if (widget.statsNavKey != null)
          TutorialStep(
            widget.statsNavKey!,
            t.habitStatistics,
            t.habitStatsDesc,
          ),
      ],
      lastLabel: t.goToStats,
      onSkip: widget.onSkipTutorial ?? () => skipTutorial(ref),
      onFinish: () {
        unawaited(
          ref.read(goalsTutorialProvider.notifier).setTutorialSeen(true),
        );
        widget.onFinishTutorial?.call();
      },
    );
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final viewState = ref.watch(macroGoalsViewProvider);
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;

    // Force re-compute on state change
    ref.watch(macroGoalsProvider);
    final categories =
        ref.watch(macroGoalCategoriesProvider).value ?? const <GoalCategory>[];

    List<MacroGoal> goalsFor(MacroGoalsViewState view) {
      return ref
          .read(macroGoalsProvider.notifier)
          .getFilteredGoals(
            type: view.selectedType,
            year: view.selectedYear,
            quarter: view.selectedQuarter,
            month: view.selectedMonth,
            weekNumber: view.selectedWeek,
            categories: categories,
          );
    }

    final period = goalsFor(viewState);

    _anchorState ??= viewState;
    ref.listen(macroGoalsViewProvider, (prev, next) {
      if (!_isInternalChange && prev != next) {
        _currentPageIndex = _basePage;
        _anchorState = next;
        if (_pageController.hasClients) {
          _pageController.jumpToPage(_basePage);
        }
      }
    });

    ref.listen(goalsTutorialProvider, (previous, next) {
      if (next == false) {
        _showStats = false;
      }
    });

    final mainTutorialSeen = ref.watch(tutorialProvider);
    final goalsTutorialSeen = ref.watch(goalsTutorialProvider);
    final isGoalsTutorialPending =
        widget.isActive && mainTutorialSeen && !goalsTutorialSeen;

    return Scaffold(
      backgroundColor: context.appColors.background,
      body: Stack(
        children: [
          AbsorbPointer(
            absorbing: isGoalsTutorialPending,
            child: SafeArea(
              child: EvolvePageColumn(
                header: [
                  if (!typing || _showStats)
                    _buildUnifiedHeader(context, ref, viewState, period),
                  if (!_showStats) ...[
                    _buildPeriodNavigator(context, ref, viewState),
                    const SizedBox(height: 4),
                  ],
                ],
                body: _showStats
                    ? const MacroGoalsStatsView()
                    : PageView.builder(
                        controller: _pageController,
                        onPageChanged: _onPageChanged,
                        physics: viewState.selectedType == GoalType.lifetime
                            ? const NeverScrollableScrollPhysics()
                            : const ClampingScrollPhysics(),
                        itemBuilder: (context, index) {
                          final stateForIndex = _getStateForIndex(
                            _anchorState!,
                            index,
                          );
                          final isCurrentPage = index == _currentPageIndex;
                          final pageGoals = List<MacroGoal>.of(
                            isCurrentPage ? period : goalsFor(stateForIndex),
                          );

                          if (isGoalsTutorialPending && isCurrentPage) {
                            pageGoals.insert(
                              0,
                              MacroGoal(
                                id: 'tutorial_fake_goal',
                                title: context.t.macroGoals.tutorialGoal,
                                status: GoalStatus.active,
                                type: stateForIndex.selectedType,
                                year: stateForIndex.selectedYear,
                                quarter: stateForIndex.selectedQuarter,
                                month: stateForIndex.selectedMonth,
                                weekNumber: stateForIndex.selectedWeek,
                                createdAt: DateTime.now(),
                              ),
                            );
                          }

                          return AnimatedBuilder(
                            animation: _pageController,
                            builder: (context, child) {
                              double pageOffset = 0.0;
                              if (_pageController.position.haveDimensions) {
                                pageOffset = _pageController.page! - index;
                              } else {
                                pageOffset = (_currentPageIndex - index)
                                    .toDouble();
                              }

                              final absOffset = pageOffset.abs();

                              // Premium Parallax & Scale Effect (matching home page)
                              final double scale =
                                  1.0 - (absOffset * 0.05).clamp(0.0, 0.05);
                              final double opacity = (1.0 - absOffset).clamp(
                                0.0,
                                1.0,
                              );

                              final double translation = pageOffset * 60;

                              return Transform.scale(
                                scale: scale,
                                child: Transform.translate(
                                  offset: Offset(translation, 0),
                                  child: Opacity(
                                    opacity: opacity,
                                    child: child,
                                  ),
                                ),
                              );
                            },
                            child: _GoalsList(
                              key: ValueKey(
                                '${stateForIndex.selectedType}-${stateForIndex.selectedYear}-${stateForIndex.selectedMonth}-${stateForIndex.selectedWeek}-${stateForIndex.selectedQuarter}',
                              ),
                              goals: pageGoals,
                              viewState: stateForIndex,
                              emptyStateKey: isCurrentPage
                                  ? _goalsListKey
                                  : null,
                              tutorialCheckboxKey: isCurrentPage
                                  ? _tutorialCheckboxKey
                                  : null,
                              tutorialActionsKey: isCurrentPage
                                  ? _tutorialActionsKey
                                  : null,
                            ),
                          );
                        },
                      ),
                footer: _showStats
                    ? null
                    : Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Container(
                          key: _addGoalKey,
                          child: AddGoalBar(viewState: viewState),
                        ),
                      ),
              ),
            ),
          ),
          if (isGoalsTutorialPending) _buildGoalsTutorialOverlay(),
        ],
      ),
    );
  }

  Widget _buildUnifiedHeader(
    BuildContext context,
    WidgetRef ref,
    MacroGoalsViewState vs,
    List<MacroGoal> period,
  ) {
    const types = [
      GoalType.weekly,
      GoalType.monthly,
      GoalType.quarterly,
      GoalType.annual,
      GoalType.lifetime,
    ];
    final label = _showStats
        ? context.t.macroGoals.myGoals
        : context.t.macroGoals.performanceAnalysis;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EvolveHeader(
          shape: FieldShape.summit,
          progress: _showStats || period.isEmpty
              ? null
              : period.where((g) => g.status == GoalStatus.completed).length /
                    period.length,
          title: context.t.common.goals,
          action: TextButton.icon(
            key: _performanceToggleKey,
            style: TextButton.styleFrom(
              foregroundColor: context.appColors.foreground,
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () {
              ref.hapticSelection();
              setState(() => _showStats = !_showStats);
            },
            icon: Icon(
              _showStats
                  ? LucideIcons.listTodo
                  : LucideIcons.chartNoAxesCombined,
              color: context.signal,
              size: 17,
            ),
            label: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
            ),
          ),
        ),
        if (!_showStats)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: EvolveTabs(
              key: _planSelectorKey,
              labels: [for (final type in types) _goalTypeLabel(context, type)],
              index: types.indexOf(vs.selectedType),
              onTap: (i) {
                if (vs.selectedType == types[i]) return;
                ref.hapticSelection();
                ref.read(macroGoalsViewProvider.notifier).setType(types[i]);
              },
            ),
          ),
      ],
    );
  }

  Future<void> _pickDate(DateTime initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(math.min(initial.year, 1900)),
      lastDate: DateTime(math.max(initial.year, 2200), 12, 31),
    );
    if (date != null && mounted) {
      ref.read(macroGoalsViewProvider.notifier).jumpToDate(date);
    }
  }

  Widget _buildPeriodNavigator(
    BuildContext context,
    WidgetRef ref,
    MacroGoalsViewState vs,
  ) {
    if (vs.selectedType == GoalType.lifetime) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
        child: Text(
          context.t.macroGoals.lifetimeGoalsDescription,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 14,
            color: context.appColors.mutedForeground,
          ),
        ),
      );
    }

    String periodTitle = '';
    final highlightColor = context.appColors.foreground;

    switch (vs.selectedType) {
      case GoalType.annual:
        periodTitle = '${vs.selectedYear}';
        break;
      case GoalType.quarterly:
        periodTitle = 'Q${vs.selectedQuarter} ${vs.selectedYear}';
        break;
      case GoalType.monthly:
        periodTitle = _capitalizeFirst(
          DateFormat.yMMMM(
            LocaleSettings.currentLocale.languageCode,
          ).format(DateTime(vs.selectedYear, vs.selectedMonth)),
        );
        break;
      case GoalType.weekly:
        // "Week 2" — the week's exact days are spelled out on the line below,
        // by [_periodRangeLabel], instead of standing in for the title.
        periodTitle =
            '${context.t.common.calendarView.week} ${vs.selectedWeek}';
        break;
      case GoalType.lifetime:
        break;
    }

    final range = macroGoalPeriodRange(
      type: vs.selectedType.name,
      year: vs.selectedYear,
      quarter: vs.selectedQuarter,
      month: vs.selectedMonth,
      week: vs.selectedWeek,
    )!;
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final current = !today.isBefore(range.start) && !today.isAfter(range.end);
    final rangeLabel = _periodRangeLabel(vs);

    final local = MaterialLocalizations.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(22, 12, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _pickDate(
                current
                    ? now
                    : DateTime(
                        range.start.year,
                        range.start.month,
                        range.start.day,
                      ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          periodTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w500,
                            color: highlightColor,
                            letterSpacing: -.6,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        LucideIcons.chevronDown,
                        size: 15,
                        color: context.appColors.mutedForeground,
                      ),
                    ],
                  ),
                  if (rangeLabel != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      rangeLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        color: context.appColors.mutedForeground,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (!current)
            IconButton(
              tooltip: local.currentDateLabel,
              onPressed: () => ref
                  .read(macroGoalsViewProvider.notifier)
                  .jumpToDate(DateTime.now()),
              icon: const Icon(LucideIcons.calendarCheck, size: 18),
            ),
          IconButton(
            tooltip: local.previousPageTooltip,
            onPressed: _goToPrevPeriod,
            icon: Icon(
              directionalIcon(
                context,
                LucideIcons.chevronLeft,
                LucideIcons.chevronRight,
              ),
              size: 20,
            ),
          ),
          IconButton(
            tooltip: local.nextPageTooltip,
            onPressed: _goToNextPeriod,
            icon: Icon(
              directionalIcon(
                context,
                LucideIcons.chevronRight,
                LucideIcons.chevronLeft,
              ),
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  String _goalTypeLabel(BuildContext context, GoalType type) {
    switch (type) {
      case GoalType.lifetime:
        return context.t.common.calendarView.life;
      case GoalType.annual:
        return context.t.common.calendarView.year;
      case GoalType.quarterly:
        return context.t.macroGoals.types.quarterly;
      case GoalType.monthly:
        return context.t.common.calendarView.month;
      case GoalType.weekly:
        return context.t.common.calendarView.week;
    }
  }

  /// The selected period's exact day span — "8 – 14 August 2026" — shown under
  /// the period title for the three plans whose title is opaque on its own
  /// (Week 2 / Q3 / August). Annual is its own range and Lifetime is unbounded,
  /// so both return null and keep a single-line header.
  ///
  /// Sourced from [macroGoalPeriodRange], the same window a linked habit's
  /// progress is summed over, so this line can never describe a different
  /// period than the one being scored. All seven Monday–Sunday dates count,
  /// including dates in the neighbouring month/year.
  String? _periodRangeLabel(MacroGoalsViewState vs) {
    if (vs.selectedType == GoalType.lifetime ||
        vs.selectedType == GoalType.annual) {
      return null;
    }
    final range = macroGoalPeriodRange(
      type: vs.selectedType.name,
      year: vs.selectedYear,
      quarter: vs.selectedQuarter,
      month: vs.selectedMonth,
      week: vs.selectedWeek,
    );
    if (range == null) return null;
    return macroGoalRangeLabel(
      range,
      monthNames: t.common.months,
      sameMonth: t.macroGoals.rangeSameMonth,
      sameYear: t.macroGoals.rangeSameYear,
      crossYear: t.macroGoals.rangeCrossYear,
    );
  }

  String _capitalizeFirst(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }
}

// ─── Goals list ───────────────────────────────────────────────────────────────

class _GoalsList extends ConsumerWidget {
  final List<MacroGoal> goals;
  final MacroGoalsViewState viewState;
  final GlobalKey? emptyStateKey;
  final GlobalKey? tutorialCheckboxKey;
  final GlobalKey? tutorialActionsKey;

  const _GoalsList({
    super.key,
    required this.goals,
    required this.viewState,
    this.emptyStateKey,
    this.tutorialCheckboxKey,
    this.tutorialActionsKey,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (goals.isEmpty) {
      // Scrollable, not a bare Center: the period navigator above this page is
      // an inflexible sibling of the Expanded that feeds it, so whatever height
      // that header takes is subtracted from here — and it grew by a line when
      // the period's date range moved under the title. At iOS accessibility
      // text sizes the icon + two wrapped paragraphs no longer fit what is
      // left, and a Column that cannot scroll answers that with a RenderFlex
      // overflow. minHeight keeps it vertically centred whenever it DOES fit,
      // so nothing changes at ordinary text sizes.
      return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Container(
                  key: emptyStateKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.target, color: context.signal, size: 40),
                      const SizedBox(height: 16),
                      Text(
                        context.t.macroGoals.emptyGoalsTitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 20,
                          fontWeight: FontWeight.w500,
                          color: context.appColors.foreground,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.t.macroGoals.emptyGoalsSubtitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          color: context.appColors.mutedForeground,
                          height: 1.4,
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

    final items = _buildItems(goals);

    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      physics: const BouncingScrollPhysics(),
      proxyDecorator: (child, index, animation) => child,
      buildDefaultDragHandles: false,
      itemCount: items.length,
      onReorderItem: (oldIndex, newIndex) {
        // Programmatic reordering is handled by the provider state change
      },
      itemBuilder: (context, index) {
        final item = items[index];
        if (item is _CategoryGap) {
          return SizedBox(key: ValueKey('gap-${item.id}'), height: 16);
        }
        if (item is _SectionHeader) {
          return _buildSectionHeader(
            context,
            item.status,
            ValueKey('header-${item.status.name}'),
          );
        }
        final goal = item as MacroGoal;
        if (goal.id == 'tutorial_fake_goal') {
          return GoalItemWidget(
            key: ValueKey(goal.id),
            goal: goal,
            checkboxKey: tutorialCheckboxKey,
            actionsKey: tutorialActionsKey,
          );
        }
        return GoalItemWidget(key: ValueKey(goal.id), goal: goal);
      },
    );
  }

  Widget _buildSectionHeader(BuildContext context, GoalStatus status, Key key) {
    final label = status == GoalStatus.completed
        ? context.t.macroGoals.completed
        : context.t.macroGoals.failed;
    final count = goals.where((goal) => goal.status == status).length;
    return Padding(
      key: key,
      padding: const EdgeInsets.fromLTRB(6, 18, 6, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: context.appColors.mutedForeground,
              ),
            ),
          ),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 13,
              color: context.appColors.mutedForeground,
            ),
          ),
        ],
      ),
    );
  }

  List<dynamic> _buildItems(List<MacroGoal> goals) {
    final result = <dynamic>[];
    bool shownCompleted = false;
    bool shownFailed = false;
    String? currentActiveCategory;

    for (final goal in goals) {
      if (goal.status == GoalStatus.active) {
        final cat = goal.categoryGroupKey;
        if (currentActiveCategory != null && currentActiveCategory != cat) {
          result.add(_CategoryGap(cat));
        }
        currentActiveCategory = cat;
      }

      if (goal.status == GoalStatus.completed && !shownCompleted) {
        result.add(_SectionHeader(GoalStatus.completed));
        shownCompleted = true;
      }
      if (goal.status == GoalStatus.failed && !shownFailed) {
        result.add(_SectionHeader(GoalStatus.failed));
        shownFailed = true;
      }
      result.add(goal);
    }
    return result;
  }
}

class _CategoryGap {
  final String id;
  _CategoryGap(this.id);
}

class _SectionHeader {
  final GoalStatus status;
  _SectionHeader(this.status);
}
