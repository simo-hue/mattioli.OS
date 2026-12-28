import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_logger.dart';
import '../core/data_mode.dart';
import 'consent_provider.dart';
import 'shared_prefs_provider.dart';
import 'tutorial_provider.dart';

/// Device-wide, independent of the synced colour, theme and data mode.
enum AppInterface { classic, modern }

const _key = 'mobile_interface';

/// Run once before onboarding can write any markers. Record the default even
/// on a fresh install so completing consent never looks like an upgrade later.
Future<void> initializeInterface(SharedPreferences prefs) async {
  if (prefs.containsKey(_key)) return;
  final existing =
      prefs.getBool(kHasCompletedConsentPrefKey) == true ||
      prefs.containsKey('active_data_mode') ||
      prefs.containsKey(TutorialFlowStep.dashboard.legacyKey) ||
      AppDataMode.values.any(
        (mode) => prefs.containsKey(TutorialFlowStep.dashboard.keyFor(mode)),
      );
  final initial = existing ? AppInterface.classic : AppInterface.modern;
  try {
    await prefs.setString(_key, initial.name);
  } catch (error, stack) {
    AppLogger.error('[Interface] Could not store initial layout', error, stack);
  }
}

class InterfaceNotifier extends Notifier<AppInterface> {
  @override
  AppInterface build() =>
      ref.watch(sharedPrefsProvider).get(_key) == AppInterface.classic.name
      ? AppInterface.classic
      : AppInterface.modern;

  Future<bool> select(AppInterface choice) async {
    if (state == choice) return true;
    try {
      final saved = await ref
          .read(sharedPrefsProvider)
          .setString(_key, choice.name);
      if (saved && ref.mounted) state = choice;
      return saved;
    } catch (error, stack) {
      AppLogger.error('[Interface] Could not save layout', error, stack);
      return false;
    }
  }
}

final interfaceProvider = NotifierProvider<InterfaceNotifier, AppInterface>(
  InterfaceNotifier.new,
);
