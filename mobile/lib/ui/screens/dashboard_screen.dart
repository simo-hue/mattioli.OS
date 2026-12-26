import '../kit/evolve_toast.dart';
import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat, toBeginningOfSentenceCase;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/calendar_days.dart';
import '../widgets/day_details_modal.dart';
import '../widgets/daily_check_in_modal.dart';
import 'app_settings_screen.dart';
import '../widgets/biometric_lock_gate.dart';

import '../../core/theme.dart';
import '../kit/evolve_header.dart';
import '../kit/evolve_surface.dart';
import '../../providers/goal_provider.dart';
import '../../providers/user_provider.dart';
import '../../providers/auth_provider.dart';
import '../../core/data_mode.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/profile_avatar_image.dart';
import '../widgets/sync_off_banner.dart';
import '../widgets/protocollo_panel.dart';
import '../widgets/view_tab_bar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../widgets/habit_calendar_widget.dart';
import '../widgets/habit_management_modal.dart';
import '../widgets/weekly_view_widget.dart';
import '../widgets/yearly_view_widget.dart';
import '../widgets/life_view_widget.dart';
import 'statistics_screen.dart';
import 'macro_goals_screen.dart';
import 'profile_screen.dart';
import '../../core/haptics.dart';
import '../kit/evolve_button.dart';
import '../../providers/tutorial_provider.dart';
import '../widgets/tutorial_overlay.dart';
import '../../core/app_logger.dart';
import '../../i18n/translations.g.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.now = DateTime.now});

  final DateTime Function() now;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with TickerProviderStateMixin {
  bool _calendarOpen = false;
  // Null follows today's date across midnight. A past selection stays on
  // screen until the user returns or a new day starts.
  DateTime? _selectedDay;
  final _dayDetails = GlobalKey<DayDetailsModalState>();
  late DateTime _today;
  Timer? _midnight;
  late final AppLifecycleListener _lifecycle;

  void _refreshDay() {
    _midnight?.cancel();
    final now = widget.now();
    if (_selectedDay != null &&
        !DateUtils.isSameDay(now, _today) &&
        _dayDetails.currentState?.hasPendingChanges != true) {
      _selectedDay = null;
    }
    _today = DateUtils.dateOnly(now);
    _midnight = Timer(shiftDays(now, 1).difference(now), _refreshDay);
    if (mounted) setState(() {});
  }

  Future<void> _showDay(DateTime day, {bool calendar = false}) async {
    final selection = calendar || DateUtils.isSameDay(day, _today) ? null : day;
    if (_selectedDay == selection && _calendarOpen == calendar) return;
    final details = _dayDetails.currentState;
    if (details != null && !await details.finishEditing()) return;
    if (!mounted) return;
    setState(() {
      _selectedDay = selection;
      _calendarOpen = calendar;
    });
  }

  int _selectedNavIndex = 1; // Starts on Home (now at index 1)
  late PageController _pageController;
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  final GlobalKey _checkInKey = GlobalKey();
  final GlobalKey _aiChatKey = GlobalKey();
  final GlobalKey _addHabitKey = GlobalKey();
  final GlobalKey _viewTabKey = GlobalKey();
  final GlobalKey _dateKey = GlobalKey();
  final GlobalKey _statsNavKey = GlobalKey();
  final GlobalKey _homeNavKey = GlobalKey();
  final GlobalKey _goalsNavKey = GlobalKey();
  bool _isRunningStartupOnboardingFlow = false;
  bool _isNameDialogOpen = false;
  bool _isWelcomeDialogOpen = false;
  bool _isDashboardTutorialShowing = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshDay);
    _refreshDay();
    _pageController = PageController(initialPage: _selectedNavIndex);
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();

    // Profile setup must finish before any tutorial overlay is allowed to run.
    // Don't start it behind the biometric lock — the build() listener resumes
    // the flow once the lock overlay is dismissed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ref.read(biometricLockActiveProvider)) {
        _runStartupOnboardingFlow();
      }
    });
  }

  Future<void> _runStartupOnboardingFlow() async {
    if (_isRunningStartupOnboardingFlow || !mounted) return;

    _isRunningStartupOnboardingFlow = true;
    try {
      final isProfileReady = await _ensureProfileNameReady();
      if (!isProfileReady || !mounted) return;
      _checkTutorial();
      _resumeInterruptedTutorialFlow();
    } finally {
      _isRunningStartupOnboardingFlow = false;
    }
  }

  Future<bool> _ensureProfileNameReady() async {
    final authState = ref.read(authProvider);
    if (!authState.canAccessApp) {
      return false;
    }

    if (authState.dataMode != AppDataMode.private) {
      return true;
    }

    final userProfile = await ref
        .read(userProfileProvider.notifier)
        .loadPrivateProfile();
    if (!mounted) return false;

    final shouldPrompt = shouldPromptForStartupName(
      authState: authState,
      userProfile: userProfile,
    );
    if (!shouldPrompt) {
      return true;
    }

    return _showNameDialog(isPrivateMode: true);
  }

  /// Puts the user back on the page where an interrupted tour resumes.
  ///
  /// Navigation is locked until all three steps are done, and each tour can only
  /// start while its own page is active — so a flow interrupted BETWEEN steps
  /// (force-quit, iOS reclaiming the backgrounded app, or a Supabase-mode
  /// upgrade that only carried the legacy `has_seen_tutorial` key) would strand
  /// the user on Home with Statistics and Goals unreachable. Handing the page
  /// over is what the finished step would have done itself.
  void _resumeInterruptedTutorialFlow() {
    if (!mounted) return;
    if (!ref.read(tutorialProvider)) return; // step one still starts on Home
    if (!ref.read(goalsTutorialProvider)) {
      _onItemTapped(2, bypassTutorialLock: true);
    } else if (!ref.read(statsTutorialProvider)) {
      _onItemTapped(0, bypassTutorialLock: true);
    }
  }

  void _checkTutorial() {
    final hasSeenTutorial = ref.read(tutorialProvider);
    if (!hasSeenTutorial &&
        mounted &&
        !ref.read(biometricLockActiveProvider) &&
        !_isNameDialogOpen &&
        !_isWelcomeDialogOpen &&
        !_isDashboardTutorialShowing) {
      final details = _dayDetails.currentState;
      if (details != null && details.hasPendingChanges) {
        unawaited(_prepareTour(details));
        return;
      }
      _selectedDay = null;
      _calendarOpen = false;
      _onItemTapped(1, bypassTutorialLock: true);
      unawaited(_showWelcomeScreen());
    }
  }

  Future<void> _prepareTour(DayDetailsModalState details) async {
    _onItemTapped(1, bypassTutorialLock: true);
    final proceed = await details.finishEditing();
    if (!mounted) return;
    if (proceed) {
      _checkTutorial();
    } else {
      // Keeping the draft cancels replay. Restore normal tab navigation.
      await skipTutorial(ref);
    }
  }

  Future<void> _showWelcomeScreen() async {
    if (_isWelcomeDialogOpen || _isDashboardTutorialShowing || !mounted) return;

    _isWelcomeDialogOpen = true;
    bool shouldStartTutorial = false;
    try {
      shouldStartTutorial =
          await showGeneralDialog<bool>(
            context: context,
            barrierDismissible: false,
            barrierColor: Colors.black,
            transitionDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 250),
            pageBuilder: (context, animation, secondaryAnimation) {
              return PopScope(
                canPop: false,
                child: _TourPage(
                  animation: animation,
                  title: context.t.tutorial.welcomeToEvolve,
                  subtitle: context.t.tutorial.welcomeDesc,
                  label: context.t.habits.startTour,
                  onPressed: () => Navigator.pop(context, true),
                  onSkip: () {
                    Navigator.pop(context, false);
                    _skipTour();
                  },
                ),
              );
            },
          ) ??
          false;
    } finally {
      _isWelcomeDialogOpen = false;
    }

    if (shouldStartTutorial && mounted) {
      setState(() => _isDashboardTutorialShowing = true);
    }
  }

  void _skipTour() {
    unawaited(skipTutorial(ref));
    setState(() {
      _calendarOpen = false;
      _isDashboardTutorialShowing = false;
    });
    _onItemTapped(1, bypassTutorialLock: true);
  }

  void _showEndTutorialScreen() {
    showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black,
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
      pageBuilder: (context, animation, secondaryAnimation) {
        return _TourPage(
          animation: animation,
          title: context.t.tutorial.youAreReady,
          subtitle: context.t.tutorial.finishDesc,
          label: context.t.habits.home,
          onPressed: () {
            Navigator.pop(context);
            _onItemTapped(1, bypassTutorialLock: true);
          },
        );
      },
    );
  }

  Widget _homeTutorial() {
    final t = context.t.tutorial;
    return TutorialOverlay(
      section: context.t.habits.home,
      steps: [
        TutorialStep(_addHabitKey, context.t.habits.addHabit, t.addHabitDesc),
        TutorialStep(
          _checkInKey,
          context.t.habits.dailyCheckIn,
          t.dailyCheckinDesc,
        ),
        TutorialStep(_aiChatKey, context.t.habits.aiChat, t.coachDesc),
        TutorialStep(_dateKey, t.calendar, t.openCalendarDesc),
        TutorialStep(_viewTabKey, t.calendarViews, t.viewsDesc),
        TutorialStep(_goalsNavKey, t.movingToGoals, t.goalsPageDesc),
      ],
      onStepChanged: (step) {
        final calendar = step.target == _viewTabKey;
        if (_calendarOpen != calendar) setState(() => _calendarOpen = calendar);
      },
      lastLabel: t.goToGoals,
      onSkip: _skipTour,
      onFinish: () {
        setState(() => _isDashboardTutorialShowing = false);
        unawaited(ref.read(tutorialProvider.notifier).setTutorialSeen(true));
        _onItemTapped(2, bypassTutorialLock: true);
      },
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    _fadeController.dispose();
    _midnight?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<bool> _showNameDialog({required bool isPrivateMode}) async {
    if (_isNameDialogOpen || !mounted) return false;

    _isNameDialogOpen = true;
    try {
      final didSave = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) {
          return _NamePromptDialog(
            onSave: (name) =>
                _saveProfileName(name, isPrivateMode: isPrivateMode),
          );
        },
      );

      return didSave ?? false;
    } finally {
      _isNameDialogOpen = false;
    }
  }

  Future<bool> _saveProfileName(
    String name, {
    required bool isPrivateMode,
  }) async {
    if (isPrivateMode) {
      try {
        await ref
            .read(userProfileProvider.notifier)
            .updatePrivateProfile(fullName: name);
        return true;
      } catch (e, stack) {
        AppLogger.error(
          '[Profile] Private profile name update error',
          e,
          stack,
        );
        return false;
      }
    }

    return ref.read(authProvider.notifier).updateProfileName(name);
  }

  bool _isTutorialFlowIncomplete() {
    return !ref.read(tutorialProvider) ||
        !ref.read(goalsTutorialProvider) ||
        !ref.read(statsTutorialProvider);
  }

  void _onItemTapped(int index, {bool bypassTutorialLock = false}) {
    if (index == _selectedNavIndex) return;
    if (!bypassTutorialLock && _isTutorialFlowIncomplete()) return;

    if (bypassTutorialLock ||
        MediaQuery.disableAnimationsOf(context) ||
        (index - _selectedNavIndex).abs() > 1) {
      _pageController.jumpToPage(index);
      setState(() => _selectedNavIndex = index);
    } else {
      unawaited(
        _pageController.animateToPage(
          index,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutQuart,
        ),
      );
    }
    ref.hapticSelection();
  }

  @override
  Widget build(BuildContext context) {
    final currentView = ref.watch(calendarViewProvider);
    final hasSeenDashboardTutorial = ref.watch(tutorialProvider);
    final hasSeenGoalsTutorial = ref.watch(goalsTutorialProvider);
    final hasSeenStatsTutorial = ref.watch(statsTutorialProvider);
    final isTutorialNavigationLocked =
        !hasSeenDashboardTutorial ||
        !hasSeenGoalsTutorial ||
        !hasSeenStatsTutorial;

    // The app-wide biometric lock lives above this screen (BiometricLockGate).
    // Resume the deferred onboarding/tutorial flow once the lock is cleared.
    ref.listen<bool>(biometricLockActiveProvider, (previous, next) {
      if (previous == true && next == false && mounted) {
        _runStartupOnboardingFlow();
      }
    });

    // Listen for tutorial reset
    ref.listen<bool>(tutorialProvider, (previous, next) {
      if (next == false && mounted && !ref.read(biometricLockActiveProvider)) {
        _isDashboardTutorialShowing = false;
        _runStartupOnboardingFlow();
      }
    });

    return Scaffold(
      backgroundColor: context.appColors.background,
      drawerScrimColor: context.appColors.background.withValues(alpha: .82),
      drawer: isTutorialNavigationLocked ? null : _drawer(context),
      drawerEnableOpenDragGesture: !isTutorialNavigationLocked,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value:
              (Theme.of(context).brightness == Brightness.dark
                      ? SystemUiOverlayStyle.light
                      : SystemUiOverlayStyle.dark)
                  .copyWith(statusBarColor: Colors.transparent),
          child: _AppBar(
            locked: isTutorialNavigationLocked,
            homeActions: _selectedNavIndex == 1
                ? ProtocolloPanel(
                    checkInKey: _checkInKey,
                    aiChatKey: _aiChatKey,
                  )
                : null,
          ),
        ),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: 3,
            onPageChanged: (index) {
              setState(() => _selectedNavIndex = index);
            },
            physics: isTutorialNavigationLocked
                ? const NeverScrollableScrollPhysics()
                : const BouncingScrollPhysics(),
            itemBuilder: (context, index) {
              return AnimatedBuilder(
                animation: _pageController,
                builder: (context, child) {
                  double value = 1.0;
                  if (_pageController.position.haveDimensions) {
                    value = (_pageController.page! - index).abs();
                    // Fade and scale the adjacent page.
                    value = (1 - (value * 0.05)).clamp(0.9, 1.0);
                  } else {
                    // Initial state
                    value = index == _selectedNavIndex ? 1.0 : 0.95;
                  }

                  return Opacity(
                    opacity: ((value - 0.9) / 0.1).clamp(0.0, 1.0),
                    child: Transform.scale(scale: value, child: child),
                  );
                },
                child: _getPage(index, currentView),
              );
            },
          ),
          if (_isDashboardTutorialShowing) _homeTutorial(),
        ],
      ),
      bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : AppBottomNavBar(
              currentIndex: _selectedNavIndex,
              manageKey: _addHabitKey,
              navKeys: [_statsNavKey, _homeNavKey, _goalsNavKey],
              navigationEnabled: !isTutorialNavigationLocked,
              onTap: (index) {
                if (index == 1 && _calendarOpen) {
                  unawaited(_showDay(_today));
                }
                _onItemTapped(index);
              },
            ),
    );
  }

  Widget _drawer(BuildContext context) {
    final t = context.t;
    final profile = ref.watch(userProfileProvider);
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? t.habits.goodMorning
        : hour < 18
        ? t.habits.goodAfternoon
        : t.habits.goodEvening;
    final colors = context.appColors;
    Widget entry(
      IconData icon,
      String name,
      VoidCallback action, {
      int? index,
    }) {
      return ListTile(
        leading: Icon(icon, size: 21),
        title: Text(name),
        selected: index == _selectedNavIndex,
        selectedColor: context.signal,
        selectedTileColor: context.signal.withValues(alpha: .12),
        iconColor: colors.mutedForeground,
        titleTextStyle: TextStyle(
          color: colors.foreground,
          fontFamily: 'Inter',
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        onTap: () {
          Navigator.pop(context);
          action();
        },
      );
    }

    return Drawer(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      constraints: const BoxConstraints(minHeight: 114),
                      decoration: context.panel(tint: context.signal),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        alignment: AlignmentDirectional.centerStart,
                        children: [
                          const Positioned.fill(child: EvolveField()),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 14,
                              end: 100,
                              top: 14,
                              bottom: 14,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  greeting,
                                  style: TextStyle(
                                    color: colors.mutedForeground,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  profile.firstName ?? profile.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colors.foreground,
                                    fontWeight: FontWeight.w500,
                                    fontSize: 32,
                                    letterSpacing: -1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    entry(LucideIcons.house, t.habits.home, () {
                      unawaited(_showDay(_today));
                      _onItemTapped(1);
                    }, index: _calendarOpen ? null : 1),
                    entry(
                      LucideIcons.flag,
                      t.common.goals,
                      () => _onItemTapped(2),
                      index: 2,
                    ),
                    entry(
                      LucideIcons.chartNoAxesColumn,
                      t.habits.statistics,
                      () => _onItemTapped(0),
                      index: 0,
                    ),
                    const Divider(height: 30, indent: 14, endIndent: 14),
                    entry(LucideIcons.calendarDays, t.tutorial.calendar, () {
                      unawaited(_showDay(_today, calendar: true));
                      _onItemTapped(1);
                    }, index: _calendarOpen ? 1 : null),
                    entry(
                      LucideIcons.listTodo,
                      t.tutorial.manageHabits,
                      () => HabitManagementModal.show(context),
                    ),
                    entry(
                      LucideIcons.heartPulse,
                      t.habits.dailyCheckIn,
                      () => DailyCheckInModal.show(context),
                    ),
                    entry(
                      LucideIcons.messageCircleMore,
                      t.habits.aiChat,
                      () => openCoach(context, ref),
                    ),
                  ],
                ),
              ),
              const Divider(),
              entry(
                LucideIcons.settings2,
                t.common.appSettings,
                () => Navigator.push(context, AppSettingsScreen.route()),
              ),
              entry(
                LucideIcons.user,
                ref.watch(userProfileProvider).displayName,
                () => Navigator.push(context, ProfileScreen.route()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dateAction({
    Key? key,
    required String label,
    bool calendar = false,
    bool showChevron = false,
    bool highlighted = false,
  }) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Flexible(
      child: TextButton(
        key: key,
        style: TextButton.styleFrom(
          foregroundColor: highlighted
              ? context.signal
              : context.appColors.foreground,
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: () {
          ref.hapticSelection();
          _showDay(_today, calendar: calendar);
        },
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                calendar
                    ? LucideIcons.calendarDays
                    : rtl
                    ? LucideIcons.arrowRight
                    : LucideIcons.arrowLeft,
                color: context.signal,
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: highlighted ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              if (showChevron) ...[
                const SizedBox(width: 4),
                Icon(
                  rtl ? LucideIcons.chevronLeft : LucideIcons.chevronRight,
                  size: 14,
                  color: context.signal,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHomeBody(CalendarView currentView) {
    final habits = ref.watch(goalsProvider);
    final calendar = _calendarOpen;
    final compact = MediaQuery.sizeOf(context).height < 500;
    final selected = _selectedDay ?? _today;
    final past = selected != _today;
    final dates = MaterialLocalizations.of(context);
    final locale = LocaleSettings.currentLocale.languageCode;
    final logs = ref.watch(habitLogsProvider);
    final dateKey = DateFormat('yyyy-MM-dd', 'en');
    double? progress(DateTime day) {
      final record = logs[dateKey.format(day)];
      final scheduled = habits.where((h) => h.isScheduledOn(day)).toList();
      if (scheduled.isEmpty) return null;
      return scheduled.where((h) => record?[h.id] == 'done').length /
          scheduled.length;
    }

    final week = calendar
        ? <DateTime, double?>{}
        : {
            for (final day in weekDaysFor(_today))
              day: day.isAfter(_today) ? null : progress(day),
          };
    return PopScope(
      canPop: !past || _selectedNavIndex != 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && past && _selectedNavIndex == 1) {
          unawaited(_showDay(_today));
        }
      },
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: EvolvePageColumn(
          header: [
            const SyncOffBanner(),
            EvolveHeader(
              progress: calendar
                  ? null
                  : (week[selected] ?? progress(selected)),
              title: calendar
                  ? context.t.tutorial.calendar
                  : past
                  ? toBeginningOfSentenceCase(
                      DateFormat.EEEE(locale).format(selected),
                      locale,
                    )
                  : dates.currentDateLabel,
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _dateAction(
                    key: _dateKey,
                    label: calendar
                        ? dates.currentDateLabel
                        : past
                        ? DateFormat.MMMd(locale).format(selected)
                        : DateFormat.MMMEd(locale).format(selected),
                    calendar: !calendar,
                    showChevron: !calendar && !past,
                  ),
                  if (past) ...[
                    const SizedBox(width: 10),
                    _dateAction(
                      label: dates.currentDateLabel,
                      highlighted: true,
                    ),
                  ],
                ],
              ),
            ),
            if (calendar)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: ViewTabBar(key: _viewTabKey),
              )
            else if (!compact)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _TodayStrip(
                  today: _today,
                  selected: selected,
                  week: week,
                  onSelected: _showDay,
                ),
              ),
          ],
          body: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: SizedBox(
              width: double.infinity,
              child:
                  habits.isEmpty &&
                      (!calendar || currentView != CalendarView.vita)
                  ? _buildGlobalEmptyState()
                  : calendar
                  ? _buildViewContent(currentView)
                  : DayDetailsModal(
                      key: _dayDetails,
                      date: selected,
                      inline: true,
                      now: widget.now,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGlobalEmptyState() {
    final primaryColor = context.signal;

    return Container(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 280;
          return SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: compact ? 56 : 80,
                      height: compact ? 56 : 80,
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        LucideIcons.sparkles,
                        size: compact ? 28 : 40,
                        color: primaryColor,
                      ),
                    ),
                    SizedBox(height: compact ? 14 : 24),
                    Text(
                      context.t.habits.yourCanvasIsEmpty,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: compact ? 18 : 22,
                        fontWeight: FontWeight.w600,
                        color: context.appColors.foreground,
                        letterSpacing: -0.5,
                      ),
                    ),
                    SizedBox(height: compact ? 8 : 12),
                    Text(
                      context.t.habits.createYourFirstHabitToStart,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: compact ? 13 : 14,
                        color: context.appColors.mutedForeground,
                        height: 1.4,
                      ),
                    ),
                    SizedBox(height: compact ? 18 : 32),
                    EvolveButton(
                      label: context.t.habits.addHabit,
                      icon: LucideIcons.plus,
                      expand: false,
                      haptic: EvolveButtonHaptic.medium,
                      onPressed: () =>
                          HabitManagementModal.show(context, startAtForm: true),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildViewContent(CalendarView view) {
    switch (view) {
      case CalendarView.month:
        return const HabitCalendarWidget(key: ValueKey('month'));
      case CalendarView.week:
        return const WeeklyViewWidget(key: ValueKey('week'));
      case CalendarView.year:
        return const YearlyViewWidget(key: ValueKey('year'));
      case CalendarView.vita:
        return const LifeViewWidget(key: ValueKey('vita'));
    }
  }

  Widget _getPage(int index, CalendarView currentView) {
    switch (index) {
      case 0:
        return StatisticsScreen(
          isActive: _selectedNavIndex == 0,
          onSkipTutorial: _skipTour,
          onFinishTutorial: () {
            _showEndTutorialScreen();
          },
        );
      case 1:
        return _HomeTabWrapper(child: _buildHomeBody(currentView));
      case 2:
        return MacroGoalsScreen(
          isActive: _selectedNavIndex == 2,
          statsNavKey: _statsNavKey,
          onSkipTutorial: _skipTour,
          onFinishTutorial: () {
            _onItemTapped(0, bypassTutorialLock: true);
          },
        );
      default:
        return const SizedBox();
    }
  }
}

class _TourPage extends StatelessWidget {
  const _TourPage({
    required this.animation,
    required this.title,
    required this.subtitle,
    required this.label,
    required this.onPressed,
    this.onSkip,
  });

  final Animation<double> animation;
  final String title;
  final String subtitle;
  final String label;
  final VoidCallback onPressed;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FadeTransition(
      opacity: animation,
      child: SafeArea(
        minimum: const EdgeInsets.all(24),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const EvolveBanner(height: 130),
                      const SizedBox(height: 28),
                      Text(
                        title,
                        style: Theme.of(
                          context,
                        ).textTheme.headlineLarge?.copyWith(height: 1.15),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 16,
                          color: context.appColors.mutedForeground,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            EvolveButton(
              label: label,
              haptic: EvolveButtonHaptic.medium,
              onPressed: onPressed,
            ),
            if (onSkip != null)
              TextButton(
                onPressed: onSkip,
                style: TextButton.styleFrom(foregroundColor: context.signal),
                child: Text(context.t.tutorial.skipTour),
              ),
          ],
        ),
      ),
    ),
  );
}

class _NamePromptDialog extends ConsumerStatefulWidget {
  const _NamePromptDialog({required this.onSave});

  final Future<bool> Function(String name) onSave;

  @override
  ConsumerState<_NamePromptDialog> createState() => _NamePromptDialogState();
}

class _NamePromptDialogState extends ConsumerState<_NamePromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    final name = _controller.text.trim();
    if (name.isEmpty) return;

    ref.hapticMedium();
    final success = await widget.onSave(name);
    if (!mounted) return;

    if (success) {
      Navigator.pop(context, true);
      return;
    }

    showEvolveToast(
      context,
      message: context.t.habits.errorSavingPleaseTryAgain,
      kind: EvolveToastKind.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: context.appColors.card.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: context.appColors.border.withValues(alpha: 0.5),
                width: 1.5,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Icon
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.person_outline,
                    size: 32,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 24),

                Text(
                  context.t.habits.welcomeToEvolve,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: context.appColors.foreground,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.t.habits.toStartWhatShouldWeCall,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: context.appColors.mutedForeground,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 24),

                TextField(
                  controller: _controller,
                  decoration: InputDecoration(
                    labelText: context.t.habits.yourName,
                    labelStyle: TextStyle(
                      color: context.appColors.mutedForeground,
                      fontSize: 14,
                    ),
                    floatingLabelStyle: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    filled: true,
                    fillColor: context.appColors.background.withValues(
                      alpha: 0.5,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: context.appColors.border.withValues(alpha: 0.5),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: Theme.of(context).colorScheme.primary,
                        width: 1.5,
                      ),
                    ),
                  ),
                  style: TextStyle(
                    color: context.appColors.foreground,
                    fontFamily: 'Inter',
                  ),
                ),
                const SizedBox(height: 24),

                // Action Button
                GestureDetector(
                  onTap: _handleSubmit,
                  child: Container(
                    width: double.infinity,
                    height: 54,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Text(
                        context.t.habits.startNow,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeTabWrapper extends StatefulWidget {
  final Widget child;
  const _HomeTabWrapper({required this.child});

  @override
  State<_HomeTabWrapper> createState() => _HomeTabWrapperState();
}

class _HomeTabWrapperState extends State<_HomeTabWrapper>
    with AutomaticKeepAliveClientMixin {
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }

  @override
  bool get wantKeepAlive => true;
}

class _TodayStrip extends ConsumerWidget {
  const _TodayStrip({
    required this.today,
    required this.selected,
    required this.week,
    required this.onSelected,
  });

  final DateTime today;
  final DateTime selected;
  final ValueChanged<DateTime> onSelected;
  final Map<DateTime, double?> week;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dates = MaterialLocalizations.of(context);
    final colors = context.appColors;
    final tint = context.signal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          for (final day in week.keys)
            Expanded(
              child: Semantics(
                label: day == today
                    ? '${dates.currentDateLabel}, ${dates.formatFullDate(day)}'
                    : dates.formatFullDate(day),
                selected: day == selected,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: day.isAfter(today)
                      ? null
                      : () {
                          if (day == selected) return;
                          ref.hapticLight();
                          onSelected(day);
                        },
                  child: Column(
                    children: [
                      Text(
                        dates.narrowWeekdays[day.weekday % 7],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: day == selected
                              ? tint
                              : colors.mutedForeground,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 40,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (!day.isAfter(today))
                              SizedBox.square(
                                dimension: 38,
                                child: CircularProgressIndicator(
                                  value: week[day] ?? 0,
                                  strokeWidth: 2,
                                  strokeCap: StrokeCap.round,
                                  backgroundColor: colors.border,
                                  color: tint,
                                ),
                              ),
                            Container(
                              alignment: Alignment.center,
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: day == selected ? tint : null,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  dates.formatDecimal(day.day),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: day == selected
                                        ? colors.background
                                        : day.isAfter(today)
                                        ? colors.mutedForeground.withValues(
                                            alpha: .75,
                                          )
                                        : colors.foreground,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),
                      SizedBox.square(
                        dimension: 4,
                        child: day == today && day != selected
                            ? DecoratedBox(
                                decoration: BoxDecoration(
                                  color: tint,
                                  shape: BoxShape.circle,
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AppBar extends ConsumerWidget {
  const _AppBar({required this.locked, required this.homeActions});
  final Widget? homeActions;
  final bool locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProfileProvider);
    final private = ref.watch(activeDataModeProvider) == AppDataMode.private;
    final name = user.firstName ?? user.displayName;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            IconButton(
              tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
              onPressed: locked
                  ? null
                  : () => Scaffold.of(context).openDrawer(),
              icon: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final width in [21.0, 14.0])
                    Container(
                      width: width,
                      height: 1.8,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: context.appColors.foreground,
                    ),
                ],
              ),
            ),
            Expanded(child: Center(child: homeActions ?? const EvolveMark())),
            IconButton(
              tooltip: user.displayName,
              onPressed: () {
                ref.hapticMedium();
                Navigator.push(context, ProfileScreen.route());
              },
              icon: CircleAvatar(
                radius: 16,
                backgroundColor: context.signal.withValues(alpha: .16),
                child: user.avatarUrl == null || user.avatarUrl!.isEmpty
                    ? Text(
                        name.isEmpty
                            ? 'E'
                            : name.characters.first.toUpperCase(),
                        style: TextStyle(
                          color: context.signal,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    : ClipOval(
                        child: SizedBox.square(
                          dimension: 32,
                          child: ProfileAvatarImage(
                            avatarUrl: user.avatarUrl,
                            isPrivate: private,
                          ),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
