import 'package:drift/drift.dart';

part 'app_database.g.dart';

/// Persisted banner presets created or saved by the user.
@DataClassName('SavedBannerRow')
class SavedBannersTable extends Table {
  TextColumn get id => text()();

  TextColumn get title => text()();

  TextColumn get payloadJson => text()();

  IntColumn get isPinned => integer()
      .withDefault(const Constant(0))
      // ignore: recursive_getters, Drift parses this AST at build time for SQL CHECK.
      .check(isPinned.isIn(const [0, 1]))();

  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  bool get isStrict => true;
}

/// Local cache of lifetime Pro and 24h rewarded pass entitlements.
@DataClassName('EntitlementCacheRow')
class EntitlementCacheTable extends Table {
  // ignore: recursive_getters, Drift parses this AST at build time for SQL CHECK.
  IntColumn get singletonId => integer().check(singletonId.equals(1))();

  IntColumn get isLifetimePro => integer()
      .withDefault(const Constant(0))
      // ignore: recursive_getters, Drift parses this AST at build time for SQL CHECK.
      .check(isLifetimePro.isIn(const [0, 1]))();

  IntColumn get rewardedExpiresAtUtcMs =>
      integer().withDefault(const Constant(0))();

  IntColumn get updatedAtUtcMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {singletonId};

  @override
  bool get isStrict => true;
}

@DriftDatabase(
  tables: [SavedBannersTable, EntitlementCacheTable],
  daos: [BannerDao, EntitlementDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e, {this.enableWal = false});

  final bool enableWal;

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          await customStatement('PRAGMA busy_timeout = 5000');
          await customStatement('PRAGMA cache_size = -1000;');
          if (enableWal) {
            await customStatement('PRAGMA journal_mode = WAL');
            await customStatement('PRAGMA synchronous = FULL');
          }
        },
      );
}

@DriftAccessor(tables: [SavedBannersTable])
class BannerDao extends DatabaseAccessor<AppDatabase> with _$BannerDaoMixin {
  BannerDao(super.attachedDatabase);

  Stream<List<SavedBannerRow>> watchAllOrdered() {
    return (select(savedBannersTable)
          ..orderBy([
            (t) => OrderingTerm.desc(t.isPinned),
            (t) => OrderingTerm.desc(t.updatedAtUtcMs),
          ]))
        .watch();
  }

  Future<void> upsertBanner({
    required String id,
    required String title,
    required String payloadJson,
    required int updatedAtUtcMs,
    int? isPinned,
  }) {
    return into(savedBannersTable).insert(
      SavedBannersTableCompanion.insert(
        id: id,
        title: title,
        payloadJson: payloadJson,
        isPinned: Value(isPinned ?? 0),
        updatedAtUtcMs: updatedAtUtcMs,
      ),
      onConflict: DoUpdate(
        (old) => SavedBannersTableCompanion(
          title: Value(title),
          payloadJson: Value(payloadJson),
          updatedAtUtcMs: Value(updatedAtUtcMs),
          isPinned: isPinned == null ? const Value.absent() : Value(isPinned),
        ),
      ),
    );
  }

  Future<int> setPinned(String id, int isPinned, int updatedAtUtcMs) {
    return (update(savedBannersTable)..where((t) => t.id.equals(id))).write(
      SavedBannersTableCompanion(
        isPinned: Value(isPinned),
        updatedAtUtcMs: Value(updatedAtUtcMs),
      ),
    );
  }

  Future<int> deleteById(String id) {
    return (delete(savedBannersTable)..where((t) => t.id.equals(id))).go();
  }

  Future<int> countAll() async {
    final countExpr = savedBannersTable.id.count();
    final query = selectOnly(savedBannersTable)..addColumns([countExpr]);
    final row = await query.getSingle();
    return row.read(countExpr) ?? 0;
  }
}

@DriftAccessor(tables: [EntitlementCacheTable])
class EntitlementDao extends DatabaseAccessor<AppDatabase>
    with _$EntitlementDaoMixin {
  EntitlementDao(super.attachedDatabase);

  Stream<EntitlementCacheRow?> watchSingleton() {
    return (select(entitlementCacheTable)
          ..where((t) => t.singletonId.equals(1)))
        .watchSingleOrNull();
  }

  Future<EntitlementCacheRow?> readSingleton() {
    return (select(entitlementCacheTable)
          ..where((t) => t.singletonId.equals(1)))
        .getSingleOrNull();
  }

  Future<void> upsertSingleton({
    required int isLifetimePro,
    required int rewardedExpiresAtUtcMs,
    required int updatedAtUtcMs,
  }) {
    return into(entitlementCacheTable).insertOnConflictUpdate(
      EntitlementCacheTableCompanion.insert(
        singletonId: const Value(1),
        isLifetimePro: Value(isLifetimePro),
        rewardedExpiresAtUtcMs: Value(rewardedExpiresAtUtcMs),
        updatedAtUtcMs: updatedAtUtcMs,
      ),
    );
  }
}
