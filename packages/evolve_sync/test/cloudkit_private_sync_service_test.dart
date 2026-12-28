import 'package:flutter_test/flutter_test.dart';
import 'package:evolve_sync/evolve_sync.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:evolve_sync/testing.dart';

class _FakeSecretStore implements SyncSecretStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _FakeEnabled implements SyncEnabledStore {
  bool value = false;
  @override
  Future<bool> isEnabled() async => value;
  @override
  Future<void> setEnabled(bool v) async => value = v;
}

/// Wraps the fake cloud and records the maximum number of overlapping
/// fetchChanges calls — 1 proves the service serialized concurrent syncs.
class _ConcurrencyProbeBridge extends FakeCloudKitBridge {
  int _inFlight = 0;
  int maxInFlight = 0;

  @override
  Future<FetchOutcome> fetchChanges(String? token) async {
    _inFlight++;
    if (_inFlight > maxInFlight) maxInFlight = _inFlight;
    await Future<void>.delayed(Duration.zero); // yield, let any racer interleave
    try {
      return await super.fetchChanges(token);
    } finally {
      _inFlight--;
    }
  }
}

class _UploadFailure extends FakeCloudKitBridge {
  bool offline = false;

  @override
  Future<SaveOutcome> saveRecords(List<CloudRecord> records) async {
    if (offline) throw StateError('disconnected after pull');
    return super.saveRecords(records);
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  final crypto = SyncCrypto();
  String t(int h) =>
      DateTime.utc(2020, 1, 1).add(Duration(hours: h)).toIso8601String();

  Future<Database> openFreshV3() => databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: PrivateDbSchema.version,
          singleInstance: false,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: PrivateDbSchema.onCreate,
          onUpgrade: PrivateDbSchema.onUpgrade,
        ),
      );

  Future<void> seed(Database db) async {
    await db.insert('profiles',
        {'id': 'owner', 'created_at': t(1), 'updated_at': t(1)});
    await db.insert('goals', {
      'id': 'g1',
      'user_id': 'owner',
      'title': 'Read',
      'color': '#FFFFFF',
      'start_date': t(2),
      'created_at': t(2),
      'updated_at': t(2),
    });
  }

  CloudKitPrivateSyncService service(
    Database db,
    FakeCloudKitBridge cloud,
    _FakeEnabled enabled,
  ) =>
      CloudKitPrivateSyncService(
        bridge: cloud,
        keys: SyncKeyStore(_FakeSecretStore(), crypto: crypto),
        crypto: crypto,
        storeProvider: () async => SyncLocalStore(db),
        ownerProvider: () async => 'owner',
        ownerWriter: (_) async {},
        enabledStore: enabled,
      );

  test('status reflects disabled state + account availability', () async {
    final db = await openFreshV3();
    final st = await service(db, FakeCloudKitBridge(), _FakeEnabled()).status();
    expect(st.isEnabled, isFalse);
    expect(st.isAvailable, isTrue);
    expect(st.account, CloudAccountStatus.available);
    await db.close();
  });

  test('enable turns sync on and uploads existing data', () async {
    final db = await openFreshV3();
    await seed(db);
    final cloud = FakeCloudKitBridge();
    final enabled = _FakeEnabled();

    final st = await service(db, cloud, enabled).enable();

    expect(st.isEnabled, isTrue);
    expect(enabled.value, isTrue);
    expect(cloud.records.containsKey('goals:g1'), isTrue);
    expect(st.lastSyncedAt, isNotNull);
    await db.close();
  });

  test('enable is rejected when iCloud is unavailable', () async {
    final db = await openFreshV3();
    await seed(db);
    final cloud = FakeCloudKitBridge()..status = CloudAccountStatus.noAccount;
    final enabled = _FakeEnabled();

    final st = await service(db, cloud, enabled).enable();

    expect(st.isEnabled, isFalse);
    expect(enabled.value, isFalse);
    expect(cloud.saveCalls, 0);
    await db.close();
  });

  test('syncNow is a no-op while disabled', () async {
    final db = await openFreshV3();
    await seed(db);
    final cloud = FakeCloudKitBridge();
    await service(db, cloud, _FakeEnabled()).syncNow();
    expect(cloud.saveCalls, 0);
    await db.close();
  });

  test('disable stops syncing but leaves cloud data intact', () async {
    final db = await openFreshV3();
    await seed(db);
    final cloud = FakeCloudKitBridge();
    final enabled = _FakeEnabled();
    final svc = service(db, cloud, enabled);

    await svc.enable();
    expect(cloud.records.containsKey('goals:g1'), isTrue);

    final st = await svc.disable();
    expect(st.isEnabled, isFalse);
    expect(enabled.value, isFalse);
    // Cloud data is NOT deleted by disable.
    expect(cloud.records.containsKey('goals:g1'), isTrue);
    await db.close();
  });

  CloudKitPrivateSyncService serviceWith(
    Database db,
    FakeCloudKitBridge cloud,
    _FakeEnabled enabled,
    _FakeSecretStore secrets,
  ) =>
      CloudKitPrivateSyncService(
        bridge: cloud,
        keys: SyncKeyStore(secrets, crypto: crypto),
        crypto: crypto,
        storeProvider: () async => SyncLocalStore(db),
        ownerProvider: () async => 'owner',
        ownerWriter: (_) async {},
        enabledStore: enabled,
      );

  test('requestFullReset wipes cloud + keys and disables (online)', () async {
    final db = await openFreshV3();
    await seed(db);
    final cloud = FakeCloudKitBridge();
    final enabled = _FakeEnabled();
    final secrets = _FakeSecretStore();
    final svc = serviceWith(db, cloud, enabled, secrets);

    await svc.enable();
    expect(secrets.values, isNotEmpty); // key + owner published

    await svc.requestFullReset();

    expect(enabled.value, isFalse);
    expect(secrets.values, isEmpty); // key + owner removed from Keychain
    expect(cloud.zoneDeleted, isTrue);
    expect(cloud.records, isEmpty);
    expect(await SyncLocalStore(db).pendingZoneWipe(), isFalse); // completed
    await db.close();
  });

  test('syncNow reports appliedChanges when it pulls remote records', () async {
    final cloud = FakeCloudKitBridge();
    final secrets = _FakeSecretStore(); // shared iCloud Keychain (same key+owner)
    final dbA = await openFreshV3();
    await seed(dbA); // profile 'owner' + goal g1
    final dbB = await openFreshV3();
    // B needs the FK target before it can apply A's goal.
    await dbB.insert('profiles',
        {'id': 'owner', 'created_at': t(1), 'updated_at': t(1)});

    await serviceWith(dbA, cloud, _FakeEnabled(), secrets).enable();
    final stB = await serviceWith(dbB, cloud, _FakeEnabled(), secrets).enable();

    expect(stB.appliedChanges, greaterThan(0)); // pulled A's records
    expect(await dbB.query('goals', where: 'id = ?', whereArgs: ['g1']),
        hasLength(1));
    await dbA.close();
    await dbB.close();
  });

  test(
    'a Mac edit and an iPhone edit both reach the peer on the next delta',
    () async {
      final cloud = FakeCloudKitBridge();
      final secrets = _FakeSecretStore();
      final mac = await openFreshV3();
      final phone = await openFreshV3();
      addTearDown(mac.close);
      addTearDown(phone.close);
      await seed(mac);
      final desktop = serviceWith(mac, cloud, _FakeEnabled(), secrets);
      final mobile = serviceWith(phone, cloud, _FakeEnabled(), secrets);
      await desktop.enable();
      await mobile.enable();
      final initialZoneWrites = cloud.ensureZoneCalls;

      await mac.update('goals', {'title': 'Edited on Mac', 'updated_at': t(3)});
      await desktop.syncNow(reason: 'write');
      expect((await mobile.syncNow(reason: 'push')).appliedChanges, 1);
      expect((await phone.query('goals')).single['title'], 'Edited on Mac');

      await phone.update('goals', {
        'title': 'Edited on phone',
        'updated_at': t(4),
      });
      await mobile.syncNow(reason: 'write');
      expect((await desktop.syncNow(reason: 'poll')).appliedChanges, 1);
      expect((await mac.query('goals')).single['title'], 'Edited on phone');
      expect((await desktop.syncNow(reason: 'poll')).appliedChanges, 0);
      expect(
        cloud.ensureZoneCalls,
        initialZoneWrites,
        reason: 'routine checks should not keep modifying the zone',
      );
    },
  );

  test('a failed upload cannot hide a committed pull from the UI', () async {
    final cloud = _UploadFailure();
    final secrets = _FakeSecretStore();
    final mac = await openFreshV3();
    final phone = await openFreshV3();
    addTearDown(mac.close);
    addTearDown(phone.close);
    await seed(mac);
    final desktop = serviceWith(mac, cloud, _FakeEnabled(), secrets);
    final mobile = serviceWith(phone, cloud, _FakeEnabled(), secrets);
    await desktop.enable();
    await mobile.enable();

    await mac.update('goals', {'title': 'Remote', 'updated_at': t(4)});
    await desktop.syncNow();
    await phone.update('profiles', {'updated_at': t(5)});
    cloud.offline = true;
    var refreshes = 0;
    await expectLater(
      mobile.syncNow(reason: 'push', onApplied: () => refreshes++),
      throwsStateError,
    );
    expect(refreshes, 1);
    expect((await phone.query('goals')).single['title'], 'Remote');
    cloud.offline = false;
    await mobile.syncNow(reason: 'poll', onApplied: () => refreshes++);
    expect(refreshes, 1, reason: 'empty delta must not refresh the UI');
    expect(await SyncLocalStore(phone).dirtyEntries(), isEmpty);
  });

  test('#2 second device adopts the canonical owner id after enable', () async {
    final cloud = FakeCloudKitBridge();
    final secrets = _FakeSecretStore(); // shared iCloud Keychain (key + owner)

    // Device A publishes the canonical owner 'ownerA'.
    final dbA = await openFreshV3();
    await dbA.insert('profiles',
        {'id': 'ownerA', 'created_at': t(1), 'updated_at': t(1)});
    await CloudKitPrivateSyncService(
      bridge: cloud,
      keys: SyncKeyStore(secrets, crypto: crypto),
      crypto: crypto,
      storeProvider: () async => SyncLocalStore(dbA),
      ownerProvider: () async => 'ownerA',
      ownerWriter: (_) async {},
      enabledStore: _FakeEnabled(),
    ).enable();

    // Device B starts with a DIFFERENT local owner 'ownerB' + its own goal.
    final dbB = await openFreshV3();
    await dbB.insert('profiles',
        {'id': 'ownerB', 'created_at': t(1), 'updated_at': t(1)});
    await dbB.insert('goals', {
      'id': 'gB',
      'user_id': 'ownerB',
      'title': 'B-goal',
      'color': '#000000',
      'start_date': t(2),
      'created_at': t(2),
      'updated_at': t(2),
    });

    String? adopted;
    await CloudKitPrivateSyncService(
      bridge: cloud,
      keys: SyncKeyStore(secrets, crypto: crypto),
      crypto: crypto,
      storeProvider: () async => SyncLocalStore(dbB),
      ownerProvider: () async => 'ownerB',
      ownerWriter: (id) async => adopted = id,
      enabledStore: _FakeEnabled(),
    ).enable();

    // The service persisted the canonical owner as THIS device's owner...
    expect(adopted, 'ownerA');
    // ...and the engine re-keyed B's local rows onto it (no 'ownerB' left).
    final ids = (await dbB.query('profiles')).map((r) => r['id']).toList();
    expect(ids, contains('ownerA'));
    expect(ids, isNot(contains('ownerB')));
    final gB = await dbB.query('goals', where: 'id = ?', whereArgs: ['gB']);
    expect(gB.single['user_id'], 'ownerA');
    await dbA.close();
    await dbB.close();
  });

  test('#5 concurrent syncNow calls are serialized (never overlap)', () async {
    final db = await openFreshV3();
    await seed(db);
    final cloud = _ConcurrencyProbeBridge();
    final enabled = _FakeEnabled();
    final secrets = _FakeSecretStore();
    final svc = serviceWith(db, cloud, enabled, secrets);
    await svc.enable(); // establishes the key + enabled flag

    // Fire two syncs without awaiting the first — the in-flight lock must run
    // them back-to-back, not concurrently.
    await Future.wait([svc.syncNow(), svc.syncNow()]);

    expect(cloud.maxInFlight, 1, reason: 'syncs must not run concurrently');
    await db.close();
  });

  test('requestFullReset queues the wipe when offline, finishes later',
      () async {
    final db = await openFreshV3();
    await seed(db);
    final cloud = FakeCloudKitBridge();
    final enabled = _FakeEnabled();
    final secrets = _FakeSecretStore();
    final svc = serviceWith(db, cloud, enabled, secrets);

    await svc.enable();
    cloud.status = CloudAccountStatus.noAccount; // go offline

    await svc.requestFullReset();
    expect(enabled.value, isFalse);
    expect(secrets.values, isEmpty); // keys removed regardless of connectivity
    expect(cloud.zoneDeleted, isFalse); // couldn't reach iCloud
    expect(await SyncLocalStore(db).pendingZoneWipe(), isTrue); // queued

    // Back online: the next syncNow completes the queued wipe even though
    // sync is disabled.
    cloud.status = CloudAccountStatus.available;
    await svc.syncNow();
    expect(cloud.zoneDeleted, isTrue);
    expect(await SyncLocalStore(db).pendingZoneWipe(), isFalse);
    await db.close();
  });

  group('resetSyncFromThisDevice', () {
    // The escape hatch from a key split: with two divergent keys neither device
    // can read the other's data, so no automatic policy can resolve it — the
    // user names the authoritative device and its copy wins.

    test('wipes the zone and re-uploads this device\'s data under a fresh key',
        () async {
      final db = await openFreshV3();
      await seed(db);
      final cloud = FakeCloudKitBridge();
      final enabled = _FakeEnabled();
      final secrets = _FakeSecretStore();
      final svc = CloudKitPrivateSyncService(
        bridge: cloud,
        keys: SyncKeyStore(secrets, crypto: crypto),
        crypto: crypto,
        storeProvider: () async => SyncLocalStore(db),
        ownerProvider: () async => 'owner',
        ownerWriter: (_) async {},
        enabledStore: enabled,
      );

      await svc.enable();
      final firstKey = secrets.values[SyncKeyStore.keyKey];
      expect(cloud.records.containsKey('goals:g1'), isTrue);

      // Simulate the rival device's unreadable junk sitting in the zone.
      await cloud.saveRecords([
        const CloudRecord(
          recordName: 'profiles:rival',
          tableName: 'profiles',
          updatedAtMs: 1,
          deleted: false,
        ),
      ]);
      expect(cloud.records.containsKey('profiles:rival'), isTrue);

      final st = await svc.resetSyncFromThisDevice();

      expect(st.isEnabled, isTrue, reason: 'sync comes back on by itself');
      expect(cloud.records.containsKey('profiles:rival'), isFalse,
          reason: 'the rival key\'s unreadable records are gone');
      expect(cloud.records.containsKey('goals:g1'), isTrue,
          reason: 'this device re-uploaded its own data');
      expect(secrets.values[SyncKeyStore.keyKey], isNot(firstKey),
          reason: 'a FRESH key — re-adopting the old one keeps the split');
      await db.close();
    });

    test('re-uploads even though every row was already marked synced', () async {
      // The regression that would make the reset silently produce an EMPTY
      // zone: after the first enable nothing is dirty, so without clearing the
      // local bookkeeping the re-enable would push zero records.
      final db = await openFreshV3();
      await seed(db);
      final cloud = FakeCloudKitBridge();
      final svc = service(db, cloud, _FakeEnabled());

      await svc.enable();
      expect((await SyncLocalStore(db).diagnostics()).totalPending, 0);

      await svc.resetSyncFromThisDevice();

      expect(cloud.records.containsKey('goals:g1'), isTrue);
      expect(cloud.records.containsKey('profiles:owner'), isTrue);
      await db.close();
    });

    test('leaves local user data completely untouched', () async {
      final db = await openFreshV3();
      await seed(db);
      final svc = service(db, FakeCloudKitBridge(), _FakeEnabled());

      await svc.enable();
      await svc.resetSyncFromThisDevice();

      expect((await db.query('goals')).length, 1);
      expect((await db.query('profiles')).length, 1);
      await db.close();
    });
  });

  group('key-split status', () {
    test('undecryptable records are reported long after the sync that found '
        'them', () async {
      // A key split does not go away between syncs, so opening the screen the
      // next day must still show it — the count cannot come only from the op
      // that just ran.
      final db = await openFreshV3();
      await seed(db);
      final store = SyncLocalStore(db);
      await store.quarantineRecord(
        'long_term_goals:x',
        'long_term_goals',
        'x',
        SyncLocalStore.undecryptableReason,
      );

      final st = await service(db, FakeCloudKitBridge(), _FakeEnabled()).status();

      expect(st.undecryptableCount, 1);
      await db.close();
    });
  });
}
