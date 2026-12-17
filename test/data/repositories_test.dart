import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/data/database/app_database.dart';
import 'package:led_banner_studio/data/models/entitlement_record.dart';
import 'package:led_banner_studio/data/models/saved_banner.dart';
import 'package:led_banner_studio/data/repositories/entitlement_repository.dart';
import 'package:led_banner_studio/data/repositories/preset_repository.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';
import 'package:uuid/uuid.dart';

void main() {
  late AppDatabase db;
  late DateTime nowUtc;
  late Clock clock;
  late PresetRepository presetRepo;
  late EntitlementRepository entitlementRepo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    nowUtc = DateTime.utc(2026, 6, 15, 12);
    clock = Clock(() => nowUtc);
    presetRepo = PresetRepository(db, clock, uuid: const Uuid());
    entitlementRepo = EntitlementRepository(db, clock);
  });

  tearDown(() async {
    await db.close();
  });

  group('BannerPayloadCodec', () {
    test('round-trips a full BannerConfig with multiple cues and flags', () {
      const config = BannerConfig(
        cues: [
          CueItem(id: 'c1', text: 'FIRST CUE'),
          CueItem(id: 'c2', text: 'SECOND CUE'),
        ],
        activeCueIndex: 1,
        surfaceType: LedSurfaceType.dotMask,
        dotMaskShape: DotMaskShape.star,
        scrollDirection: ScrollDirection.up,
        distancePreset: DistancePreset.custom,
        customMatrixRows: 28,
        customVelocityDpPerSec: 185.5,
        primaryColor: Color(0xFF00FF9D),
        secondaryColor: Color(0xFFFF2BD6),
        backgroundColor: Color(0xFF121214),
        isMirrored: true,
        isBeatReactive: true,
        isWristShakeEnabled: false,
      );

      final encoded = BannerPayloadCodec.encode(config);
      final decoded = BannerPayloadCodec.decode(encoded);

      expect(decoded, isA<Ok<BannerConfig, PersistFailure>>());
      final value = (decoded as Ok<BannerConfig, PersistFailure>).value;
      expect(value, config);
    });

    test('guards non-finite customVelocityDpPerSec during encode', () {
      final config = BannerConfig.initial().copyWith(
        distancePreset: DistancePreset.custom,
        customVelocityDpPerSec: double.nan,
      );

      final encoded = BannerPayloadCodec.encode(config);
      final decoded = BannerPayloadCodec.decode(encoded);

      expect(decoded, isA<Ok<BannerConfig, PersistFailure>>());
      final value = (decoded as Ok<BannerConfig, PersistFailure>).value;
      expect(value.customVelocityDpPerSec.isFinite, isTrue);
    });

    test('rejects unsupported schemaVersion and malformed JSON', () {
      final validMap = jsonDecode(
        BannerPayloadCodec.encode(BannerConfig.initial()),
      ) as Map<String, Object?>;

      final wrongSchema = jsonEncode({
        ...validMap,
        'schemaVersion': 2,
      });
      expect(
        BannerPayloadCodec.decode(wrongSchema),
        const Err<BannerConfig, PersistFailure>(PersistDecodeFailed()),
      );

      expect(
        BannerPayloadCodec.decode('not json {'),
        const Err<BannerConfig, PersistFailure>(PersistDecodeFailed()),
      );

      expect(
        BannerPayloadCodec.decode('[]'),
        const Err<BannerConfig, PersistFailure>(PersistDecodeFailed()),
      );

      final emptyCues = jsonEncode({
        ...validMap,
        'cues': <Object?>[],
      });
      expect(
        BannerPayloadCodec.decode(emptyCues),
        const Err<BannerConfig, PersistFailure>(PersistDecodeFailed()),
      );

      final badEnum = jsonEncode({
        ...validMap,
        'surfaceType': 'hologram',
      });
      expect(
        BannerPayloadCodec.decode(badEnum),
        const Err<BannerConfig, PersistFailure>(PersistDecodeFailed()),
      );

      final badDotShape = jsonEncode({
        ...validMap,
        'dotMaskShape': 'hexagon',
      });
      expect(
        BannerPayloadCodec.decode(badDotShape),
        const Err<BannerConfig, PersistFailure>(PersistDecodeFailed()),
      );
    });
  });

  group('PresetRepository', () {
    test('builtInTemplates exposes 4 valid zero-emoji templates', () {
      final templates = PresetRepository.builtInTemplates;
      expect(templates, hasLength(4));

      final byKind = {for (final t in templates) t.kind: t};
      expect(byKind.keys, containsAll(BannerTemplateKind.values));

      final airport = byKind[BannerTemplateKind.airportPickup]!;
      expect(airport.config.activeText, 'WELCOME DAVID');
      expect(airport.config.surfaceType, LedSurfaceType.splitFlap);
      expect(airport.config.distancePreset, DistancePreset.medium15m);
      expect(airport.config.primaryColor, StudioTokens.ledSwatches[3]);
      expect(airport.config.backgroundColor, StudioTokens.canvasPureBlack);

      final concert = byKind[BannerTemplateKind.concertCheering]!;
      expect(concert.config.activeText, 'ENCORE WE LOVE YOU');
      expect(concert.config.surfaceType, LedSurfaceType.dotMask);
      expect(concert.config.dotMaskShape, DotMaskShape.heart);
      expect(concert.config.distancePreset, DistancePreset.far40m);
      expect(concert.config.primaryColor, StudioTokens.ledSwatches[5]);
      expect(concert.config.backgroundColor, StudioTokens.canvasPureBlack);
      expect(concert.config.isBeatReactive, isTrue);

      final carHud = byKind[BannerTemplateKind.carCourtesyHud]!;
      expect(carHud.config.activeText, 'THANK YOU');
      expect(carHud.config.surfaceType, LedSurfaceType.rgbMatrix);
      expect(carHud.config.distancePreset, DistancePreset.near3m);
      expect(carHud.config.primaryColor, StudioTokens.ledSwatches[1]);
      expect(carHud.config.backgroundColor, StudioTokens.canvasPureBlack);
      expect(carHud.config.isMirrored, isTrue);

      final barOrder = byKind[BannerTemplateKind.barCafeOrder]!;
      expect(barOrder.config.activeText, 'TWO ESPRESSOS PLEASE');
      expect(barOrder.config.surfaceType, LedSurfaceType.neonTube);
      expect(barOrder.config.distancePreset, DistancePreset.near3m);
      expect(barOrder.config.primaryColor, StudioTokens.ledSwatches[2]);
      expect(barOrder.config.backgroundColor, StudioTokens.canvasPureBlack);

      final asciiOnly = RegExp(r'^[\x20-\x7E]+$');
      for (final template in templates) {
        expect(asciiOnly.hasMatch(template.config.activeText), isTrue);
      }
    });

    test(
        'enforces 5-banner free limit, allows Pro, and preserves pin on update',
        () async {
      final savedIds = <String>[];
      for (var i = 0; i < PresetRepository.freeMaxSavedBanners; i++) {
        nowUtc = nowUtc.add(const Duration(seconds: 10));
        final res = await presetRepo.saveBanner(
          title: 'Banner $i',
          config: BannerConfig.initial().copyWith(
            cues: [CueItem(id: 'cue-$i', text: 'TEXT $i')],
          ),
          isPro: false,
        );
        expect(res, isA<Ok<SavedBanner, PersistFailure>>());
        savedIds.add((res as Ok<SavedBanner, PersistFailure>).value.id);
      }

      // 6th banner fails when isPro == false
      final rejected = await presetRepo.saveBanner(
        title: 'Banner 6',
        config: BannerConfig.initial(),
        isPro: false,
      );
      expect(
        rejected,
        const Err<SavedBanner, PersistFailure>(FreeBannerLimitReached()),
      );

      // Pin banner 0, then update it at limit -> succeeds and preserves pin state
      final pinRes =
          await presetRepo.togglePin(id: savedIds[0], isPinned: true);
      expect(pinRes, isA<Ok<void, PersistFailure>>());

      nowUtc = nowUtc.add(const Duration(seconds: 10));
      final updatedExisting = await presetRepo.saveBanner(
        title: '   ',
        config: BannerConfig.initial().copyWith(
          cues: const [CueItem(id: 'cue-0', text: 'UPDATED ZERO')],
        ),
        isPro: false,
        existingId: savedIds[0],
      );
      expect(updatedExisting, isA<Ok<SavedBanner, PersistFailure>>());
      final updatedValue =
          (updatedExisting as Ok<SavedBanner, PersistFailure>).value;
      expect(updatedValue.id, savedIds[0]);
      expect(updatedValue.title, 'UPDATED ZERO');
      expect(updatedValue.isPinned, isTrue);

      // 6th banner succeeds when isPro == true
      nowUtc = nowUtc.add(const Duration(seconds: 10));
      final proRes = await presetRepo.saveBanner(
        title: 'Pro Banner 6',
        config: BannerConfig.initial(),
        isPro: true,
      );
      expect(proRes, isA<Ok<SavedBanner, PersistFailure>>());

      final all = await presetRepo.watchAll().first;
      expect(all, hasLength(6));
      expect(all.first.id, savedIds[0]);
      expect(all.first.isPinned, isTrue);
    });

    test('togglePin reorders watchAll() and deleteBanner removes banner',
        () async {
      final emissions = <List<SavedBanner>>[];
      final sub = presetRepo.watchAll().listen(emissions.add);
      addTearDown(sub.cancel);

      final first = (await presetRepo.saveBanner(
        title: 'First',
        config: BannerConfig.initial(),
        isPro: true,
      ) as Ok<SavedBanner, PersistFailure>)
          .value;

      nowUtc = nowUtc.add(const Duration(seconds: 5));
      final second = (await presetRepo.saveBanner(
        title: 'Second',
        config: BannerConfig.initial(),
        isPro: true,
      ) as Ok<SavedBanner, PersistFailure>)
          .value;

      await pumpEventQueue();
      expect(emissions.last.map((b) => b.id).toList(), [second.id, first.id]);

      nowUtc = nowUtc.add(const Duration(seconds: 5));
      await presetRepo.togglePin(id: first.id, isPinned: true);
      await pumpEventQueue();
      expect(emissions.last.map((b) => b.id).toList(), [first.id, second.id]);

      final delRes = await presetRepo.deleteBanner(first.id);
      expect(delRes, isA<Ok<void, PersistFailure>>());
      await pumpEventQueue();
      expect(emissions.last.map((b) => b.id).toList(), [second.id]);
    });

    test('watchAll skips corrupt payload rows without crashing', () async {
      await db.bannerDao.upsertBanner(
        id: 'corrupt-1',
        title: 'Corrupt',
        payloadJson: '{"schemaVersion":999}',
        updatedAtUtcMs: 100,
      );
      await presetRepo.saveBanner(
        title: 'Valid',
        config: BannerConfig.initial(),
        isPro: false,
      );

      final items = await presetRepo.watchAll().first;
      expect(items, hasLength(1));
      expect(items.single.title, 'Valid');
    });
  });

  group('EntitlementRepository', () {
    test('defaults to free() and handles rewarded + lifetime transitions',
        () async {
      final emissions = <EntitlementRecord>[];
      final sub = entitlementRepo.watchEntitlement().listen(emissions.add);
      addTearDown(sub.cancel);

      expect(
        await entitlementRepo.readEntitlement(),
        const EntitlementRecord.free(),
      );
      await pumpEventQueue();
      expect(emissions.last, const EntitlementRecord.free());

      final nowMs = nowUtc.millisecondsSinceEpoch;
      final expiryMs = nowMs + const Duration(hours: 24).inMilliseconds;

      final grantRes = await entitlementRepo.grantRewardedPro(expiryMs);
      expect(grantRes, isA<Ok<EntitlementRecord, PersistFailure>>());
      final granted = (grantRes as Ok<EntitlementRecord, PersistFailure>).value;
      expect(granted.isLifetimePro, isFalse);
      expect(granted.rewardedExpiresAtUtcMs, expiryMs);
      expect(granted.isProAt(expiryMs - 1), isTrue);
      expect(granted.isProAt(expiryMs), isFalse);
      expect(granted.isProAt(expiryMs + 1), isFalse);

      nowUtc = nowUtc.add(const Duration(minutes: 5));
      final lifetimeRes = await entitlementRepo.setLifetimePro(true);
      expect(lifetimeRes, isA<Ok<EntitlementRecord, PersistFailure>>());
      final lifetime =
          (lifetimeRes as Ok<EntitlementRecord, PersistFailure>).value;
      expect(lifetime.isLifetimePro, isTrue);
      expect(lifetime.rewardedExpiresAtUtcMs, expiryMs);
      expect(lifetime.isProAt(expiryMs + 100000), isTrue);

      await pumpEventQueue();
      expect(emissions.last, lifetime);
      expect(await entitlementRepo.readEntitlement(), lifetime);
    });
  });
}
