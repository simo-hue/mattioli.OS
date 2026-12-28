import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mattioli_os/core/macro_goal_calendar.dart';
import 'package:mattioli_os/core/watch_sync.dart';
import 'package:mattioli_os/models/macro_goal.dart';
import 'package:mattioli_os/providers/auth_provider.dart';
import 'package:mattioli_os/providers/goal_provider.dart';
import 'package:mattioli_os/providers/settings_provider.dart';
import 'package:mattioli_os/providers/shared_prefs_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    hide AuthState;

class _Auth extends AuthNotifier {
  @override
  AuthState build() => AuthState(
    isLoggedIn: true,
    user: Supabase.instance.client.auth.currentUser,
  );
  void disconnect() {
    state = const AuthState(isLoggedIn: false);
  }
}

class _Plan extends AppSettingsNotifier {
  _Plan(this.paid);
  final bool paid;
  @override
  AppSettings build() => AppSettings(
    themeMode: 'dark',
    accentColor: Colors.blue,
    defaultCalendarView: 'week',
    hapticFeedback: true,
    language: 'en',
    timeFormat24h: true,
    aiSuggestions: false,
    isPro: paid,
    habitReminders: false,
    goalDeadlines: false,
    aiInsights: false,
    weeklyReports: false,
    focusMode: false,
    milestones: false,
    deepWorkInsights: false,
    biometricLock: false,
    eveningReview: false,
    verificationNudges: false,
    verificationCelebrations: false,
    verificationFailureSummary: false,
    morningBriefTime: '08:00',
    eveningReviewTime: '20:00',
    statsHabitFilter: 'all',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final writes = <http.Request>[];
  int count = 0;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://dummy.supabase.co',
      publishableKey: 'test-only',
      httpClient: MockClient((request) async {
        http.Response respond(Object value) => http.Response(
          jsonEncode(value),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
        if (request.url.path.endsWith('/long_term_goals')) {
          if (request.method == 'GET') {
            return respond([
              for (int i = 0; i < count; i++)
                watchGoal(
                  DateTime.now(),
                  GoalType.lifetime,
                  'goal-$i',
                  'Existing',
                  null,
                ).toJson(),
            ]);
          }
          writes.add(request);
          if (request.method == 'POST') {
            return respond(jsonDecode(request.body));
          }
          return respond({'id': 'g'});
        }
        return respond([]);
      }),
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
      debug: false,
    );
    await Supabase.instance.client.auth.setInitialSession(
      jsonEncode({
        'access_token': 'test',
        'token_type': 'bearer',
        'user': {
          'id': 'u1',
          'app_metadata': {},
          'user_metadata': {},
          'aud': 'authenticated',
        },
      }),
    );
  });
  for (final (paid, total) in [(false, 99), (false, 100), (true, 100)]) {
    test(
      'Account with Pro=$paid and $total goals uses the same Watch bridge',
      () async {
        count = total;
        writes.clear();
        SharedPreferences.setMockInitialValues({'has_completed_consent': true});
        FlutterSecureStorage.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final auth = _Auth();
        final c = ProviderContainer(
          overrides: [
            authProvider.overrideWith(() => auth),
            settingsProvider.overrideWith(() => _Plan(paid)),
            sharedPrefsProvider.overrideWithValue(prefs),
            initialGoalsProvider.overrideWithValue('[]'),
            initialLogsProvider.overrideWithValue('{}'),
            initialProgressProvider.overrideWithValue('{}'),
          ],
        );
        const channel = MethodChannel('evolve/watch');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final sent = <WatchJson>[];
        const uuid = 'bc860943-64db-4429-9b2c-1d541e28d82f';
        final day = calendarDateKey(DateTime.now());
        await c.read(watchAccessProvider.notifier).setEnabled(true);
        final scope = c.read(watchAccessProvider);
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'read') {
            return jsonEncode({
              'client': 'watch',
              'scope': scope,
              'edits': [
                {
                  'seq': 1,
                  'kind': 'create',
                  'day': day,
                  'id': '',
                  'goal': {'period': 'weekly', 'title': 'Test', 'id': uuid},
                },
                {
                  'seq': 2,
                  'kind': 'goal',
                  'day': day,
                  'id': 'goal-0',
                  'status': 'completed',
                },
              ],
            });
          }
          sent.add(jsonDecode(call.arguments as String) as WatchJson);
          return null;
        });
        try {
          c.listen(watchSyncProvider, (_, _) {});
          for (var i = 0; i < 5; i++) {
            if (sent.isNotEmpty) break;
            await Future<void>.delayed(const Duration(milliseconds: 300));
          }
          expect(sent.last['ack'], 2);
          expect(sent.last['snapshot']['slots'], paid ? isNull : 0);
          if (!paid && total == 100) {
            expect(sent.last['rejected'], 1);
            expect(writes.single.method, 'PATCH');
          } else {
            expect(writes.map((e) => e.method), ['POST', 'PATCH']);
            expect(jsonDecode(writes.first.body)['id'], uuid);
            expect(jsonDecode(writes.first.body)['user_id'], 'u1');
            expect(
              writes.first.headers['Prefer'],
              contains('ignore-duplicates'),
            );
          }
          auth.disconnect();
          await c.pump();
          await Future<void>.delayed(const Duration(milliseconds: 10));
          expect(c.read(watchAccessProvider), isNull);
          expect(sent.last, {'scope': ''});
        } finally {
          c.dispose();
          messenger.setMockMethodCallHandler(channel, null);
        }
      },
    );
  }
}
