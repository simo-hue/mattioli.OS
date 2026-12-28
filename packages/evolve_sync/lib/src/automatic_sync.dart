import 'dart:async';

import 'private_sync_service.dart';
import 'sync_write_debouncer.dart';

/// Names also form the reply to the iOS background notification handler.
enum SyncFetchResult {
  newData,
  noData,
  failed;

  static SyncFetchResult fromStatus(PrivateSyncStatus status) {
    if (status.appliedChanges > 0) return newData;
    if (status.isEnabled && (!status.isAvailable || !status.hasKey)) {
      return failed;
    }
    return noData;
  }
}

/// One automatic sync policy for iOS and macOS. The host checks Private mode
/// on each pass (including queued passes), handles errors and refreshes the UI.
class AutomaticSync {
  AutomaticSync({required this.sync, required this.canPollQuickly}) {
    _writes = SyncWriteDebouncer(
      maxDelay: const Duration(seconds: 1),
      onFlush: () async {
        await request('write');
      },
    );
  }

  final Future<SyncFetchResult> Function(String reason) sync;
  final bool Function() canPollQuickly;
  late final SyncWriteDebouncer _writes;
  Timer? _poll;
  bool _disposed = false;
  bool _running = false;
  Completer<SyncFetchResult>? _next;
  String? _nextReason;
  int _emptyPolls = 0;

  void notifyWrite({bool background = false}) {
    _writes.notifyWrite();
    // A commit may finish after the lifecycle event that flushed earlier edits.
    if (background) _writes.flushPending();
  }

  void leaveForeground() {
    _writes.flushPending();
    if (!_running && !_disposed) _schedulePoll(slow: true);
  }

  /// Enabling sync already performs a full pass. Start checking for the next
  /// change without waiting for the old, disabled timer.
  void syncEnabled() {
    _emptyPolls = 0;
    if (!_running && !_disposed) _schedulePoll(slow: false);
  }

  /// A push or edit arriving during a fetch may postdate its snapshot. Keep
  /// one trailing pass, and acknowledge those pushes only after that pass.
  Future<SyncFetchResult> request(String reason) {
    if (_disposed) return Future.value(SyncFetchResult.noData);
    if (_running) {
      _nextReason = reason;
      return (_next ??= Completer<SyncFetchResult>()).future;
    }
    _poll?.cancel();
    _running = true;
    return _run(reason);
  }

  Future<SyncFetchResult> _run(String reason) async {
    var result = SyncFetchResult.failed;
    try {
      result = await sync(reason);
      if (reason != 'poll' || result == SyncFetchResult.newData) {
        _emptyPolls = 0;
      } else {
        _emptyPolls++;
      }
      return result;
    } finally {
      _running = false;
      final next = _next;
      _next = null;
      if (next != null) {
        next.complete(request(_nextReason!));
      } else if (!_disposed) {
        _schedulePoll(slow: result == SyncFetchResult.failed);
      }
    }
  }

  // Push is best effort. Check soon after an edit, launch or resume, then
  // ease off after 20 quiet checks. Hidden windows, errors and disabled sync
  // keep the old minute cadence (including retries of a pending zone wipe).
  // Schedule from completion so slow iCloud calls can't build up a backlog.
  void _schedulePoll({required bool slow}) {
    _poll?.cancel();
    final seconds = slow || !canPollQuickly()
        ? 60
        : (_emptyPolls < 20 ? 4 : 12);
    _poll = Timer(Duration(seconds: seconds), () => unawaited(request('poll')));
  }

  void dispose() {
    _disposed = true;
    _poll?.cancel();
    _writes.dispose();
    _next?.complete(SyncFetchResult.noData);
    _next = null;
  }
}
