import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';

@immutable
sealed class QrScannerFailure extends Failure {
  const QrScannerFailure(super.code);
}

final class QrCameraPermissionDenied extends QrScannerFailure {
  const QrCameraPermissionDenied() : super('camera_permission_denied');
}

final class QrCameraUnavailable extends QrScannerFailure {
  const QrCameraUnavailable() : super('camera_unavailable');
}

abstract interface class QrScannerGateway {
  Future<Result<Stream<String>, QrScannerFailure>> startQrScan();
  Future<void> stopQrScan();
  void dispose();
}

final class SystemQrScannerGateway implements QrScannerGateway {
  static const MethodChannel _channel =
      MethodChannel('com.ledstudio.app/qr_scanner');
  static const EventChannel _eventChannel =
      EventChannel('com.ledstudio.app/qr_scanner_stream');

  final StreamController<String> _controller =
      StreamController<String>.broadcast();
  StreamSubscription<Object?>? _eventSubscription;
  bool _isActive = false;
  bool _isDisposed = false;
  int _scanGeneration = 0;

  @override
  Future<Result<Stream<String>, QrScannerFailure>> startQrScan() async {
    if (_isDisposed) {
      return const Err(QrCameraUnavailable());
    }

    final generation = ++_scanGeneration;
    _isActive = false;
    await _eventSubscription?.cancel();
    _eventSubscription = null;

    if (_isDisposed || _scanGeneration != generation) {
      return const Err(QrCameraUnavailable());
    }

    try {
      await _channel.invokeMethod<void>('startQrScan');
      if (_isDisposed || _scanGeneration != generation) {
        await _invokeStopQrScan();
        return const Err(QrCameraUnavailable());
      }
      _isActive = true;
      _eventSubscription = _eventChannel.receiveBroadcastStream().listen(
        (Object? event) {
          if (_isActive &&
              !_isDisposed &&
              !_controller.isClosed &&
              event is String &&
              event.isNotEmpty) {
            _controller.add(event);
          }
        },
        onError: (Object _) {},
      );
      return Ok(_controller.stream);
    } on MissingPluginException {
      _isActive = false;
      return const Err(QrCameraUnavailable());
    } on PlatformException catch (e) {
      _isActive = false;
      if (e.code == 'camera_permission_denied') {
        return const Err(QrCameraPermissionDenied());
      }
      return const Err(QrCameraUnavailable());
    }
  }

  @override
  Future<void> stopQrScan() async {
    _scanGeneration++;
    _isActive = false;
    await _eventSubscription?.cancel();
    _eventSubscription = null;
    await _invokeStopQrScan();
  }

  Future<void> _invokeStopQrScan() async {
    try {
      await _channel.invokeMethod<void>('stopQrScan');
    } on MissingPluginException {
      // Safe graceful no-op when native channel is absent.
    } on PlatformException {
      // Best-effort stop when platform channel reports an error.
    }
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _scanGeneration++;
    final wasActive = _isActive;
    _isActive = false;
    unawaited(_eventSubscription?.cancel() ?? Future<void>.value());
    _eventSubscription = null;
    if (wasActive) {
      unawaited(_invokeStopQrScan());
    }
    if (!_controller.isClosed) {
      unawaited(_controller.close());
    }
  }
}

final class FakeQrScannerGateway implements QrScannerGateway {
  FakeQrScannerGateway({this.startOutcome, this.startGate});

  Result<Stream<String>, QrScannerFailure>? startOutcome;
  Completer<void>? startGate;

  final StreamController<String> _controller =
      StreamController<String>.broadcast();

  int startCount = 0;
  int stopCount = 0;
  bool isScanning = false;
  bool _isDisposed = false;

  @override
  Future<Result<Stream<String>, QrScannerFailure>> startQrScan() async {
    if (_isDisposed) {
      return const Err(QrCameraUnavailable());
    }
    startCount++;
    final gate = startGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    if (_isDisposed) {
      await stopQrScan();
      return const Err(QrCameraUnavailable());
    }
    final outcome = startOutcome;
    if (outcome != null) {
      isScanning = outcome is Ok<Stream<String>, QrScannerFailure>;
      return outcome;
    }
    isScanning = true;
    return Ok(_controller.stream);
  }

  void emitPayload(String payload) {
    if (!_controller.isClosed) {
      _controller.add(payload);
    }
  }

  @override
  Future<void> stopQrScan() async {
    stopCount++;
    isScanning = false;
  }

  @override
  void dispose() {
    _isDisposed = true;
    isScanning = false;
    if (!_controller.isClosed) {
      unawaited(_controller.close());
    }
  }
}

final qrScannerGatewayProvider = Provider<QrScannerGateway>(
  (ref) => throw UnimplementedError(
    'Override qrScannerGatewayProvider in bootstrap',
  ),
);
