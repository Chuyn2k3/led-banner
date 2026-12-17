import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:meta/meta.dart';

/// Typed failures produced by [VideoExportGateway] operations.
@immutable
sealed class VideoExportFailure extends Failure {
  /// Creates a [VideoExportFailure] with a stable diagnostic [code].
  const VideoExportFailure(super.code);
}

/// Device storage ran out while writing or finalizing the MP4 export.
final class ExportStorageInsufficient extends VideoExportFailure {
  /// Creates an [ExportStorageInsufficient] failure.
  const ExportStorageInsufficient() : super('storage_insufficient');
}

/// The export was cancelled before completion.
final class ExportCancelled extends VideoExportFailure {
  /// Creates an [ExportCancelled] failure.
  const ExportCancelled() : super('export_cancelled');
}

/// The platform video encoder or share service is unavailable or failed.
final class ExportEncoderUnavailable extends VideoExportFailure {
  /// Creates an [ExportEncoderUnavailable] failure.
  const ExportEncoderUnavailable() : super('encoder_unavailable');
}

/// Target MP4 video export resolutions.
enum VideoExportResolution {
  /// 720p HD export (`1280x720`), available to all users.
  hd720p(width: 1280, height: 720),

  /// 1080p Full HD export (`1920x1080`), gated behind Pro entitlement.
  fullHd1080p(width: 1920, height: 1080);

  const VideoExportResolution({
    required this.width,
    required this.height,
  });

  /// Frame width in physical pixels.
  final int width;

  /// Frame height in physical pixels.
  final int height;
}

/// Hardware offscreen MP4 encoding and native share-sheet gateway.
abstract interface class VideoExportGateway {
  /// Opens a new hardware encoding session and returns its session identifier.
  @useResult
  Future<Result<String, VideoExportFailure>> beginSession({
    required int width,
    required int height,
    required int fps,
    required String outputFileName,
  });

  /// Appends a single `rawRgba` frame buffer to an active [sessionId].
  @useResult
  Future<Result<void, VideoExportFailure>> appendRgbaFrame({
    required String sessionId,
    required Uint8List rgbaBytes,
  });

  /// Finalizes [sessionId] and returns the output MP4 file path.
  @useResult
  Future<Result<String, VideoExportFailure>> finishSession({
    required String sessionId,
  });

  /// Cancels [sessionId] and deletes any temporary `.mp4.part` artifacts.
  Future<void> cancelSession({required String sessionId});

  /// Opens the platform share sheet for the exported video at [filePath].
  @useResult
  Future<Result<void, VideoExportFailure>> shareVideoFile({
    required String filePath,
  });

  /// Releases gateway resources and rejects future encoding calls.
  void dispose();
}

/// MethodChannel-backed [VideoExportGateway] for iOS/Android encoders.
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
    } on MissingPluginException catch (error, stackTrace) {
      debugPrint('[VideoExportGateway] $error\n$stackTrace');
      return const Err(ExportEncoderUnavailable());
    } on PlatformException catch (error, stackTrace) {
      debugPrint('[VideoExportGateway] $error\n$stackTrace');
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
    } on MissingPluginException catch (error, stackTrace) {
      debugPrint('[VideoExportGateway] $error\n$stackTrace');
      return const Err(ExportEncoderUnavailable());
    } on PlatformException catch (error, stackTrace) {
      debugPrint('[VideoExportGateway] $error\n$stackTrace');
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
    } on MissingPluginException catch (error, stackTrace) {
      debugPrint('[VideoExportGateway] $error\n$stackTrace');
      return const Err(ExportEncoderUnavailable());
    } on PlatformException catch (error, stackTrace) {
      debugPrint('[VideoExportGateway] $error\n$stackTrace');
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
    } on MissingPluginException catch (error, stackTrace) {
      debugPrint('[VideoExportGateway] $error\n$stackTrace');
    } on PlatformException catch (error, stackTrace) {
      debugPrint('[VideoExportGateway] $error\n$stackTrace');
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
    } on MissingPluginException catch (error, stackTrace) {
      debugPrint('[VideoExportGateway] $error\n$stackTrace');
      return const Err(ExportEncoderUnavailable());
    } on PlatformException catch (error, stackTrace) {
      debugPrint('[VideoExportGateway] $error\n$stackTrace');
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

/// Deterministic in-memory [VideoExportGateway] fake for tests.
final class FakeVideoExportGateway implements VideoExportGateway {
  /// Creates a configurable [FakeVideoExportGateway].
  FakeVideoExportGateway({
    this.beginOutcome = const Ok<String, VideoExportFailure>('session-1'),
    this.appendOutcome = const Ok<void, VideoExportFailure>(null),
    this.finishOutcome =
        const Ok<String, VideoExportFailure>('/tmp/led_banner.mp4'),
    this.shareOutcome = const Ok<void, VideoExportFailure>(null),
    this.beginGate,
    this.frameGate,
    this.finishGate,
    this.failAppendOnFrame,
    this.onAppendFrameStarted,
  });

  /// Result returned by [beginSession].
  Result<String, VideoExportFailure> beginOutcome;

  /// Result returned by [appendRgbaFrame] (or on [failAppendOnFrame] when set).
  Result<void, VideoExportFailure> appendOutcome;

  /// Result returned by [finishSession].
  Result<String, VideoExportFailure> finishOutcome;

  /// Result returned by [shareVideoFile].
  Result<void, VideoExportFailure> shareOutcome;

  /// Optional async gate awaited inside [beginSession].
  Completer<void>? beginGate;

  /// Optional async gate awaited inside [appendRgbaFrame].
  Completer<void>? frameGate;

  /// Optional async gate awaited inside [finishSession].
  Completer<void>? finishGate;

  /// Optional 1-indexed frame on which [appendRgbaFrame] fails.
  int? failAppendOnFrame;

  /// Optional hook invoked right as a 1-indexed frame append starts.
  void Function(int frameIndex)? onAppendFrameStarted;

  final Set<String> _activeSessionIds = <String>{};
  final Set<String> _closedSessionIds = <String>{};

  /// Number of [beginSession] invocations.
  int beginCount = 0;

  /// Frame byte buffers successfully appended to active sessions.
  final List<Uint8List> appendedFrames = <Uint8List>[];

  /// Number of [finishSession] invocations on active sessions.
  int finishCount = 0;

  /// Number of [cancelSession] invocations.
  int cancelCount = 0;

  /// Number of [shareVideoFile] invocations.
  int shareCount = 0;

  /// Arguments passed to the most recent [beginSession] call.
  Map<String, Object?>? lastBeginArgs;

  /// Session ID passed to the most recent [cancelSession] call.
  String? lastCancelledSessionId;

  /// Session ID passed to the most recent [finishSession] call.
  String? lastFinishedSessionId;

  /// File path passed to the most recent [shareVideoFile] call.
  String? lastSharedPath;

  /// Whether [dispose] has been called.
  bool isDisposed = false;

  /// Unmodifiable view of currently active session IDs.
  Set<String> get activeSessionIds =>
      Set<String>.unmodifiable(_activeSessionIds);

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
    await _awaitGateIfPending(beginGate);
    if (isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    if (beginOutcome case Ok(:final value)) {
      _closedSessionIds.remove(value);
      _activeSessionIds.add(value);
    }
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
    final preGateError = _validateActiveSession(sessionId);
    if (preGateError != null) {
      return Err(preGateError);
    }

    final frameIndex = appendedFrames.length + 1;
    onAppendFrameStarted?.call(frameIndex);
    await _awaitGateIfPending(frameGate);
    if (isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }

    final postGateError = _validateActiveSession(sessionId);
    if (postGateError != null) {
      return Err(postGateError);
    }

    final targetFailFrame = failAppendOnFrame;
    if (targetFailFrame != null) {
      if (frameIndex == targetFailFrame) {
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
    await _awaitGateIfPending(finishGate);
    if (isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    final sessionError = _validateActiveSession(sessionId);
    if (sessionError != null) {
      return Err(sessionError);
    }

    finishCount++;
    lastFinishedSessionId = sessionId;
    _activeSessionIds.remove(sessionId);
    _closedSessionIds.add(sessionId);
    return finishOutcome;
  }

  @override
  Future<void> cancelSession({required String sessionId}) async {
    cancelCount++;
    lastCancelledSessionId = sessionId;
    _activeSessionIds.remove(sessionId);
    _closedSessionIds.add(sessionId);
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
    _activeSessionIds.clear();
  }

  VideoExportFailure? _validateActiveSession(String sessionId) {
    if (_activeSessionIds.contains(sessionId)) {
      return null;
    }
    if (_closedSessionIds.contains(sessionId)) {
      return const ExportCancelled();
    }
    return const ExportEncoderUnavailable();
  }

  Future<void> _awaitGateIfPending(Completer<void>? gate) async {
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
  }
}

/// DI provider for [VideoExportGateway], overridden at app bootstrap.
final videoExportGatewayProvider = Provider<VideoExportGateway>(
  (ref) => throw UnimplementedError(
    'Override videoExportGatewayProvider in bootstrap',
  ),
);
