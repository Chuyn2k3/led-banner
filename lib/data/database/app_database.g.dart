// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $SavedBannersTableTable extends SavedBannersTable
    with TableInfo<$SavedBannersTableTable, SavedBannerRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SavedBannersTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _payloadJsonMeta =
      const VerificationMeta('payloadJson');
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
      'payload_json', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _isPinnedMeta =
      const VerificationMeta('isPinned');
  @override
  late final GeneratedColumn<int> isPinned = GeneratedColumn<int>(
      'is_pinned', aliasedName, false,
      check: () => isPinned.isIn(const [0, 1]),
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _updatedAtUtcMsMeta =
      const VerificationMeta('updatedAtUtcMs');
  @override
  late final GeneratedColumn<int> updatedAtUtcMs = GeneratedColumn<int>(
      'updated_at_utc_ms', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns =>
      [id, title, payloadJson, isPinned, updatedAtUtcMs];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'saved_banners_table';
  @override
  VerificationContext validateIntegrity(Insertable<SavedBannerRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('payload_json')) {
      context.handle(
          _payloadJsonMeta,
          payloadJson.isAcceptableOrUnknown(
              data['payload_json']!, _payloadJsonMeta));
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
    }
    if (data.containsKey('is_pinned')) {
      context.handle(_isPinnedMeta,
          isPinned.isAcceptableOrUnknown(data['is_pinned']!, _isPinnedMeta));
    }
    if (data.containsKey('updated_at_utc_ms')) {
      context.handle(
          _updatedAtUtcMsMeta,
          updatedAtUtcMs.isAcceptableOrUnknown(
              data['updated_at_utc_ms']!, _updatedAtUtcMsMeta));
    } else if (isInserting) {
      context.missing(_updatedAtUtcMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SavedBannerRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SavedBannerRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      payloadJson: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}payload_json'])!,
      isPinned: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}is_pinned'])!,
      updatedAtUtcMs: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}updated_at_utc_ms'])!,
    );
  }

  @override
  $SavedBannersTableTable createAlias(String alias) {
    return $SavedBannersTableTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class SavedBannerRow extends DataClass implements Insertable<SavedBannerRow> {
  final String id;
  final String title;
  final String payloadJson;
  final int isPinned;
  final int updatedAtUtcMs;
  const SavedBannerRow(
      {required this.id,
      required this.title,
      required this.payloadJson,
      required this.isPinned,
      required this.updatedAtUtcMs});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['payload_json'] = Variable<String>(payloadJson);
    map['is_pinned'] = Variable<int>(isPinned);
    map['updated_at_utc_ms'] = Variable<int>(updatedAtUtcMs);
    return map;
  }

  SavedBannersTableCompanion toCompanion(bool nullToAbsent) {
    return SavedBannersTableCompanion(
      id: Value(id),
      title: Value(title),
      payloadJson: Value(payloadJson),
      isPinned: Value(isPinned),
      updatedAtUtcMs: Value(updatedAtUtcMs),
    );
  }

  factory SavedBannerRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SavedBannerRow(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      isPinned: serializer.fromJson<int>(json['isPinned']),
      updatedAtUtcMs: serializer.fromJson<int>(json['updatedAtUtcMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'isPinned': serializer.toJson<int>(isPinned),
      'updatedAtUtcMs': serializer.toJson<int>(updatedAtUtcMs),
    };
  }

  SavedBannerRow copyWith(
          {String? id,
          String? title,
          String? payloadJson,
          int? isPinned,
          int? updatedAtUtcMs}) =>
      SavedBannerRow(
        id: id ?? this.id,
        title: title ?? this.title,
        payloadJson: payloadJson ?? this.payloadJson,
        isPinned: isPinned ?? this.isPinned,
        updatedAtUtcMs: updatedAtUtcMs ?? this.updatedAtUtcMs,
      );
  SavedBannerRow copyWithCompanion(SavedBannersTableCompanion data) {
    return SavedBannerRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      payloadJson:
          data.payloadJson.present ? data.payloadJson.value : this.payloadJson,
      isPinned: data.isPinned.present ? data.isPinned.value : this.isPinned,
      updatedAtUtcMs: data.updatedAtUtcMs.present
          ? data.updatedAtUtcMs.value
          : this.updatedAtUtcMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SavedBannerRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('isPinned: $isPinned, ')
          ..write('updatedAtUtcMs: $updatedAtUtcMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, title, payloadJson, isPinned, updatedAtUtcMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SavedBannerRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.payloadJson == this.payloadJson &&
          other.isPinned == this.isPinned &&
          other.updatedAtUtcMs == this.updatedAtUtcMs);
}

class SavedBannersTableCompanion extends UpdateCompanion<SavedBannerRow> {
  final Value<String> id;
  final Value<String> title;
  final Value<String> payloadJson;
  final Value<int> isPinned;
  final Value<int> updatedAtUtcMs;
  final Value<int> rowid;
  const SavedBannersTableCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.isPinned = const Value.absent(),
    this.updatedAtUtcMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SavedBannersTableCompanion.insert({
    required String id,
    required String title,
    required String payloadJson,
    this.isPinned = const Value.absent(),
    required int updatedAtUtcMs,
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        title = Value(title),
        payloadJson = Value(payloadJson),
        updatedAtUtcMs = Value(updatedAtUtcMs);
  static Insertable<SavedBannerRow> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? payloadJson,
    Expression<int>? isPinned,
    Expression<int>? updatedAtUtcMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (isPinned != null) 'is_pinned': isPinned,
      if (updatedAtUtcMs != null) 'updated_at_utc_ms': updatedAtUtcMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SavedBannersTableCompanion copyWith(
      {Value<String>? id,
      Value<String>? title,
      Value<String>? payloadJson,
      Value<int>? isPinned,
      Value<int>? updatedAtUtcMs,
      Value<int>? rowid}) {
    return SavedBannersTableCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      payloadJson: payloadJson ?? this.payloadJson,
      isPinned: isPinned ?? this.isPinned,
      updatedAtUtcMs: updatedAtUtcMs ?? this.updatedAtUtcMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (isPinned.present) {
      map['is_pinned'] = Variable<int>(isPinned.value);
    }
    if (updatedAtUtcMs.present) {
      map['updated_at_utc_ms'] = Variable<int>(updatedAtUtcMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SavedBannersTableCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('isPinned: $isPinned, ')
          ..write('updatedAtUtcMs: $updatedAtUtcMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $EntitlementCacheTableTable extends EntitlementCacheTable
    with TableInfo<$EntitlementCacheTableTable, EntitlementCacheRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $EntitlementCacheTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _singletonIdMeta =
      const VerificationMeta('singletonId');
  @override
  late final GeneratedColumn<int> singletonId = GeneratedColumn<int>(
      'singleton_id', aliasedName, false,
      check: () => singletonId.equals(1),
      type: DriftSqlType.int,
      requiredDuringInsert: false);
  static const VerificationMeta _isLifetimeProMeta =
      const VerificationMeta('isLifetimePro');
  @override
  late final GeneratedColumn<int> isLifetimePro = GeneratedColumn<int>(
      'is_lifetime_pro', aliasedName, false,
      check: () => isLifetimePro.isIn(const [0, 1]),
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _rewardedExpiresAtUtcMsMeta =
      const VerificationMeta('rewardedExpiresAtUtcMs');
  @override
  late final GeneratedColumn<int> rewardedExpiresAtUtcMs = GeneratedColumn<int>(
      'rewarded_expires_at_utc_ms', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _updatedAtUtcMsMeta =
      const VerificationMeta('updatedAtUtcMs');
  @override
  late final GeneratedColumn<int> updatedAtUtcMs = GeneratedColumn<int>(
      'updated_at_utc_ms', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns =>
      [singletonId, isLifetimePro, rewardedExpiresAtUtcMs, updatedAtUtcMs];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'entitlement_cache_table';
  @override
  VerificationContext validateIntegrity(
      Insertable<EntitlementCacheRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('singleton_id')) {
      context.handle(
          _singletonIdMeta,
          singletonId.isAcceptableOrUnknown(
              data['singleton_id']!, _singletonIdMeta));
    }
    if (data.containsKey('is_lifetime_pro')) {
      context.handle(
          _isLifetimeProMeta,
          isLifetimePro.isAcceptableOrUnknown(
              data['is_lifetime_pro']!, _isLifetimeProMeta));
    }
    if (data.containsKey('rewarded_expires_at_utc_ms')) {
      context.handle(
          _rewardedExpiresAtUtcMsMeta,
          rewardedExpiresAtUtcMs.isAcceptableOrUnknown(
              data['rewarded_expires_at_utc_ms']!,
              _rewardedExpiresAtUtcMsMeta));
    }
    if (data.containsKey('updated_at_utc_ms')) {
      context.handle(
          _updatedAtUtcMsMeta,
          updatedAtUtcMs.isAcceptableOrUnknown(
              data['updated_at_utc_ms']!, _updatedAtUtcMsMeta));
    } else if (isInserting) {
      context.missing(_updatedAtUtcMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {singletonId};
  @override
  EntitlementCacheRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EntitlementCacheRow(
      singletonId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}singleton_id'])!,
      isLifetimePro: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}is_lifetime_pro'])!,
      rewardedExpiresAtUtcMs: attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}rewarded_expires_at_utc_ms'])!,
      updatedAtUtcMs: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}updated_at_utc_ms'])!,
    );
  }

  @override
  $EntitlementCacheTableTable createAlias(String alias) {
    return $EntitlementCacheTableTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class EntitlementCacheRow extends DataClass
    implements Insertable<EntitlementCacheRow> {
  final int singletonId;
  final int isLifetimePro;
  final int rewardedExpiresAtUtcMs;
  final int updatedAtUtcMs;
  const EntitlementCacheRow(
      {required this.singletonId,
      required this.isLifetimePro,
      required this.rewardedExpiresAtUtcMs,
      required this.updatedAtUtcMs});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['singleton_id'] = Variable<int>(singletonId);
    map['is_lifetime_pro'] = Variable<int>(isLifetimePro);
    map['rewarded_expires_at_utc_ms'] = Variable<int>(rewardedExpiresAtUtcMs);
    map['updated_at_utc_ms'] = Variable<int>(updatedAtUtcMs);
    return map;
  }

  EntitlementCacheTableCompanion toCompanion(bool nullToAbsent) {
    return EntitlementCacheTableCompanion(
      singletonId: Value(singletonId),
      isLifetimePro: Value(isLifetimePro),
      rewardedExpiresAtUtcMs: Value(rewardedExpiresAtUtcMs),
      updatedAtUtcMs: Value(updatedAtUtcMs),
    );
  }

  factory EntitlementCacheRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EntitlementCacheRow(
      singletonId: serializer.fromJson<int>(json['singletonId']),
      isLifetimePro: serializer.fromJson<int>(json['isLifetimePro']),
      rewardedExpiresAtUtcMs:
          serializer.fromJson<int>(json['rewardedExpiresAtUtcMs']),
      updatedAtUtcMs: serializer.fromJson<int>(json['updatedAtUtcMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'singletonId': serializer.toJson<int>(singletonId),
      'isLifetimePro': serializer.toJson<int>(isLifetimePro),
      'rewardedExpiresAtUtcMs': serializer.toJson<int>(rewardedExpiresAtUtcMs),
      'updatedAtUtcMs': serializer.toJson<int>(updatedAtUtcMs),
    };
  }

  EntitlementCacheRow copyWith(
          {int? singletonId,
          int? isLifetimePro,
          int? rewardedExpiresAtUtcMs,
          int? updatedAtUtcMs}) =>
      EntitlementCacheRow(
        singletonId: singletonId ?? this.singletonId,
        isLifetimePro: isLifetimePro ?? this.isLifetimePro,
        rewardedExpiresAtUtcMs:
            rewardedExpiresAtUtcMs ?? this.rewardedExpiresAtUtcMs,
        updatedAtUtcMs: updatedAtUtcMs ?? this.updatedAtUtcMs,
      );
  EntitlementCacheRow copyWithCompanion(EntitlementCacheTableCompanion data) {
    return EntitlementCacheRow(
      singletonId:
          data.singletonId.present ? data.singletonId.value : this.singletonId,
      isLifetimePro: data.isLifetimePro.present
          ? data.isLifetimePro.value
          : this.isLifetimePro,
      rewardedExpiresAtUtcMs: data.rewardedExpiresAtUtcMs.present
          ? data.rewardedExpiresAtUtcMs.value
          : this.rewardedExpiresAtUtcMs,
      updatedAtUtcMs: data.updatedAtUtcMs.present
          ? data.updatedAtUtcMs.value
          : this.updatedAtUtcMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EntitlementCacheRow(')
          ..write('singletonId: $singletonId, ')
          ..write('isLifetimePro: $isLifetimePro, ')
          ..write('rewardedExpiresAtUtcMs: $rewardedExpiresAtUtcMs, ')
          ..write('updatedAtUtcMs: $updatedAtUtcMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      singletonId, isLifetimePro, rewardedExpiresAtUtcMs, updatedAtUtcMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EntitlementCacheRow &&
          other.singletonId == this.singletonId &&
          other.isLifetimePro == this.isLifetimePro &&
          other.rewardedExpiresAtUtcMs == this.rewardedExpiresAtUtcMs &&
          other.updatedAtUtcMs == this.updatedAtUtcMs);
}

class EntitlementCacheTableCompanion
    extends UpdateCompanion<EntitlementCacheRow> {
  final Value<int> singletonId;
  final Value<int> isLifetimePro;
  final Value<int> rewardedExpiresAtUtcMs;
  final Value<int> updatedAtUtcMs;
  const EntitlementCacheTableCompanion({
    this.singletonId = const Value.absent(),
    this.isLifetimePro = const Value.absent(),
    this.rewardedExpiresAtUtcMs = const Value.absent(),
    this.updatedAtUtcMs = const Value.absent(),
  });
  EntitlementCacheTableCompanion.insert({
    this.singletonId = const Value.absent(),
    this.isLifetimePro = const Value.absent(),
    this.rewardedExpiresAtUtcMs = const Value.absent(),
    required int updatedAtUtcMs,
  }) : updatedAtUtcMs = Value(updatedAtUtcMs);
  static Insertable<EntitlementCacheRow> custom({
    Expression<int>? singletonId,
    Expression<int>? isLifetimePro,
    Expression<int>? rewardedExpiresAtUtcMs,
    Expression<int>? updatedAtUtcMs,
  }) {
    return RawValuesInsertable({
      if (singletonId != null) 'singleton_id': singletonId,
      if (isLifetimePro != null) 'is_lifetime_pro': isLifetimePro,
      if (rewardedExpiresAtUtcMs != null)
        'rewarded_expires_at_utc_ms': rewardedExpiresAtUtcMs,
      if (updatedAtUtcMs != null) 'updated_at_utc_ms': updatedAtUtcMs,
    });
  }

  EntitlementCacheTableCompanion copyWith(
      {Value<int>? singletonId,
      Value<int>? isLifetimePro,
      Value<int>? rewardedExpiresAtUtcMs,
      Value<int>? updatedAtUtcMs}) {
    return EntitlementCacheTableCompanion(
      singletonId: singletonId ?? this.singletonId,
      isLifetimePro: isLifetimePro ?? this.isLifetimePro,
      rewardedExpiresAtUtcMs:
          rewardedExpiresAtUtcMs ?? this.rewardedExpiresAtUtcMs,
      updatedAtUtcMs: updatedAtUtcMs ?? this.updatedAtUtcMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (singletonId.present) {
      map['singleton_id'] = Variable<int>(singletonId.value);
    }
    if (isLifetimePro.present) {
      map['is_lifetime_pro'] = Variable<int>(isLifetimePro.value);
    }
    if (rewardedExpiresAtUtcMs.present) {
      map['rewarded_expires_at_utc_ms'] =
          Variable<int>(rewardedExpiresAtUtcMs.value);
    }
    if (updatedAtUtcMs.present) {
      map['updated_at_utc_ms'] = Variable<int>(updatedAtUtcMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EntitlementCacheTableCompanion(')
          ..write('singletonId: $singletonId, ')
          ..write('isLifetimePro: $isLifetimePro, ')
          ..write('rewardedExpiresAtUtcMs: $rewardedExpiresAtUtcMs, ')
          ..write('updatedAtUtcMs: $updatedAtUtcMs')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $SavedBannersTableTable savedBannersTable =
      $SavedBannersTableTable(this);
  late final $EntitlementCacheTableTable entitlementCacheTable =
      $EntitlementCacheTableTable(this);
  late final BannerDao bannerDao = BannerDao(this as AppDatabase);
  late final EntitlementDao entitlementDao =
      EntitlementDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities =>
      [savedBannersTable, entitlementCacheTable];
}

typedef $$SavedBannersTableTableCreateCompanionBuilder
    = SavedBannersTableCompanion Function({
  required String id,
  required String title,
  required String payloadJson,
  Value<int> isPinned,
  required int updatedAtUtcMs,
  Value<int> rowid,
});
typedef $$SavedBannersTableTableUpdateCompanionBuilder
    = SavedBannersTableCompanion Function({
  Value<String> id,
  Value<String> title,
  Value<String> payloadJson,
  Value<int> isPinned,
  Value<int> updatedAtUtcMs,
  Value<int> rowid,
});

class $$SavedBannersTableTableFilterComposer
    extends Composer<_$AppDatabase, $SavedBannersTableTable> {
  $$SavedBannersTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get payloadJson => $composableBuilder(
      column: $table.payloadJson, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get isPinned => $composableBuilder(
      column: $table.isPinned, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get updatedAtUtcMs => $composableBuilder(
      column: $table.updatedAtUtcMs,
      builder: (column) => ColumnFilters(column));
}

class $$SavedBannersTableTableOrderingComposer
    extends Composer<_$AppDatabase, $SavedBannersTableTable> {
  $$SavedBannersTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get payloadJson => $composableBuilder(
      column: $table.payloadJson, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get isPinned => $composableBuilder(
      column: $table.isPinned, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get updatedAtUtcMs => $composableBuilder(
      column: $table.updatedAtUtcMs,
      builder: (column) => ColumnOrderings(column));
}

class $$SavedBannersTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $SavedBannersTableTable> {
  $$SavedBannersTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get payloadJson => $composableBuilder(
      column: $table.payloadJson, builder: (column) => column);

  GeneratedColumn<int> get isPinned =>
      $composableBuilder(column: $table.isPinned, builder: (column) => column);

  GeneratedColumn<int> get updatedAtUtcMs => $composableBuilder(
      column: $table.updatedAtUtcMs, builder: (column) => column);
}

class $$SavedBannersTableTableTableManager extends RootTableManager<
    _$AppDatabase,
    $SavedBannersTableTable,
    SavedBannerRow,
    $$SavedBannersTableTableFilterComposer,
    $$SavedBannersTableTableOrderingComposer,
    $$SavedBannersTableTableAnnotationComposer,
    $$SavedBannersTableTableCreateCompanionBuilder,
    $$SavedBannersTableTableUpdateCompanionBuilder,
    (
      SavedBannerRow,
      BaseReferences<_$AppDatabase, $SavedBannersTableTable, SavedBannerRow>
    ),
    SavedBannerRow,
    PrefetchHooks Function()> {
  $$SavedBannersTableTableTableManager(
      _$AppDatabase db, $SavedBannersTableTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SavedBannersTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SavedBannersTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SavedBannersTableTableAnnotationComposer(
                  $db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<String> payloadJson = const Value.absent(),
            Value<int> isPinned = const Value.absent(),
            Value<int> updatedAtUtcMs = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              SavedBannersTableCompanion(
            id: id,
            title: title,
            payloadJson: payloadJson,
            isPinned: isPinned,
            updatedAtUtcMs: updatedAtUtcMs,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String title,
            required String payloadJson,
            Value<int> isPinned = const Value.absent(),
            required int updatedAtUtcMs,
            Value<int> rowid = const Value.absent(),
          }) =>
              SavedBannersTableCompanion.insert(
            id: id,
            title: title,
            payloadJson: payloadJson,
            isPinned: isPinned,
            updatedAtUtcMs: updatedAtUtcMs,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$SavedBannersTableTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $SavedBannersTableTable,
    SavedBannerRow,
    $$SavedBannersTableTableFilterComposer,
    $$SavedBannersTableTableOrderingComposer,
    $$SavedBannersTableTableAnnotationComposer,
    $$SavedBannersTableTableCreateCompanionBuilder,
    $$SavedBannersTableTableUpdateCompanionBuilder,
    (
      SavedBannerRow,
      BaseReferences<_$AppDatabase, $SavedBannersTableTable, SavedBannerRow>
    ),
    SavedBannerRow,
    PrefetchHooks Function()>;
typedef $$EntitlementCacheTableTableCreateCompanionBuilder
    = EntitlementCacheTableCompanion Function({
  Value<int> singletonId,
  Value<int> isLifetimePro,
  Value<int> rewardedExpiresAtUtcMs,
  required int updatedAtUtcMs,
});
typedef $$EntitlementCacheTableTableUpdateCompanionBuilder
    = EntitlementCacheTableCompanion Function({
  Value<int> singletonId,
  Value<int> isLifetimePro,
  Value<int> rewardedExpiresAtUtcMs,
  Value<int> updatedAtUtcMs,
});

class $$EntitlementCacheTableTableFilterComposer
    extends Composer<_$AppDatabase, $EntitlementCacheTableTable> {
  $$EntitlementCacheTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get singletonId => $composableBuilder(
      column: $table.singletonId, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get isLifetimePro => $composableBuilder(
      column: $table.isLifetimePro, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get rewardedExpiresAtUtcMs => $composableBuilder(
      column: $table.rewardedExpiresAtUtcMs,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get updatedAtUtcMs => $composableBuilder(
      column: $table.updatedAtUtcMs,
      builder: (column) => ColumnFilters(column));
}

class $$EntitlementCacheTableTableOrderingComposer
    extends Composer<_$AppDatabase, $EntitlementCacheTableTable> {
  $$EntitlementCacheTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get singletonId => $composableBuilder(
      column: $table.singletonId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get isLifetimePro => $composableBuilder(
      column: $table.isLifetimePro,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get rewardedExpiresAtUtcMs => $composableBuilder(
      column: $table.rewardedExpiresAtUtcMs,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get updatedAtUtcMs => $composableBuilder(
      column: $table.updatedAtUtcMs,
      builder: (column) => ColumnOrderings(column));
}

class $$EntitlementCacheTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $EntitlementCacheTableTable> {
  $$EntitlementCacheTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get singletonId => $composableBuilder(
      column: $table.singletonId, builder: (column) => column);

  GeneratedColumn<int> get isLifetimePro => $composableBuilder(
      column: $table.isLifetimePro, builder: (column) => column);

  GeneratedColumn<int> get rewardedExpiresAtUtcMs => $composableBuilder(
      column: $table.rewardedExpiresAtUtcMs, builder: (column) => column);

  GeneratedColumn<int> get updatedAtUtcMs => $composableBuilder(
      column: $table.updatedAtUtcMs, builder: (column) => column);
}

class $$EntitlementCacheTableTableTableManager extends RootTableManager<
    _$AppDatabase,
    $EntitlementCacheTableTable,
    EntitlementCacheRow,
    $$EntitlementCacheTableTableFilterComposer,
    $$EntitlementCacheTableTableOrderingComposer,
    $$EntitlementCacheTableTableAnnotationComposer,
    $$EntitlementCacheTableTableCreateCompanionBuilder,
    $$EntitlementCacheTableTableUpdateCompanionBuilder,
    (
      EntitlementCacheRow,
      BaseReferences<_$AppDatabase, $EntitlementCacheTableTable,
          EntitlementCacheRow>
    ),
    EntitlementCacheRow,
    PrefetchHooks Function()> {
  $$EntitlementCacheTableTableTableManager(
      _$AppDatabase db, $EntitlementCacheTableTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$EntitlementCacheTableTableFilterComposer(
                  $db: db, $table: table),
          createOrderingComposer: () =>
              $$EntitlementCacheTableTableOrderingComposer(
                  $db: db, $table: table),
          createComputedFieldComposer: () =>
              $$EntitlementCacheTableTableAnnotationComposer(
                  $db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> singletonId = const Value.absent(),
            Value<int> isLifetimePro = const Value.absent(),
            Value<int> rewardedExpiresAtUtcMs = const Value.absent(),
            Value<int> updatedAtUtcMs = const Value.absent(),
          }) =>
              EntitlementCacheTableCompanion(
            singletonId: singletonId,
            isLifetimePro: isLifetimePro,
            rewardedExpiresAtUtcMs: rewardedExpiresAtUtcMs,
            updatedAtUtcMs: updatedAtUtcMs,
          ),
          createCompanionCallback: ({
            Value<int> singletonId = const Value.absent(),
            Value<int> isLifetimePro = const Value.absent(),
            Value<int> rewardedExpiresAtUtcMs = const Value.absent(),
            required int updatedAtUtcMs,
          }) =>
              EntitlementCacheTableCompanion.insert(
            singletonId: singletonId,
            isLifetimePro: isLifetimePro,
            rewardedExpiresAtUtcMs: rewardedExpiresAtUtcMs,
            updatedAtUtcMs: updatedAtUtcMs,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$EntitlementCacheTableTableProcessedTableManager
    = ProcessedTableManager<
        _$AppDatabase,
        $EntitlementCacheTableTable,
        EntitlementCacheRow,
        $$EntitlementCacheTableTableFilterComposer,
        $$EntitlementCacheTableTableOrderingComposer,
        $$EntitlementCacheTableTableAnnotationComposer,
        $$EntitlementCacheTableTableCreateCompanionBuilder,
        $$EntitlementCacheTableTableUpdateCompanionBuilder,
        (
          EntitlementCacheRow,
          BaseReferences<_$AppDatabase, $EntitlementCacheTableTable,
              EntitlementCacheRow>
        ),
        EntitlementCacheRow,
        PrefetchHooks Function()>;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$SavedBannersTableTableTableManager get savedBannersTable =>
      $$SavedBannersTableTableTableManager(_db, _db.savedBannersTable);
  $$EntitlementCacheTableTableTableManager get entitlementCacheTable =>
      $$EntitlementCacheTableTableTableManager(_db, _db.entitlementCacheTable);
}

mixin _$BannerDaoMixin on DatabaseAccessor<AppDatabase> {
  $SavedBannersTableTable get savedBannersTable =>
      attachedDatabase.savedBannersTable;
}
mixin _$EntitlementDaoMixin on DatabaseAccessor<AppDatabase> {
  $EntitlementCacheTableTable get entitlementCacheTable =>
      attachedDatabase.entitlementCacheTable;
}
