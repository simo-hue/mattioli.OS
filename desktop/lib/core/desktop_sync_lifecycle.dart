import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_logger.dart';
import 'desktop_data_mode.dart';
import 'desktop_private_db.dart';
import 'desktop_private_sync_service.dart';
import 'private_data_refresh.dart';

/// Routes launch, refocus, writes, CloudKit pushes and fallback polling
/// through the same automatic sync policy as iOS.
class DesktopSyncLifecycle extends ConsumerStatefulWidget {
  const DesktopSyncLifecycle({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<DesktopSyncLifecycle> createState() =>
      _DesktopSyncLifecycleState();
}

class _DesktopSyncLifecycleState extends ConsumerState<DesktopSyncLifecycle> {
  late final AutomaticSync _automaticSync;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _automaticSync = AutomaticSync(
      sync: _sync,
      canPollQuickly: () =>
          mounted &&
          _isPrivateMode &&
          _visible &&
          ref.read(desktopSyncEnabledProvider),
    );
    DesktopPrivateDb.onPrivateWrite = _onPrivateWrite;
    ref.listenManual(desktopSyncEnabledProvider, (_, enabled) {
      if (enabled && _isPrivateMode) _automaticSync.syncEnabled();
    });
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycleChanged);
    MethodChannelCloudKitBridge.setRemoteChangeHandler(
      () => _automaticSync.request('push'),
      // Native-side APNs events: the only way an "this device has no push
      // token" state becomes visible in an exported log.
      onNativeLog: (level, message) => level == 'error'
          ? AppLogger.error(message, 'native')
          : AppLogger.info(message),
    );
    WidgetsBinding.instance
        .addPostFrameCallback((_) => unawaited(_automaticSync.request('launch')));
  }

  @override
  void dispose() {
    if (DesktopPrivateDb.onPrivateWrite == _onPrivateWrite) {
      DesktopPrivateDb.onPrivateWrite = null;
    }
    _automaticSync.dispose();
    _lifecycle.dispose();
    MethodChannelCloudKitBridge.clearRemoteChangeHandler();
    super.dispose();
  }

  // An unfocused Mac window can still be visible next to another app.
  bool get _visible {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
  }

  void _onPrivateWrite() {
    if (_isPrivateMode) _automaticSync.notifyWrite(background: !_visible);
  }

  void _onLifecycleChanged(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_automaticSync.request('refocus'));
    } else if (!_visible) {
      _automaticSync.leaveForeground();
    }
  }

  bool get _isPrivateMode =>
      ref.read(activeDesktopDataModeProvider) == DesktopDataMode.private;

  Future<SyncFetchResult> _sync(String reason) async {
    if (!mounted || !_isPrivateMode) return SyncFetchResult.noData;
    try {
      final status = await ref.read(desktopPrivateSyncServiceProvider).syncNow(
        reason: reason,
        onApplied: () {
          if (!mounted || !_isPrivateMode) return;
          refreshPrivateAfterPull(ProviderScope.containerOf(context, listen: false));
        },
      );
      return SyncFetchResult.fromStatus(status);
    } on PrivateDatabaseLockedException {
      // The encrypted Private DB is in the recoverable *locked* state (its file
      // exists but the SQLCipher key is unreadable — a fresh machine, or a
      // code-signing change that rotated the Keychain access group). Recovering
      // it belongs to [PrivateModeGate], which offers reset / iCloud-restore /
      // import; the mode is still `private` while that screen is up, so these
      // triggers (window refocus, the periodic timer, the post-frame launch sync)
      // keep firing. They run fire-and-forget via `unawaited`, so an uncaught
      // throw here becomes an UNHANDLED zone exception and crashes the app.
      // Swallow it quietly and let the gate drive recovery.
    } on PrivateDatabaseUndecryptableException {
      // A key is present but does not open the file. Same reasoning as the
      // locked case: the gate owns that conversation, and sync must not pile
      // modal failures on top of it every 60 seconds.
    } catch (error, stack) {
      // A database file that was renamed or replaced under our open handle
      // wedges that handle FOREVER: SQLite answers every write with
      // SQLITE_READONLY_DBMOVED while reads keep succeeding from cache, so the
      // UI looks perfectly healthy while nothing persists. That is exactly what
      // happened here — 36 consecutive syncs failed over 33 minutes and the
      // user was never told. `isOpen` is a Dart-side flag a rename cannot
      // clear, so nothing recovers on its own; the handle has to be dropped
      // explicitly, and the next sync then reopens cleanly.
      if (classifyPrivateDbOpenFailure(error, fileExistedNonEmpty: true) ==
          PrivateDbOpenFailure.movedOrReadonly) {
        AppLogger.warning(
          '[DesktopSync] the private database moved under our open handle; '
          'dropping the stale connection so the next sync reopens it.',
          error,
          stack,
        );
        await DesktopPrivateDb.instance.dropStaleHandle();
        return SyncFetchResult.failed;
      }
      // Automatic sync is best-effort: a transient CloudKit / network / store
      // failure must never crash the app for the same fire-and-forget reason.
      AppLogger.warning('[DesktopSync] automatic sync failed', error, stack);
    }
    return SyncFetchResult.failed;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
