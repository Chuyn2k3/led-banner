import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';

@immutable
sealed class VideoExportFailure extends Failure {
  const VideoExportFailure(super.code);
}

final class ExportStorageInsufficient extends VideoExportFailure {
  const ExportStorageInsufficient() : super('storage_insufficient');
}

final class ExportCancelled extends VideoExportFailure {
  const ExportCancelled() : super('export_cancelled');
}

final class ExportEncoderUnavailable extends VideoExportFailure {
  const ExportEncoderUnavailable() : super('encoder_unavailable');
}

enum VideoExportResolution {
  hd720p(width: 1280, height: 720),
  fullHd1080p(width: 1920, height: 1080);

  const VideoExportResolution({
    required this.width,
    required this.height,
  });

  final int width;
  final int height;
}

abstract interface class VideoExportGateway {
  Future<Result<String, VideoExportFailure>> beginSession({
    required int width,
    required int height,
    required int fps,
    required String outputFileName,
  });

  Future<Result<void, VideoExportFailure>> appendRgbaFrame({
    required String sessionId,
    required Uint8List rgbaBytes,
  });

  Future<Result<String, VideoExportFailure>> finishSession({
    required String sessionId,
  });

  Future<void> cancelSession({required String sessionId});

  Future<Result<void, VideoExportFailure>> shareVideoFile({
    required String filePath,
  });

  void dispose();
}

final class SystemVideoExportGateway implements VideoExportGateway {
  static const MethodChannel _channel = MethodChannel(
    'com.ledstudio.app/video_export',
  );

  bool _isDisposed = false;

  @override
  Future<Result<String, VideoExportFailure>> beginSession({
    required int width,
    required int height,
    required int fps,
    required String outputFileName,
  }) async {
    if (_isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    try {
      final sessionId = await _channel.invokeMethod<String>(
        'beginSession',
        <String, Object?>{
          'width': width,
          'height': height,
          'fps': fps,
          'outputFileName': outputFileName,
        },
      );
      if (_isDisposed || sessionId == null || sessionId.isEmpty) {
        return const Err(ExportEncoderUnavailable());
      }
      return Ok(sessionId);
    } on MissingPluginException {
      return const Err(ExportEncoderUnavailable());
    } on PlatformException catch (error) {
      return Err(_mapPlatformException(error));
    }
  }

  @override
  Future<Result<void, VideoExportFailure>> appendRgbaFrame({
    required String sessionId,
    required Uint8List rgbaBytes,
  }) async {
    if (_isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    try {
      await _channel.invokeMethod<void>(
        'appendRgbaFrame',
        <String, Object?>{
          'sessionId': sessionId,
          'rgbaBytes': rgbaBytes,
        },
      );
      return const Ok(null);
    } on MissingPluginException {
      return const Err(ExportEncoderUnavailable());
    } on PlatformException catch (error) {
      return Err(_mapPlatformException(error));
    }
  }

  @override
  Future<Result<String, VideoExportFailure>> finishSession({
    required String sessionId,
  }) async {
    if (_isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    try {
      final filePath = await _channel.invokeMethod<String>(
        'finishSession',
        <String, Object?>{'sessionId': sessionId},
      );
      if (_isDisposed || filePath == null || filePath.isEmpty) {
        return const Err(ExportEncoderUnavailable());
      }
      return Ok(filePath);
    } on MissingPluginException {
      return const Err(ExportEncoderUnavailable());
    } on PlatformException catch (error) {
      return Err(_mapPlatformException(error));
    }
  }

  @override
  Future<void> cancelSession({required String sessionId}) async {
    if (_isDisposed) return;
    try {
      await _channel.invokeMethod<void>(
        'cancelSession',
        <String, Object?>{'sessionId': sessionId},
      );
    } on MissingPluginException {
      // Safe graceful no-op when native channel is absent.
    } on PlatformException {
      // Best-effort temp file cleanup only.
    }
  }

  @override
  Future<Result<void, VideoExportFailure>> shareVideoFile({
    required String filePath,
  }) async {
    if (_isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    try {
      await _channel.invokeMethod<void>(
        'shareVideoFile',
        <String, Object?>{'filePath': filePath},
      );
      return const Ok(null);
    } on MissingPluginException {
      return const Err(ExportEncoderUnavailable());
    } on PlatformException catch (error) {
      return Err(_mapPlatformException(error));
    }
  }

  VideoExportFailure _mapPlatformException(PlatformException error) {
    return switch (error.code) {
      'storage_insufficient' => const ExportStorageInsufficient(),
      'cancelled' => const ExportCancelled(),
      _ => const ExportEncoderUnavailable(),
    };
  }

  @override
  void dispose() {
    _isDisposed = true;
  }
}

final class FakeVideoExportGateway implements VideoExportGateway {
  FakeVideoExportGateway({
    this.beginOutcome = const Ok<String, VideoExportFailure>('session-1'),
    this.appendOutcome = const Ok<void, VideoExportFailure>(null),
    this.finishOutcome =
        const Ok<String, VideoExportFailure>('/tmp/led_banner.mp4'),
    this.shareOutcome = const Ok<void, VideoExportFailure>(null),
    this.frameGate,
    this.failAppendOnFrame,
  });

  Result<String, VideoExportFailure> beginOutcome;
  Result<void, VideoExportFailure> appendOutcome;
  Result<String, VideoExportFailure> finishOutcome;
  Result<void, VideoExportFailure> shareOutcome;
  Completer<void>? frameGate;
  int? failAppendOnFrame;

  int beginCount = 0;
  final List<Uint8List> appendedFrames = <Uint8List>[];
  int finishCount = 0;
  int cancelCount = 0;
  int shareCount = 0;
  Map<String, Object?>? lastBeginArgs;
  String? lastCancelledSessionId;
  String? lastFinishedSessionId;
  String? lastSharedPath;
  bool isDisposed = false;

  @override
  Future<Result<String, VideoExportFailure>> beginSession({
    required int width,
    required int height,
    required int fps,
    required String outputFileName,
  }) async {
    if (isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    beginCount++;
    lastBeginArgs = <String, Object?>{
      'width': width,
      'height': height,
      'fps': fps,
      'outputFileName': outputFileName,
    };
    return beginOutcome;
  }

  @override
  Future<Result<void, VideoExportFailure>> appendRgbaFrame({
    required String sessionId,
    required Uint8List rgbaBytes,
  }) async {
    if (isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    final pendingGate = frameGate;
    if (pendingGate != null && !pendingGate.isCompleted) {
      await pendingGate.future;
    }
    if (isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    final frameIndex = appendedFrames.length + 1;
    if (failAppendOnFrame != null) {
      if (frameIndex == failAppendOnFrame) {
        return switch (appendOutcome) {
          Err() => appendOutcome,
          Ok() => const Err(ExportStorageInsufficient()),
        };
      }
      appendedFrames.add(rgbaBytes);
      return const Ok(null);
    }
    if (appendOutcome case Err()) {
      return appendOutcome;
    }
    appendedFrames.add(rgbaBytes);
    return appendOutcome;
  }

  @override
  Future<Result<String, VideoExportFailure>> finishSession({
    required String sessionId,
  }) async {
    if (isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    finishCount++;
    lastFinishedSessionId = sessionId;
    return finishOutcome;
  }

  @override
  Future<void> cancelSession({required String sessionId}) async {
    cancelCount++;
    lastCancelledSessionId = sessionId;
  }

  @override
  Future<Result<void, VideoExportFailure>> shareVideoFile({
    required String filePath,
  }) async {
    if (isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    shareCount++;
    lastSharedPath = filePath;
    return shareOutcome;
  }

  @override
  void dispose() {
    isDisposed = true;
  }
}

final videoExportGatewayProvider = Provider<VideoExportGateway>(
  (ref) => throw UnimplementedError(
    'Override videoExportGatewayProvider in bootstrap',
  ),
);
