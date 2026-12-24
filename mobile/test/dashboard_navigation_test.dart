import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mattioli_os/core/theme.dart';
import 'package:mattioli_os/i18n/translations.g.dart';
import 'package:mattioli_os/models/goal.dart';
import 'package:mattioli_os/models/macro_goal.dart';
import 'package:mattioli_os/providers/auth_provider.dart';
import 'package:mattioli_os/providers/goal_provider.dart';
import 'package:mattioli_os/providers/user_provider.dart';
import 'package:mattioli_os/providers/macro_goals_provider.dart';
import 'package:mattioli_os/providers/shared_prefs_provider.dart';
import 'package:mattioli_os/ui/screens/dashboard_screen.dart';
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
    DateFormat('yyyy-MM-dd').format(DateTime.now()): {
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

void main() {
  setUpAll(() => initializeDateFormatting());
  testWidgets(
    'Today, drawer, goal periods, row actions and calendar work together',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        'has_seen_tutorial_supabase': true,
        'has_seen_goals_tutorial_supabase': true,
        'has_seen_stats_tutorial_supabase': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final key = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            authProvider.overrideWith(_Auth.new),
            goalsProvider.overrideWith(_Habits.new),
            habitLogsProvider.overrideWith(_Logs.new),
            macroGoalsProvider.overrideWith(_Goals.new),
            userProfileProvider.overrideWith(_User.new),
          ],
          child: TranslationProvider(
            child: MaterialApp(
              theme: AppTheme.darkTheme(null),
              locale: const Locale('en'),
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              supportedLocales: AppLocaleUtils.supportedLocales,
              home: HomeScreen(key: key),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('4 / 6'), findsOneWidget);
      await tester.tap(find.text('Meditate'));
      await tester.pumpAndSettle();
      expect(find.text('5 / 6'), findsOneWidget);
      await tester.longPress(find.text('Read 20 pages'));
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
      await tester.tap(find.byTooltip('Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.calendarDays));
      await tester.pumpAndSettle();
      expect(find.byType(ViewTabBar), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    },
  );
}
