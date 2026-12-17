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
  String get beatMicPermissionNotice =>
      'Microphone access denied — Tap-Tempo is active';

  @override
  String get openSettingsAction => 'Open Settings';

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
  String get syncFailureBleUnavailable =>
      'Bluetooth unavailable — switched to Optical QR';

  @override
  String get syncFailureCameraPermissionDenied =>
      'Camera permission denied — enter the 4-character room code or enable Camera in Settings';

  @override
  String get syncFailureInvalidQrPayload =>
      'Invalid QR code — scan a host QR from LED Studio';

  @override
  String get syncFailureUnsupportedProtocolVersion =>
      'Unsupported QR version — update the app on both phones';

  @override
  String get syncFailureCalibrationTimeout =>
      'Calibration timed out — move closer to the host and try again';

  @override
  String get cancelAction => 'Cancel';

  @override
  String get templatesTab => 'Templates';

  @override
  String get savedTab => 'Saved';

  @override
  String get saveCurrentAction => 'Save Current';

  @override
  String get noSavedBannersYet => 'No saved banners yet';

  @override
  String get pinAction => 'Pin';

  @override
  String get unpinAction => 'Unpin';

  @override
  String get deleteAction => 'Delete';

  @override
  String get exportAction => 'Export';

  @override
  String get exportTitle => 'Export MP4 Video';

  @override
  String get resolution720pFree => '720p 60fps (Free)';

  @override
  String get resolution1080pPro => '1080p 60fps Clean (Pro)';

  @override
  String exportingProgress(int percent) {
    return 'Rendering $percent%';
  }

  @override
  String get exportCompleted => 'Video ready to share';

  @override
  String get shareVideoAction => 'Share Video';

  @override
  String get proUnlockTitle => 'LED Studio Pro';

  @override
  String get proLifetimeAction => 'Unlock Lifetime Pro';

  @override
  String get restorePurchasesAction => 'Restore Purchases';

  @override
  String get watchVideoFor24hAction => 'Unlock 24h via Short Video';

  @override
  String get proActiveBadge => 'Lifetime Pro Active';

  @override
  String get pro24hActiveBadge => '24h Pro Pass Active';

  @override
  String get freeLimitReached => 'Free tier allows up to 5 saved banners';

  @override
  String get templateAirportTitle => 'Airport Pickup';

  @override
  String get templateConcertTitle => 'Concert Cheering';

  @override
  String get templateCarTitle => 'Car Courtesy HUD';

  @override
  String get templateCafeTitle => 'Bar & Cafe Order';

  @override
  String get persistActionFailed => 'Unable to update saved banners';

  @override
  String get exportStorageInsufficientError =>
      'Not enough storage space to export video';

  @override
  String get exportEncoderUnavailableError =>
      'Video encoder unavailable on this device';

  @override
  String get exportCancelledNotice => 'Video export cancelled';

  @override
  String get iapCancelledError => 'Purchase cancelled';

  @override
  String get iapUnavailableError => 'In-app purchases unavailable right now';

  @override
  String get iapPurchaseFailedError => 'Purchase could not be completed';

  @override
  String get restoreNotFoundNotice => 'No previous Pro purchase found';

  @override
  String get closeAction => 'Close';

  @override
  String get earlyAccessBadge => 'Early Access';

  @override
  String get proComingSoonTitle => 'Pro Coming Soon';

  @override
  String get proComingSoonBody =>
      'All LED surfaces, Beat Reactive, Crowd-Sync, unlimited presets, and clean 1080p export are unlocked free during early access.';

  @override
  String get resolution720p => '720p 60fps';

  @override
  String get resolution1080p => '1080p 60fps Clean';
}
