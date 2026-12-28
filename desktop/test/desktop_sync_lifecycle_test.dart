import 'package:evolve_desktop/core/app_bootstrap.dart';
import 'package:evolve_desktop/core/desktop_data_mode.dart';
import 'package:evolve_desktop/core/desktop_private_db.dart';
import 'package:evolve_desktop/core/desktop_private_sync_service.dart';
import 'package:evolve_desktop/core/desktop_sync_lifecycle.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Recorder extends NoOpPrivateSyncService {
  final reasons = <String>[];

  @override
  Future<PrivateSyncStatus> syncNow({
    String reason = 'manual',
    void Function()? onApplied,
  }) async {
    reasons.add(reason);
    return const PrivateSyncStatus(isAvailable: true, isEnabled: true);
  }
}

void main() {
  testWidgets('Mac commits trigger prompt sync only while in Private mode', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'active_data_mode': 'private',
      kSyncEnabledPrefKey: true,
    });
    final prefs = await SharedPreferences.getInstance();
    final service = _Recorder();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        desktopPrivateSyncServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const DesktopSyncLifecycle(child: SizedBox.shrink()),
      ),
    );
    expect(service.reasons, ['launch']);
    DesktopPrivateDb.notifyWrite();
    DesktopPrivateDb.notifyWrite();
    await tester.pump(const Duration(milliseconds: 250));
    expect(service.reasons, ['launch', 'write']);
    await tester.pump(const Duration(seconds: 4));
    expect(service.reasons.last, 'poll');

    DesktopPrivateDb.notifyWrite();
    await container
        .read(activeDesktopDataModeProvider.notifier)
        .enterSupabaseMode();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(minutes: 1));
    expect(service.reasons, ['launch', 'write', 'poll']);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(DesktopPrivateDb.onPrivateWrite, isNull);
  });
}
