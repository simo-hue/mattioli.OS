import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mattioli_os/core/theme.dart';
import 'package:mattioli_os/i18n/translations.g.dart';
import 'package:mattioli_os/models/goal.dart';
import 'package:mattioli_os/models/macro_goal.dart';
import 'package:mattioli_os/providers/auth_provider.dart';
import 'package:mattioli_os/providers/goal_provider.dart';
import 'package:mattioli_os/providers/macro_goals_provider.dart';
import 'package:mattioli_os/providers/shared_prefs_provider.dart';
import 'package:mattioli_os/ui/screens/statistics_screen.dart';
import 'package:mattioli_os/ui/widgets/statistics/report_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends AuthNotifier {
  @override
  AuthState build() => const AuthState(isLoggedIn: true);
}

class _Habits extends GoalsNotifier {
  @override
  List<Goal> build() => [
    Goal(
      id: '1',
      title: 'Reading',
      color: Colors.indigo,
      startDate: DateTime(2026, 1, 1),
    ),
    Goal(
      id: '2',
      title: 'Running',
      color: Colors.pink,
      startDate: DateTime(2026, 1, 1),
      endDate: DateTime(2026, 1, 2),
    ),
    Goal(
      id: '3',
      title: 'Swimming',
      color: Colors.green,
      startDate: DateTime(2026, 5, 1),
    ),
  ];
}

class _Logs extends HabitLogsNotifier {
  @override
  HabitLogsMap build() => {
    '2026-01-01': {'2': 'done'},
    '2026-01-02': {'2': 'done'},
    '2026-03-01': {'1': 'done'},
  };
}

class _Goals extends MacroGoalsNotifier {
  @override
  MacroGoalsState build() => MacroGoalsState(
    goals: [
      for (final m in [1, 2, 3, 7])
        MacroGoal(
          id: '$m',
          title: 'Goal $m',
          status: m == 1 ? GoalStatus.completed : GoalStatus.active,
          type: GoalType.monthly,
          year: 2026,
          month: m,
          createdAt: DateTime(2026),
          categoryKey: 'hobby',
        ),
    ],
  );
}

Future<void> pump(
  WidgetTester tester, {
  AppLocale locale = AppLocale.en,
  double scale = 1,
}) async {
  await tester.runAsync(() => LocaleSettings.setLocale(locale));
  addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));
  tester.view.physicalSize = Size(scale > 1 ? 320 : 390, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'pref_is_pro': true});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        authProvider.overrideWith(_User.new),
        goalsProvider.overrideWith(_Habits.new),
        habitLogsProvider.overrideWith(_Logs.new),
        macroGoalsProvider.overrideWith(_Goals.new),
      ],
      child: TranslationProvider(
        child: MaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: AppLocaleUtils.supportedLocales,
          locale: locale.flutterLocale,
          theme: AppTheme.darkTheme(null),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: StatisticsScreen(isActive: false, today: DateTime(2026, 3, 15)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> hit(WidgetTester t, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      finder,
      240,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting());
  testWidgets(
    'Archive keeps lifetime results separate from the current period',
    (tester) async {
      await pump(tester);
      expect(find.text('Reading'), findsOneWidget);
      expect(find.text('Running'), findsNothing);
      expect(find.text('Swimming'), findsNothing);
      await hit(tester, find.text(t.reports.archive));
      expect(find.text('100%'), findsOneWidget);
      await hit(tester, find.text('Running'));
      expect(find.text(t.statistics.currentStreak2), findsNothing);
      expect(find.text(t.reports.best), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await hit(tester, find.text(t.reports.history));
      expect(find.text(t.reports.days(n: 30)), findsOneWidget);
      await hit(tester, find.text(t.reports.past));
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
    },
  );
  testWidgets(
    'Chart selection and the range follow the habit detail back to its overview',
    (tester) async {
      await pump(tester);
      await tester.tap(find.byType(ConsistencyChart));
      await tester.pumpAndSettle();
      expect(find.textContaining(' · 0%'), findsOneWidget);
      await hit(tester, find.text('Reading'));
      await hit(tester, find.text(t.reports.days(n: 30)));
      await hit(tester, find.text(t.reports.days(n: 7)));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text(t.reports.days(n: 7)), findsOneWidget);
      await hit(tester, find.text(t.reports.days(n: 7)));
      await hit(tester, find.text(t.reports.custom));
      expect(find.byType(DateRangePickerDialog), findsOneWidget);
    },
  );
  testWidgets('All years and yearly history exclude future months', (
    tester,
  ) async {
    await pump(tester);
    await hit(tester, find.text(t.common.goals));
    expect(find.text(t.reports.ofTotal(done: 1, total: 3)), findsOneWidget);
    await hit(tester, find.text(t.reports.overdue).last);
    expect(find.text('Goal 2'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, 900));
    await tester.pumpAndSettle();
    await hit(tester, find.text(t.macroGoals.allYears));
    await hit(tester, find.text('2026').hitTestable());
    await hit(tester, find.text(t.reports.performance));
    expect(find.text(t.macroGoals.bestMonth), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Insights stay descriptive when the user has no mood observations',
    (tester) async {
      await pump(tester);
      await tester.drag(find.byType(ListView).first, const Offset(0, -500));
      await tester.pumpAndSettle();
      await hit(tester, find.text(t.reports.seeAll).last);
      expect(find.text(t.reports.weekday), findsOneWidget);
      expect(
        find.text(t.statistics.notEnoughDataForCorrelationAnalysis),
        findsOneWidget,
      );
      expect(find.text(t.statistics.correlationAnalysis), findsNothing);
    },
  );
  for (final lang in AppLocale.values) {
    testWidgets('Small screens keep reports usable in ${lang.name}', (
      tester,
    ) async {
      await pump(tester, locale: lang, scale: 1.55);
      await tester.drag(find.byType(ListView).first, const Offset(0, -510));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, -650));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await hit(tester, find.text(t.common.goals));
      await tester.drag(find.byType(ListView).first, const Offset(0, -540));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
