import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart' show SqliteException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/data/database/app_database.dart';
import 'package:led_banner_studio/data/models/entitlement_record.dart';
import 'package:led_banner_studio/data/models/saved_banner.dart';

class EntitlementRepository {
  EntitlementRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  Stream<EntitlementRecord> watchEntitlement() {
    return _db.entitlementDao.watchSingleton().map(_mapRow);
  }

  Future<EntitlementRecord> readEntitlement() async {
    final row = await _db.entitlementDao.readSingleton();
    return _mapRow(row);
  }

  Future<Result<EntitlementRecord, PersistFailure>> setLifetimePro(
    // Positional boolean matches the repository contract signature.
    // ignore: avoid_positional_boolean_parameters
    bool value,
  ) async {
    try {
      final record = await _db.transaction(() async {
        final existing = await _db.entitlementDao.readSingleton();
        final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
        final rewardedExpiresAtUtcMs = existing?.rewardedExpiresAtUtcMs ?? 0;

        await _db.entitlementDao.upsertSingleton(
          isLifetimePro: value ? 1 : 0,
          rewardedExpiresAtUtcMs: rewardedExpiresAtUtcMs,
          updatedAtUtcMs: nowMs,
        );

        return EntitlementRecord(
          isLifetimePro: value,
          rewardedExpiresAtUtcMs: rewardedExpiresAtUtcMs,
          updatedAtUtcMs: nowMs,
        );
      });
      return Ok(record);
    } on SqliteException {
      return const Err(PersistWriteFailed());
    } on DriftWrappedException {
      return const Err(PersistWriteFailed());
    }
  }

  Future<Result<EntitlementRecord, PersistFailure>> grantRewardedPro(
    int expiresAtUtcMs,
  ) async {
    try {
      final record = await _db.transaction(() async {
        final existing = await _db.entitlementDao.readSingleton();
        final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
        final isLifetimePro = (existing?.isLifetimePro ?? 0) == 1;

        await _db.entitlementDao.upsertSingleton(
          isLifetimePro: isLifetimePro ? 1 : 0,
          rewardedExpiresAtUtcMs: expiresAtUtcMs,
          updatedAtUtcMs: nowMs,
        );

        return EntitlementRecord(
          isLifetimePro: isLifetimePro,
          rewardedExpiresAtUtcMs: expiresAtUtcMs,
          updatedAtUtcMs: nowMs,
        );
      });
      return Ok(record);
    } on SqliteException {
      return const Err(PersistWriteFailed());
    } on DriftWrappedException {
      return const Err(PersistWriteFailed());
    }
  }

  EntitlementRecord _mapRow(EntitlementCacheRow? row) {
    if (row == null) return const EntitlementRecord.free();
    return EntitlementRecord(
      isLifetimePro: row.isLifetimePro == 1,
      rewardedExpiresAtUtcMs: row.rewardedExpiresAtUtcMs,
      updatedAtUtcMs: row.updatedAtUtcMs,
    );
  }
}

final entitlementRepositoryProvider = Provider<EntitlementRepository>(
  (ref) => throw UnimplementedError(
    'Override entitlementRepositoryProvider in bootstrap',
  ),
);
