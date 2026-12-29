// Run with flutter test test/support/goal_vault_capture.dart.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:mattioli_os/core/classic_theme.dart';
import 'package:mattioli_os/ui/classic/screens/macro_goals_screen.dart'
    as classic;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mattioli_os/core/theme.dart';
import 'package:mattioli_os/i18n/translations.g.dart';
import 'package:mattioli_os/models/macro_goal.dart';
import 'package:mattioli_os/providers/auth_provider.dart';
import 'package:mattioli_os/providers/macro_goal_categories_provider.dart';
import 'package:mattioli_os/providers/macro_goals_provider.dart';
import 'package:mattioli_os/providers/shared_prefs_provider.dart';
import 'package:mattioli_os/ui/screens/macro_goals_screen.dart';

import 'package:shared_preferences/shared_preferences.dart';

class _Goals extends MacroGoalsNotifier {
  _Goals(this.goals);
  final List<MacroGoal> goals;
  @override
  MacroGoalsState build() => MacroGoalsState(goals: goals);
}

class _Categories extends MacroGoalCategoriesNotifier {
  @override
  Future<List<GoalCategory>> build() async => const [
    GoalCategory(key: 'yellow-id', label: 'Personal', color: Color(0xff9a81ed)),
    GoalCategory(key: 'red-id', label: 'Work', color: Color(0xff459de9)),
  ];
}

class _Auth extends AuthNotifier {
  @override
  AuthState build() => const AuthState(isLoggedIn: false);
}

MacroGoal _goal(
  String id,
  int day, {
  String? categoryId,
  String? categoryKey,
  GoalStatus status = GoalStatus.active,
}) => MacroGoal(
  id: id,
  title: id,
  type: GoalType.weekly,
  status: status,
  year: 2026,
  month: 10,
  weekNumber: 1,
  categoryId: categoryId,
  categoryKey: categoryKey,
  createdAt: DateTime(2026, 10, day),
);

Future<void> _pump(
  WidgetTester tester,
  List<MacroGoal> goals, {
  required bool dark,
  required bool legacy,
}) async {
  await tester.binding.setSurfaceSize(const Size(402, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  FlutterSecureStorage.setMockInitialValues({});
  SharedPreferences.setMockInitialValues({
    'has_seen_tutorial_supabase': true,
    'has_seen_goals_tutorial_supabase': true,
    'has_seen_stats_tutorial_supabase': true,
  });
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      authProvider.overrideWith(_Auth.new),
      macroGoalsProvider.overrideWith(() => _Goals(goals)),
      macroGoalCategoriesProvider.overrideWith(_Categories.new),
    ],
  );
  addTearDown(container.dispose);
  final view = container.read(macroGoalsViewProvider.notifier);
  view.setYear(2026);
  view.setMonth(10);
  view.setWeek(1);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TranslationProvider(
        child: RepaintBoundary(
          key: captureKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: legacy
                ? (dark
                      ? ClassicTheme.darkTheme(null)
                      : ClassicTheme.lightTheme(null))
                : dark
                ? AppTheme.darkTheme(null)
                : AppTheme.lightTheme(null),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: AppLocaleUtils.supportedLocales,
            locale: const Locale('en'),
            home: legacy
                ? const classic.MacroGoalsScreen(isActive: true)
                : const MacroGoalsScreen(isActive: true),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final captureKey = GlobalKey();

Future<void> capture(WidgetTester tester, String name) async {
  final box =
      captureKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await box.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File(
      'build/goal-vault/$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    Directory('build/goal-vault').createSync(recursive: true);
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final font in manifest) {
      final loader = FontLoader(font['family']);
      for (final face in font['fonts']) {
        loader.addFont(rootBundle.load(face['asset']));
      }
      await loader.load();
    }
  });
  for (final legacy in [false, true]) {
    for (final dark in [true, false]) {
      final name =
          "${legacy ? 'classic' : 'modern'}-${dark ? 'dark' : 'light'}-summit";
      testWidgets(name, (tester) async {
        final goals = [
          _goal('Finish the last chapter', 1, categoryId: 'yellow-id'),
          _goal('Run 5 km by the river', 2, categoryId: 'yellow-id'),
          _goal('Review the launch plan', 3, categoryId: 'red-id'),
          _goal('Send the design brief', 4, categoryId: 'red-id'),
          _goal('Book the train to Rome', 5),
          for (final title in [
            'Plan a weekend hike',
            'Call the architect',
            'Update my portfolio',
            'Try a new recipe',
            'Organize the studio',
            'Print the photos',
          ])
            _goal(title, 6, status: GoalStatus.completed),
          for (final title in ['Renew the gym pass', 'Visit the exhibition'])
            _goal(title, 7, status: GoalStatus.failed),
        ];
        await _pump(tester, goals, dark: dark, legacy: legacy);
        await capture(tester, name);
        await tester.tap(find.text('Goal history'));
        await tester.pumpAndSettle();
        expect(find.text('Plan a weekend hike'), findsOneWidget);
        await capture(tester, '$name-open');
        await tester.tap(find.text('Failed  2'));
        await tester.pumpAndSettle();
        expect(find.text('Visit the exhibition'), findsOneWidget);
        expect(find.text('Plan a weekend hike'), findsNothing);
        await capture(tester, '$name-failed');
      });
    }
  }
}
