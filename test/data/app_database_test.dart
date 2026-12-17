import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/data/database/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('enables PRAGMA foreign_keys and busy_timeout on open', () async {
    final fkRows = await db.customSelect('PRAGMA foreign_keys').get();
    expect(fkRows.single.read<int>('foreign_keys'), 1);

    final busyRows = await db.customSelect('PRAGMA busy_timeout').get();
    expect(busyRows.single.read<int>('timeout'), 5000);
  });

  test('enables WAL, synchronous FULL, and busy_timeout 5000 on file DB',
      () async {
    await db.close();
    final tempDir = await Directory.systemTemp.createTemp('led_banner_db_');
    final dbFile = File('${tempDir.path}/test.sqlite');
    final fileDb = AppDatabase(NativeDatabase(dbFile), enableWal: true);
    addTearDown(() async {
      await fileDb.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    final journalRows = await fileDb.customSelect('PRAGMA journal_mode').get();
    expect(journalRows.single.read<String>('journal_mode'), 'wal');

    final syncRows = await fileDb.customSelect('PRAGMA synchronous').get();
    expect(syncRows.single.read<int>('synchronous'), 2);

    final busyRows = await fileDb.customSelect('PRAGMA busy_timeout').get();
    expect(busyRows.single.read<int>('timeout'), 5000);

    final fkRows = await fileDb.customSelect('PRAGMA foreign_keys').get();
    expect(fkRows.single.read<int>('foreign_keys'), 1);
  });

  test('SavedBannersTable is STRICT and enforces isPinned IN (0, 1)', () async {
    final schemaRow = await db.customSelect(
      "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable.withString(db.savedBannersTable.actualTableName)],
    ).getSingle();
    expect(schemaRow.read<String>('sql').toUpperCase(), contains('STRICT'));

    await expectLater(
      () => db.into(db.savedBannersTable).insert(
            SavedBannersTableCompanion.insert(
              id: 'b-bad-check',
              title: 'Invalid Pin',
              payloadJson: '{}',
              isPinned: const Value(2),
              updatedAtUtcMs: 1000,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );

    await expectLater(
      () => db.customStatement(
        'INSERT INTO ${db.savedBannersTable.actualTableName} '
        '(id, title, payload_json, is_pinned, updated_at_utc_ms) '
        "VALUES ('b-bad-type', 'Bad Type', '{}', 'not_an_int', 1000)",
      ),
      throwsA(isA<SqliteException>()),
    );
  });

  test(
      'EntitlementCacheTable is STRICT and enforces singleton_id = 1 and is_lifetime_pro IN (0, 1)',
      () async {
    final schemaRow = await db.customSelect(
      "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [
        Variable.withString(db.entitlementCacheTable.actualTableName),
      ],
    ).getSingle();
    expect(schemaRow.read<String>('sql').toUpperCase(), contains('STRICT'));

    await expectLater(
      () => db.into(db.entitlementCacheTable).insert(
            EntitlementCacheTableCompanion.insert(
              singletonId: const Value(2),
              updatedAtUtcMs: 1000,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );

    await expectLater(
      () => db.into(db.entitlementCacheTable).insert(
            EntitlementCacheTableCompanion.insert(
              singletonId: const Value(1),
              isLifetimePro: const Value(2),
              updatedAtUtcMs: 1000,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test(
      'BannerDao orders pinned first then newest updatedAtUtcMs, and updates watchAllOrdered',
      () async {
    final dao = db.bannerDao;
    expect(await dao.countAll(), 0);

    final emissions = <List<SavedBannerRow>>[];
    final sub = dao.watchAllOrdered().listen(emissions.add);
    addTearDown(sub.cancel);

    await dao.upsertBanner(
      id: 'u-old',
      title: 'Unpinned Old',
      payloadJson: '{"text":"old"}',
      updatedAtUtcMs: 100,
    );
    await dao.upsertBanner(
      id: 'u-new',
      title: 'Unpinned New',
      payloadJson: '{"text":"new"}',
      updatedAtUtcMs: 300,
    );
    await dao.upsertBanner(
      id: 'p-old',
      title: 'Pinned Old',
      payloadJson: '{"text":"pin-old"}',
      isPinned: 1,
      updatedAtUtcMs: 50,
    );
    await dao.upsertBanner(
      id: 'p-new',
      title: 'Pinned New',
      payloadJson: '{"text":"pin-new"}',
      isPinned: 1,
      updatedAtUtcMs: 200,
    );

    expect(await dao.countAll(), 4);

    await pumpEventQueue();
    expect(
      emissions.last.map((row) => row.id).toList(),
      ['p-new', 'p-old', 'u-new', 'u-old'],
    );

    await dao.setPinned('u-old', 1, 400);
    await pumpEventQueue();
    expect(
      emissions.last.map((row) => row.id).toList(),
      ['u-old', 'p-new', 'p-old', 'u-new'],
    );

    await dao.upsertBanner(
      id: 'u-new',
      title: 'Unpinned New Updated',
      payloadJson: '{"text":"updated"}',
      updatedAtUtcMs: 500,
    );
    await pumpEventQueue();
    expect(
      emissions.last.firstWhere((row) => row.id == 'u-new').title,
      'Unpinned New Updated',
    );

    await dao.deleteById('p-old');
    await pumpEventQueue();
    expect(await dao.countAll(), 3);
    expect(
      emissions.last.map((row) => row.id).toList(),
      ['u-old', 'p-new', 'u-new'],
    );
  });

  test(
      'BannerDao.upsertBanner preserves isPinned == 1 when omitted on conflict',
      () async {
    final dao = db.bannerDao;

    await dao.upsertBanner(
      id: 'pinned-1',
      title: 'Initial',
      payloadJson: '{"text":"a"}',
      isPinned: 1,
      updatedAtUtcMs: 100,
    );

    await dao.upsertBanner(
      id: 'pinned-1',
      title: 'Updated',
      payloadJson: '{"text":"b"}',
      updatedAtUtcMs: 200,
    );

    final rows = await dao.watchAllOrdered().first;
    expect(rows, hasLength(1));
    final updated = rows.single;
    expect(updated.title, 'Updated');
    expect(updated.payloadJson, '{"text":"b"}');
    expect(updated.updatedAtUtcMs, 200);
    expect(updated.isPinned, 1);
  });

  test('EntitlementDao upserts, watches, and reads singleton row cleanly',
      () async {
    final dao = db.entitlementDao;
    expect(await dao.readSingleton(), isNull);

    final emissions = <EntitlementCacheRow?>[];
    final sub = dao.watchSingleton().listen(emissions.add);
    addTearDown(sub.cancel);

    await pumpEventQueue();
    expect(emissions.last, isNull);

    await dao.upsertSingleton(
      isLifetimePro: 0,
      rewardedExpiresAtUtcMs: 1700000000000,
      updatedAtUtcMs: 1699900000000,
    );
    await pumpEventQueue();

    final firstRead = await dao.readSingleton();
    expect(firstRead, isNotNull);
    expect(firstRead!.singletonId, 1);
    expect(firstRead.isLifetimePro, 0);
    expect(firstRead.rewardedExpiresAtUtcMs, 1700000000000);
    expect(emissions.last?.rewardedExpiresAtUtcMs, 1700000000000);

    await dao.upsertSingleton(
      isLifetimePro: 1,
      rewardedExpiresAtUtcMs: 0,
      updatedAtUtcMs: 1699900500000,
    );
    await pumpEventQueue();

    final secondRead = await dao.readSingleton();
    expect(secondRead, isNotNull);
    expect(secondRead!.singletonId, 1);
    expect(secondRead.isLifetimePro, 1);
    expect(secondRead.rewardedExpiresAtUtcMs, 0);
    expect(secondRead.updatedAtUtcMs, 1699900500000);
    expect(emissions.last?.isLifetimePro, 1);
  });
}
