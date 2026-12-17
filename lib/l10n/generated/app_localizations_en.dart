import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'LED Studio';

  @override
  String get presetsAction => 'Presets';

  @override
  String get proBadge => 'PRO';

  @override
  String get messagePlaceholder => 'Enter banner message';

  @override
  String get displayAction => 'Display';

  @override
  String get distanceNear => '3m';

  @override
  String get distanceMedium => '15m';

  @override
  String get distanceFar => '40m';

  @override
  String get distanceCustom => 'Custom';

  @override
  String get beatToggle => 'Beat';

  @override
  String get mirrorToggle => 'Mirror';

  @override
  String get tabSurface => 'Surface';

  @override
  String get tabCueList => 'Cue List';

  @override
  String get tabSync => 'Sync';

  @override
  String get surfaceRgbMatrix => 'RGB Matrix';

  @override
  String get surfaceSplitFlap => 'Split-Flap';

  @override
  String get surfaceNeonTube => 'Neon Tube';

  @override
  String get surfaceDotMask => 'Dot Mask';

  @override
  String get shapeDiamond => 'Diamond';

  @override
  String get shapeStar => 'Star';

  @override
  String get shapeHeart => 'Heart';

  @override
  String get directionLeft => 'Left';

  @override
  String get directionRight => 'Right';

  @override
  String get directionUp => 'Up';

  @override
  String get directionDown => 'Down';

  @override
  String get directionStatic => 'Static';

  @override
  String get speedLabel => 'Speed';

  @override
  String get densityLabel => 'Density';

  @override
  String get colorLabel => 'Color';

  @override
  String get addCueAction => 'Add Cue';

  @override
  String cueIndexBadge(int current, int total) {
    return 'Cue $current of $total';
  }

  @override
  String get holdToUnlockHint => 'Hold 1.5s to unlock';

  @override
  String get lockNowAction => 'Lock';

  @override
  String get exitStageAction => 'Done';

  @override
  String get nextCueAction => 'Next';

  @override
  String get prevCueAction => 'Prev';

  @override
  String get syncPhaseTwoNotice =>
      'Multi-device offline Crowd-Sync activates in Phase 2.';

  @override
  String ledPreviewSemantics(String text) {
    return 'LED banner preview: $text';
  }

  @override
  String get clearMessageTooltip => 'Clear message';

  @override
  String get removeCueTooltip => 'Remove cue';

  @override
  String ledColorLabel(String colorName) {
    return 'LED color: $colorName';
  }

  @override
  String get colorWhite => 'White';

  @override
  String get colorMint => 'Mint';

  @override
  String get colorCyan => 'Cyan';

  @override
  String get colorAmber => 'Amber';

  @override
  String get colorRed => 'Red';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get beatFallbackNotice => 'Mic unavailable — Tap-Tempo active';

  @override
  String bpmReadout(int bpm) {
    return '$bpm BPM';
  }

  @override
  String get tapTempoAction => 'Tap';

  @override
  String get syncHostMode => 'Host';

  @override
  String get syncJoinMode => 'Join';

  @override
  String syncRoomCodeLabel(String code) {
    return 'Room $code';
  }

  @override
  String get syncRoomCodeHint => '4-character room code';

  @override
  String syncSlotCountLabel(int count) {
    return '$count phones';
  }

  @override
  String syncSlotBadge(int current, int total) {
    return 'Slot $current/$total';
  }

  @override
  String get syncTransportBle => 'BLE Ready';

  @override
  String get syncTransportQr => 'Optical QR';

  @override
  String get syncStartHostAction => 'Start Sync';

  @override
  String get syncJoinBleAction => 'Join BLE';

  @override
  String get syncScanQrAction => 'Scan Host QR';

  @override
  String get syncStartDisplayAction => 'Start Synced Display';

  @override
  String get syncLeaveAction => 'Leave Sync';

  @override
  String syncQrCalibrating(int frames) {
    return 'Calibrating QR $frames/3';
  }

  @override
  String get syncQrReady => 'Synced and ready';

  @override
  String get cancelAction => 'Cancel';
}
