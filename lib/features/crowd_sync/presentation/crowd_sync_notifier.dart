import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/clock_offset_estimator.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_codec.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';
import 'package:led_banner_studio/features/led_engine/domain/synced_scroll_math.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/services/sync/p2p_sync_gateway.dart';

final monotonicClockMsProvider = Provider<int Function()>((ref) {
  final sw = Stopwatch()..start();
  return () => sw.elapsedMilliseconds;
});

@immutable
final class CrowdSyncState {
  const CrowdSyncState({
    required this.role,
    required this.transport,
    required this.roomCode,
    required this.totalSlots,
    required this.slotIndex,
    required this.clockOffsetMs,
    required this.sessionStartHostMs,
    required this.calibratedQrFrames,
    required this.isCalibrated,
    required this.currentQrPayload,
    required this.failure,
    required this.isAdvertising,
  });

  const CrowdSyncState.idle()
      : role = CrowdSyncRole.idle,
        transport = CrowdSyncTransport.ble,
        roomCode = '',
        totalSlots = 3,
        slotIndex = 0,
        clockOffsetMs = 0,
        sessionStartHostMs = 0,
        calibratedQrFrames = 0,
        isCalibrated = false,
        currentQrPayload = null,
        failure = null,
        isAdvertising = false;

  final CrowdSyncRole role;
  final CrowdSyncTransport transport;
  final String roomCode;
  final int totalSlots;
  final int slotIndex;
  final int clockOffsetMs;
  final int sessionStartHostMs;
  final int calibratedQrFrames;
  final bool isCalibrated;
  final String? currentQrPayload;
  final CrowdSyncFailure? failure;
  final bool isAdvertising;

  CrowdSyncState copyWith({
    CrowdSyncRole? role,
    CrowdSyncTransport? transport,
    String? roomCode,
    int? totalSlots,
    int? slotIndex,
    int? clockOffsetMs,
    int? sessionStartHostMs,
    int? calibratedQrFrames,
    bool? isCalibrated,
    String? currentQrPayload,
    bool clearQrPayload = false,
    CrowdSyncFailure? failure,
    bool clearFailure = false,
    bool? isAdvertising,
  }) {
    return CrowdSyncState(
      role: role ?? this.role,
      transport: transport ?? this.transport,
      roomCode: roomCode ?? this.roomCode,
      totalSlots: totalSlots ?? this.totalSlots,
      slotIndex: slotIndex ?? this.slotIndex,
      clockOffsetMs: clockOffsetMs ?? this.clockOffsetMs,
      sessionStartHostMs: sessionStartHostMs ?? this.sessionStartHostMs,
      calibratedQrFrames: calibratedQrFrames ?? this.calibratedQrFrames,
      isCalibrated: isCalibrated ?? this.isCalibrated,
      currentQrPayload:
          clearQrPayload ? null : (currentQrPayload ?? this.currentQrPayload),
      failure: clearFailure ? null : (failure ?? this.failure),
      isAdvertising: isAdvertising ?? this.isAdvertising,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CrowdSyncState &&
          runtimeType == other.runtimeType &&
          role == other.role &&
          transport == other.transport &&
          roomCode == other.roomCode &&
          totalSlots == other.totalSlots &&
          slotIndex == other.slotIndex &&
          clockOffsetMs == other.clockOffsetMs &&
          sessionStartHostMs == other.sessionStartHostMs &&
          calibratedQrFrames == other.calibratedQrFrames &&
          isCalibrated == other.isCalibrated &&
          currentQrPayload == other.currentQrPayload &&
          failure == other.failure &&
          isAdvertising == other.isAdvertising;

  @override
  int get hashCode => Object.hash(
        runtimeType,
        role,
        transport,
        roomCode,
        totalSlots,
        slotIndex,
        clockOffsetMs,
        sessionStartHostMs,
        calibratedQrFrames,
        isCalibrated,
        currentQrPayload,
        failure,
        isAdvertising,
      );
}

class CrowdSyncNotifier extends Notifier<CrowdSyncState> {
  static const Duration _qrRefreshInterval = Duration(milliseconds: 66);
  static const int _hostStartCountdownMs = 1200;
  static const int _minSlots = 2;
  static const int _maxSlots = 8;
  static const int _maxQrObservations = 12;
  static const String _roomCodeAlphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';

  late P2pSyncGateway _gateway;
  late int Function() _readMonoMs;

  Timer? _qrRefreshTimer;
  final List<({int hostNowMs, int localMonoMs})> _qrObservations = [];
  BannerConfig? _activeHostConfig;
  ({
    String text,
    int matrixRows,
    double velocityDpPerSec,
    int primaryColorArgb,
  })? _lastAppliedBannerSnapshot;
  int _sessionEpoch = 0;
  bool _isDisposed = false;

  @override
  CrowdSyncState build() {
    _isDisposed = false;
    final gateway = _gateway = ref.read(p2pSyncGatewayProvider);
    _readMonoMs = ref.read(monotonicClockMsProvider);

    ref.onDispose(() {
      _isDisposed = true;
      _sessionEpoch++;
      _cancelQrRefreshTimer();
      _qrObservations.clear();
      _activeHostConfig = null;
      _lastAppliedBannerSnapshot = null;
      unawaited(gateway.stopHostAdvertising());
    });

    return const CrowdSyncState.idle();
  }

  Future<void> startHosting({
    required BannerConfig config,
    int? totalSlots,
    String? customRoomCode,
  }) async {
    if (_isDisposed) return;

    final epoch = ++_sessionEpoch;
    _cancelQrRefreshTimer();
    _qrObservations.clear();
    _activeHostConfig = config;
    _lastAppliedBannerSnapshot = null;

    final resolvedSlots =
        (totalSlots ?? state.totalSlots).clamp(_minSlots, _maxSlots);
    final nowMs = _readMonoMs();
    final roomCode = _resolveRoomCode(customRoomCode, nowMs);
    final sessionStartHostMs = nowMs + _hostStartCountdownMs;

    final initialPayload = _encodeHostPayload(
      config: config,
      roomCode: roomCode,
      totalSlots: resolvedSlots,
      sessionStartHostMs: sessionStartHostMs,
      hostNowMs: nowMs,
    );

    state = CrowdSyncState(
      role: CrowdSyncRole.host,
      transport: CrowdSyncTransport.ble,
      roomCode: roomCode,
      totalSlots: resolvedSlots,
      slotIndex: 0,
      clockOffsetMs: 0,
      sessionStartHostMs: sessionStartHostMs,
      calibratedQrFrames: 0,
      isCalibrated: true,
      currentQrPayload: initialPayload,
      failure: null,
      isAdvertising: false,
    );

    _startQrRefreshTimer(epoch);
    await _advertiseHostPayload(
      epoch: epoch,
      roomCode: roomCode,
      encodedPayload: initialPayload,
    );
  }

  void setTotalSlots(int count) {
    if (_isDisposed) return;

    final clampedTotal = count.clamp(_minSlots, _maxSlots);
    final clampedSlot = state.slotIndex.clamp(0, clampedTotal - 1);
    final hostConfig = _activeHostConfig;

    if (state.role == CrowdSyncRole.host && hostConfig != null) {
      final refreshedPayload = _encodeHostPayload(
        config: hostConfig,
        roomCode: state.roomCode,
        totalSlots: clampedTotal,
        sessionStartHostMs: state.sessionStartHostMs,
        hostNowMs: _readMonoMs(),
      );
      final shouldAdvertiseBle =
          state.transport == CrowdSyncTransport.ble || state.isAdvertising;
      state = state.copyWith(
        totalSlots: clampedTotal,
        slotIndex: clampedSlot,
        currentQrPayload: refreshedPayload,
      );
      if (shouldAdvertiseBle) {
        unawaited(
          _advertiseHostPayload(
            epoch: _sessionEpoch,
            roomCode: state.roomCode,
            encodedPayload: refreshedPayload,
          ),
        );
      }
      return;
    }

    state = state.copyWith(
      totalSlots: clampedTotal,
      slotIndex: clampedSlot,
    );
  }

  void setSlotIndex(int index) {
    if (_isDisposed) return;

    final clamped = index.clamp(0, state.totalSlots - 1);
    state = state.copyWith(slotIndex: clamped);
  }

  Future<Result<void, CrowdSyncFailure>> joinViaBle(String roomCode) async {
    if (_isDisposed) {
      return const Err(BleUnavailable());
    }

    final cleanCode = roomCode.trim().toUpperCase();
    if (cleanCode.isEmpty || cleanCode.length > 12) {
      return const Err(InvalidQrPayload());
    }

    final epoch = ++_sessionEpoch;
    _cancelQrRefreshTimer();
    _qrObservations.clear();
    _activeHostConfig = null;
    _lastAppliedBannerSnapshot = null;

    if (state.role == CrowdSyncRole.host) {
      if (state.isAdvertising) {
        unawaited(_gateway.stopHostAdvertising());
      }
      state = const CrowdSyncState.idle().copyWith(
        totalSlots: state.totalSlots,
        slotIndex: state.slotIndex,
      );
    }

    final bleResult = await _gateway.connectAndSampleBle(
      roomCode: cleanCode,
      readMonoMs: _readMonoMs,
    );

    if (_isDisposed || _sessionEpoch != epoch) {
      return const Err(CalibrationTimeout());
    }

    switch (bleResult) {
      case Err(:final failure):
        final mapped = switch (failure) {
          P2pBleUnavailable() => const BleUnavailable(),
          P2pConnectionFailed() => const CalibrationTimeout(),
        };
        state = state.copyWith(failure: mapped, isAdvertising: false);
        return Err(mapped);

      case Ok(:final value):
        final frameResult = CrowdSyncPayloadCodec.decode(value.encodedPayload);
        switch (frameResult) {
          case Err(:final failure):
            state = state.copyWith(failure: failure, isAdvertising: false);
            return Err(failure);

          case Ok(value: final frame):
            final pingSamples = value.pingSamples
                .map(
                  (sample) => BleTimePingSample(
                    t1LocalSendMs: sample.t1,
                    t2HostRecvMs: sample.t2,
                    t3HostSendMs: sample.t3,
                    t4LocalRecvMs: sample.t4,
                  ),
                )
                .toList();

            final offsetResult =
                ClockOffsetEstimator.estimateFromBleSamples(pingSamples);
            switch (offsetResult) {
              case Err(:final failure):
                state = state.copyWith(failure: failure, isAdvertising: false);
                return Err(failure);

              case Ok(value: final offset):
                _applyFrameToBanner(frame);
                _lastAppliedBannerSnapshot = _snapshotForFrame(frame);
                state = state.copyWith(
                  role: CrowdSyncRole.joiner,
                  transport: CrowdSyncTransport.ble,
                  roomCode: frame.roomCode,
                  totalSlots: frame.totalSlots,
                  slotIndex: state.slotIndex.clamp(0, frame.totalSlots - 1),
                  clockOffsetMs: offset,
                  sessionStartHostMs: frame.sessionStartHostMs,
                  calibratedQrFrames: 0,
                  isCalibrated: true,
                  clearQrPayload: true,
                  clearFailure: true,
                  isAdvertising: false,
                );
                return const Ok(null);
            }
        }
    }
  }

  Result<void, CrowdSyncFailure> ingestScannedQrPayload(String rawPayload) {
    if (_isDisposed) {
      return const Err(CalibrationTimeout());
    }

    final localMonoMs = _readMonoMs();
    final decodeResult = CrowdSyncPayloadCodec.decode(rawPayload);

    switch (decodeResult) {
      case Err(:final failure):
        state = state.copyWith(failure: failure);
        return Err(failure);

      case Ok(value: final frame):
        final switchingSession = state.role != CrowdSyncRole.joiner ||
            state.roomCode != frame.roomCode;
        final wasCalibrated = !switchingSession && state.isCalibrated;
        if (switchingSession) {
          _qrObservations.clear();
          _lastAppliedBannerSnapshot = null;
          if (state.role == CrowdSyncRole.host) {
            _sessionEpoch++;
            _cancelQrRefreshTimer();
            _activeHostConfig = null;
            if (state.isAdvertising) {
              unawaited(_gateway.stopHostAdvertising());
            }
          }
        }

        if (_qrObservations.length >= _maxQrObservations) {
          _qrObservations.removeAt(0);
        }
        _qrObservations.add(
          (hostNowMs: frame.hostNowMs, localMonoMs: localMonoMs),
        );

        final nextSlot = state.slotIndex.clamp(0, frame.totalSlots - 1);
        final progressCount = _qrObservations.length.clamp(0, 3);

        if (_qrObservations.length < 3) {
          state = CrowdSyncState(
            role: CrowdSyncRole.joiner,
            transport: CrowdSyncTransport.opticalQr,
            roomCode: frame.roomCode,
            totalSlots: frame.totalSlots,
            slotIndex: nextSlot,
            clockOffsetMs: 0,
            sessionStartHostMs: frame.sessionStartHostMs,
            calibratedQrFrames: progressCount,
            isCalibrated: false,
            currentQrPayload: null,
            failure: null,
            isAdvertising: false,
          );
          return const Ok(null);
        }

        final offsetResult =
            ClockOffsetEstimator.estimateFromQrFrames(_qrObservations);
        switch (offsetResult) {
          case Err(:final failure):
            state = state.copyWith(failure: failure);
            return Err(failure);

          case Ok(value: final offset):
            final snapshot = _snapshotForFrame(frame);
            if (!wasCalibrated || _lastAppliedBannerSnapshot != snapshot) {
              _applyFrameToBanner(frame);
              _lastAppliedBannerSnapshot = snapshot;
            }
            state = CrowdSyncState(
              role: CrowdSyncRole.joiner,
              transport: CrowdSyncTransport.opticalQr,
              roomCode: frame.roomCode,
              totalSlots: frame.totalSlots,
              slotIndex: nextSlot,
              clockOffsetMs: offset,
              sessionStartHostMs: frame.sessionStartHostMs,
              calibratedQrFrames: progressCount,
              isCalibrated: true,
              currentQrPayload: null,
              failure: null,
              isAdvertising: false,
            );
            return const Ok(null);
        }
    }
  }

  SyncScrollTiming? buildTimingForPlayback() {
    if (state.role == CrowdSyncRole.idle || !state.isCalibrated) {
      return null;
    }
    return SyncScrollTiming(
      clockOffsetMs: state.clockOffsetMs,
      sessionStartMonoMs: state.sessionStartHostMs,
      slotIndex: state.slotIndex,
      totalSlots: state.totalSlots,
      readMonoMs: _readMonoMs,
    );
  }

  Future<void> stopSession() async {
    if (_isDisposed) return;

    final epoch = ++_sessionEpoch;
    _cancelQrRefreshTimer();
    _qrObservations.clear();
    _activeHostConfig = null;
    _lastAppliedBannerSnapshot = null;
    state = const CrowdSyncState.idle();
    await _gateway.stopHostAdvertising();
    if (!_isDisposed && _sessionEpoch == epoch) {
      state = const CrowdSyncState.idle();
    }
  }

  Future<void> pauseForLifecycle() async {
    if (_isDisposed) return;

    final epoch = ++_sessionEpoch;
    _cancelQrRefreshTimer();
    if (state.role == CrowdSyncRole.host) {
      state = state.copyWith(isAdvertising: false);
      await _gateway.stopHostAdvertising();
      if (!_isDisposed && _sessionEpoch == epoch) {
        state = state.copyWith(isAdvertising: false);
      }
    }
  }

  Future<void> resumeFromLifecycle() async {
    if (_isDisposed) return;

    final hostConfig = _activeHostConfig;
    if (state.role != CrowdSyncRole.host || hostConfig == null) {
      return;
    }

    final epoch = ++_sessionEpoch;
    final refreshedPayload = _encodeHostPayload(
      config: hostConfig,
      roomCode: state.roomCode,
      totalSlots: state.totalSlots,
      sessionStartHostMs: state.sessionStartHostMs,
      hostNowMs: _readMonoMs(),
    );
    state = state.copyWith(currentQrPayload: refreshedPayload);
    _startQrRefreshTimer(epoch);
    await _advertiseHostPayload(
      epoch: epoch,
      roomCode: state.roomCode,
      encodedPayload: refreshedPayload,
    );
  }

  Future<void> _advertiseHostPayload({
    required int epoch,
    required String roomCode,
    required String encodedPayload,
  }) async {
    final result = await _gateway.startHostAdvertising(
      roomCode: roomCode,
      encodedPayload: encodedPayload,
    );

    if (_isDisposed || _sessionEpoch != epoch) {
      if (result is Ok<void, P2pSyncFailure>) {
        unawaited(_gateway.stopHostAdvertising());
      }
      return;
    }

    switch (result) {
      case Ok():
        state = state.copyWith(
          transport: CrowdSyncTransport.ble,
          isAdvertising: true,
          clearFailure: true,
        );
      case Err(:final failure):
        final mappedFailure = switch (failure) {
          P2pBleUnavailable() => const BleUnavailable(),
          P2pConnectionFailed() => const BleUnavailable(),
        };
        state = state.copyWith(
          transport: CrowdSyncTransport.opticalQr,
          isAdvertising: false,
          failure: mappedFailure,
        );
    }
  }

  void _startQrRefreshTimer(int epoch) {
    _qrRefreshTimer?.cancel();
    _qrRefreshTimer = Timer.periodic(_qrRefreshInterval, (_) {
      if (_isDisposed ||
          _sessionEpoch != epoch ||
          state.role != CrowdSyncRole.host) {
        return;
      }
      final hostConfig = _activeHostConfig;
      if (hostConfig == null) return;

      final nextPayload = _encodeHostPayload(
        config: hostConfig,
        roomCode: state.roomCode,
        totalSlots: state.totalSlots,
        sessionStartHostMs: state.sessionStartHostMs,
        hostNowMs: _readMonoMs(),
      );
      if (nextPayload != state.currentQrPayload) {
        state = state.copyWith(currentQrPayload: nextPayload);
      }
    });
  }

  void _cancelQrRefreshTimer() {
    _qrRefreshTimer?.cancel();
    _qrRefreshTimer = null;
  }

  String _encodeHostPayload({
    required BannerConfig config,
    required String roomCode,
    required int totalSlots,
    required int sessionStartHostMs,
    required int hostNowMs,
  }) {
    final metrics = SmartDistanceCalculator.resolve(config);
    final frame = CrowdSyncQrFrame(
      protocolVersion: CrowdSyncQrFrame.currentVersion,
      roomCode: roomCode,
      text: config.activeText,
      totalSlots: totalSlots,
      sessionStartHostMs: sessionStartHostMs,
      hostNowMs: hostNowMs,
      velocityDpPerSec: metrics.velocityDpPerSec,
      matrixRows: metrics.matrixRows,
      primaryColorArgb: config.primaryColor.value,
    );
    return CrowdSyncPayloadCodec.encode(frame);
  }

  ({
    String text,
    int matrixRows,
    double velocityDpPerSec,
    int primaryColorArgb,
  }) _snapshotForFrame(CrowdSyncQrFrame frame) => (
        text: frame.text,
        matrixRows: frame.matrixRows,
        velocityDpPerSec: frame.velocityDpPerSec,
        primaryColorArgb: frame.primaryColorArgb,
      );

  void _applyFrameToBanner(CrowdSyncQrFrame frame) {
    ref.read(bannerSessionProvider.notifier)
      ..updateActiveCueText(frame.text)
      ..setCustomMatrixRows(frame.matrixRows)
      ..setCustomVelocity(frame.velocityDpPerSec)
      ..setPrimaryColor(Color(frame.primaryColorArgb));
  }

  String _resolveRoomCode(String? customRoomCode, int seedMs) {
    if (customRoomCode != null) {
      final trimmed = customRoomCode.trim().toUpperCase();
      if (trimmed.isNotEmpty) {
        return trimmed.length > 12 ? trimmed.substring(0, 12) : trimmed;
      }
    }

    var mixed = (seedMs ^ 0x5A17) & 0x7FFFFFFF;
    final chars = List<String>.filled(4, '');
    const radix = _roomCodeAlphabet.length;
    for (var i = 0; i < 4; i++) {
      chars[i] = _roomCodeAlphabet[mixed % radix];
      mixed = (mixed ~/ radix) + (i * 13) + 7;
    }
    return chars.join();
  }
}

final crowdSyncProvider = NotifierProvider<CrowdSyncNotifier, CrowdSyncState>(
  CrowdSyncNotifier.new,
);
