import 'dart:async';

import 'package:evolve_sync/evolve_sync.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a push is acknowledged only after the method channel pull completes',
    () async {
      const codec = StandardMethodCodec();
      final pending = Completer<SyncFetchResult>();
      final started = Completer<void>();
      MethodChannelCloudKitBridge.setRemoteChangeHandler(() {
        started.complete();
        return pending.future;
      });
      addTearDown(MethodChannelCloudKitBridge.clearRemoteChangeHandler);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final reply = Completer<Object?>();
      final delivery = messenger.handlePlatformMessage(
        MethodChannelCloudKitBridge.channel.name,
        codec.encodeMethodCall(const MethodCall('remoteChange')),
        (data) => reply.complete(codec.decodeEnvelope(data!)),
      );
      await started.future;
      await Future<void>.delayed(Duration.zero);
      expect(reply.isCompleted, isFalse);
      pending.complete(SyncFetchResult.newData);
      await delivery;
      expect(await reply.future, 'newData');
    },
  );

  test(
    'outcomes distinguish disabled sync, an unavailable account and changes',
    () {
      expect(
        SyncFetchResult.fromStatus(const PrivateSyncStatus.localOnly()),
        SyncFetchResult.noData,
      );
      expect(
        SyncFetchResult.fromStatus(
          const PrivateSyncStatus(isEnabled: true, isAvailable: false),
        ),
        SyncFetchResult.failed,
      );
      expect(
        SyncFetchResult.fromStatus(
          const PrivateSyncStatus(
            isEnabled: true,
            isAvailable: true,
            appliedChanges: 3,
          ),
        ),
        SyncFetchResult.newData,
      );
    },
  );

  test(
    'foreground catches missed pushes, eases off when idle, backs off after failure',
    () {
      fakeAsync((clock) {
        final calls = <String>[];
        var result = SyncFetchResult.noData;
        final policy = AutomaticSync(
          canPollQuickly: () => true,
          sync: (reason) async {
            calls.add(reason);
            return result;
          },
        );
        policy.request('launch');
        clock.elapse(const Duration(seconds: 4));
        expect(calls, ['launch', 'poll']);
        clock.elapse(const Duration(seconds: 76));
        expect(calls.length, 21);
        clock.elapse(const Duration(seconds: 11));
        expect(calls.length, 21);
        result = SyncFetchResult.newData;
        clock.elapse(const Duration(seconds: 1));
        expect(calls.length, 22);
        result = SyncFetchResult.failed;
        clock.elapse(const Duration(seconds: 4));
        expect(calls.length, 23);
        clock.elapse(const Duration(seconds: 59));
        expect(calls.length, 23);
        clock.elapse(const Duration(seconds: 1));
        expect(calls.length, 24);
        policy.dispose();
        clock.elapse(const Duration(minutes: 2));
        expect(calls.length, 24);
      });
    },
  );

  test(
    'a write burst is bounded and backgrounding flushes pending edits once',
    () {
      fakeAsync((clock) {
        final calls = <String>[];
        final policy = AutomaticSync(
          canPollQuickly: () => false,
          sync: (reason) async {
            calls.add(reason);
            return SyncFetchResult.noData;
          },
        );
        for (var i = 0; i < 5; i++) {
          policy.notifyWrite();
          clock.elapse(const Duration(milliseconds: 200));
        }
        expect(calls, ['write']);
        policy.notifyWrite();
        policy.leaveForeground();
        policy.leaveForeground();
        clock.elapse(const Duration(seconds: 59));
        expect(calls, ['write', 'write']);
        clock.elapse(const Duration(seconds: 1));
        expect(calls.last, 'poll');
        policy.dispose();
      });
    },
  );

  test(
    'enable restarts the foreground timer and late background commits flush immediately',
    () {
      fakeAsync((clock) {
        var enabled = false;
        final calls = <String>[];
        final policy = AutomaticSync(
          canPollQuickly: () => enabled,
          sync: (reason) async {
            calls.add(reason);
            return SyncFetchResult.noData;
          },
        );
        policy.request('launch');
        clock.elapse(const Duration(seconds: 10));
        expect(calls, ['launch']);
        enabled = true;
        policy.syncEnabled();
        clock.elapse(const Duration(seconds: 4));
        expect(calls, ['launch', 'poll']);
        policy.leaveForeground();
        policy.notifyWrite(background: true);
        expect(calls.last, 'write');
        policy.dispose();
      });
    },
  );

  test(
    'slow fetch cannot queue polls or lose changes made after its snapshot',
    () {
      fakeAsync((clock) {
        final calls = <String>[];
        final first = Completer<SyncFetchResult>();
        final second = Completer<SyncFetchResult>();
        final policy = AutomaticSync(
          canPollQuickly: () => true,
          sync: (reason) {
            calls.add(reason);
            return calls.length == 1 ? first.future : second.future;
          },
        );
        policy.request('launch');
        policy.notifyWrite();
        clock.elapse(const Duration(minutes: 2));
        var replies = 0;
        for (var i = 0; i < 5; i++) {
          policy.request('push').then((r) {
            expect(r, SyncFetchResult.newData);
            replies++;
          });
        }
        expect(calls, ['launch']);
        first.complete(SyncFetchResult.noData);
        clock.flushMicrotasks();
        expect(calls, ['launch', 'push']);
        expect(replies, 0);
        second.complete(SyncFetchResult.newData);
        clock.flushMicrotasks();
        expect(replies, 5);
        policy.dispose();
      });
    },
  );
}
