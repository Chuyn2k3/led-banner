import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';

@immutable
sealed class PersistFailure extends Failure {
  const PersistFailure(super.code);
}

final class PersistWriteFailed extends PersistFailure {
  const PersistWriteFailed() : super('persist_write_failed');
}

final class PersistDecodeFailed extends PersistFailure {
  const PersistDecodeFailed() : super('persist_decode_failed');
}

final class FreeBannerLimitReached extends PersistFailure {
  const FreeBannerLimitReached() : super('free_banner_limit_reached');
}

enum BannerTemplateKind {
  airportPickup,
  concertCheering,
  carCourtesyHud,
  barCafeOrder,
}

@immutable
final class BuiltInTemplate {
  const BuiltInTemplate({
    required this.id,
    required this.kind,
    required this.config,
  });

  final String id;
  final BannerTemplateKind kind;
  final BannerConfig config;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BuiltInTemplate &&
          other.id == id &&
          other.kind == kind &&
          other.config == config;

  @override
  int get hashCode => Object.hash(id, kind, config);
}

@immutable
final class SavedBanner {
  const SavedBanner({
    required this.id,
    required this.title,
    required this.config,
    required this.isPinned,
    required this.updatedAtUtcMs,
  });

  final String id;
  final String title;
  final BannerConfig config;
  final bool isPinned;
  final int updatedAtUtcMs;

  SavedBanner copyWith({
    String? id,
    String? title,
    BannerConfig? config,
    bool? isPinned,
    int? updatedAtUtcMs,
  }) {
    return SavedBanner(
      id: id ?? this.id,
      title: title ?? this.title,
      config: config ?? this.config,
      isPinned: isPinned ?? this.isPinned,
      updatedAtUtcMs: updatedAtUtcMs ?? this.updatedAtUtcMs,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavedBanner &&
          other.id == id &&
          other.title == title &&
          other.config == config &&
          other.isPinned == isPinned &&
          other.updatedAtUtcMs == updatedAtUtcMs;

  @override
  int get hashCode => Object.hash(id, title, config, isPinned, updatedAtUtcMs);
}

abstract final class BannerPayloadCodec {
  static const int currentSchemaVersion = 1;

  static String encode(BannerConfig config) {
    final safeVelocity = config.customVelocityDpPerSec.isFinite
        ? config.customVelocityDpPerSec
        : 220.0;

    return jsonEncode(<String, Object?>{
      'schemaVersion': currentSchemaVersion,
      'cues': config.cues
          .map(
            (cue) => <String, Object?>{
              'id': cue.id,
              'text': cue.text,
            },
          )
          .toList(growable: false),
      'activeCueIndex': config.activeCueIndex,
      'surfaceType': config.surfaceType.name,
      'dotMaskShape': config.dotMaskShape.name,
      'scrollDirection': config.scrollDirection.name,
      'distancePreset': config.distancePreset.name,
      'customMatrixRows': config.customMatrixRows,
      'customVelocityDpPerSec': safeVelocity,
      'primaryColorArgb': config.primaryColor.value,
      'secondaryColorArgb': config.secondaryColor.value,
      'backgroundColorArgb': config.backgroundColor.value,
      'isMirrored': config.isMirrored,
      'isBeatReactive': config.isBeatReactive,
      'isWristShakeEnabled': config.isWristShakeEnabled,
    });
  }

  static Result<BannerConfig, PersistFailure> decode(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const Err(PersistDecodeFailed());
    }

    if (decoded is! Map<String, Object?>) {
      return const Err(PersistDecodeFailed());
    }

    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int || schemaVersion != currentSchemaVersion) {
      return const Err(PersistDecodeFailed());
    }

    final rawCues = decoded['cues'];
    if (rawCues is! List<Object?> || rawCues.isEmpty) {
      return const Err(PersistDecodeFailed());
    }

    final cues = <CueItem>[];
    for (final rawCue in rawCues) {
      if (rawCue is! Map<String, Object?>) {
        return const Err(PersistDecodeFailed());
      }
      final id = rawCue['id'];
      final text = rawCue['text'];
      if (id is! String || text is! String) {
        return const Err(PersistDecodeFailed());
      }
      cues.add(CueItem(id: id, text: text));
    }

    final activeCueIndex = decoded['activeCueIndex'];
    if (activeCueIndex is! int ||
        activeCueIndex < 0 ||
        activeCueIndex >= cues.length) {
      return const Err(PersistDecodeFailed());
    }

    final surfaceType =
        _parseEnum(LedSurfaceType.values, decoded['surfaceType']);
    final dotMaskShape =
        _parseEnum(DotMaskShape.values, decoded['dotMaskShape']);
    final scrollDirection =
        _parseEnum(ScrollDirection.values, decoded['scrollDirection']);
    final distancePreset =
        _parseEnum(DistancePreset.values, decoded['distancePreset']);
    if (surfaceType == null ||
        dotMaskShape == null ||
        scrollDirection == null ||
        distancePreset == null) {
      return const Err(PersistDecodeFailed());
    }

    final customMatrixRows = decoded['customMatrixRows'];
    if (customMatrixRows is! int) {
      return const Err(PersistDecodeFailed());
    }

    final rawVelocity = decoded['customVelocityDpPerSec'];
    if (rawVelocity is! num) {
      return const Err(PersistDecodeFailed());
    }
    final customVelocityDpPerSec = rawVelocity.toDouble();
    if (!customVelocityDpPerSec.isFinite) {
      return const Err(PersistDecodeFailed());
    }

    final primaryColorArgb = decoded['primaryColorArgb'];
    final secondaryColorArgb = decoded['secondaryColorArgb'];
    final backgroundColorArgb = decoded['backgroundColorArgb'];
    if (primaryColorArgb is! int ||
        secondaryColorArgb is! int ||
        backgroundColorArgb is! int) {
      return const Err(PersistDecodeFailed());
    }

    final isMirrored = decoded['isMirrored'];
    final isBeatReactive = decoded['isBeatReactive'];
    final isWristShakeEnabled = decoded['isWristShakeEnabled'];
    if (isMirrored is! bool ||
        isBeatReactive is! bool ||
        isWristShakeEnabled is! bool) {
      return const Err(PersistDecodeFailed());
    }

    return Ok(
      BannerConfig(
        cues: List<CueItem>.unmodifiable(cues),
        activeCueIndex: activeCueIndex,
        surfaceType: surfaceType,
        dotMaskShape: dotMaskShape,
        scrollDirection: scrollDirection,
        distancePreset: distancePreset,
        customMatrixRows: customMatrixRows,
        customVelocityDpPerSec: customVelocityDpPerSec,
        primaryColor: Color(primaryColorArgb),
        secondaryColor: Color(secondaryColorArgb),
        backgroundColor: Color(backgroundColorArgb),
        isMirrored: isMirrored,
        isBeatReactive: isBeatReactive,
        isWristShakeEnabled: isWristShakeEnabled,
      ),
    );
  }

  static T? _parseEnum<T extends Enum>(List<T> values, Object? raw) {
    if (raw is! String) return null;
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}
