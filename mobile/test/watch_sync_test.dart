import 'dart:convert';

import 'package:evolve_targets/evolve_targets.dart';
import 'package:evolve_verification/evolve_verification.dart';
import 'package:evolve_verification/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mattioli_os/core/macro_goal_calendar.dart';
import 'package:mattioli_os/core/private_local_database.dart';
import 'package:mattioli_os/core/verification_providers.dart';
import 'package:mattioli_os/core/watch_sync.dart';
import 'package:mattioli_os/models/goal.dart';
import 'package:mattioli_os/models/macro_goal.dart';
import 'package:mattioli_os/providers/goal_provider.dart';
import 'package:mattioli_os/providers/shared_prefs_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_private_data_store.dart';

class _Local extends FakePrivateDataStore {
  @override
  Future<List<Goal>> loadGoals() async => [
    Goal(
      id: 'a',
      title: 'Walk',
      color: Colors.amber,
      startDate: DateTime(2020),
    ),
    Goal(
      id: 'b',
      title: 'Water',
      color: Colors.blue,
      startDate: DateTime(2020),
      target: TargetPresetCatalog.countDaily.targetWith(amount: 8, step: 1),
    ),
    Goal(
      id: 'c',
      title: 'Steps',
      color: Colors.green,
      startDate: DateTime(2020),
      verificationRule: VerificationCatalog.steps.ruleWith(10000),
    ),
  ];
  @override
  Future<List<GoalCategory>> loadMacroGoalCategories({
    bool includeArchived = false,
  }) async => [
    const GoalCategory(key: 'cat', label: 'Books', color: Colors.blue),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('goal cap applies only to a free account', () {
    expect(watchGoalSlots(private: false, pro: false, count: 99), 1);
    expect(watchGoalSlots(private: false, pro: false, count: 101), 0);
    expect(watchGoalSlots(private: true, pro: false, count: 101), isNull);
    expect(watchGoalSlots(private: false, pro: true, count: 101), isNull);
  });
  test('watch and phone agree on five period keys across New Year', () {
    final day = DateTime(2025, 12, 31);
    final weekly = watchGoal(day, GoalType.weekly, 'id', 'Goal', null);
    expect([weekly.year, weekly.month, weekly.weekNumber], [2026, 1, 1]);
    expect(
      [
        for (final type in GoalType.values)
          watchPeriodKey(watchGoal(day, type, 'id', 'goal', null)),
      ],
      ['', '2025', '2025-Q4', '2025-12', '2025-12-29'],
    );
  });
  test('retry is ordered, scoped, gap-safe and idempotent', () async {
    final applied = <int>[];
    WatchJson cursor = {};
    Future<void> run(String token, List<int> seqs, {bool fail = false}) async {
      await replayWatchBatch(
        scope: 'one',
        batch: {
          'scope': token,
          'client': 'w',
          'edits': [
            for (final n in seqs) {'seq': n},
          ],
        },
        receipt: cursor,
        apply: (e) async {
          if (fail && e['seq'] == 2) return WatchResult.retry;
          applied.add(e['seq'] as int);
          return e['seq'] == 3 ? WatchResult.rejected : WatchResult.applied;
        },
        commit: (value) async {
          cursor = value;
        },
      );
    }

    await run('other', [1]);
    await run('one', [1, 2, 3], fail: true);
    await run('one', [3]);
    expect(applied, [1]);
    await run('one', [1, 2, 3, 4]);
    await run('one', [1, 2, 3, 4]);
    expect(applied, [1, 2, 3, 4]);
    expect(cursor['ack'], 4);
    expect(cursor['rejected'], 3);
  });
  testWidgets(
    'Private Watch round trip, replay and revocation without Supabase',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'active_data_mode': 'private',
        'has_completed_consent': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final db = _Local();
      final health = FakeHealthKitBridge()
        ..setQuantity('stepCount', DateTime.now(), 6372);
      final container = ProviderContainer(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          healthKitBridgeProvider.overrideWithValue(health),
          privateLocalDatabaseProvider.overrideWith((ref) => db),
          initialGoalsProvider.overrideWithValue('[]'),
          initialLogsProvider.overrideWithValue('{}'),
          initialProgressProvider.overrideWithValue('{}'),
        ],
      );
      const channel = MethodChannel('evolve/watch');
      final messenger = tester.binding.defaultBinaryMessenger;
      String? incoming;
      final sent = <WatchJson>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'read') return incoming;
        sent.add(jsonDecode(call.arguments as String) as WatchJson);
        return null;
      });
      try {
        container.listen(watchSyncProvider, (_, _) {});
        await tester.pump();
        expect(sent.single, {'scope': ''});
        await container.read(watchAccessProvider.notifier).setEnabled(true);
        final scope = container.read(watchAccessProvider);
        expect(scope, isNotNull);
        const id = 'f35fde2c-559a-431f-83e4-d7d52610589f';
        final day = calendarDateKey(DateTime.now());
        incoming = jsonEncode({
          'scope': scope,
          'client': 'watch',
          'edits': [
            {
              'seq': 1,
              'kind': 'habit',
              'id': 'a',
              'day': day,
              'status': 'done',
            },
            {'seq': 2, 'kind': 'amount', 'id': 'b', 'day': day, 'amount': 8},
            {
              'seq': 3,
              'kind': 'check',
              'id': '',
              'day': day,
              'check': {'mood': 0, 'energy': 10},
            },
            {
              'seq': 4,
              'kind': 'create',
              'id': '',
              'day': day,
              'goal': {
                'title': ' Read ',
                'id': id,
                'period': 'weekly',
                'category': 'cat',
              },
            },
            {
              'seq': 5,
              'kind': 'goal',
              'id': id,
              'day': day,
              'status': 'failed',
            },
            {
              'seq': 6,
              'kind': 'goal',
              'id': id,
              'day': day,
              'status': 'completed',
            },
            {
              'seq': 7,
              'kind': 'goal',
              'id': id,
              'day': day,
              'status': 'active',
            },
            {
              'seq': 8,
              'kind': 'check',
              'id': '',
              'day': day,
              'check': {'mood': 11, 'energy': 1},
            },
          ],
        });
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 350));
        }
        expect(sent.last['ack'], 8, reason: '$sent / ${db.calls}');
        expect(sent.last['rejected'], 8);
        final snapshot = sent.last['snapshot'];
        expect(snapshot['check'], {'mood': 0, 'energy': 10});
        expect(snapshot['habits'][0]['status'], 'done');
        expect(snapshot['habits'][1]['status'], 'done');
        expect(snapshot['habits'][1]['amount'], 8);
        expect(snapshot['habits'][2]['fraction'], 0.6);
        expect(snapshot['habits'][2]['automatic'], isTrue);
        expect(jsonEncode(snapshot), isNot(contains('6372')));
        expect(jsonEncode(snapshot), isNot(contains('stepCount')));
        expect(health.authorizationRequests, isEmpty);
        expect(snapshot['goals'].single['id'], id);
        expect(snapshot['goals'].single['category'], 'cat');
        expect(snapshot['goals'].single['status'], 'active');
        expect(snapshot['slots'], isNull);
        expect(db.calls.where((c) => c == 'upsertMacroGoal'), hasLength(4));
        expect(db.calls.where((c) => c == 'saveMood'), hasLength(1));
        await container.read(watchAccessProvider.notifier).setEnabled(false);
        await tester.pump(const Duration(milliseconds: 1));
        expect(sent.last, {'scope': ''});
        await container.read(watchAccessProvider.notifier).setEnabled(true);
        expect(container.read(watchAccessProvider), isNot(scope));
        await tester.pump(const Duration(seconds: 1));
        expect(db.calls.where((c) => c == 'saveMood'), hasLength(1));
      } finally {
        container.dispose();
        messenger.setMockMethodCallHandler(channel, null);
      }
    },
  );
}
