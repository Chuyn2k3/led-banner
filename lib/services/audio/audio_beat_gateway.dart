import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';

@immutable
sealed class AudioBeatFailure extends Failure {
  const AudioBeatFailure(super.code);
}

final class MicPermissionDenied extends AudioBeatFailure {
  const MicPermissionDenied() : super('mic_permission_denied');
}

final class AudioInputUnavailable extends AudioBeatFailure {
  const AudioInputUnavailable() : super('audio_input_unavailable');
}

abstract interface class AudioBeatGateway {
  Future<Result<Stream<List<double>>, AudioBeatFailure>> startPcmStream();
  Future<void> stopPcmStream();
  void dispose();
}

final class SystemAudioBeatGateway implements AudioBeatGateway {
  static const MethodChannel _channel =
      MethodChannel('com.ledstudio.app/audio_pcm');
  static const EventChannel _eventChannel =
      EventChannel('com.ledstudio.app/audio_pcm_stream');

  bool _isRunning = false;
  bool _isDisposed = false;

  @override
  Future<Result<Stream<List<double>>, AudioBeatFailure>>
      startPcmStream() async {
    if (_isDisposed) {
      return const Err(AudioInputUnavailable());
    }
    try {
      await _channel.invokeMethod<void>('startPcmStream');
      if (_isDisposed) {
        await stopPcmStream();
        return const Err(AudioInputUnavailable());
      }
      _isRunning = true;
      final stream = _eventChannel
          .receiveBroadcastStream()
          .where(
            (Object? event) =>
                event is Float32List ||
                event is Float64List ||
                event is List<Object?>,
          )
          .map<List<double>>((Object? event) {
        if (event is Float32List) {
          return event;
        }
        if (event is Float64List) {
          return event;
        }
        if (event is! List<Object?>) {
          return const <double>[];
        }
        final samples = <double>[];
        for (final item in event) {
          if (item is num) {
            samples.add(item.toDouble());
          }
        }
        return samples;
      });
      return Ok(stream);
    } on MissingPluginException {
      _isRunning = false;
      return const Err(AudioInputUnavailable());
    } on PlatformException catch (e) {
      _isRunning = false;
      if (e.code == 'permission_denied') {
        return const Err(MicPermissionDenied());
      }
      return const Err(AudioInputUnavailable());
    }
  }

  @override
  Future<void> stopPcmStream() async {
    _isRunning = false;
    try {
      await _channel.invokeMethod<void>('stopPcmStream');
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
    if (_isRunning) {
      unawaited(stopPcmStream());
    }
  }
}

final class FakeAudioBeatGateway implements AudioBeatGateway {
  FakeAudioBeatGateway({this.startOutcome, this.startGate});

  Result<Stream<List<double>>, AudioBeatFailure>? startOutcome;
  Completer<void>? startGate;

  final StreamController<List<double>> _controller =
      StreamController<List<double>>.broadcast();

  int startCount = 0;
  int stopCount = 0;
  bool isRunning = false;
  bool _isDisposed = false;

  @override
  Future<Result<Stream<List<double>>, AudioBeatFailure>>
      startPcmStream() async {
    if (_isDisposed) {
      return const Err(AudioInputUnavailable());
    }
    startCount++;
    final gate = startGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    if (_isDisposed) {
      await stopPcmStream();
      return const Err(AudioInputUnavailable());
    }
    final outcome = startOutcome;
    if (outcome != null) {
      isRunning = outcome is Ok<Stream<List<double>>, AudioBeatFailure>;
      return outcome;
    }
    isRunning = true;
    return Ok(_controller.stream);
  }

  void emitFrame(List<double> samples) {
    if (!_controller.isClosed) {
      _controller.add(samples);
    }
  }

  @override
  Future<void> stopPcmStream() async {
    stopCount++;
    isRunning = false;
  }

  @override
  void dispose() {
    _isDisposed = true;
    isRunning = false;
    if (!_controller.isClosed) {
      unawaited(_controller.close());
    }
  }
}

final audioBeatGatewayProvider = Provider<AudioBeatGateway>(
  (ref) => throw UnimplementedError(
    'Override audioBeatGatewayProvider in bootstrap',
  ),
);
