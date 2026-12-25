import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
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
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';
import '../../providers/tutorial_provider.dart';
import '../../core/app_logger.dart';
import '../../i18n/translations.g.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with TickerProviderStateMixin {
  bool _calendarOpen = false;
  Timer? _midnight;
  late final AppLifecycleListener _lifecycle;

  void _refreshDay() {
    _midnight?.cancel();
    final now = DateTime.now();
    _midnight = Timer(shiftDays(now, 1).difference(now), _refreshDay);
    if (mounted) setState(() {});
  }

  int _selectedNavIndex = 1; // Starts on Home (now at index 1)
  late PageController _pageController;
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  final GlobalKey _checkInKey = GlobalKey();
  final GlobalKey _aiChatKey = GlobalKey();
  final GlobalKey _manageHabitsKey = GlobalKey();
  final GlobalKey _viewTabKey = GlobalKey();
  final GlobalKey _calendarBoxKey = GlobalKey();
  final GlobalKey _addHabitKey = GlobalKey();
  final GlobalKey _statsNavKey = GlobalKey();
  final GlobalKey _homeNavKey = GlobalKey();
  final GlobalKey _goalsNavKey = GlobalKey();
  bool _isRunningStartupOnboardingFlow = false;
  bool _isNameDialogOpen = false;
  bool _isWelcomeDialogOpen = false;
  bool _isDashboardTutorialShowing = false;
  Timer? _dashboardTutorialStartTimer;
  TutorialCoachMark? _dashboardTutorial;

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
      unawaited(_showWelcomeScreen());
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
            transitionDuration: const Duration(milliseconds: 500),
            pageBuilder: (context, animation, secondaryAnimation) {
              return _TourPage(
                animation: animation,
                title: context.t.tutorial.welcomeToEvolve,
                subtitle: context.t.tutorial.welcomeDesc,
                label: context.t.habits.startTour,
                onPressed: () => Navigator.pop(context, true),
              );
            },
          ) ??
          false;
    } finally {
      _isWelcomeDialogOpen = false;
    }

    if (shouldStartTutorial && mounted) {
      _scheduleTutorialStart();
    }
  }

  void _scheduleTutorialStart() {
    _dashboardTutorialStartTimer?.cancel();
    _dashboardTutorialStartTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || _isNameDialogOpen) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_isNameDialogOpen) {
          _showTutorial();
        }
      });
    });
  }

  void _showEndTutorialScreen() {
    showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (context, animation, secondaryAnimation) {
        return _TourPage(
          animation: animation,
          title: context.t.tutorial.youAreReady,
          subtitle: context.t.tutorial.theJourneyStartsNowGiveYour,
          label: context.t.habits.start,
          onPressed: () {
            ref.read(tutorialProvider.notifier).setTutorialSeen(true);
            ref.read(calendarViewProvider.notifier).setView(CalendarView.month);
            Navigator.pop(context);
            _onItemTapped(1, bypassTutorialLock: true);
          },
        );
      },
    );
  }

  Widget _buildTutorialContent(
    String title,
    String description,
    TutorialCoachMarkController controller, {
    bool isFirst = false,
    bool isLast = false,
    VoidCallback? onNextPressed,
    String? nextButtonText,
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

    return Align(
      alignment: AlignmentDirectional.topStart,
      child: SizedBox(
        width: maxWidth,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Container(
            padding: cardPadding,
            decoration: BoxDecoration(
              color: context.appColors.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.5),
                width: 1.5,
              ),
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
                            fontWeight: FontWeight.w600,
                            color: context.appColors.foreground,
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
                      color: context.appColors.mutedForeground,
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
                            controller.previous();
                          },
                          child: Text(
                            context.t.tutorial.back,
                            style: TextStyle(
                              color: context.appColors.mutedForeground,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                      ElevatedButton(
                        onPressed: () {
                          ref.hapticSelection();
                          if (onNextPressed != null) {
                            onNextPressed();
                          } else if (isLast) {
                            controller.skip();
                          } else {
                            controller.next();
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.primary,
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
                          nextButtonText ??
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
      ),
    );
  }

  bool _canStartDashboardTutorial() {
    if (!mounted ||
        _isNameDialogOpen ||
        _isWelcomeDialogOpen ||
        _isDashboardTutorialShowing) {
      return false;
    }

    final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
    if (!isCurrentRoute) return false;

    return [
      _checkInKey,
      _aiChatKey,
      _manageHabitsKey,
      _viewTabKey,
      _calendarBoxKey,
      _goalsNavKey,
    ].every((key) => key.currentContext != null);
  }

  void _completeDashboardTutorial() {
    unawaited(ref.read(tutorialProvider.notifier).setTutorialSeen(true));
  }

  void _clearDashboardTutorialState({bool removeOverlay = false}) {
    _dashboardTutorialStartTimer?.cancel();
    if (removeOverlay) {
      _dashboardTutorial?.removeOverlayEntry();
    }
    _dashboardTutorial = null;
    _isDashboardTutorialShowing = false;
  }

  void _finishDashboardTutorial({bool advanceToGoals = false}) {
    if (!mounted) return;

    _clearDashboardTutorialState(removeOverlay: true);
    _completeDashboardTutorial();

    if (!advanceToGoals) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _onItemTapped(2, bypassTutorialLock: true);
    });
  }

  void _showTutorial() {
    if (!_canStartDashboardTutorial()) return;

    final List<TargetFocus> targets = [
      TargetFocus(
        identify: "Daily Check-in",
        keyTarget: _checkInKey,
        enableTargetTab: false,
        enableOverlayTab: false,
        contents: [
          TargetContent(
            align: ContentAlign.bottom,
            builder: (context, controller) {
              return _buildTutorialContent(
                context.t.tutorial.dailyCheckIn,
                context.t.tutorial.dailyCheckinDesc,
                controller,
                isFirst: true,
              );
            },
          ),
        ],
      ),
      TargetFocus(
        identify: "AI Chat",
        keyTarget: _aiChatKey,
        enableTargetTab: false,
        enableOverlayTab: false,
        contents: [
          TargetContent(
            align: ContentAlign.bottom,
            builder: (context, controller) {
              return _buildTutorialContent(
                context.t.tutorial.aiChat,
                context.t.tutorial.yourPersonalAiAssistantAskFor,
                controller,
              );
            },
          ),
        ],
      ),
      TargetFocus(
        identify: "Gestione Abitudini",
        keyTarget: _manageHabitsKey,
        enableTargetTab: false,
        enableOverlayTab: false,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            builder: (context, controller) {
              return _buildTutorialContent(
                context.t.tutorial.manageHabits,
                context.t.tutorial.addEditOrDeleteDailyHabits,
                controller,
              );
            },
          ),
        ],
      ),
      TargetFocus(
        identify: "Viste Calendario",
        keyTarget: _viewTabKey,
        enableTargetTab: false,
        enableOverlayTab: false,
        contents: [
          TargetContent(
            align: ContentAlign.bottom,
            builder: (context, controller) {
              return _buildTutorialContent(
                context.t.tutorial.calendarViews,
                context.t.tutorial.navigateBetweenDifferentViewsToSee,
                controller,
              );
            },
          ),
        ],
      ),
      TargetFocus(
        identify: "Calendario Box",
        keyTarget: _calendarBoxKey,
        enableTargetTab: false,
        enableOverlayTab: false,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            builder: (context, controller) {
              return _buildTutorialContent(
                context.t.tutorial.calendar,
                context.t.tutorial.simplyClickOnADayTo,
                controller,
              );
            },
          ),
        ],
      ),
      TargetFocus(
        identify: "Obiettivi Nav",
        keyTarget: _goalsNavKey,
        enableTargetTab: false,
        enableOverlayTab: false,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            builder: (context, controller) {
              return _buildTutorialContent(
                context.t.tutorial.movingToGoals,
                context.t.tutorial.goalsPageDesc,
                controller,
                isLast: true,
                nextButtonText: context.t.tutorial.goToGoals,
                onNextPressed: () {
                  _finishDashboardTutorial(advanceToGoals: true);
                },
              );
            },
          ),
        ],
      ),
    ];

    final tutorial = TutorialCoachMark(
      targets: targets,
      colorShadow: Colors.black,
      hideSkip: true,
      paddingFocus: 10,
      opacityShadow: 0.85,
      focusAnimationDuration: const Duration(milliseconds: 400),
      unFocusAnimationDuration: Duration.zero,
      pulseEnable: false,
      onFinish: () {
        _finishDashboardTutorial();
      },
      onSkip: () {
        _finishDashboardTutorial();
        return true;
      },
    );
    _dashboardTutorial = tutorial;
    _isDashboardTutorialShowing = true;
    try {
      tutorial.show(context: context);
    } catch (e, stack) {
      _clearDashboardTutorialState();
      AppLogger.warning(
        '[Tutorial] Unable to start dashboard tutorial',
        e,
        stack,
      );
    }
  }

  @override
  void dispose() {
    _dashboardTutorialStartTimer?.cancel();
    _dashboardTutorial?.removeOverlayEntry();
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

    if (MediaQuery.disableAnimationsOf(context) ||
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
        _clearDashboardTutorialState(removeOverlay: true);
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
      body: PageView.builder(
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
      bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : AppBottomNavBar(
              currentIndex: _selectedNavIndex,
              manageKey: _manageHabitsKey,
              navKeys: [_statsNavKey, _homeNavKey, _goalsNavKey],
              navigationEnabled: !isTutorialNavigationLocked,
              onTap: (index) {
                if (index == 1 && _calendarOpen) {
                  setState(() => _calendarOpen = false);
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
                      setState(() => _calendarOpen = false);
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
                      setState(() => _calendarOpen = true);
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

  Widget _buildHomeBody(CalendarView currentView) {
    final habits = ref.watch(goalsProvider);
    final calendar = _calendarOpen || !ref.watch(tutorialProvider);
    final compact = MediaQuery.sizeOf(context).height < 500;
    final now = DateTime.now();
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
            for (final day in weekDaysFor(now))
              day: day.isAfter(now) ? null : progress(day),
          };
    return FadeTransition(
      opacity: _fadeAnimation,
      child: EvolvePageColumn(
        header: [
          const SyncOffBanner(),
          EvolveHeader(
            progress: week[DateUtils.dateOnly(now)],
            title: calendar
                ? context.t.tutorial.calendar
                : MaterialLocalizations.of(context).currentDateLabel,
            action: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: context.appColors.foreground,
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () {
                ref.hapticSelection();
                setState(() => _calendarOpen = !calendar);
              },
              icon: Icon(
                calendar
                    ? Directionality.of(context) == TextDirection.rtl
                          ? LucideIcons.arrowRight
                          : LucideIcons.arrowLeft
                    : LucideIcons.calendarDays,
                color: context.signal,
                size: 16,
              ),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      calendar
                          ? MaterialLocalizations.of(context).currentDateLabel
                          : DateFormat.MMMEd(
                              LocaleSettings.currentLocale.languageCode,
                            ).format(now),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                  if (!calendar) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? LucideIcons.chevronLeft
                          : LucideIcons.chevronRight,
                      size: 14,
                      color: context.signal,
                    ),
                  ],
                ],
              ),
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
              child: _TodayStrip(now: now, week: week),
            ),
        ],
        body: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
          child: SizedBox(
            key: _calendarBoxKey,
            width: double.infinity,
            child:
                habits.isEmpty &&
                    (!calendar || currentView != CalendarView.vita)
                ? _buildGlobalEmptyState()
                : calendar
                ? _buildViewContent(currentView)
                : DayDetailsModal(date: DateUtils.dateOnly(now), inline: true),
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
                      key: _addHabitKey,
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
  });

  final Animation<double> animation;
  final String title;
  final String subtitle;
  final String label;
  final VoidCallback onPressed;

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

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.t.habits.errorSavingPleaseTryAgain)),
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
                          color:
                              Theme.of(
                                    context,
                                  ).colorScheme.primary.computeLuminance() >
                                  0.5
                              ? Colors.black
                              : Colors.white,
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
  const _TodayStrip({required this.now, required this.week});
  final DateTime now;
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
                label: dates.formatFullDate(day),
                selected: DateUtils.isSameDay(now, day),
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: day.isAfter(now)
                      ? null
                      : () {
                          ref.hapticLight();
                          showModalBottomSheet<void>(
                            context: context,
                            backgroundColor: Colors.transparent,
                            isScrollControlled: true,
                            builder: (_) => DayDetailsModal(date: day),
                          );
                        },
                  child: Column(
                    children: [
                      Text(
                        dates.narrowWeekdays[day.weekday % 7],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: DateUtils.isSameDay(now, day)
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
                            if (!day.isAfter(now))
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
                                color: DateUtils.isSameDay(now, day)
                                    ? tint
                                    : null,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  dates.formatDecimal(day.day),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: DateUtils.isSameDay(now, day)
                                        ? colors.background
                                        : day.isAfter(now)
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
