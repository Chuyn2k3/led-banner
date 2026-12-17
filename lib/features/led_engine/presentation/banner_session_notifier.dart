import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';

class BannerSessionNotifier extends Notifier<BannerConfig> {
  static const int maxCueTextLength = 256;

  int _nextIdCounter = 2;

  @override
  BannerConfig build() => BannerConfig.initial();

  static String _clampCueText(String text) {
    if (text.length <= maxCueTextLength) return text;
    var end = maxCueTextLength;
    final codeUnit = text.codeUnitAt(end - 1);
    if (codeUnit >= 0xD800 && codeUnit <= 0xDBFF) {
      end -= 1;
    }
    return text.substring(0, end);
  }

  void updateActiveCueText(String text) {
    if (state.cues.isEmpty) return;
    final clamped = _clampCueText(text);
    final index = state.activeCueIndex.clamp(0, state.cues.length - 1);
    final updated = List<CueItem>.of(state.cues);
    updated[index] = updated[index].copyWith(text: clamped);
    state = state.copyWith(cues: List<CueItem>.unmodifiable(updated));
  }

  void addCue([String text = 'NEW CUE']) {
    if (state.cues.length >= 20) return;
    final id = 'cue-${_nextIdCounter++}';
    final updated = List<CueItem>.unmodifiable([
      ...state.cues,
      CueItem(id: id, text: _clampCueText(text)),
    ]);
    state = state.copyWith(
      cues: updated,
      activeCueIndex: updated.length - 1,
    );
  }

  void selectCue(int index) {
    if (index < 0 || index >= state.cues.length) return;
    state = state.copyWith(activeCueIndex: index);
  }

  void removeCueAt(int index) {
    if (state.cues.length <= 1 || index < 0 || index >= state.cues.length) {
      return;
    }
    final updated = List<CueItem>.of(state.cues)..removeAt(index);
    final nextActive = state.activeCueIndex.clamp(0, updated.length - 1);
    state = state.copyWith(
      cues: List<CueItem>.unmodifiable(updated),
      activeCueIndex: nextActive,
    );
  }

  void nextCue() {
    if (state.cues.length <= 1) return;
    final next = (state.activeCueIndex + 1) % state.cues.length;
    state = state.copyWith(activeCueIndex: next);
  }

  void previousCue() {
    if (state.cues.length <= 1) return;
    final prev =
        (state.activeCueIndex - 1 + state.cues.length) % state.cues.length;
    state = state.copyWith(activeCueIndex: prev);
  }

  void cycleDistancePreset() {
    final next = switch (state.distancePreset) {
      DistancePreset.near3m => DistancePreset.medium15m,
      DistancePreset.medium15m => DistancePreset.far40m,
      DistancePreset.far40m => DistancePreset.near3m,
      DistancePreset.custom => DistancePreset.medium15m,
    };
    state = state.copyWith(distancePreset: next);
  }

  void toggleMirror() {
    state = state.copyWith(isMirrored: !state.isMirrored);
  }

  void toggleBeatReactive() {
    state = state.copyWith(isBeatReactive: !state.isBeatReactive);
  }

  void setSurfaceType(LedSurfaceType type) {
    state = state.copyWith(surfaceType: type);
  }

  void setDotMaskShape(DotMaskShape shape) {
    state = state.copyWith(
      surfaceType: LedSurfaceType.dotMask,
      dotMaskShape: shape,
    );
  }

  void setScrollDirection(ScrollDirection direction) {
    state = state.copyWith(scrollDirection: direction);
  }

  void setPrimaryColor(Color color) {
    state = state.copyWith(primaryColor: color);
  }

  void setCustomVelocity(double velocityDpPerSec) {
    final safeVelocity =
        velocityDpPerSec.isFinite ? velocityDpPerSec.clamp(40.0, 500.0) : 220.0;
    state = state.copyWith(
      distancePreset: DistancePreset.custom,
      customVelocityDpPerSec: safeVelocity,
    );
  }

  void applyBannerConfig(BannerConfig config) {
    final nextCues = config.cues.isEmpty
        ? const [CueItem(id: 'cue-1', text: 'WELCOME')]
        : List<CueItem>.unmodifiable(config.cues);
    final nextIndex = config.activeCueIndex.clamp(0, nextCues.length - 1);
    if (nextCues.length + 1 > _nextIdCounter) {
      _nextIdCounter = nextCues.length + 1;
    }
    state = config.copyWith(
      cues: nextCues,
      activeCueIndex: nextIndex,
    );
  }

  void setCustomMatrixRows(int rows) {
    state = state.copyWith(
      distancePreset: DistancePreset.custom,
      customMatrixRows: rows.clamp(10, 48),
    );
  }
}

final bannerSessionProvider =
    NotifierProvider<BannerSessionNotifier, BannerConfig>(
  BannerSessionNotifier.new,
);
