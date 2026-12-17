# LED Banner Pro Studio (Phase 2: Audio Beat-Reactive RAM DSP & Offline Crowd-Sync) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement Phase 2 of LED Banner Pro Studio: real-time RAM-only `AudioBeatService` (2nd-order Biquad low-pass `150 Hz` + moving-average energy onset + smooth `0.86` decay + Tap-Tempo `120 BPM` fallback when Mic permission is denied) and offline multi-phone `Crowd-Sync` (`2..8` phones synchronized via BLE 5-round time ping-pong and Optical Dynamic `15 fps` QR fallback with `45ms` camera latency compensation, feeding deterministic `SyncedScrollMath` into `OpticalLedView`).

**Architecture:** Extends the strict downward-only Feature-First MVVM DAG without peer cross-feature imports:
- `services/audio/` (`BeatDetectorEngine`, `AudioBeatGateway`) and `services/sync/` (`P2pSyncGateway`) depend only on `core/`.
- `features/led_engine/` gains pure `SyncedScrollMath` and optional `syncTiming` on `OpticalLedView` (zero imports from `services/`, `beat_reactive/`, or `crowd_sync/`).
- `features/beat_reactive/` owns `BeatReactiveNotifier` and `BeatFallbackBar`.
- `features/crowd_sync/` owns `CrowdSyncCodec`, `ClockOffsetEstimator`, `CrowdSyncNotifier`, `DynamicQrCard`, and `CrowdSyncPanel`.
- `features/studio/` and `features/stage_player/` compose these modules downward and coordinate lifecycle pause/resume via `WidgetsBindingObserver`.

**Tech Stack:** Flutter 3.24.4 / Dart 3.5.4, `flutter_riverpod: ^2.6.1`, `clock: ^1.1.1`, `qr: ^3.0.2`, `very_good_analysis: ^6.0.0`.

---

## File Structure Map

- `pubspec.yaml` — Add `qr: ^3.0.2` (sorted alphabetically).
- `lib/l10n/app_en.arb`, `lib/l10n/app_vi.arb` — Zero-emoji EN/VI strings for Beat Tap-Tempo fallback and Crowd-Sync UI.
- `lib/services/audio/beat_detector_engine.dart` — Pure `BiquadLowPassFilter`, `BeatDetectorEngine`, and `TapTempoEstimator`.
- `lib/services/audio/audio_beat_gateway.dart` — `AudioBeatFailure`, `AudioBeatGateway`, `SystemAudioBeatGateway`, `FakeAudioBeatGateway`, and `audioBeatGatewayProvider`.
- `lib/features/beat_reactive/presentation/beat_reactive_notifier.dart` — `BeatMode`, `BeatReactiveState`, `BeatReactiveNotifier`, and `beatReactiveProvider`.
- `lib/features/beat_reactive/presentation/widgets/beat_fallback_bar.dart` — Inline iOS Clean Tap-Tempo fallback bar.
- `lib/features/led_engine/domain/synced_scroll_math.dart` — `SyncScrollTiming` and deterministic `SyncedScrollMath.computeLocalScrollCells`.
- `lib/features/crowd_sync/domain/crowd_sync_models.dart` — `CrowdSyncRole`, `CrowdSyncTransport`, `CrowdSyncFailure`, `BleTimePingSample`, `CrowdSyncQrFrame`.
- `lib/features/crowd_sync/domain/crowd_sync_codec.dart` — Compact JSON codec for `CrowdSyncQrFrame`.
- `lib/features/crowd_sync/domain/clock_offset_estimator.dart` — BLE 5-round outlier-trimmed estimator and Optical QR 3-frame median estimator.
- `lib/services/sync/p2p_sync_gateway.dart` — `P2pSyncGateway`, `SystemP2pSyncGateway`, `FakeP2pSyncGateway`, and `p2pSyncGatewayProvider`.
- `lib/features/crowd_sync/presentation/crowd_sync_notifier.dart` — `CrowdSyncState`, `CrowdSyncNotifier`, and `crowdSyncProvider`.
- `lib/features/crowd_sync/presentation/widgets/qr_matrix_painter.dart` — `DynamicQrCard` rendering `QrCode` cleanly with `StudioTokens`.
- `lib/features/crowd_sync/presentation/widgets/crowd_sync_panel.dart` — Host/Join Crowd-Sync panel for `StudioControlCard`.
- Modify: `lib/features/led_engine/presentation/optical_led_view.dart`, `lib/features/studio/presentation/widgets/studio_control_card.dart`, `lib/features/studio/presentation/studio_screen.dart`, `lib/features/stage_player/presentation/stage_player_screen.dart`, `lib/bootstrap.dart`.
- Tests:
  - `test/unit/audio/beat_detector_engine_test.dart`
  - `test/unit/beat_reactive/beat_reactive_notifier_test.dart`
  - `test/unit/crowd_sync/crowd_sync_math_test.dart`
  - `test/unit/crowd_sync/crowd_sync_notifier_test.dart`
  - `test/widget/crowd_sync/qr_matrix_painter_test.dart`
  - `test/widget/studio/phase2_beat_and_sync_flow_test.dart`

---

### Task 1: Dependencies (`qr: ^3.0.2`), Phase 2 L10n ARBs & Pure Audio DSP Core
- Add `qr: ^3.0.2` to `pubspec.yaml` and run `flutter pub get`.
- Add zero-emoji EN/VI localization strings for Beat fallback & Crowd-Sync and run `flutter gen-l10n`.
- TDD `lib/services/audio/beat_detector_engine.dart` (`BiquadLowPassFilter` 150 Hz Q=0.707 @ 16kHz, `BeatDetectorEngine` 512-sample frame / 40-frame moving average / 1.35x threshold / 180ms refractory / 0.86 decay, `TapTempoEstimator` clamped `40..220` BPM) and `test/unit/audio/beat_detector_engine_test.dart`.

### Task 2: `AudioBeatGateway` Seam & `BeatReactiveNotifier`
- TDD `lib/services/audio/audio_beat_gateway.dart` (`AudioBeatFailure`, `AudioBeatGateway`, `SystemAudioBeatGateway`, `FakeAudioBeatGateway`, `audioBeatGatewayProvider`) and `lib/features/beat_reactive/presentation/beat_reactive_notifier.dart` (`BeatMode`, `BeatReactiveState`, `BeatReactiveNotifier`, `beatReactiveProvider`) + `test/unit/beat_reactive/beat_reactive_notifier_test.dart`.

### Task 3: Offline `Crowd-Sync` Protocol Math & `SyncedScrollMath`
- TDD `lib/features/led_engine/domain/synced_scroll_math.dart`, `lib/features/crowd_sync/domain/crowd_sync_models.dart`, `lib/features/crowd_sync/domain/crowd_sync_codec.dart`, `lib/features/crowd_sync/domain/clock_offset_estimator.dart`, and `test/unit/crowd_sync/crowd_sync_math_test.dart`.

### Task 4: `P2pSyncGateway` Seam, `CrowdSyncNotifier` & `QrMatrixPainter`
- TDD `lib/services/sync/p2p_sync_gateway.dart`, `lib/features/crowd_sync/presentation/crowd_sync_notifier.dart`, `lib/features/crowd_sync/presentation/widgets/qr_matrix_painter.dart`, `test/unit/crowd_sync/crowd_sync_notifier_test.dart`, and `test/widget/crowd_sync/qr_matrix_painter_test.dart`.

### Task 5: Wire Beat-Reactive & Crowd-Sync into UI, Stage Player & `bootstrap.dart`
- Modify `optical_led_view.dart`, create `crowd_sync_panel.dart` and `beat_fallback_bar.dart`, modify `studio_control_card.dart`, `studio_screen.dart`, `stage_player_screen.dart`, `bootstrap.dart`, and update existing test scopes.

### Task 6: Phase 2 End-to-End Widget Tests, Responsive Fit Verification & Final Branch Review
- TDD `test/widget/studio/phase2_beat_and_sync_flow_test.dart`, run `flutter gen-l10n`, `dart format --set-exit-if-changed lib test`, `dart analyze --fatal-infos`, `flutter test --test-randomize-ordering-seed random`, and complete final full-branch review.
