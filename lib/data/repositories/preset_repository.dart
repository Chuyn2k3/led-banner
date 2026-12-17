import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart' show SqliteException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/data/database/app_database.dart';
import 'package:led_banner_studio/data/models/saved_banner.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class PresetRepository {
  PresetRepository(this._db, this._clock);

  static final math.Random _secureRandom = math.Random.secure();

  static const int freeMaxSavedBanners = 5;

  static final List<BuiltInTemplate> _builtInTemplates =
      List<BuiltInTemplate>.unmodifiable([
    BuiltInTemplate(
      id: 'builtin_airport_pickup',
      kind: BannerTemplateKind.airportPickup,
      config: BannerConfig(
        cues: const [CueItem(id: 'cue-1', text: 'WELCOME DAVID')],
        activeCueIndex: 0,
        surfaceType: LedSurfaceType.splitFlap,
        dotMaskShape: DotMaskShape.diamond,
        scrollDirection: ScrollDirection.left,
        distancePreset: DistancePreset.medium15m,
        customMatrixRows: 20,
        customVelocityDpPerSec: 220,
        primaryColor: StudioTokens.ledSwatches[3],
        secondaryColor: StudioTokens.ledSwatches[2],
        backgroundColor: StudioTokens.canvasPureBlack,
        isMirrored: false,
        isBeatReactive: false,
        isWristShakeEnabled: true,
      ),
    ),
    BuiltInTemplate(
      id: 'builtin_concert_cheering',
      kind: BannerTemplateKind.concertCheering,
      config: BannerConfig(
        cues: const [CueItem(id: 'cue-1', text: 'ENCORE WE LOVE YOU')],
        activeCueIndex: 0,
        surfaceType: LedSurfaceType.dotMask,
        dotMaskShape: DotMaskShape.heart,
        scrollDirection: ScrollDirection.left,
        distancePreset: DistancePreset.far40m,
        customMatrixRows: 20,
        customVelocityDpPerSec: 220,
        primaryColor: StudioTokens.ledSwatches[5],
        secondaryColor: StudioTokens.ledSwatches[2],
        backgroundColor: StudioTokens.canvasPureBlack,
        isMirrored: false,
        isBeatReactive: true,
        isWristShakeEnabled: true,
      ),
    ),
    BuiltInTemplate(
      id: 'builtin_car_courtesy_hud',
      kind: BannerTemplateKind.carCourtesyHud,
      config: BannerConfig(
        cues: const [CueItem(id: 'cue-1', text: 'THANK YOU')],
        activeCueIndex: 0,
        surfaceType: LedSurfaceType.rgbMatrix,
        dotMaskShape: DotMaskShape.diamond,
        scrollDirection: ScrollDirection.left,
        distancePreset: DistancePreset.near3m,
        customMatrixRows: 20,
        customVelocityDpPerSec: 220,
        primaryColor: StudioTokens.ledSwatches[1],
        secondaryColor: StudioTokens.ledSwatches[2],
        backgroundColor: StudioTokens.canvasPureBlack,
        isMirrored: true,
        isBeatReactive: false,
        isWristShakeEnabled: true,
      ),
    ),
    BuiltInTemplate(
      id: 'builtin_bar_cafe_order',
      kind: BannerTemplateKind.barCafeOrder,
      config: BannerConfig(
        cues: const [CueItem(id: 'cue-1', text: 'TWO ESPRESSOS PLEASE')],
        activeCueIndex: 0,
        surfaceType: LedSurfaceType.neonTube,
        dotMaskShape: DotMaskShape.diamond,
        scrollDirection: ScrollDirection.left,
        distancePreset: DistancePreset.near3m,
        customMatrixRows: 20,
        customVelocityDpPerSec: 220,
        primaryColor: StudioTokens.ledSwatches[2],
        secondaryColor: StudioTokens.ledSwatches[0],
        backgroundColor: StudioTokens.canvasPureBlack,
        isMirrored: false,
        isBeatReactive: false,
        isWristShakeEnabled: true,
      ),
    ),
  ]);

  static List<BuiltInTemplate> get builtInTemplates => _builtInTemplates;

  final AppDatabase _db;
  final Clock _clock;

  static String _generateUuidV4() {
    final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = StringBuffer();
    for (var i = 0; i < 16; i++) {
      if (i == 4 || i == 6 || i == 8 || i == 10) {
        hex.write('-');
      }
      hex.write(bytes[i].toRadixString(16).padLeft(2, '0'));
    }
    return hex.toString();
  }

  Stream<List<SavedBanner>> watchAll() {
    return _db.bannerDao.watchAllOrdered().map((rows) {
      final banners = <SavedBanner>[];
      for (final row in rows) {
        final decoded = BannerPayloadCodec.decode(row.payloadJson);
        if (decoded case Ok(:final value)) {
          banners.add(
            SavedBanner(
              id: row.id,
              title: row.title,
              config: value,
              isPinned: row.isPinned == 1,
              updatedAtUtcMs: row.updatedAtUtcMs,
            ),
          );
        }
      }
      return List<SavedBanner>.unmodifiable(banners);
    });
  }

  Future<Result<SavedBanner, PersistFailure>> saveBanner({
    required String title,
    required BannerConfig config,
    required bool isPro,
    String? existingId,
  }) async {
    try {
      return await _db.transaction(() async {
        if (existingId == null && !isPro) {
          final currentCount = await _db.bannerDao.countAll();
          if (currentCount >= freeMaxSavedBanners) {
            return const Err(FreeBannerLimitReached());
          }
        }

        var isPinned = false;
        if (existingId != null) {
          final existingRow = await (_db.select(_db.savedBannersTable)
                ..where((t) => t.id.equals(existingId)))
              .getSingleOrNull();
          isPinned = existingRow?.isPinned == 1;
        }

        final id = existingId ?? _generateUuidV4();
        final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
        final trimmedTitle = title.trim();
        final cleanTitle =
            trimmedTitle.isEmpty ? config.activeText : trimmedTitle;

        await _db.bannerDao.upsertBanner(
          id: id,
          title: cleanTitle,
          payloadJson: BannerPayloadCodec.encode(config),
          updatedAtUtcMs: nowMs,
        );

        return Ok(
          SavedBanner(
            id: id,
            title: cleanTitle,
            config: config,
            isPinned: isPinned,
            updatedAtUtcMs: nowMs,
          ),
        );
      });
    } on SqliteException {
      return const Err(PersistWriteFailed());
    } on DriftWrappedException {
      return const Err(PersistWriteFailed());
    }
  }

  Future<Result<void, PersistFailure>> togglePin({
    required String id,
    required bool isPinned,
  }) async {
    try {
      await _db.transaction(() async {
        final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
        await _db.bannerDao.setPinned(id, isPinned ? 1 : 0, nowMs);
      });
      return const Ok(null);
    } on SqliteException {
      return const Err(PersistWriteFailed());
    } on DriftWrappedException {
      return const Err(PersistWriteFailed());
    }
  }

  Future<Result<void, PersistFailure>> deleteBanner(String id) async {
    try {
      await _db.transaction(() async {
        await _db.bannerDao.deleteById(id);
      });
      return const Ok(null);
    } on SqliteException {
      return const Err(PersistWriteFailed());
    } on DriftWrappedException {
      return const Err(PersistWriteFailed());
    }
  }
}

final presetRepositoryProvider = Provider<PresetRepository>(
  (ref) => throw UnimplementedError(
    'Override presetRepositoryProvider in bootstrap',
  ),
);
