import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:evolve_verification/evolve_verification.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../i18n/translations.g.dart';
import '../models/macro_goal.dart';
import '../providers/auth_provider.dart';
import '../providers/consent_provider.dart';
import '../providers/goal_provider.dart';
import '../providers/macro_goal_categories_provider.dart';
import '../providers/macro_goals_provider.dart';
import '../providers/mood_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/shared_prefs_provider.dart';
import '../ui/widgets/target_ring.dart';
import 'data_mode.dart';
import 'macro_goal_calendar.dart';
import 'verification_config.dart';
import 'verification_providers.dart';
import 'verification_wiring.dart';

typedef WatchJson = Map<String, dynamic>;

/// A random grant is scoped to one owner and one opt-in. The Watch never
/// receives a Supabase identifier, session, verification rule or app token.
final _owner = Provider<String?>((ref) {
  if (!ref.watch(consentProvider).hasCompletedOnboarding) return null;
  if (ref.watch(activeDataModeProvider).isPrivate) return 'private';
  final auth = ref.watch(authProvider);
  final id = auth.userId;
  if (!auth.isLoggedIn || id == null) return null;
  return sha256.convert(utf8.encode(id)).toString();
});

class WatchAccess extends Notifier<String?> {
  static const _key = 'apple_watch_grant_v1';

  @override
  String? build() {
    final owner = ref.watch(_owner);
    final prefs = ref.read(sharedPrefsProvider);
    final grant = prefs.getString(_key);
    if (owner != null && grant != null && grant.startsWith('$owner/')) {
      return grant.split('/').last;
    }
    if (grant != null) unawaited(prefs.remove(_key));
    return null;
  }

  Future<void> setEnabled(bool value) async {
    final owner = ref.read(_owner);
    final prefs = ref.read(sharedPrefsProvider);
    if (!value || owner == null) {
      state = null;
      await prefs.remove(_key);
      return;
    }
    final scope = const Uuid().v4();
    if (await prefs.setString(_key, '$owner/$scope') &&
        ref.mounted &&
        ref.read(_owner) == owner) {
      state = scope;
    }
  }
}

final watchAccessProvider = NotifierProvider<WatchAccess, String?>(
  WatchAccess.new,
);

int? watchGoalSlots({
  required bool private,
  required bool pro,
  required int count,
}) => private || pro ? null : max(0, 100 - count);

String watchPeriodKey(MacroGoal goal) => switch (goal.type) {
  GoalType.weekly => goal.weekStartDate ?? '',
  GoalType.monthly => '${goal.year}-${goal.month.toString().padLeft(2, '0')}',
  GoalType.quarterly => '${goal.year}-Q${goal.quarter}',
  GoalType.annual => '${goal.year}',
  GoalType.lifetime => '',
};

/// Use the civil date when dictated, even when delivery crosses a boundary.
MacroGoal watchGoal(
  DateTime day,
  GoalType type,
  String id,
  String title,
  String? category,
) {
  final bucket = weekBucketOf(day);
  final weekly = type == GoalType.weekly;
  return MacroGoal(
    id: id,
    title: title,
    type: type,
    status: GoalStatus.active,
    categoryId: category,
    createdAt: day.toUtc(),
    year: weekly
        ? bucket.year
        : type == GoalType.lifetime
        ? null
        : day.year,
    month: weekly
        ? bucket.month
        : type == GoalType.monthly
        ? day.month
        : null,
    quarter: type == GoalType.quarterly ? (day.month + 2) ~/ 3 : null,
    weekNumber: weekly ? bucket.week : null,
  );
}

enum WatchResult { applied, retry, rejected }

/// A cumulative cursor lets WatchConnectivity replace older contexts without
/// losing earlier edits. Stop at a failed write; never acknowledge over a gap.
Future<Map<String, dynamic>> replayWatchBatch({
  required String scope,
  required WatchJson batch,
  required WatchJson receipt,
  required Future<WatchResult> Function(WatchJson) apply,
  required Future<void> Function(WatchJson) commit,
}) async {
  if (scope.isEmpty || scope != batch['scope'] || batch['client'] is! String) {
    return receipt;
  }
  final client = batch['client'] as String;
  if (receipt['client'] != client || receipt['scope'] != scope) {
    receipt = {'scope': scope, 'client': client, 'ack': 0};
  }
  for (final item in (batch['edits'] as List).whereType<WatchJson>()) {
    final seq = item['seq'] as int;
    final ack = receipt['ack'] as int;
    if (seq <= ack) continue;
    if (seq != ack + 1) break;
    final result = await apply(item);
    if (result == WatchResult.retry) break;
    receipt = {
      ...receipt,
      'ack': seq,
      if (result == WatchResult.rejected) 'rejected': seq,
    };
    await commit(receipt);
  }
  return receipt;
}

final watchSyncProvider = Provider<void>((ref) {
  final scope = ref.watch(watchAccessProvider);
  final sync = _WatchSync(ref, scope);
  ref.onDispose(sync.dispose);
  sync.start();
});

class _WatchSync {
  _WatchSync(this.ref, this.scope);
  final Ref ref;
  final String? scope;
  static const channel = MethodChannel('evolve/watch');
  static const _receiptKey = 'apple_watch_receipt_v1';
  Timer? _timer, _poll;
  AppLifecycleListener? _listener;
  bool _running = false, _dirty = false;
  DateTime? _retryAfter;
  bool get live => ref.mounted && ref.read(watchAccessProvider) == scope;

  void start() {
    channel.setMethodCallHandler((_) async => schedule());
    if (scope == null) {
      unawaited(_run());
      return;
    }
    ref.listen(goalsProvider, (_, _) => schedule());
    ref.listen(habitLogsProvider, (_, _) => schedule());
    ref.listen(habitProgressProvider, (_, _) => schedule());
    ref.listen(macroGoalsProvider, (_, _) => schedule());
    ref.listen(macroGoalCategoriesProvider, (_, _) => schedule());
    ref.listen(dailyMoodsProvider, (_, _) => schedule());
    ref.listen(settingsProvider, (_, _) => schedule());
    ref.listen(manuallyResolvedDaysProvider, (_, _) => schedule());
    ref.listen(couldNotVerifyDaysProvider, (_, _) => schedule());
    _listener = AppLifecycleListener(onResume: schedule);
    _poll = Timer.periodic(const Duration(minutes: 1), (_) => schedule());
    schedule();
  }

  void dispose() {
    channel.setMethodCallHandler(null);
    _timer?.cancel();
    _poll?.cancel();
    _listener?.dispose();
  }

  void schedule() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 250), _run);
  }

  Future<void> _run() async {
    if (!live) return;
    if (_running) {
      _dirty = true;
      return;
    }
    _running = true;
    try {
      final token = scope;
      if (token == null) {
        await channel.invokeMethod<void>('publish', '{"scope":""}');
        return;
      }
      final prefs = ref.read(sharedPrefsProvider);
      final raw = await channel.invokeMethod<String>('read');
      if (!live) return;
      final ready = await Future.wait([
        ref.read(goalsProvider.notifier).ensureLoaded(),
        ref.read(habitLogsProvider.notifier).ensureLoaded(),
        ref.read(habitProgressProvider.notifier).ensureLoaded(),
        ref.read(macroGoalsProvider.notifier).ensureLoaded(),
        ref.read(dailyMoodsProvider.notifier).ensureLoaded(),
      ]);
      if (!live) return;
      if (ready.contains(false) || ref.read(macroGoalsProvider).error != null) {
        // An offline cold start isn't an empty day. Keep the last snapshot
        // and retry failed loaders when the phone has had time to reconnect.
        _retryLoads();
        return;
      }
      final categories = await ref.read(macroGoalCategoriesProvider.future);
      if (!live) return;
      final saved =
          jsonDecode(prefs.getString(_receiptKey) ?? '{}') as WatchJson;
      var receipt = saved['scope'] == scope ? saved : <String, dynamic>{};
      if (raw != null) {
        receipt = await replayWatchBatch(
          scope: token,
          batch: jsonDecode(raw) as WatchJson,
          receipt: receipt,
          apply: (item) async {
            if (!live) return WatchResult.retry;
            // Optimistic updates and rollbacks notify our own listeners.
            // Avoid an immediate retry loop when the server is offline.
            if (_retryAfter?.isAfter(DateTime.now()) ?? false) {
              return WatchResult.retry;
            }
            final result = await _apply(item, categories);
            if (result == WatchResult.retry) {
              _retryAfter = DateTime.now().add(const Duration(seconds: 15));
            }
            return result;
          },
          commit: (value) async {
            if (!live ||
                !await prefs.setString(_receiptKey, jsonEncode(value))) {
              throw StateError('Watch receipt not persisted');
            }
          },
        );
      }
      if (!live) return;
      final health = await _healthProgress();
      if (!live) return;
      await channel.invokeMethod<void>(
        'publish',
        jsonEncode({
          ...receipt,
          'scope': token,
          'snapshot': _snapshot(categories, health),
        }),
      );
    } on MissingPluginException {
      // iPad and unsupported devices have no WCSession.
    } catch (e) {
      // Never log a habit title, notification payload or journal contents.
      debugPrint('Watch synchronization deferred (${e.runtimeType})');
    } finally {
      _running = false;
      if (_dirty && live) {
        _dirty = false;
        schedule();
      }
    }
  }

  DateTime? _lastRetry;
  void _retryLoads() {
    final now = DateTime.now();
    if (_lastRetry != null && now.difference(_lastRetry!).inSeconds < 55) {
      return;
    }
    _lastRetry = now;
    unawaited(ref.read(goalsProvider.notifier).refresh());
    ref.invalidate(habitLogsProvider);
    ref.invalidate(habitProgressProvider);
    ref.invalidate(macroGoalsProvider);
    ref.invalidate(macroGoalCategoriesProvider);
    ref.invalidate(dailyMoodsProvider);
  }

  int? get slots => watchGoalSlots(
    private: ref.read(activeDataModeProvider).isPrivate,
    pro: ref.read(settingsProvider).isPro,
    count: ref.read(macroGoalsProvider).goals.length,
  );

  // Only a coarse fraction crosses the bridge. Screen Time reports threshold
  // events, never minutes or the apps selected in Family Controls.
  DateTime? _measured;
  Map<String, double> _fractions = {};
  Future<Map<String, double>> _healthProgress() async {
    if (!VerificationConfig.healthKitEnabled) return {};
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final last = _measured;
    if (last != null &&
        !last.isBefore(day) &&
        now.difference(last).inSeconds < 60) {
      return _fractions;
    }
    final fractions = <String, double>{};
    final health = ref.read(healthKitBridgeProvider);
    final habits = ref.read(goalsProvider);
    final reads = <String, Future<double?>>{};
    await Future.wait(
      habits.map((h) async {
        final rule = h.verificationRule;
        if (rule == null ||
            !rule.isHealthKit ||
            h.isCompoundVerified ||
            !h.isScheduledOn(day) ||
            !h.verificationRuleAppliesOn(day) ||
            rule.threshold <= 0) {
          return;
        }
        final type = rule.template?.healthKitTypeIdentifier ?? rule.metricKey;
        final aggregation =
            rule.template?.aggregation ?? VerificationAggregation.sum;
        try {
          final value =
              await (reads['$type/$aggregation'] ??= health.dailyQuantity(
                typeIdentifier: type,
                aggregation: aggregation,
                day: day,
              )).timeout(const Duration(seconds: 2));
          if (value != null && value.isFinite) {
            fractions[h.id] =
                ((value / rule.threshold).clamp(0, 1) * 20).floor() / 20;
          }
        } catch (_) {
          // Locked or unavailable Health data leaves only the saved verdict.
        }
      }),
    );
    _measured = now;
    return _fractions = fractions;
  }

  WatchJson _snapshot(
    List<GoalCategory> categories,
    Map<String, double> health,
  ) {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final key = calendarDateKey(day);
    final logs = ref.read(habitLogsProvider)[key];
    final progress = ref.read(habitProgressProvider)[key];
    final check = ref.read(dailyMoodsProvider)[key];
    final manual = ref.read(manuallyResolvedDaysProvider).value;
    final unknown = ref.read(couldNotVerifyDaysProvider).value;
    final periods = {
      for (final type in GoalType.values)
        type: watchPeriodKey(watchGoal(day, type, '', '', null)),
    };
    final habits = <WatchJson>[];
    for (final h in ref.read(goalsProvider)) {
      if (h.endDate?.isBefore(day) ?? false) continue;
      final target = !h.isVerified && (h.target?.isUserEnterable ?? false)
          ? h.target
          : null;
      habits.add({
        'id': h.id,
        'title': h.title,
        'color': h.color.toARGB32(),
        'start': calendarDateKey(h.startDate),
        if (h.endDate != null) 'end': calendarDateKey(h.endDate!),
        'weekdays': h.frequencyDays ?? <int>[],
        'status': logs?[h.id] ?? '',
        'amount': target == null ? 0 : progress?[h.id] ?? 0,
        if (target != null) ...{
          'target': target.amount,
          'step': target.step,
          'unit': targetUnitShortLabel(t, target.unit),
        },
        'limit': target?.isLimit ?? false,
        'automatic': h.isVerified,
        if (h.isVerified && health.containsKey(h.id)) 'fraction': health[h.id],
        'manual': manual?[h.id]?.contains(day) ?? false,
        'unknown': unknown?[h.id]?.contains(day) ?? false,
      });
    }
    return {
      'day': key,
      'habits': habits,
      'slots': slots,
      if (check != null)
        'check': {'mood': check.moodScore, 'energy': check.energyScore},
      'categories': [
        for (final c in categories)
          if (!c.isArchived)
            {'id': c.key, 'title': c.label, 'color': c.color.toARGB32()},
      ],
      'goals': [
        for (final g in ref.read(macroGoalsProvider).goals)
          if (watchPeriodKey(g) == periods[g.type])
            {
              'id': g.id,
              'title': g.title,
              'status': g.status.name,
              'period': g.type.name,
              'key': watchPeriodKey(g),
              'category': g.categoryId,
            },
      ],
    };
  }

  Future<WatchResult> _apply(
    WatchJson edit,
    List<GoalCategory> categories,
  ) async {
    const reject = WatchResult.rejected;
    final key = edit['day'] as String;
    final date = DateTime.tryParse(key);
    if (date == null || calendarDateKey(date) != key) return reject;
    final id = edit['id'] as String;
    final status = edit['status'];
    final planner = ref.read(macroGoalsProvider);
    bool ok;
    switch (edit['kind']) {
      case 'create':
        final data = edit['goal'] as WatchJson;
        final uuid = data['id'] as String;
        final title = (data['title'] as String).trim();
        if (!RegExp(
              r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
            ).hasMatch(uuid) ||
            title.isEmpty ||
            title.characters.length > 240) {
          return reject;
        }
        if (planner.goals.any((g) => g.id == uuid)) return WatchResult.applied;
        if (slots == 0) return reject;
        final category = data['category'] as String?;
        final type = GoalType.values
            .where((p) => p.name == data['period'])
            .firstOrNull;
        if (type == null) return reject;
        final goal = watchGoal(
          date,
          type,
          uuid,
          title,
          categories.any((c) => c.key == category && !c.isArchived)
              ? category
              : null,
        );
        ok = await ref
            .read(macroGoalsProvider.notifier)
            .persistGoal(goal, stableId: true);
      case 'goal':
        final next = GoalStatus.values
            .where((s) => s.name == status)
            .firstOrNull;
        if (next == null || !planner.goals.any((g) => g.id == id)) {
          return reject;
        }
        ok = await ref
            .read(macroGoalsProvider.notifier)
            .persistStatus(id, next, silent: true);
      case 'check':
        final check = edit['check'] as WatchJson;
        final mood = check['mood'] as int, energy = check['energy'] as int;
        if (mood < 0 || mood > 10 || energy < 0 || energy > 10) return reject;
        ok = await ref
            .read(dailyMoodsProvider.notifier)
            .persistMood(date, mood, energy, silent: true);
      case 'amount':
      case 'habit':
        final habit = ref
            .read(goalsProvider)
            .where((h) => h.id == id)
            .firstOrNull;
        if (habit == null || !habit.isScheduledOn(date)) return reject;
        if (edit['kind'] == 'amount') {
          final amount = (edit['amount'] as num).toDouble();
          final target = habit.target;
          if (!amount.isFinite ||
              amount < 0 ||
              target == null ||
              !target.isUserEnterable ||
              habit.isVerified ||
              (habit.targetEffectiveFrom != null &&
                  calendarDateKey(habit.targetEffectiveFrom!).compareTo(key) >
                      0)) {
            return reject;
          }
          ok = await ref
              .read(habitProgressProvider.notifier)
              .setProgress(
                dateKey: key,
                goalId: id,
                amount: amount,
                target: target,
              );
        } else {
          if (!const ['done', 'missed', ''].contains(status)) return reject;
          ok = await ref
              .read(habitLogsProvider.notifier)
              .setStatus(date, id, status == '' ? null : status as String);
        }
        if (ok && live && key != calendarDateKey(DateTime.now())) {
          await ref.read(habitLogsProvider.notifier).recomputeStreaksForHabits({
            id,
          });
        }
      default:
        return reject;
    }
    return ok ? WatchResult.applied : WatchResult.retry;
  }
}
