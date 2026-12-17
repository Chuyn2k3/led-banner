import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';

@immutable
sealed class P2pSyncFailure extends Failure {
  const P2pSyncFailure(super.code);
}

final class P2pBleUnavailable extends P2pSyncFailure {
  const P2pBleUnavailable() : super('ble_unavailable');
}

final class P2pConnectionFailed extends P2pSyncFailure {
  const P2pConnectionFailed() : super('ble_connection_failed');
}

typedef BleRawPingSample = ({int t1, int t2, int t3, int t4});

typedef BleConnectResult = ({
  String encodedPayload,
  List<BleRawPingSample> pingSamples,
});

abstract interface class P2pSyncGateway {
  Future<Result<void, P2pSyncFailure>> startHostAdvertising({
    required String roomCode,
    required String encodedPayload,
  });

  Future<void> updateHostPayload({required String encodedPayload});

  Future<void> stopHostAdvertising();

  Future<Result<BleConnectResult, P2pSyncFailure>> connectAndSampleBle({
    required String roomCode,
    required int Function() readMonoMs,
  });

  /// Cancels any in-flight BLE join/scan and settles its pending callback.
  Future<void> cancelJoin() async {}

  /// Reads the native OS monotonic boot clock (millisecond domain used by the
  /// BLE GATT time ping-pong). Returns `null` when no native handler is
  /// available so callers can fall back to an app-lifetime Stopwatch.
  Future<int?> readNativeMonotonicClockMs() async => null;

  void dispose();
}

final class SystemP2pSyncGateway implements P2pSyncGateway {
  static const MethodChannel _channel =
      MethodChannel('com.ledstudio.app/ble_sync');

  bool _isAdvertising = false;
  bool _isDisposed = false;
  int _hostGeneration = 0;
  Future<void> _operationQueue = Future<void>.value();

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _operationQueue = _operationQueue.then((_) async {
      try {
        completer.complete(await action());
      } on Object catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  @override
  Future<Result<void, P2pSyncFailure>> startHostAdvertising({
    required String roomCode,
    required String encodedPayload,
  }) {
    if (_isDisposed) {
      return Future.value(const Err(P2pBleUnavailable()));
    }
    final generation = ++_hostGeneration;
    return _enqueue(() async {
      if (_isDisposed || _hostGeneration != generation) {
        return const Err<void, P2pSyncFailure>(P2pBleUnavailable());
      }
      try {
        await _channel.invokeMethod<void>(
          'startHostAdvertising',
          <String, Object?>{
            'roomCode': roomCode,
            'payload': encodedPayload,
          },
        );
        if (_isDisposed || _hostGeneration != generation) {
          await _stopHostAdvertisingNow();
          return const Err<void, P2pSyncFailure>(P2pBleUnavailable());
        }
        _isAdvertising = true;
        return const Ok<void, P2pSyncFailure>(null);
      } on MissingPluginException {
        _isAdvertising = false;
        return const Err<void, P2pSyncFailure>(P2pBleUnavailable());
      } on PlatformException catch (e) {
        _isAdvertising = false;
        if (e.code == 'ble_unavailable') {
          return const Err<void, P2pSyncFailure>(P2pBleUnavailable());
        }
        return const Err<void, P2pSyncFailure>(P2pConnectionFailed());
      }
    });
  }

  @override
  Future<void> updateHostPayload({required String encodedPayload}) async {
    if (_isDisposed) return;
    try {
      await _channel.invokeMethod<void>(
        'updateHostPayload',
        <String, Object?>{'payload': encodedPayload},
      );
    } on MissingPluginException {
      // Safe graceful no-op when native BLE channel is absent.
    } on PlatformException {
      // Best-effort update when platform channel reports an error.
    }
  }

  Future<void> _stopHostAdvertisingNow() async {
    _isAdvertising = false;
    try {
      await _channel.invokeMethod<void>('stopHostAdvertising');
    } on MissingPluginException {
      // Safe graceful no-op when native BLE channel is absent.
    } on PlatformException {
      // Best-effort stop when platform channel reports an error.
    }
  }

  @override
  Future<void> stopHostAdvertising() {
    _hostGeneration++;
    return _stopHostAdvertisingNow();
  }

  @override
  Future<Result<BleConnectResult, P2pSyncFailure>> connectAndSampleBle({
    required String roomCode,
    required int Function() readMonoMs,
  }) {
    if (_isDisposed) {
      return Future.value(const Err(P2pBleUnavailable()));
    }
    return _enqueue(() async {
      if (_isDisposed) {
        return const Err<BleConnectResult, P2pSyncFailure>(P2pBleUnavailable());
      }
      try {
        final raw = await _channel.invokeMethod<Object?>(
          'connectAndSampleBle',
          <String, Object?>{
            'roomCode': roomCode,
            'clientMonoMs': readMonoMs(),
          },
        );
        if (_isDisposed) {
          return const Err<BleConnectResult, P2pSyncFailure>(
            P2pBleUnavailable(),
          );
        }
        return _parseBleResponse(raw);
      } on MissingPluginException {
        return const Err<BleConnectResult, P2pSyncFailure>(P2pBleUnavailable());
      } on PlatformException catch (e) {
        if (e.code == 'ble_unavailable') {
          return const Err<BleConnectResult, P2pSyncFailure>(
            P2pBleUnavailable(),
          );
        }
        return const Err<BleConnectResult, P2pSyncFailure>(
          P2pConnectionFailed(),
        );
      }
    });
  }

  @override
  Future<void> cancelJoin() async {
    try {
      await _channel.invokeMethod<void>('cancelJoin');
    } on MissingPluginException {
      // Safe graceful no-op when native BLE channel is absent.
    } on PlatformException {
      // Best-effort cancel when platform channel reports an error.
    }
  }

  Result<BleConnectResult, P2pSyncFailure> _parseBleResponse(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return const Err(P2pConnectionFailed());
    }
    final payload = raw['payload'];
    final rawSamples = raw['samples'];
    if (payload is! String || rawSamples is! List<Object?>) {
      return const Err(P2pConnectionFailed());
    }

    final samples = <BleRawPingSample>[];
    for (final item in rawSamples) {
      if (item is! Map<Object?, Object?>) {
        return const Err(P2pConnectionFailed());
      }
      final t1 = item['t1'];
      final t2 = item['t2'];
      final t3 = item['t3'];
      final t4 = item['t4'];
      if (t1 is! int || t2 is! int || t3 is! int || t4 is! int) {
        return const Err(P2pConnectionFailed());
      }
      samples.add((t1: t1, t2: t2, t3: t3, t4: t4));
    }

    return Ok((encodedPayload: payload, pingSamples: samples));
  }

  @override
  Future<int?> readNativeMonotonicClockMs() async {
    try {
      return await _channel.invokeMethod<int>('getMonotonicClockMs');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    if (_isAdvertising) {
      unawaited(stopHostAdvertising());
    }
  }
}

final class FakeP2pSyncGateway implements P2pSyncGateway {
  FakeP2pSyncGateway({
    this.hostResult,
    this.joinResult,
    this.gate,
  });

  Result<void, P2pSyncFailure>? hostResult;
  Result<BleConnectResult, P2pSyncFailure>? joinResult;
  Completer<void>? gate;

  int startAdvertisingCount = 0;
  int stopAdvertisingCount = 0;
  int updatePayloadCount = 0;
  int cancelJoinCount = 0;
  int connectCount = 0;
  bool isAdvertising = false;
  String? lastRoomCode;
  String? lastEncodedPayload;
  int? nativeClockMs;
  bool _isDisposed = false;

  @override
  Future<Result<void, P2pSyncFailure>> startHostAdvertising({
    required String roomCode,
    required String encodedPayload,
  }) async {
    if (_isDisposed) {
      return const Err(P2pBleUnavailable());
    }
    startAdvertisingCount++;
    lastRoomCode = roomCode;
    lastEncodedPayload = encodedPayload;

    final pendingGate = gate;
    if (pendingGate != null && !pendingGate.isCompleted) {
      await pendingGate.future;
    }
    if (_isDisposed) {
      await stopHostAdvertising();
      return const Err(P2pBleUnavailable());
    }

    final outcome = hostResult ?? const Ok<void, P2pSyncFailure>(null);
    isAdvertising = outcome is Ok<void, P2pSyncFailure>;
    return outcome;
  }

  @override
  Future<void> updateHostPayload({required String encodedPayload}) async {
    if (_isDisposed) return;
    updatePayloadCount++;
    lastEncodedPayload = encodedPayload;
  }

  @override
  Future<void> stopHostAdvertising() async {
    stopAdvertisingCount++;
    isAdvertising = false;
  }

  @override
  Future<Result<BleConnectResult, P2pSyncFailure>> connectAndSampleBle({
    required String roomCode,
    required int Function() readMonoMs,
  }) async {
    if (_isDisposed) {
      return const Err(P2pBleUnavailable());
    }
    connectCount++;
    lastRoomCode = roomCode;

    final pendingGate = gate;
    if (pendingGate != null && !pendingGate.isCompleted) {
      await pendingGate.future;
    }
    if (_isDisposed) {
      return const Err(P2pBleUnavailable());
    }

    return joinResult ?? const Err(P2pBleUnavailable());
  }

  @override
  Future<void> cancelJoin() async {
    cancelJoinCount++;
  }

  @override
  Future<int?> readNativeMonotonicClockMs() async => nativeClockMs;

  @override
  void dispose() {
    _isDisposed = true;
    isAdvertising = false;
  }
}

final p2pSyncGatewayProvider = Provider<P2pSyncGateway>(
  (ref) => throw UnimplementedError(
    'Override p2pSyncGatewayProvider in bootstrap',
  ),
);
