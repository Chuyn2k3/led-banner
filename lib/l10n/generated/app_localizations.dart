import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_vi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('vi')
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'LED Studio'**
  String get appTitle;

  /// No description provided for @presetsAction.
  ///
  /// In en, this message translates to:
  /// **'Presets'**
  String get presetsAction;

  /// No description provided for @proBadge.
  ///
  /// In en, this message translates to:
  /// **'PRO'**
  String get proBadge;

  /// No description provided for @messagePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Enter banner message'**
  String get messagePlaceholder;

  /// No description provided for @displayAction.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get displayAction;

  /// No description provided for @distanceNear.
  ///
  /// In en, this message translates to:
  /// **'3m'**
  String get distanceNear;

  /// No description provided for @distanceMedium.
  ///
  /// In en, this message translates to:
  /// **'15m'**
  String get distanceMedium;

  /// No description provided for @distanceFar.
  ///
  /// In en, this message translates to:
  /// **'40m'**
  String get distanceFar;

  /// No description provided for @distanceCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get distanceCustom;

  /// No description provided for @beatToggle.
  ///
  /// In en, this message translates to:
  /// **'Beat'**
  String get beatToggle;

  /// No description provided for @mirrorToggle.
  ///
  /// In en, this message translates to:
  /// **'Mirror'**
  String get mirrorToggle;

  /// No description provided for @tabSurface.
  ///
  /// In en, this message translates to:
  /// **'Surface'**
  String get tabSurface;

  /// No description provided for @tabCueList.
  ///
  /// In en, this message translates to:
  /// **'Cue List'**
  String get tabCueList;

  /// No description provided for @tabSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get tabSync;

  /// No description provided for @surfaceRgbMatrix.
  ///
  /// In en, this message translates to:
  /// **'RGB Matrix'**
  String get surfaceRgbMatrix;

  /// No description provided for @surfaceSplitFlap.
  ///
  /// In en, this message translates to:
  /// **'Split-Flap'**
  String get surfaceSplitFlap;

  /// No description provided for @surfaceNeonTube.
  ///
  /// In en, this message translates to:
  /// **'Neon Tube'**
  String get surfaceNeonTube;

  /// No description provided for @surfaceDotMask.
  ///
  /// In en, this message translates to:
  /// **'Dot Mask'**
  String get surfaceDotMask;

  /// No description provided for @shapeDiamond.
  ///
  /// In en, this message translates to:
  /// **'Diamond'**
  String get shapeDiamond;

  /// No description provided for @shapeStar.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get shapeStar;

  /// No description provided for @shapeHeart.
  ///
  /// In en, this message translates to:
  /// **'Heart'**
  String get shapeHeart;

  /// No description provided for @directionLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get directionLeft;

  /// No description provided for @directionRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get directionRight;

  /// No description provided for @directionUp.
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get directionUp;

  /// No description provided for @directionDown.
  ///
  /// In en, this message translates to:
  /// **'Down'**
  String get directionDown;

  /// No description provided for @directionStatic.
  ///
  /// In en, this message translates to:
  /// **'Static'**
  String get directionStatic;

  /// No description provided for @speedLabel.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get speedLabel;

  /// No description provided for @densityLabel.
  ///
  /// In en, this message translates to:
  /// **'Density'**
  String get densityLabel;

  /// No description provided for @colorLabel.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get colorLabel;

  /// No description provided for @addCueAction.
  ///
  /// In en, this message translates to:
  /// **'Add Cue'**
  String get addCueAction;

  /// No description provided for @cueIndexBadge.
  ///
  /// In en, this message translates to:
  /// **'Cue {current} of {total}'**
  String cueIndexBadge(int current, int total);

  /// No description provided for @holdToUnlockHint.
  ///
  /// In en, this message translates to:
  /// **'Hold 1.5s to unlock'**
  String get holdToUnlockHint;

  /// No description provided for @lockNowAction.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get lockNowAction;

  /// No description provided for @exitStageAction.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get exitStageAction;

  /// No description provided for @nextCueAction.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get nextCueAction;

  /// No description provided for @prevCueAction.
  ///
  /// In en, this message translates to:
  /// **'Prev'**
  String get prevCueAction;

  /// No description provided for @syncPhaseTwoNotice.
  ///
  /// In en, this message translates to:
  /// **'Multi-device offline Crowd-Sync activates in Phase 2.'**
  String get syncPhaseTwoNotice;

  /// No description provided for @ledPreviewSemantics.
  ///
  /// In en, this message translates to:
  /// **'LED banner preview: {text}'**
  String ledPreviewSemantics(String text);

  /// No description provided for @clearMessageTooltip.
  ///
  /// In en, this message translates to:
  /// **'Clear message'**
  String get clearMessageTooltip;

  /// No description provided for @removeCueTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove cue'**
  String get removeCueTooltip;

  /// No description provided for @ledColorLabel.
  ///
  /// In en, this message translates to:
  /// **'LED color: {colorName}'**
  String ledColorLabel(String colorName);

  /// No description provided for @colorWhite.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get colorWhite;

  /// No description provided for @colorMint.
  ///
  /// In en, this message translates to:
  /// **'Mint'**
  String get colorMint;

  /// No description provided for @colorCyan.
  ///
  /// In en, this message translates to:
  /// **'Cyan'**
  String get colorCyan;

  /// No description provided for @colorAmber.
  ///
  /// In en, this message translates to:
  /// **'Amber'**
  String get colorAmber;

  /// No description provided for @colorRed.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get colorRed;

  /// No description provided for @colorMagenta.
  ///
  /// In en, this message translates to:
  /// **'Magenta'**
  String get colorMagenta;

  /// No description provided for @beatFallbackNotice.
  ///
  /// In en, this message translates to:
  /// **'Mic unavailable — Tap-Tempo active'**
  String get beatFallbackNotice;

  /// No description provided for @bpmReadout.
  ///
  /// In en, this message translates to:
  /// **'{bpm} BPM'**
  String bpmReadout(int bpm);

  /// No description provided for @tapTempoAction.
  ///
  /// In en, this message translates to:
  /// **'Tap'**
  String get tapTempoAction;

  /// No description provided for @beatMicPermissionNotice.
  ///
  /// In en, this message translates to:
  /// **'Microphone access denied — Tap-Tempo is active'**
  String get beatMicPermissionNotice;

  /// No description provided for @openSettingsAction.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get openSettingsAction;

  /// No description provided for @syncHostMode.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get syncHostMode;

  /// No description provided for @syncJoinMode.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get syncJoinMode;

  /// No description provided for @syncRoomCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Room {code}'**
  String syncRoomCodeLabel(String code);

  /// No description provided for @syncRoomCodeHint.
  ///
  /// In en, this message translates to:
  /// **'4-character room code'**
  String get syncRoomCodeHint;

  /// No description provided for @syncSlotCountLabel.
  ///
  /// In en, this message translates to:
  /// **'{count} phones'**
  String syncSlotCountLabel(int count);

  /// No description provided for @syncSlotBadge.
  ///
  /// In en, this message translates to:
  /// **'Slot {current}/{total}'**
  String syncSlotBadge(int current, int total);

  /// No description provided for @syncTransportBle.
  ///
  /// In en, this message translates to:
  /// **'BLE Ready'**
  String get syncTransportBle;

  /// No description provided for @syncTransportQr.
  ///
  /// In en, this message translates to:
  /// **'Optical QR'**
  String get syncTransportQr;

  /// No description provided for @syncStartHostAction.
  ///
  /// In en, this message translates to:
  /// **'Start Sync'**
  String get syncStartHostAction;

  /// No description provided for @syncJoinBleAction.
  ///
  /// In en, this message translates to:
  /// **'Join BLE'**
  String get syncJoinBleAction;

  /// No description provided for @syncScanQrAction.
  ///
  /// In en, this message translates to:
  /// **'Scan Host QR'**
  String get syncScanQrAction;

  /// No description provided for @syncStartDisplayAction.
  ///
  /// In en, this message translates to:
  /// **'Start Synced Display'**
  String get syncStartDisplayAction;

  /// No description provided for @syncLeaveAction.
  ///
  /// In en, this message translates to:
  /// **'Leave Sync'**
  String get syncLeaveAction;

  /// No description provided for @syncQrCalibrating.
  ///
  /// In en, this message translates to:
  /// **'Calibrating QR {frames}/3'**
  String syncQrCalibrating(int frames);

  /// No description provided for @syncQrReady.
  ///
  /// In en, this message translates to:
  /// **'Synced and ready'**
  String get syncQrReady;

  /// No description provided for @syncFailureBleUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth unavailable — switched to Optical QR'**
  String get syncFailureBleUnavailable;

  /// No description provided for @syncFailureCameraPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera permission denied — enter the 4-character room code or enable Camera in Settings'**
  String get syncFailureCameraPermissionDenied;

  /// No description provided for @syncFailureInvalidQrPayload.
  ///
  /// In en, this message translates to:
  /// **'Invalid QR code — scan a host QR from LED Studio'**
  String get syncFailureInvalidQrPayload;

  /// No description provided for @syncFailureUnsupportedProtocolVersion.
  ///
  /// In en, this message translates to:
  /// **'Unsupported QR version — update the app on both phones'**
  String get syncFailureUnsupportedProtocolVersion;

  /// No description provided for @syncFailureCalibrationTimeout.
  ///
  /// In en, this message translates to:
  /// **'Calibration timed out — move closer to the host and try again'**
  String get syncFailureCalibrationTimeout;

  /// No description provided for @cancelAction.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelAction;

  /// No description provided for @templatesTab.
  ///
  /// In en, this message translates to:
  /// **'Templates'**
  String get templatesTab;

  /// No description provided for @savedTab.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get savedTab;

  /// No description provided for @saveCurrentAction.
  ///
  /// In en, this message translates to:
  /// **'Save Current'**
  String get saveCurrentAction;

  /// No description provided for @noSavedBannersYet.
  ///
  /// In en, this message translates to:
  /// **'No saved banners yet'**
  String get noSavedBannersYet;

  /// No description provided for @pinAction.
  ///
  /// In en, this message translates to:
  /// **'Pin'**
  String get pinAction;

  /// No description provided for @unpinAction.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get unpinAction;

  /// No description provided for @deleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteAction;

  /// No description provided for @exportAction.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get exportAction;

  /// No description provided for @exportTitle.
  ///
  /// In en, this message translates to:
  /// **'Export MP4 Video'**
  String get exportTitle;

  /// No description provided for @resolution720pFree.
  ///
  /// In en, this message translates to:
  /// **'720p 60fps (Free)'**
  String get resolution720pFree;

  /// No description provided for @resolution1080pPro.
  ///
  /// In en, this message translates to:
  /// **'1080p 60fps Clean (Pro)'**
  String get resolution1080pPro;

  /// No description provided for @exportingProgress.
  ///
  /// In en, this message translates to:
  /// **'Rendering {percent}%'**
  String exportingProgress(int percent);

  /// No description provided for @exportCompleted.
  ///
  /// In en, this message translates to:
  /// **'Video ready to share'**
  String get exportCompleted;

  /// No description provided for @shareVideoAction.
  ///
  /// In en, this message translates to:
  /// **'Share Video'**
  String get shareVideoAction;

  /// No description provided for @proUnlockTitle.
  ///
  /// In en, this message translates to:
  /// **'LED Studio Pro'**
  String get proUnlockTitle;

  /// No description provided for @proLifetimeAction.
  ///
  /// In en, this message translates to:
  /// **'Unlock Lifetime Pro'**
  String get proLifetimeAction;

  /// No description provided for @restorePurchasesAction.
  ///
  /// In en, this message translates to:
  /// **'Restore Purchases'**
  String get restorePurchasesAction;

  /// No description provided for @watchVideoFor24hAction.
  ///
  /// In en, this message translates to:
  /// **'Unlock 24h via Short Video'**
  String get watchVideoFor24hAction;

  /// No description provided for @proActiveBadge.
  ///
  /// In en, this message translates to:
  /// **'Lifetime Pro Active'**
  String get proActiveBadge;

  /// No description provided for @pro24hActiveBadge.
  ///
  /// In en, this message translates to:
  /// **'24h Pro Pass Active'**
  String get pro24hActiveBadge;

  /// No description provided for @freeLimitReached.
  ///
  /// In en, this message translates to:
  /// **'Free tier allows up to 5 saved banners'**
  String get freeLimitReached;

  /// No description provided for @templateAirportTitle.
  ///
  /// In en, this message translates to:
  /// **'Airport Pickup'**
  String get templateAirportTitle;

  /// No description provided for @templateConcertTitle.
  ///
  /// In en, this message translates to:
  /// **'Concert Cheering'**
  String get templateConcertTitle;

  /// No description provided for @templateCarTitle.
  ///
  /// In en, this message translates to:
  /// **'Car Courtesy HUD'**
  String get templateCarTitle;

  /// No description provided for @templateCafeTitle.
  ///
  /// In en, this message translates to:
  /// **'Bar & Cafe Order'**
  String get templateCafeTitle;

  /// No description provided for @persistActionFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to update saved banners'**
  String get persistActionFailed;

  /// No description provided for @exportStorageInsufficientError.
  ///
  /// In en, this message translates to:
  /// **'Not enough storage space to export video'**
  String get exportStorageInsufficientError;

  /// No description provided for @exportEncoderUnavailableError.
  ///
  /// In en, this message translates to:
  /// **'Video encoder unavailable on this device'**
  String get exportEncoderUnavailableError;

  /// No description provided for @exportCancelledNotice.
  ///
  /// In en, this message translates to:
  /// **'Video export cancelled'**
  String get exportCancelledNotice;

  /// No description provided for @iapCancelledError.
  ///
  /// In en, this message translates to:
  /// **'Purchase cancelled'**
  String get iapCancelledError;

  /// No description provided for @iapUnavailableError.
  ///
  /// In en, this message translates to:
  /// **'In-app purchases unavailable right now'**
  String get iapUnavailableError;

  /// No description provided for @iapPurchaseFailedError.
  ///
  /// In en, this message translates to:
  /// **'Purchase could not be completed'**
  String get iapPurchaseFailedError;

  /// No description provided for @restoreNotFoundNotice.
  ///
  /// In en, this message translates to:
  /// **'No previous Pro purchase found'**
  String get restoreNotFoundNotice;

  /// No description provided for @closeAction.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeAction;

  /// No description provided for @earlyAccessBadge.
  ///
  /// In en, this message translates to:
  /// **'Early Access'**
  String get earlyAccessBadge;

  /// No description provided for @proComingSoonTitle.
  ///
  /// In en, this message translates to:
  /// **'Pro Coming Soon'**
  String get proComingSoonTitle;

  /// No description provided for @proComingSoonBody.
  ///
  /// In en, this message translates to:
  /// **'All LED surfaces, Beat Reactive, Crowd-Sync, unlimited presets, and clean 1080p export are unlocked free during early access.'**
  String get proComingSoonBody;

  /// No description provided for @resolution720p.
  ///
  /// In en, this message translates to:
  /// **'720p 60fps'**
  String get resolution720p;

  /// No description provided for @resolution1080p.
  ///
  /// In en, this message translates to:
  /// **'1080p 60fps Clean'**
  String get resolution1080p;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'vi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'vi':
      return AppLocalizationsVi();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
