import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/macro_goal_calendar.dart';
import '../../core/macro_goal_range_label.dart';
import '../../core/theme.dart';
import '../../core/rtl.dart';
import '../../models/macro_goal.dart';
import '../../providers/macro_goals_provider.dart';
import '../../providers/macro_goal_categories_provider.dart';
import '../widgets/macro_goals/goal_item_widget.dart';
import '../widgets/macro_goals/add_goal_bar.dart';
import '../widgets/macro_goals/macro_goals_stats_view.dart';
import '../../core/haptics.dart';
import '../../providers/tutorial_provider.dart';
import '../../i18n/translations.g.dart';

class MacroGoalsScreen extends ConsumerStatefulWidget {
  final bool isActive;
  final VoidCallback? onFinishTutorial;
  final GlobalKey? statsNavKey;
  const MacroGoalsScreen({
    super.key,
    required this.isActive,
    this.onFinishTutorial,
    this.statsNavKey,
  });

  @override
  ConsumerState<MacroGoalsScreen> createState() => _MacroGoalsScreenState();
}

class _MacroGoalsScreenState extends ConsumerState<MacroGoalsScreen>
    with AutomaticKeepAliveClientMixin {
  static const int _performanceTutorialIndex = 7;

  bool _showStats = false;
  bool _didFinishGoalsTutorial = false;
  int _goalsTutorialIndex = 0;
  bool _isRefreshingGoalsTutorialGeometry = false;

  static const int _basePage = 4000;
  late PageController _pageController;
  int _currentPageIndex = _basePage;
  bool _isInternalChange = false;
  MacroGoalsViewState? _anchorState;

  final GlobalKey _goalsTutorialOverlayKey = GlobalKey();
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

  @override
  void didUpdateWidget(covariant MacroGoalsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      setState(() {});
    }
    if (oldWidget.isActive && !widget.isActive) {
      _clearGoalsTutorialState();
    }
  }

  Widget _buildTutorialContent(
    String title,
    String description, {
    bool isFirst = false,
    bool isLast = false,
    required VoidCallback onPreviousPressed,
    required VoidCallback onNextPressed,
    String? nextButtonLabel,
  }) {
    final mediaQuery = MediaQuery.of(context);
    final size = mediaQuery.size;
    final isLandscape = size.width > size.height;
    final horizontalMargin = isLandscape ? 16.0 : 20.0;
    final availableWidth = math.max(240.0, size.width - (horizontalMargin * 2));
    final maxWidth = math.min(availableWidth, isLandscape ? 480.0 : 520.0);
    final availableHeight = math.max(
      160.0,
      size.height - mediaQuery.padding.vertical,
    );
    final maxHeight = isLandscape
        ? math.min(220.0, math.max(160.0, availableHeight - 48.0))
        : math.min(360.0, math.max(220.0, availableHeight - 96.0));
    final cardPadding = isLandscape
        ? const EdgeInsets.all(16)
        : const EdgeInsets.all(22);

    return SizedBox(
      width: maxWidth,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Container(
          padding: cardPadding,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.5),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      LucideIcons.info,
                      color: Theme.of(context).colorScheme.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: isLandscape ? 17.0 : 18.0,
                          fontFamily: 'Inter',
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: isLandscape ? 10.0 : 12.0),
                Text(
                  description,
                  style: TextStyle(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.7),
                    fontFamily: 'Inter',
                    fontSize: isLandscape ? 13 : 14,
                    height: isLandscape ? 1.38 : 1.5,
                  ),
                ),
                SizedBox(height: isLandscape ? 14.0 : 20.0),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (!isFirst)
                      TextButton(
                        onPressed: () {
                          ref.hapticSelection();
                          onPreviousPressed();
                        },
                        child: Text(
                          context.t.tutorial.back,
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurface.withValues(alpha: 0.5),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                    ElevatedButton(
                      onPressed: () {
                        ref.hapticSelection();
                        onNextPressed();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        foregroundColor:
                            Theme.of(
                                  context,
                                ).colorScheme.primary.computeLuminance() >
                                0.5
                            ? Colors.black
                            : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        nextButtonLabel ??
                            (isLast
                                ? context.t.tutorial.finish
                                : context.t.tutorial.next),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<_GoalsTutorialStep> _buildGoalsTutorialSteps() {
    return [
      _GoalsTutorialStep(
        targetKey: _planSelectorKey,
        title: context.t.tutorial.planningType,
        description: context.t.tutorial.hereYouCanSelectTheTime,
      ),
      _GoalsTutorialStep(
        targetKey: _addGoalKey,
        title: context.t.tutorial.newGoal,
        description: context.t.tutorial.fromHereYouCanInsertA,
      ),
      _GoalsTutorialStep(
        targetKey: _tutorialCheckboxKey,
        title: context.t.tutorial.completeOrFail,
        description: context.t.tutorial.markGoalDesc,
      ),
      _GoalsTutorialStep(
        targetKey: _tutorialActionsKey,
        title: context.t.tutorial.category,
        description: context.t.tutorial.assignCategoryDesc,
      ),
      _GoalsTutorialStep(
        targetKey: _tutorialActionsKey,
        title: context.t.tutorial.reschedule,
        description: context.t.tutorial.rescheduleGoalDesc,
      ),
      _GoalsTutorialStep(
        targetKey: _tutorialActionsKey,
        title: context.t.tutorial.edit,
        description: context.t.tutorial.editGoalDesc,
      ),
      _GoalsTutorialStep(
        targetKey: _tutorialActionsKey,
        title: context.t.tutorial.delete,
        description: context.t.tutorial.deleteGoalDesc,
      ),
      _GoalsTutorialStep(
        targetKey: _performanceToggleKey,
        showStats: true,
        title: context.t.tutorial.analysisStats,
        description: context.t.tutorial.analyticsTabDesc,
        nextButtonLabel: widget.statsNavKey == null
            ? context.t.tutorial.goToStats
            : context.t.tutorial.continueLabel,
      ),
      if (widget.statsNavKey != null)
        _GoalsTutorialStep(
          showStats: true,
          title: context.t.tutorial.habitStatistics,
          description: context.t.tutorial.toViewStatisticsForYourDaily,
          nextButtonLabel: context.t.tutorial.goToStats,
        ),
    ];
  }

  int get _goalsTutorialStepCount => widget.statsNavKey == null ? 8 : 9;

  int get _clampedGoalsTutorialIndex {
    return _goalsTutorialIndex.clamp(0, _goalsTutorialStepCount - 1).toInt();
  }

  void _goToGoalsTutorialStep(int index) {
    if (index < 0) return;
    final steps = _buildGoalsTutorialSteps();
    if (index >= steps.length) {
      _finishGoalsTutorial(advanceToStats: true);
      return;
    }

    setState(() {
      _goalsTutorialIndex = index;
      _showStats = steps[index].showStats;
    });
    _scheduleGoalsTutorialGeometryRefresh();
  }

  void _scheduleGoalsTutorialGeometryRefresh() {
    if (_isRefreshingGoalsTutorialGeometry) return;
    _isRefreshingGoalsTutorialGeometry = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _isRefreshingGoalsTutorialGeometry = false;
      if (!mounted || !_isGoalsTutorialActive) return;
      setState(() {});
    });
  }

  bool get _isGoalsTutorialActive {
    if (!mounted || !widget.isActive || _didFinishGoalsTutorial) return false;
    return ref.read(tutorialProvider) && !ref.read(goalsTutorialProvider);
  }

  Rect? _targetRectForKey(GlobalKey? targetKey) {
    final overlayContext = _goalsTutorialOverlayKey.currentContext;
    final targetContext = targetKey?.currentContext;
    if (overlayContext == null || targetContext == null) return null;

    final overlayObject = overlayContext.findRenderObject();
    final targetObject = targetContext.findRenderObject();
    if (overlayObject is! RenderBox ||
        targetObject is! RenderBox ||
        !overlayObject.attached ||
        !targetObject.attached ||
        !targetObject.hasSize) {
      return null;
    }

    final targetSize = targetObject.size;
    if (targetSize.width <= 1 || targetSize.height <= 1) return null;

    final targetOffset = targetObject.localToGlobal(
      Offset.zero,
      ancestor: overlayObject,
    );
    return targetOffset & targetSize;
  }

  void _clearGoalsTutorialState() {
    _goalsTutorialIndex = 0;
    _showStats = false;
  }

  Widget _buildGoalsTutorialOverlay() {
    final steps = _buildGoalsTutorialSteps();
    final index = _clampedGoalsTutorialIndex;
    final step = steps[index];
    final targetRect = _targetRectForKey(step.targetKey);
    if (step.targetKey != null && targetRect == null) {
      _scheduleGoalsTutorialGeometryRefresh();
    }

    return Positioned.fill(
      child: Material(
        key: _goalsTutorialOverlayKey,
        color: Colors.transparent,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final overlaySize = Size(
              constraints.maxWidth,
              constraints.maxHeight,
            );
            final showCardAtTop =
                targetRect != null &&
                targetRect.center.dy > overlaySize.height * 0.52;

            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _GoalsTutorialScrimPainter(targetRect),
                  ),
                ),
                if (targetRect != null)
                  Positioned.fromRect(
                    rect: targetRect.inflate(8),
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.primary,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                Align(
                  alignment: showCardAtTop
                      ? Alignment.topCenter
                      : Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      MediaQuery.paddingOf(context).top + 16,
                      20,
                      MediaQuery.paddingOf(context).bottom + 24,
                    ),
                    child: _buildTutorialContent(
                      step.title,
                      step.description,
                      isFirst: index == 0,
                      isLast: index == steps.length - 1,
                      nextButtonLabel: step.nextButtonLabel,
                      onPreviousPressed: () =>
                          _goToGoalsTutorialStep(index - 1),
                      onNextPressed: () {
                        if (index == steps.length - 1 ||
                            (index == _performanceTutorialIndex &&
                                widget.statsNavKey == null)) {
                          _finishGoalsTutorial(advanceToStats: true);
                          return;
                        }
                        _goToGoalsTutorialStep(index + 1);
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _completeGoalsTutorial() {
    unawaited(ref.read(goalsTutorialProvider.notifier).setTutorialSeen(true));
  }

  void _finishGoalsTutorial({bool advanceToStats = false}) {
    if (!mounted || _didFinishGoalsTutorial) return;

    _didFinishGoalsTutorial = true;
    _clearGoalsTutorialState();
    _completeGoalsTutorial();

    if (!advanceToStats || widget.onFinishTutorial == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onFinishTutorial!();
    });
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final viewState = ref.watch(macroGoalsViewProvider);
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final primaryColor = Theme.of(context).colorScheme.primary;

    // Force re-compute on state change
    ref.watch(macroGoalsProvider);
    final categories =
        ref.watch(macroGoalCategoriesProvider).value ?? const <GoalCategory>[];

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
        _didFinishGoalsTutorial = false;
        _clearGoalsTutorialState();
      }
    });

    final mainTutorialSeen = ref.watch(tutorialProvider);
    final goalsTutorialSeen = ref.watch(goalsTutorialProvider);
    final isGoalsTutorialPending =
        widget.isActive &&
        !_didFinishGoalsTutorial &&
        mainTutorialSeen &&
        !goalsTutorialSeen;

    return Scaffold(
      backgroundColor: context.appColors.background,
      body: Stack(
        children: [
          AbsorbPointer(
            absorbing: isGoalsTutorialPending,
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Unified Native Header ─────────────────────────────────────
                  if (!typing || _showStats)
                    _buildUnifiedHeader(context, ref, viewState, primaryColor),

                  if (_showStats)
                    const Expanded(child: MacroGoalsStatsView())
                  else ...[
                    // ── Native Period Navigator Stepper ───────────────────────────
                    _buildPeriodNavigator(context, ref, viewState),

                    const SizedBox(height: 4),

                    // ── Goals list ────────────────────────────────────────────────
                    Expanded(
                      child: PageView.builder(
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
                          final goalsForIndex = ref
                              .read(macroGoalsProvider.notifier)
                              .getFilteredGoals(
                                type: stateForIndex.selectedType,
                                year: stateForIndex.selectedYear,
                                quarter: stateForIndex.selectedQuarter,
                                month: stateForIndex.selectedMonth,
                                weekNumber: stateForIndex.selectedWeek,
                                categories: categories,
                              );

                          final isCurrentPage = index == _currentPageIndex;
                          final List<MacroGoal> pageGoals = List.from(
                            goalsForIndex,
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
                    ),
                    const SizedBox(height: 12),
                    Container(
                      key: _addGoalKey,
                      child: AddGoalBar(viewState: viewState),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
          if (isGoalsTutorialPending && widget.isActive)
            _buildGoalsTutorialOverlay(),
        ],
      ),
    );
  }

  Widget _buildUnifiedHeader(
    BuildContext context,
    WidgetRef ref,
    MacroGoalsViewState vs,
    Color primaryColor,
  ) {
    const types = [
      GoalType.weekly,
      GoalType.monthly,
      GoalType.quarterly,
      GoalType.annual,
      GoalType.lifetime,
    ];
    final compact =
        MediaQuery.sizeOf(context).width < 365 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    final label = _showStats
        ? context.t.macroGoals.myGoals
        : context.t.macroGoals.performanceAnalysis;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.t.common.goals,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
              ),
              if (compact)
                IconButton(
                  key: _performanceToggleKey,
                  tooltip: label,
                  style: IconButton.styleFrom(
                    backgroundColor: context.appColors.cardElevated,
                  ),
                  icon: Icon(
                    _showStats
                        ? LucideIcons.listTodo
                        : LucideIcons.chartNoAxesCombined,
                    size: 19,
                  ),
                  onPressed: () {
                    ref.hapticSelection();
                    setState(() => _showStats = !_showStats);
                  },
                )
              else
                Tooltip(
                  message: label,
                  child: TextButton.icon(
                    key: _performanceToggleKey,
                    style: TextButton.styleFrom(
                      backgroundColor: context.appColors.cardElevated,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () {
                      ref.hapticSelection();
                      setState(() => _showStats = !_showStats);
                    },
                    icon: Icon(
                      _showStats
                          ? LucideIcons.listTodo
                          : LucideIcons.chartNoAxesCombined,
                      size: 17,
                    ),
                    label: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.4,
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (!_showStats)
            DefaultTabController(
              key: ValueKey(vs.selectedType),
              length: types.length,
              initialIndex: types.indexOf(vs.selectedType),
              child: TabBar(
                key: _planSelectorKey,
                tabAlignment: TabAlignment.start,
                isScrollable: true,
                dividerColor: Colors.transparent,
                indicatorColor: primaryColor,
                labelColor: primaryColor,
                unselectedLabelColor: context.appColors.mutedForeground,
                labelPadding: EdgeInsets.symmetric(
                  horizontal: compact ? 7 : 10,
                ),
                labelStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                onTap: (i) {
                  if (vs.selectedType == types[i]) return;
                  ref.hapticSelection();
                  ref.read(macroGoalsViewProvider.notifier).setType(types[i]);
                },
                tabs: [
                  for (final type in types)
                    Tab(text: _goalTypeLabel(context, type)),
                ],
              ),
            ),
        ],
      ),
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Previous Button
          GestureDetector(
            onTap: _goToPrevPeriod,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.appColors.card.withValues(alpha: 0.8),
              ),
              child: Icon(
                directionalIcon(
                  context,
                  LucideIcons.chevronLeft,
                  LucideIcons.chevronRight,
                ),
                size: 20,
                color: context.appColors.foreground,
              ),
            ),
          ),

          // Central title representing the context, over the exact days the
          // period covers. Two sizes rather than one: at equal weight the pair
          // shouts and crowds the chevrons on a small iPhone, and the range is
          // supporting detail for the title, not a second headline.
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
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
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          periodTitle,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: highlightColor,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        LucideIcons.chevronDown,
                        size: 14,
                        color: context.appColors.mutedForeground,
                      ),
                    ],
                  ),
                  if (rangeLabel != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      rangeLabel,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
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
              tooltip: MaterialLocalizations.of(context).currentDateLabel,
              onPressed: () => ref
                  .read(macroGoalsViewProvider.notifier)
                  .jumpToDate(DateTime.now()),
              icon: const Icon(LucideIcons.calendarCheck, size: 19),
            ),
          // Next Button
          GestureDetector(
            onTap: _goToNextPeriod,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.appColors.card.withValues(alpha: 0.8),
              ),
              child: Icon(
                directionalIcon(
                  context,
                  LucideIcons.chevronRight,
                  LucideIcons.chevronLeft,
                ),
                size: 20,
                color: context.appColors.foreground,
              ),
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

class _GoalsTutorialStep {
  const _GoalsTutorialStep({
    this.targetKey,
    this.showStats = false,
    required this.title,
    required this.description,
    this.nextButtonLabel,
  });

  final GlobalKey? targetKey;
  final bool showStats;
  final String title;
  final String description;
  final String? nextButtonLabel;
}

class _GoalsTutorialScrimPainter extends CustomPainter {
  const _GoalsTutorialScrimPainter(this.targetRect);

  final Rect? targetRect;

  @override
  void paint(Canvas canvas, Size size) {
    final overlayBounds = Offset.zero & size;
    final scrimPaint = Paint()..color = Colors.black.withValues(alpha: 0.82);
    final target = targetRect;

    if (target == null) {
      canvas.drawRect(overlayBounds, scrimPaint);
      return;
    }

    final highlightedRect = target.inflate(10).intersect(overlayBounds);
    if (highlightedRect.isEmpty) {
      canvas.drawRect(overlayBounds, scrimPaint);
      return;
    }

    final overlayPath = Path()..addRect(overlayBounds);
    final highlightPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(highlightedRect, const Radius.circular(16)),
      );
    canvas.drawPath(
      Path.combine(PathOperation.difference, overlayPath, highlightPath),
      scrimPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GoalsTutorialScrimPainter oldDelegate) {
    return oldDelegate.targetRect != targetRect;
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
                      Icon(
                        LucideIcons.target,
                        color: context.appColors.mutedForeground,
                        size: 40,
                      ),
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
