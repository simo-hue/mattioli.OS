import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/interface_provider.dart';
import '../classic/screens/dashboard_screen.dart' as classic;
import 'dashboard_screen.dart';
import '../widgets/macro_goals/add_goal_bar.dart' show goalDraftProvider;

/// Switch just the dashboard below the router, lock and private-store gate.
/// Keeping Settings on the same route also lets the user reverse the change.
class InterfaceHome extends ConsumerWidget {
  const InterfaceHome({super.key, this.now = DateTime.now});

  final DateTime Function() now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(goalDraftProvider);
    return switch (ref.watch(interfaceProvider)) {
      AppInterface.classic => const classic.HomeScreen(),
      AppInterface.modern => HomeScreen(now: now),
    };
  }
}
