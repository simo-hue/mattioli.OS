import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/tutorial_provider.dart';
import '../widgets/tutorial_overlay.dart';
import '../../core/theme.dart';
import '../kit/evolve_header.dart';
import '../kit/evolve_surface.dart';
import '../../models/goal.dart';
import '../../providers/goal_provider.dart';
import '../../providers/settings_provider.dart';
import '../../core/haptics.dart';
import '../widgets/pro_features_modal.dart';
import '../widgets/statistics/info_tab_widget.dart';
import '../widgets/statistics/global_trend_tab_widget.dart';
import '../widgets/statistics/habit_overview_tab_widget.dart';
import '../widgets/statistics/habit_calendario_tab_widget.dart';
import '../widgets/statistics/habit_performance_tab_widget.dart';
import '../widgets/statistics/habit_miglioramento_tab_widget.dart';
import '../widgets/statistics/habit_mood_tab_widget.dart';
import '../widgets/statistics/global_alerts_tab_widget.dart';
import '../widgets/statistics/global_habits_tab_widget.dart';
import '../widgets/statistics/global_mood_tab_widget.dart';
import '../../i18n/translations.g.dart';
import '../../core/l10n_dynamic.dart';
import '../kit/evolve_sheet.dart';

class StatisticsScreen extends ConsumerStatefulWidget {
  final bool isActive;
  final VoidCallback? onFinishTutorial;
  final VoidCallback? onSkipTutorial;
  const StatisticsScreen({
    super.key,
    required this.isActive,
    this.onFinishTutorial,
    this.onSkipTutorial,
  });

  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen>
    with AutomaticKeepAliveClientMixin {
  String _selectedTab = 'Info';
  List<String> _tabs = ['Info', 'Trend', 'Alert', 'Abitudini', 'Mood'];
  String? _selectedGoalId;

  final GlobalKey _goalDropdownKey = GlobalKey();
  final GlobalKey _tabsKey = GlobalKey();

  @override
  bool get wantKeepAlive => true;

  Widget _buildStatsTutorialOverlay() {
    final t = context.t.tutorial;
    return TutorialOverlay(
      section: context.t.statistics.statistics,
      steps: [
        TutorialStep(_goalDropdownKey, t.filterByHabit, t.filterHabitDesc),
        TutorialStep(_tabsKey, t.statisticsSections, t.statsSectionsDesc),
      ],
      lastLabel: t.finish,
      onSkip: widget.onSkipTutorial ?? () => skipTutorial(ref),
      onFinish: () {
        unawaited(
          ref.read(statsTutorialProvider.notifier).setTutorialSeen(true),
        );
        widget.onFinishTutorial?.call();
      },
    );
  }

  void _selectGoal(String? goalId) {
    final settings = ref.read(settingsProvider);
    if (goalId != null && !settings.isPro) {
      ref.hapticHeavy();
      ProFeaturesModal.show(context).then((_) {
        if (mounted) {
          _selectGoal(null);
        }
      });
      return;
    }
    setState(() {
      _selectedGoalId = goalId;
      if (_selectedGoalId == null) {
        _tabs = ['Info', 'Trend', 'Alert', 'Abitudini', 'Mood'];
        _selectedTab = 'Info';
      } else {
        _tabs = ['Info', 'Trend', 'Stats', 'Alert', 'Mood'];
        _selectedTab = 'Info';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final goals = ref.watch(goalsProvider);
    final goalsTutorialSeen = ref.watch(goalsTutorialProvider);
    final statsTutorialSeen = ref.watch(statsTutorialProvider);

    final settings = ref.watch(settingsProvider);
    if (!settings.isPro && _selectedGoalId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _selectGoal(null);
        }
      });
    }

    final isStatsTutorialPending =
        widget.isActive && goalsTutorialSeen && !statsTutorialSeen;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        // Keep the tour tappable even while the stats body is a short loader.
        fit: StackFit.expand,
        children: [
          AbsorbPointer(
            absorbing: isStatsTutorialPending,
            child: SafeArea(
              bottom: false,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    EvolveHeader(
                      shape: FieldShape.pulse,
                      title: context.t.statistics.statistics,
                      action: Container(
                        key: _goalDropdownKey,
                        child: _buildGoalDropdown(goals),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        14,
                        0,
                        14,
                        16,
                      ),
                      child: Container(key: _tabsKey, child: _buildTabs()),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: _buildTabContent(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (isStatsTutorialPending) _buildStatsTutorialOverlay(),
        ],
      ),
    );
  }

  Widget _buildGoalDropdown(List<Goal> goals) {
    String displayTitle = context.t.statistics.allHabits;
    Color displayColor = context.signal;

    if (_selectedGoalId != null) {
      final match = goals.where((g) => g.id == _selectedGoalId).toList();
      if (match.isNotEmpty) {
        displayTitle = match.first.title;
        displayColor = match.first.color;
      }
    }

    final settings = ref.watch(settingsProvider);
    final isPro = settings.isPro;

    return GestureDetector(
      onTap: () {
        ref.hapticAction();
        _showGoalSelector(goals);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _selectedGoalId != null && !isPro
                  ? LucideIcons.lock
                  : LucideIcons.listFilter,
              size: 16,
              color: displayColor,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: context.appColors.foreground,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              LucideIcons.chevronDown,
              size: 16,
              color: context.appColors.mutedForeground,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabs() {
    return EvolveTabs(
      labels: [for (final tab in _tabs) tStatTab(context, tab)],
      index: _tabs.indexOf(_selectedTab),
      onTap: (i) {
        ref.hapticSelection();
        setState(() => _selectedTab = _tabs[i]);
      },
    );
  }

  Widget _buildTabContent() {
    if (_selectedGoalId == null) {
      switch (_selectedTab) {
        case 'Info':
          return const InfoTabWidget(key: ValueKey('Info'));
        case 'Trend':
          return const GlobalTrendTabWidget(key: ValueKey('GlobalTrend'));
        case 'Alert':
          return const GlobalAlertsTabWidget(key: ValueKey('GlobalAlert'));
        case 'Abitudini':
          return GlobalHabitsTabWidget(
            key: const ValueKey('GlobalHabits'),
            onGoalSelected: _selectGoal,
          );
        case 'Mood':
          return const GlobalMoodTabWidget(key: ValueKey('GlobalMood'));
        default:
          return Center(
            key: ValueKey(_selectedTab),
            child: Text(
              '${tStatTab(context, _selectedTab)} - ${context.t.statistics.comingSoon}',
              style: TextStyle(color: context.appColors.mutedForeground),
            ),
          );
      }
    } else {
      switch (_selectedTab) {
        case 'Info':
          return HabitOverviewTabWidget(
            key: ValueKey('Info_$_selectedGoalId'),
            goalId: _selectedGoalId!,
          );
        case 'Trend':
          return HabitCalendarioTabWidget(
            key: ValueKey('Trend_$_selectedGoalId'),
            goalId: _selectedGoalId!,
          );
        case 'Stats':
          return HabitPerformanceTabWidget(
            key: ValueKey('Stats_$_selectedGoalId'),
            goalId: _selectedGoalId!,
          );
        case 'Alert':
          return HabitMiglioramentoTabWidget(
            key: ValueKey('Alert_$_selectedGoalId'),
            goalId: _selectedGoalId!,
          );
        case 'Mood':
          return HabitMoodTabWidget(
            key: ValueKey('Mood_$_selectedGoalId'),
            goalId: _selectedGoalId!,
          );
        default:
          return Center(
            key: ValueKey('$_selectedTab$_selectedGoalId'),
            child: Text(
              '${tStatTab(context, _selectedTab)} - ${context.t.statistics.comingSoon}',
              style: TextStyle(color: context.appColors.mutedForeground),
            ),
          );
      }
    }
  }

  void _showGoalSelector(List<Goal> goals) {
    final settings = ref.read(settingsProvider);
    final isPro = settings.isPro;

    showEvolveSheet<void>(
      context: context,
      title: context.t.statistics.selectHabit,
      itemsBuilder: (context) => [
        EvolveListSection(
          children: [
            EvolveListRow(
              leading: EvolveIconTile(
                icon: LucideIcons.list,
                tint: context.appColors.foreground,
              ),
              title: context.t.statistics.allHabits,
              selected: _selectedGoalId == null,
              onTap: () {
                _selectGoal(null);
                Navigator.pop(context);
              },
            ),
            ...goals.map((goal) {
              return EvolveListRow(
                rowTint: goal.color,
                leading: EvolveColorDotTile(color: goal.color),
                title: goal.title,
                titleColor: isPro ? null : context.appColors.mutedForeground,
                selected: isPro && _selectedGoalId == goal.id,
                trailing: isPro
                    ? null
                    : Icon(
                        LucideIcons.lock,
                        color: context.appColors.mutedForeground,
                        size: 14,
                      ),
                onTap: () {
                  if (!isPro) {
                    Navigator.pop(context);
                    ref.hapticHeavy();
                    ProFeaturesModal.show(context).then((_) {
                      if (mounted) {
                        _selectGoal(null);
                      }
                    });
                  } else {
                    _selectGoal(goal.id);
                    Navigator.pop(context);
                  }
                },
              );
            }),
          ],
        ),
      ],
    );
  }
}
