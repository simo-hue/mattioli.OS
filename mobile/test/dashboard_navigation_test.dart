import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mattioli_os/core/theme.dart';
import 'package:mattioli_os/ui/kit/evolve_header.dart';
import 'package:mattioli_os/i18n/translations.g.dart';
import 'package:mattioli_os/models/goal.dart';
import 'package:mattioli_os/models/daily_mood.dart';
import 'package:mattioli_os/providers/mood_provider.dart';
import 'package:mattioli_os/ui/screens/ai_chat_screen.dart';
import 'package:mattioli_os/ui/widgets/daily_check_in_modal.dart';
import 'package:mattioli_os/ui/widgets/day_details_modal.dart';
import 'package:mattioli_os/ui/widgets/pro_features_modal.dart';
import 'package:mattioli_os/models/macro_goal.dart';
import 'package:mattioli_os/providers/auth_provider.dart';
import 'package:mattioli_os/providers/goal_provider.dart';
import 'package:mattioli_os/providers/user_provider.dart';
import 'package:mattioli_os/providers/macro_goals_provider.dart';
import 'package:mattioli_os/providers/shared_prefs_provider.dart';
import 'package:mattioli_os/core/classic_theme.dart';
import 'package:mattioli_os/providers/interface_provider.dart';
import 'package:mattioli_os/providers/macro_goals_stats_provider.dart';
import 'package:mattioli_os/ui/screens/interface_home.dart';
import 'package:mattioli_os/ui/widgets/profile_avatar_image.dart';
import 'package:mattioli_os/ui/classic/screens/statistics_screen.dart'
    as classic;
import 'package:mattioli_os/ui/classic/screens/macro_goals_screen.dart'
    as classic;
import 'package:mattioli_os/ui/classic/widgets/view_tab_bar.dart' as classic;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:mattioli_os/ui/widgets/habit_management_modal.dart';
import 'package:mattioli_os/ui/widgets/view_tab_bar.dart';
import 'package:intl/date_symbol_data_local.dart';

class _User extends UserProfileNotifier {
  @override
  UserProfile build() => const UserProfile(firstName: 'Simo');
}

class _Auth extends AuthNotifier {
  @override
  AuthState build() => const AuthState(isLoggedIn: true);
}

class _Habits extends GoalsNotifier {
  @override
  List<Goal> build() => [
    for (final (i, title) in [
      'Morning workout',
      'Read 20 pages',
      'Meditate',
      'Evening walk',
      'Drink water',
      'Write journal',
    ].indexed)
      Goal(
        id: '$i',
        title: title,
        color: [Colors.amber, Colors.lightBlue, Colors.pink][i % 3],
        startDate: DateTime(2026, 1, 1),
      ),
  ];
}

class _Logs extends HabitLogsNotifier {
  _Logs(this.now);
  final DateTime Function() now;

  @override
  Future<bool> setStatus(DateTime date, String habitId, String? status) async {
    final key = DateFormat('yyyy-MM-dd', 'en').format(date);
    final day = {...?state[key]};
    if (status == null) {
      day.remove(habitId);
    } else {
      day[habitId] = status;
    }
    state = {...state, key: day};
    return true;
  }

  @override
  Future<void> recomputeStreaksForHabits(Set<String> habitIds) async {}

  @override
  Future<void> cycleStatus(DateTime date, String habitId) async {
    final key = DateFormat('yyyy-MM-dd').format(date);
    state = {
      ...state,
      key: {...?state[key], habitId: 'done'},
    };
  }

  @override
  HabitLogsMap build() => {
    DateFormat('yyyy-MM-dd', 'en').format(now()): {
      '0': 'done',
      '1': 'done',
      '4': 'done',
      '5': 'done',
    },
  };
}

class _Goals extends MacroGoalsNotifier {
  @override
  MacroGoalsState build() => MacroGoalsState(
    goals: [
      for (final (i, title) in [
        'Publish the new video',
        'Complete the business plan',
        'Finish the redesign',
        'Review the budget',
      ].indexed)
        MacroGoal(
          id: '$i',
          title: title,
          type: GoalType.monthly,
          status: i == 3 ? GoalStatus.completed : GoalStatus.active,
          year: DateTime.now().year,
          month: DateTime.now().month,
          createdAt: DateTime.now(),
        ),
    ],
  );
}

class _Moods extends DailyMoodsNotifier {
  @override
  DailyMoodsMap build() => {};

  @override
  Future<void> saveMood(DateTime date, int mood, int energy) async {
    final day = DateFormat('yyyy-MM-dd', 'en').format(date);
    state = {
      day: DailyMood(
        id: 'test',
        userId: 'test',
        date: day,
        moodScore: mood,
        energyScore: energy,
      ),
    };
  }
}

Future<GlobalKey> _pumpHome(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  bool pro = false,
  bool tour = false,
  bool upgrade = false,
  AppLocale locale = AppLocale.en,
  double textScale = 1,
  bool light = false,
  bool reduceMotion = false,
  DateTime Function() now = DateTime.now,
}) async {
  await tester.runAsync(() => LocaleSettings.setLocale(locale));
  addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    if (upgrade) 'has_completed_consent': true,
    'pref_is_pro': pro,
  });
  final prefs = await SharedPreferences.getInstance();
  await initializeInterface(prefs);
  await prefs.setBool('has_seen_tutorial_supabase', !tour);
  await prefs.setBool('has_seen_goals_tutorial_supabase', !tour);
  await prefs.setBool('has_seen_stats_tutorial_supabase', !tour);
  final key = GlobalKey();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        globalTrendProvider.overrideWith((ref, timeframe) async => []),
        bestHabitsProvider.overrideWith((ref, timeframe) async => []),
        criticalHabitsProvider.overrideWith((ref) async => []),
        authProvider.overrideWith(_Auth.new),
        goalsProvider.overrideWith(_Habits.new),
        habitLogsProvider.overrideWith(() => _Logs(now)),
        dailyMoodsProvider.overrideWith(_Moods.new),
        macroGoalsProvider.overrideWith(_Goals.new),
        macroGoalsStatsProvider.overrideWith(
          (ref, year) async => {'total_goals': 4, 'completed_goals': 1},
        ),
        userProfileProvider.overrideWith(_User.new),
      ],
      child: TranslationProvider(
        child: Consumer(
          builder: (context, ref, _) {
            final isClassic =
                ref.watch(interfaceProvider) == AppInterface.classic;
            return MaterialApp(
              theme: isClassic
                  ? (light
                        ? ClassicTheme.lightTheme(Colors.blue)
                        : ClassicTheme.darkTheme(null))
                  : light
                  ? AppTheme.lightTheme(Colors.blue)
                  : AppTheme.darkTheme(null),
              locale: locale.flutterLocale,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                  disableAnimations: reduceMotion,
                ),
                child: child!,
              ),
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              supportedLocales: AppLocaleUtils.supportedLocales,
              home: InterfaceHome(key: key, now: now),
            );
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  return key;
}

void main() {
  setUpAll(() => initializeDateFormatting());

  for (final (locale, size, scale) in [
    for (final locale in AppLocale.values) (locale, const Size(320, 568), 1.5),
    (AppLocale.en, const Size(568, 320), 1.0),
    (AppLocale.de, const Size(320, 568), 3.1),
  ]) {
    testWidgets(
      'Guided tour follows live controls in ${locale.name} at ${scale}x',
      (tester) async {
        await _pumpHome(
          tester,
          tour: true,
          locale: locale,
          light: locale == AppLocale.it,
          size: size,
          textScale: scale,
        );
        final copy = t.tutorial;
        Future<void> tap(String label) async {
          await tester.tap(find.text(label).hitTestable().last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        await tap(t.habits.startTour);
        expect(find.byType(ViewTabBar), findsNothing);
        for (final description in [
          copy.addHabitDesc,
          copy.dailyCheckinDesc,
          copy.coachDesc,
          copy.openCalendarDesc,
          copy.viewsDesc,
        ]) {
          expect(find.text(description), findsOneWidget);
          if (description == copy.viewsDesc) {
            expect(find.byType(ViewTabBar), findsOneWidget);
            await tester.tap(find.byTooltip(copy.back));
            await tester.pumpAndSettle();
            expect(find.byType(ViewTabBar), findsNothing);
            await tap(copy.next);
          }
          await tap(copy.next);
        }
        await tap(copy.goToGoals);
        for (final description in [
          copy.planningDesc,
          copy.newGoalDesc,
          copy.markGoalDesc,
          copy.goalActionsDesc,
          copy.analyticsTabDesc,
        ]) {
          expect(find.text(description), findsOneWidget);
          await tap(copy.next);
        }
        await tap(copy.goToStats);
        expect(find.text(copy.filterHabitDesc), findsOneWidget);
        await tap(copy.next);
        expect(find.text(copy.statsSectionsDesc), findsOneWidget);
        await tap(copy.finish);
        expect(find.text(copy.finishDesc), findsOneWidget);
        await tap(t.habits.home);
        expect(find.byType(ViewTabBar), findsNothing);
        await tester.tap(find.byTooltip(t.common.goals));
        await tester.pumpAndSettle();
        expect(find.text(t.macroGoals.tutorialGoal), findsNothing);
        expect(find.text(t.macroGoals.performanceAnalysis), findsOneWidget);
      },
    );
  }

  for (final welcome in [true, false]) {
    testWidgets(
      'Skip unlocks all tabs from ${welcome ? "welcome" : "a card"}',
      (tester) async {
        await _pumpHome(tester, tour: true, reduceMotion: true);
        if (!welcome) {
          await tester.tap(find.text(t.habits.startTour));
          await tester.pumpAndSettle();
        }
        await tester.tap(
          find.text(welcome ? t.tutorial.skipTour : t.tutorial.skip),
        );
        await tester.pumpAndSettle();
        final prefs = await SharedPreferences.getInstance();
        for (final key in ['tutorial', 'goals_tutorial', 'stats_tutorial']) {
          expect(prefs.getBool('has_seen_${key}_supabase'), isTrue);
          expect(prefs.getBool('has_seen_${key}_private'), isNull);
        }
        await tester.tap(find.byTooltip(t.habits.statistics));
        await tester.pumpAndSettle();
        expect(find.text(t.reports.consistency), findsOneWidget);
      },
    );
  }

  testWidgets('Compact Statistics keeps the shared range selector usable', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      size: const Size(320, 568),
      textScale: 1.5,
      light: true,
    );
    await tester.tap(find.byTooltip('Statistics'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.reports.days(n: 30)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.reports.days(n: 7)));
    await tester.pumpAndSettle();
    expect(find.text(t.reports.days(n: 7)), findsOneWidget);
    expect(find.text(t.reports.consistency), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets(
    'Goals shortcut opens goal reports and keeps yearly details Pro',
    (tester) async {
      await _pumpHome(tester);
      await tester.tap(find.byTooltip(t.common.goals));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.reports.view).hitTestable());
      await tester.pumpAndSettle();
      expect(find.text(t.reports.goals).hitTestable(), findsOneWidget);
      await tester.tap(find.text(t.macroGoals.allYears).hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('${DateTime.now().year}').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(ProFeaturesModal), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    },
  );
  testWidgets('Home shortcut opens Pro habit reports and returns to Today', (
    tester,
  ) async {
    await _pumpHome(tester, pro: true);
    await tester.longPress(find.text('Read 20 pages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.reports.view).hitTestable());
    await tester.pumpAndSettle();
    expect(find.text(t.reports.best), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('4 / 6'), findsOneWidget);
  });
  testWidgets('Free habit details remain locked', (tester) async {
    await _pumpHome(tester);
    await tester.tap(find.byTooltip(t.habits.statistics));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Morning workout').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(ProFeaturesModal), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
  test('saved calendar names resolve consistently across app versions', () {
    for (final (raw, expected) in [
      ('month', CalendarView.month),
      ('MESE', CalendarView.month),
      ('giorno', CalendarView.month),
      ('year', CalendarView.year),
      ('anno', CalendarView.year),
      ('vita', CalendarView.vita),
      ('life', CalendarView.vita),
      ('week', CalendarView.week),
      ('settimana', CalendarView.week),
      ('unknown', CalendarView.week),
    ]) {
      expect(CalendarView.fromPreference(raw), expected, reason: raw);
    }
  });

  for (final tab in ['Goals', 'Statistics']) {
    testWidgets('Replay from $tab returns to the Home tour anchors', (
      tester,
    ) async {
      await _pumpHome(tester, reduceMotion: true);
      await tester.tap(find.byTooltip(tab));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Simo'));
      await tester.pumpAndSettle();
      final replay = find.text(t.profile.repeatTutorial);
      await tester.ensureVisible(replay);
      await tester.pumpAndSettle();
      await tester.tap(replay);
      await tester.pumpAndSettle();
      expect(find.text(t.habits.startTour), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(t.habits.startTour), findsOneWidget);
      await tester.tap(find.text(t.habits.startTour));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(t.tutorial.addHabitDesc), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });
  }

  // Friday keeps both quick logging and older days in the visible week,
  // independent of the weekday on which the suite runs.
  Future<void> tapAndSettle(WidgetTester tester, Finder target) async {
    await tester.tap(target.hitTestable().last);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Settings switches both ways without losing habits or relaunching',
    (tester) async {
      final key = await _pumpHome(tester, reduceMotion: true);
      final container = ProviderScope.containerOf(
        key.currentContext!,
        listen: false,
      );
      final initial = container.read(goalsProvider);
      final labels = t.settings.appearance;
      await tapAndSettle(tester, find.byTooltip('Open navigation menu'));
      await tapAndSettle(tester, find.text(t.common.appSettings));
      await tapAndSettle(tester, find.text(labels.classic));
      expect(container.read(interfaceProvider), AppInterface.classic);
      expect(key.currentContext!.appColors.isClassic, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(classic.ViewTabBar), findsOneWidget);
      expect(find.text(t.habits.protocol), findsOneWidget);
      await tapAndSettle(tester, find.byIcon(LucideIcons.activity));
      expect(find.byType(classic.StatisticsScreen), findsOneWidget);
      expect(find.text(t.statistics.allHabits), findsOneWidget);
      await tapAndSettle(tester, find.byIcon(LucideIcons.chartPie));
      expect(find.byType(classic.MacroGoalsScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Draft for next week');
      await tester.pumpAndSettle();
      await tapAndSettle(tester, find.byType(ProfileAvatarImage));
      await tapAndSettle(tester, find.text(t.common.appSettings));
      await tapAndSettle(tester, find.text(labels.modern));
      for (var i = 0; i < 2; i++) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      expect(find.text('Read 20 pages'), findsOneWidget);
      expect(container.read(goalsProvider), same(initial));
      expect(container.read(interfaceProvider), AppInterface.modern);
      expect(key.currentContext!.appColors.isClassic, isFalse);
      await tapAndSettle(tester, find.byTooltip(t.common.goals));
      expect(find.text('Draft for next week'), findsOneWidget);
    },
  );

  testWidgets(
    'Classic welcome remains usable with large text and system Back',
    (tester) async {
      await _pumpHome(
        tester,
        upgrade: true,
        tour: true,
        reduceMotion: true,
        size: const Size(320, 568),
        textScale: 1.6,
        locale: AppLocale.de,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(t.classicTutorial.welcomeDesc), findsOneWidget);
      expect(find.text(t.habits.startTour).hitTestable(), findsOneWidget);
    },
  );

  testWidgets('An upgrade opens Classic and can complete its original tour', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      upgrade: true,
      tour: true,
      reduceMotion: true,
      light: true,
    );
    final copy = t.classicTutorial;
    expect(find.text(copy.welcomeDesc), findsOneWidget);
    await tapAndSettle(tester, find.text(t.habits.startTour));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    for (final (desc, action) in [
      (copy.dailyCheckinDesc, copy.next),
      (copy.yourPersonalAiAssistantAskFor, copy.next),
      (copy.addEditOrDeleteDailyHabits, copy.next),
      (copy.navigateBetweenDifferentViewsToSee, copy.next),
      (copy.simplyClickOnADayTo, copy.next),
      (copy.goalsPageDesc, copy.goToGoals),
      (copy.hereYouCanSelectTheTime, copy.next),
      (copy.fromHereYouCanInsertA, copy.next),
      (copy.markGoalDesc, copy.next),
      (copy.assignCategoryDesc, copy.next),
      (copy.rescheduleGoalDesc, copy.next),
      (copy.editGoalDesc, copy.next),
      (copy.deleteGoalDesc, copy.next),
      (copy.analyticsTabDesc, copy.continueLabel),
      (copy.toViewStatisticsForYourDaily, copy.goToStats),
      (copy.filterHabitDesc, copy.next),
      (copy.statsSectionsDesc, copy.finish),
      (copy.theJourneyStartsNowGiveYour, t.habits.start),
    ]) {
      expect(find.text(desc), findsOneWidget);
      await tapAndSettle(tester, find.text(action));
    }
    expect(find.byType(classic.ViewTabBar), findsOneWidget);
  });

  for (final locale in AppLocale.values) {
    testWidgets('Classic settings remain reachable in ${locale.name}', (
      tester,
    ) async {
      await _pumpHome(
        tester,
        upgrade: true,
        reduceMotion: true,
        locale: locale,
        size: const Size(320, 568),
        textScale: 1.3,
      );
      await tapAndSettle(tester, find.byType(ProfileAvatarImage));
      await tester.scrollUntilVisible(
        find.text(t.common.appSettings),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tapAndSettle(tester, find.text(t.common.appSettings));
      await tapAndSettle(tester, find.text(t.settings.appearance.modern));
      expect(
        find.byType(classic.ViewTabBar, skipOffstage: false),
        findsNothing,
      );
    });
  }

  DateTime friday() => DateTime(2026, 12, 25, 12);

  Future<void> tapDay(WidgetTester tester, int day) async {
    await tester.tap(find.text('$day'));
    await tester.pumpAndSettle();
  }

  testWidgets('Home selects yesterday inline and logs only to that date', (
    tester,
  ) async {
    await _pumpHome(tester, now: friday);
    final dial = find.byType(EvolveDial);
    final details = find.byType(DayDetailsModal);
    await tapDay(tester, 26);
    expect(tester.widget<EvolveDial>(dial).value, 4 / 6);
    await tapDay(tester, 24);
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.widget<DayDetailsModal>(details).inline, isTrue);
    expect(
      tester.widget<DayDetailsModal>(details).date,
      DateTime(2026, 12, 24),
    );
    expect(find.text('Thursday'), findsOneWidget);
    expect(find.text('Dec 24'), findsOneWidget);
    expect(find.byTooltip(t.habits.editThisDay), findsNothing);
    expect(tester.widget<EvolveDial>(dial).value, 0);
    await tester.tap(find.text('Meditate'));
    await tester.pumpAndSettle();
    expect(tester.widget<EvolveDial>(dial).value, 1 / 6);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(tester.widget<EvolveDial>(dial).value, 4 / 6);
    await tapDay(tester, 24);
    expect(find.text('1 / 6'), findsOneWidget);
    await tapDay(tester, 25);
    expect(find.text('4 / 6'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('Keeping a staged edit cancels a switch to Classic', (
    tester,
  ) async {
    final key = await _pumpHome(tester, now: friday, reduceMotion: true);
    await tapDay(tester, 23);
    await tapAndSettle(tester, find.byTooltip(t.habits.editThisDay));
    await tapAndSettle(tester, find.text('Read 20 pages'));
    await tapAndSettle(tester, find.byTooltip('Open navigation menu'));
    await tapAndSettle(tester, find.text(t.common.appSettings));
    await tapAndSettle(tester, find.text(t.settings.appearance.classic));
    await tapAndSettle(tester, find.text(t.habits.keepEditing));
    expect(
      ProviderScope.containerOf(
        key.currentContext!,
        listen: false,
      ).read(interfaceProvider),
      AppInterface.modern,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text(t.common.actions.save));
    expect(find.text('1 / 6'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Past drafts stay on their day until saved or discarded', (
    tester,
  ) async {
    await _pumpHome(tester, now: friday, reduceMotion: true);
    await tapDay(tester, 23);
    final edit = find.byTooltip(t.habits.editThisDay);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read 20 pages'));
    await tester.pumpAndSettle();
    await tapDay(tester, 24);
    await tester.tap(find.text(t.habits.keepEditing));
    await tester.pumpAndSettle();
    expect(find.text('Wednesday'), findsOneWidget);
    await tester.tap(find.text(t.common.actions.save));
    await tester.pumpAndSettle();
    expect(find.text('1 / 6'), findsOneWidget);
    expect(tester.widget<EvolveDial>(find.byType(EvolveDial)).value, 1 / 6);
    await tester.pump(const Duration(seconds: 3));

    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Meditate'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.calendarDays));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.habits.discard));
    await tester.pumpAndSettle();
    expect(find.byType(ViewTabBar), findsOneWidget);
    await tester.tap(find.byTooltip(t.habits.home));
    await tester.pumpAndSettle();
    await tapDay(tester, 23);
    expect(find.text('1 / 6'), findsOneWidget);
    expect(edit, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('4 / 6'), findsOneWidget);
  });

  testWidgets('A past-day draft survives a tab change and midnight', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 25, 23, 59, 45);
    await _pumpHome(tester, now: () => now, reduceMotion: true);
    await tapDay(tester, 23);
    await tester.tap(find.byTooltip(t.habits.editThisDay));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Meditate'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(t.common.goals));
    await tester.pumpAndSettle();
    now = DateTime(2026, 12, 26);
    await tester.pump(const Duration(seconds: 16));
    await tester.tap(find.byTooltip(t.habits.home));
    await tester.pumpAndSettle();
    expect(find.text('Wednesday'), findsOneWidget);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.habits.discard));
    await tester.pumpAndSettle();
    expect(find.text('Sat, Dec 26'), findsOneWidget);
    await tapDay(tester, 23);
    expect(find.text('0 / 6'), findsOneWidget);
  });

  for (final locale in AppLocale.values) {
    testWidgets('Compact past-day controls in ${locale.name}', (tester) async {
      final key = await _pumpHome(
        tester,
        now: friday,
        size: const Size(320, 568),
        textScale: 1.5,
        locale: locale,
        light: true,
      );
      final dates = MaterialLocalizations.of(key.currentContext!);
      await tester.tap(find.text(dates.formatDecimal(23)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(t.habits.editThisDay));
      await tester.pumpAndSettle();
      expect(find.text(t.common.actions.save), findsOneWidget);
      await tester.tap(find.byTooltip(t.common.actions.cancel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(dates.currentDateLabel));
      await tester.pumpAndSettle();
      expect(find.text('4 / 6'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('The dial follows habit logging with motion disabled', (
    tester,
  ) async {
    await _pumpHome(tester, light: true, reduceMotion: true);
    final dial = find.byType(EvolveDial);
    expect(tester.widget<EvolveDial>(dial).value, 4 / 6);
    await tester.tap(find.text('Meditate'));
    await tester.pumpAndSettle();
    expect(tester.widget<EvolveDial>(dial).value, 5 / 6);
    expect(find.text('5 / 6'), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.calendarDays));
    await tester.pumpAndSettle();
    expect(dial, findsNothing);
    await tester.tap(find.byTooltip(t.habits.home));
    await tester.pumpAndSettle();
    expect(tester.widget<EvolveDial>(dial).value, 5 / 6);
    await tester.pump(const Duration(seconds: 3));
  });

  for (final locale in [
    AppLocale.de,
    AppLocale.it,
    AppLocale.ar,
    AppLocale.es,
  ]) {
    for (final (size, scale) in const [
      (Size(320, 568), 1.4),
      (Size(375, 667), 3.1),
    ]) {
      testWidgets('Compact navigation in ${locale.languageCode} at ${scale}x', (
        tester,
      ) async {
        await _pumpHome(tester, size: size, textScale: scale, locale: locale);
        expect(find.byType(EvolveDial), findsNothing);
        expect(find.text('4 / 6'), findsOneWidget);
        await tester.tap(find.byIcon(LucideIcons.calendarDays));
        await tester.pumpAndSettle();
        expect(find.byType(ViewTabBar), findsOneWidget);
        await tester.tap(find.byTooltip(t.common.goals));
        await tester.pumpAndSettle();
        expect(find.byType(EvolveTabs), findsOneWidget);
        await tester.tap(find.byTooltip(t.habits.home));
        await tester.pumpAndSettle();
        expect(find.text('4 / 6'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      });
    }
  }

  testWidgets(
    'Header shortcuts work on Today and Calendar and preserve the calendar on return',
    (tester) async {
      final key = await _pumpHome(
        tester,
        size: const Size(320, 568),
        pro: true,
      );
      final checkIn = find.byTooltip(t.habits.dailyCheckIn);
      final chat = find.byTooltip(t.habits.aiChat);
      final menu = find.byTooltip('Open navigation menu');
      for (final action in [checkIn, chat]) {
        expect(tester.getCenter(action).dy, tester.getCenter(menu).dy);
        expect(tester.getSize(action).shortestSide, greaterThanOrEqualTo(48));
      }
      await tester.tap(checkIn);
      await tester.pumpAndSettle();
      expect(find.byType(DailyCheckInModal), findsOneWidget);
      await tester.tapAt(
        tester.getTopLeft(find.byType(Slider).first) + const Offset(210, 24),
      );
      await tester.pumpAndSettle();
      final score = tester.widget<Slider>(find.byType(Slider).first).value;
      expect(score, greaterThan(5));
      await tester.tap(find.text(t.common.actions.save));
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.circleCheck), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.calendarDays));
      await tester.pumpAndSettle();
      expect(find.text(t.habits.dailyCheckIn), findsNothing);
      expect(find.text(t.habits.aiChat), findsNothing);
      await tester.tap(checkIn);
      await tester.pumpAndSettle();
      expect(find.text(t.habits.update), findsOneWidget);
      expect(tester.widget<Slider>(find.byType(Slider).first).value, score);
      expect(tester.widget<Slider>(find.byType(Slider).last).value, 5);
      Navigator.pop(key.currentContext!);
      await tester.pumpAndSettle();
      await tester.tap(chat);
      await tester.pumpAndSettle();
      expect(find.byType(AIChatScreen), findsOneWidget);
      Navigator.pop(key.currentContext!);
      await tester.pumpAndSettle();
      expect(find.byType(ViewTabBar), findsOneWidget);
      await tester.tap(find.byTooltip('Goals'));
      await tester.pumpAndSettle();
      expect(checkIn, findsNothing);
      expect(chat, findsNothing);
      await tester.pump(const Duration(seconds: 3));
    },
  );
  testWidgets('AI Chat shortcut keeps the existing free account gate', (
    tester,
  ) async {
    await _pumpHome(tester);
    await tester.tap(find.byTooltip(t.habits.aiChat));
    await tester.pumpAndSettle();
    expect(find.byType(ProFeaturesModal), findsOneWidget);
    expect(find.byType(AIChatScreen), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });
  testWidgets(
    'Today, drawer, goal periods, row actions and calendar work together',
    (tester) async {
      final key = await _pumpHome(tester);
      expect(find.text('4 / 6'), findsOneWidget);
      Finder todayRing() => find
          .byWidgetPredicate(
            (widget) =>
                widget is CircularProgressIndicator && widget.value != null,
          )
          .last;
      expect(
        tester.widget<CircularProgressIndicator>(todayRing()).value,
        4 / 6,
      );
      await tester.tap(find.text('Meditate'));
      await tester.pumpAndSettle();
      expect(find.text('5 / 6'), findsOneWidget);
      expect(
        tester.widget<CircularProgressIndicator>(todayRing()).value,
        5 / 6,
      );
      await tester.longPress(find.text('Read 20 pages'));
      await tester.pumpAndSettle();
      expect(find.text(t.reports.view).hitTestable(), findsOneWidget);
      await tester.tap(find.text(t.habits.editHabit));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<HabitManagementModal>(find.byType(HabitManagementModal))
            .edit
            ?.id,
        '1',
      );
      Navigator.pop(key.currentContext!);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(t.habits.addHabit));
      await tester.pumpAndSettle();
      expect(find.text(t.habits.habitName).hitTestable(), findsOneWidget);

      Navigator.pop(key.currentContext!);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      await tester.tapAt(const Offset(380, 550));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Goals'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      final view = ProviderScope.containerOf(
        key.currentContext!,
        listen: false,
      ).read(macroGoalsViewProvider.notifier);
      view.jumpToDate(DateTime.now());
      await tester.pumpAndSettle();
      expect(find.text('Finish the redesign'), findsOneWidget);
      expect(tester.widget<EvolveDial>(find.byType(EvolveDial)).value, 1 / 4);
      await tester.tap(find.byIcon(LucideIcons.chevronDown).first);
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      Navigator.pop(key.currentContext!);
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Finish the redesign'));
      await tester.pumpAndSettle();
      expect(find.text(t.macroGoals.editGoal), findsOneWidget);
      Navigator.pop(key.currentContext!);
      await tester.pumpAndSettle();
      for (final (label, type) in [
        ('Quarterly', GoalType.quarterly),
        ('Year', GoalType.annual),
        ('Life', GoalType.lifetime),
        ('Week', GoalType.weekly),
      ]) {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(
          ProviderScope.containerOf(
            key.currentContext!,
            listen: false,
          ).read(macroGoalsViewProvider).selectedType,
          type,
        );
      }
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.calendarDays));
      await tester.pumpAndSettle();
      expect(find.byType(ViewTabBar), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    },
  );
}
