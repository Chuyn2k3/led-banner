import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

enum LedSurfaceType { rgbMatrix, splitFlap, neonTube, dotMask }

enum DotMaskShape { diamond, star, heart }

enum ScrollDirection { left, right, up, down, staticCenter }

enum DistancePreset { near3m, medium15m, far40m, custom }

@immutable
final class CueItem {
  const CueItem({
    required this.id,
    required this.text,
  });

  final String id;
  final String text;

  CueItem copyWith({String? id, String? text}) {
    return CueItem(
      id: id ?? this.id,
      text: text ?? this.text,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CueItem && other.id == id && other.text == text;

  @override
  int get hashCode => Object.hash(id, text);
}

@immutable
final class BannerConfig {
  const BannerConfig({
    required this.cues,
    required this.activeCueIndex,
    required this.surfaceType,
    required this.dotMaskShape,
    required this.scrollDirection,
    required this.distancePreset,
    required this.customMatrixRows,
    required this.customVelocityDpPerSec,
    required this.primaryColor,
    required this.secondaryColor,
    required this.backgroundColor,
    required this.isMirrored,
    required this.isBeatReactive,
    required this.isWristShakeEnabled,
  });

  factory BannerConfig.initial() {
    return const BannerConfig(
      cues: [CueItem(id: 'cue-1', text: 'WELCOME')],
      activeCueIndex: 0,
      surfaceType: LedSurfaceType.rgbMatrix,
      dotMaskShape: DotMaskShape.diamond,
      scrollDirection: ScrollDirection.left,
      distancePreset: DistancePreset.medium15m,
      customMatrixRows: 20,
      customVelocityDpPerSec: 220,
      primaryColor: Color(0xFFFFFFFF),
      secondaryColor: Color(0xFF00F0FF),
      backgroundColor: Color(0xFF000000),
      isMirrored: false,
      isBeatReactive: false,
      isWristShakeEnabled: true,
    );
  }

  final List<CueItem> cues;
  final int activeCueIndex;
  final LedSurfaceType surfaceType;
  final DotMaskShape dotMaskShape;
  final ScrollDirection scrollDirection;
  final DistancePreset distancePreset;
  final int customMatrixRows;
  final double customVelocityDpPerSec;
  final Color primaryColor;
  final Color secondaryColor;
  final Color backgroundColor;
  final bool isMirrored;
  final bool isBeatReactive;
  final bool isWristShakeEnabled;

  String get activeText {
    if (cues.isEmpty) return '';
    final clamped = activeCueIndex.clamp(0, cues.length - 1);
    return cues[clamped].text;
  }

  BannerConfig copyWith({
    List<CueItem>? cues,
    int? activeCueIndex,
    LedSurfaceType? surfaceType,
    DotMaskShape? dotMaskShape,
    ScrollDirection? scrollDirection,
    DistancePreset? distancePreset,
    int? customMatrixRows,
    double? customVelocityDpPerSec,
    Color? primaryColor,
    Color? secondaryColor,
    Color? backgroundColor,
    bool? isMirrored,
    bool? isBeatReactive,
    bool? isWristShakeEnabled,
  }) {
    return BannerConfig(
      cues: cues != null ? List<CueItem>.unmodifiable(cues) : this.cues,
      activeCueIndex: activeCueIndex ?? this.activeCueIndex,
      surfaceType: surfaceType ?? this.surfaceType,
      dotMaskShape: dotMaskShape ?? this.dotMaskShape,
      scrollDirection: scrollDirection ?? this.scrollDirection,
      distancePreset: distancePreset ?? this.distancePreset,
      customMatrixRows: customMatrixRows ?? this.customMatrixRows,
      customVelocityDpPerSec:
          customVelocityDpPerSec ?? this.customVelocityDpPerSec,
      primaryColor: primaryColor ?? this.primaryColor,
      secondaryColor: secondaryColor ?? this.secondaryColor,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      isMirrored: isMirrored ?? this.isMirrored,
      isBeatReactive: isBeatReactive ?? this.isBeatReactive,
      isWristShakeEnabled: isWristShakeEnabled ?? this.isWristShakeEnabled,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BannerConfig &&
          listEquals(other.cues, cues) &&
          other.activeCueIndex == activeCueIndex &&
          other.surfaceType == surfaceType &&
          other.dotMaskShape == dotMaskShape &&
          other.scrollDirection == scrollDirection &&
          other.distancePreset == distancePreset &&
          other.customMatrixRows == customMatrixRows &&
          other.customVelocityDpPerSec == customVelocityDpPerSec &&
          other.primaryColor == primaryColor &&
          other.secondaryColor == secondaryColor &&
          other.backgroundColor == backgroundColor &&
          other.isMirrored == isMirrored &&
          other.isBeatReactive == isBeatReactive &&
          other.isWristShakeEnabled == isWristShakeEnabled;

  @override
  int get hashCode => Object.hash(
        Object.hashAll(cues),
        activeCueIndex,
        surfaceType,
        dotMaskShape,
        scrollDirection,
        distancePreset,
        customMatrixRows,
        customVelocityDpPerSec,
        primaryColor,
        secondaryColor,
        backgroundColor,
        isMirrored,
        isBeatReactive,
        isWristShakeEnabled,
      );
}
