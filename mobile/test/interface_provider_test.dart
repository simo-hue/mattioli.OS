import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mattioli_os/providers/consent_provider.dart';
import 'package:mattioli_os/providers/interface_provider.dart';
import 'package:mattioli_os/providers/shared_prefs_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ProviderContainer> launch() async {
    final prefs = await SharedPreferences.getInstance();
    await initializeInterface(prefs);
    final container = ProviderContainer(
      overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test(
    'New remains the default after a fresh install finishes onboarding',
    () async {
      SharedPreferences.setMockInitialValues({});
      final first = await launch();
      expect(first.read(interfaceProvider), AppInterface.modern);
      final prefs = first.read(sharedPrefsProvider);
      await prefs.setBool(kHasCompletedConsentPrefKey, true);
      await prefs.setString('active_data_mode', 'private');
      await prefs.reload();
      expect((await launch()).read(interfaceProvider), AppInterface.modern);
    },
  );

  for (final (label, marker) in [
    ('account', {kHasCompletedConsentPrefKey: true}),
    ('private', {'active_data_mode': 'private'}),
    ('legacy', {'has_seen_tutorial': true}),
    ('account tour', {'has_seen_tutorial_supabase': true}),
    ('private tour', {'has_seen_tutorial_private': true}),
  ]) {
    test(
      'An existing $label install keeps Classic until explicitly changed',
      () async {
        SharedPreferences.setMockInitialValues(marker);
        final first = await launch();
        expect(first.read(interfaceProvider), AppInterface.classic);
        final prefs = first.read(sharedPrefsProvider);
        await first
            .read(interfaceProvider.notifier)
            .select(AppInterface.modern);
        await prefs.reload();
        final second = await launch();
        expect(second.read(interfaceProvider), AppInterface.modern);
        await second
            .read(interfaceProvider.notifier)
            .select(AppInterface.classic);
        await prefs.reload();
        expect((await launch()).read(interfaceProvider), AppInterface.classic);
        for (final entry in marker.entries) {
          expect(prefs.get(entry.key), entry.value);
        }
      },
    );
  }
}
