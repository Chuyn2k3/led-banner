import 'dart:async';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/export/presentation/video_export_notifier.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/rendering/glyph_matrix_rasterizer.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/services/export/video_export_gateway.dart';

final class _RecordedRenderCall {
  const _RecordedRenderCall({
    required this.resolution,
    required this.elapsedSeconds,
    required this.includeWatermark,
    required this.hasCachedStrip,
  });

  final VideoExportResolution resolution;
  final double elapsedSeconds;
  final bool includeWatermark;
  final bool hasCachedStrip;
}

final class _FakeOffscreenFrameRenderer implements OffscreenFrameRenderer {
  final List<_RecordedRenderCall> calls = <_RecordedRenderCall>[];
  StateError? errorToThrow;

  @override
  Future<Uint8List> renderFrame({
    required BannerConfig config,
    required ShaderBundle? shaders,
    required VideoExportResolution resolution,
    required double elapsedSeconds,
    required bool includeWatermark,
    RasterizedGlyphStrip? cachedStrip,
    ui.FragmentShader? cachedShader,
  }) async {
    final error = errorToThrow;
    if (error != null) {
      throw error;
    }
    calls.add(
      _RecordedRenderCall(
        resolution: resolution,
        elapsedSeconds: elapsedSeconds,
        includeWatermark: includeWatermark,
        hasCachedStrip: cachedStrip != null,
      ),
    );
    return Uint8List.fromList(const <int>[1, 2, 3, 4]);
  }
}

final class _ExportTestHarness {
  _ExportTestHarness._({
    required this.nowUtc,
    required this.gateway,
    required this.renderer,
    required this.config,
    required this.clock,
    required this.container,
  });

  factory _ExportTestHarness.create() {
    final nowUtc = DateTime.utc(2026, 7, 1, 14, 30);
    final clock = Clock(() => nowUtc);
    final gateway = FakeVideoExportGateway();
    final renderer = _FakeOffscreenFrameRenderer();
    final config = BannerConfig.initial().copyWith(
      cues: const <CueItem>[CueItem(id: '1', text: 'STAGE LIVE')],
    );
    final container = ProviderContainer(
      overrides: [
        videoExportGatewayProvider.overrideWithValue(gateway),
        offscreenFrameRendererProvider.overrideWithValue(renderer),
        clockProvider.overrideWithValue(clock),
      ],
    );
    return _ExportTestHarness._(
      nowUtc: nowUtc,
      gateway: gateway,
      renderer: renderer,
      config: config,
      clock: clock,
      container: container,
    );
  }

  final DateTime nowUtc;
  final FakeVideoExportGateway gateway;
  final _FakeOffscreenFrameRenderer renderer;
  final BannerConfig config;
  final Clock clock;
  final ProviderContainer container;

  VideoExportNotifier get notifier =>
      container.read(videoExportProvider.notifier);

  VideoExportState get state => container.read(videoExportProvider);
}

_ExportTestHarness _createHarness() {
  final harness = _ExportTestHarness.create();
  addTearDown(harness.container.dispose);
  return harness;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SystemVideoExportGateway', () {
    const channel = MethodChannel('com.ledstudio.app/video_export');

    test(
      'maps MissingPluginException and PlatformException codes safely',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final gateway = SystemVideoExportGateway();
        addTearDown(gateway.dispose);

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw MissingPluginException('missing'),
        );
        expect(
          await gateway.beginSession(
            width: 1280,
            height: 720,
            fps: 60,
            outputFileName: 'test.mp4',
          ),
          const Err<String, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(
          await gateway.appendRgbaFrame(
            sessionId: 's1',
            rgbaBytes: Uint8List(4),
          ),
          const Err<void, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(
          await gateway.finishSession(sessionId: 's1'),
          const Err<String, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(
          await gateway.shareVideoFile(filePath: '/tmp/test.mp4'),
          const Err<void, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        await gateway.cancelSession(sessionId: 's1');

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw PlatformException(code: 'storage_insufficient'),
        );
        expect(
          await gateway.appendRgbaFrame(
            sessionId: 's1',
            rgbaBytes: Uint8List(4),
          ),
          const Err<void, VideoExportFailure>(ExportStorageInsufficient()),
        );

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw PlatformException(code: 'cancelled'),
        );
        expect(
          await gateway.finishSession(sessionId: 's1'),
          const Err<String, VideoExportFailure>(ExportCancelled()),
        );
        await gateway.cancelSession(sessionId: 's1');

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw PlatformException(code: 'unknown_codec_err'),
        );
        expect(
          await gateway.beginSession(
            width: 1280,
            height: 720,
            fps: 60,
            outputFileName: 'test.mp4',
          ),
          const Err<String, VideoExportFailure>(ExportEncoderUnavailable()),
        );
      },
    );

    test(
      'forwards expected method arguments and respects dispose()',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final recordedCalls = <MethodCall>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          recordedCalls.add(call);
          return switch (call.method) {
            'beginSession' => 'session-42',
            'finishSession' => '/tmp/final.mp4',
            _ => null,
          };
        });

        final gateway = SystemVideoExportGateway();
        final frameBytes = Uint8List.fromList(const <int>[10, 20, 30, 255]);

        expect(
          await gateway.beginSession(
            width: 1920,
            height: 1080,
            fps: 60,
            outputFileName: 'pro.mp4',
          ),
          const Ok<String, VideoExportFailure>('session-42'),
        );
        expect(
          await gateway.appendRgbaFrame(
            sessionId: 'session-42',
            rgbaBytes: frameBytes,
          ),
          const Ok<void, VideoExportFailure>(null),
        );
        expect(
          await gateway.finishSession(sessionId: 'session-42'),
          const Ok<String, VideoExportFailure>('/tmp/final.mp4'),
        );
        await gateway.cancelSession(sessionId: 'session-42');
        expect(
          await gateway.shareVideoFile(filePath: '/tmp/final.mp4'),
          const Ok<void, VideoExportFailure>(null),
        );

        expect(recordedCalls, hasLength(5));
        expect(recordedCalls[0].method, 'beginSession');
        expect(recordedCalls[0].arguments, <String, Object?>{
          'width': 1920,
          'height': 1080,
          'fps': 60,
          'outputFileName': 'pro.mp4',
        });
        expect(recordedCalls[1].method, 'appendRgbaFrame');
        expect(recordedCalls[1].arguments, <String, Object?>{
          'sessionId': 'session-42',
          'rgbaBytes': frameBytes,
        });
        expect(recordedCalls[2].method, 'finishSession');
        expect(
          recordedCalls[2].arguments,
          <String, Object?>{'sessionId': 'session-42'},
        );
        expect(recordedCalls[3].method, 'cancelSession');
        expect(
          recordedCalls[3].arguments,
          <String, Object?>{'sessionId': 'session-42'},
        );
        expect(recordedCalls[4].method, 'shareVideoFile');
        expect(
          recordedCalls[4].arguments,
          <String, Object?>{'filePath': '/tmp/final.mp4'},
        );

        gateway.dispose();
        expect(
          await gateway.beginSession(
            width: 1280,
            height: 720,
            fps: 60,
            outputFileName: 'after_dispose.mp4',
          ),
          const Err<String, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(recordedCalls, hasLength(5));
      },
    );
  });

  group('FakeVideoExportGateway', () {
    test(
      'rejects appendRgbaFrame and finishSession for unknown or cancelled sessions',
      () async {
        final gateway = FakeVideoExportGateway();
        addTearDown(gateway.dispose);

        expect(
          await gateway.appendRgbaFrame(
            sessionId: 'unknown',
            rgbaBytes: Uint8List(4),
          ),
          const Err<void, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(
          await gateway.finishSession(sessionId: 'unknown'),
          const Err<String, VideoExportFailure>(ExportEncoderUnavailable()),
        );

        final session = await gateway.beginSession(
          width: 1280,
          height: 720,
          fps: 60,
          outputFileName: 'a.mp4',
        );
        expect(session, const Ok<String, VideoExportFailure>('session-1'));
        await gateway.cancelSession(sessionId: 'session-1');

        expect(
          await gateway.appendRgbaFrame(
            sessionId: 'session-1',
            rgbaBytes: Uint8List(4),
          ),
          const Err<void, VideoExportFailure>(ExportCancelled()),
        );
        expect(
          await gateway.finishSession(sessionId: 'session-1'),
          const Err<String, VideoExportFailure>(ExportCancelled()),
        );
      },
    );
  });

  group('VideoExportState', () {
    test('supports copyWith clearOutput/clearFailure and value equality', () {
      const a = VideoExportState.idle();
      const b = VideoExportState(
        phase: VideoExportPhase.idle,
        resolution: VideoExportResolution.hd720p,
        progress: 0,
      );
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));

      final withValues = a.copyWith(
        phase: VideoExportPhase.failed,
        resolution: VideoExportResolution.fullHd1080p,
        progress: 0.5,
        outputFilePath: '/tmp/out.mp4',
        failure: const ExportStorageInsufficient(),
      );
      expect(withValues, isNot(equals(a)));

      final cleared = withValues.copyWith(
        phase: VideoExportPhase.idle,
        resolution: VideoExportResolution.hd720p,
        progress: 0,
        clearOutput: true,
        clearFailure: true,
      );
      expect(cleared, equals(a));
    });
  });

  group('VideoExportNotifier', () {
    test(
      'exports hd720p (Free) with 6 frames, 1/60s dt steps, scaled progress, watermark true, and shares output',
      () async {
        final harness = _createHarness();
        final progressLog = <double>[];
        harness.container.listen(
          videoExportProvider,
          (_, next) => progressLog.add(next.progress),
        );

        final result = await harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.hd720p,
          isPro: false,
          frameCount: 6,
        );

        expect(
          result,
          const Ok<String, VideoExportFailure>('/tmp/led_banner.mp4'),
        );
        expect(harness.gateway.beginCount, 1);
        expect(harness.gateway.lastBeginArgs, <String, Object?>{
          'width': 1280,
          'height': 720,
          'fps': 60,
          'outputFileName':
              'led_banner_${harness.nowUtc.millisecondsSinceEpoch}.mp4',
        });
        expect(harness.gateway.appendedFrames, hasLength(6));
        expect(harness.gateway.finishCount, 1);
        expect(harness.gateway.cancelCount, 0);

        expect(harness.renderer.calls, hasLength(6));
        for (var i = 0; i < 6; i++) {
          expect(
            harness.renderer.calls[i].resolution,
            VideoExportResolution.hd720p,
          );
          expect(harness.renderer.calls[i].includeWatermark, isTrue);
          expect(harness.renderer.calls[i].hasCachedStrip, isTrue);
          expect(
            harness.renderer.calls[i].elapsedSeconds,
            closeTo(i / 60.0, 1e-9),
          );
        }

        // Loop progress stays below 1.0 until finishSession succeeds.
        expect(progressLog.first, 0.0);
        expect(progressLog[progressLog.length - 2], closeTo(0.95, 1e-9));
        expect(progressLog.last, 1.0);

        expect(harness.state.phase, VideoExportPhase.completed);
        expect(harness.state.progress, 1.0);
        expect(harness.state.outputFilePath, '/tmp/led_banner.mp4');
        expect(harness.state.failure, isNull);

        final shareResult = await harness.notifier.shareExportedVideo();
        expect(shareResult, const Ok<void, VideoExportFailure>(null));
        expect(harness.gateway.shareCount, 1);
        expect(harness.gateway.lastSharedPath, '/tmp/led_banner.mp4');
      },
    );

    test(
      'exports fullHd1080p (Pro) at 1920x1080 with includeWatermark false',
      () async {
        final harness = _createHarness();
        final result = await harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.fullHd1080p,
          isPro: true,
          frameCount: 4,
        );

        expect(
          result,
          const Ok<String, VideoExportFailure>('/tmp/led_banner.mp4'),
        );
        expect(harness.gateway.lastBeginArgs?['width'], 1920);
        expect(harness.gateway.lastBeginArgs?['height'], 1080);
        expect(harness.renderer.calls, hasLength(4));
        for (final call in harness.renderer.calls) {
          expect(call.resolution, VideoExportResolution.fullHd1080p);
          expect(call.includeWatermark, isFalse);
        }
        expect(harness.state.resolution, VideoExportResolution.fullHd1080p);
      },
    );

    test(
      'downgrades non-Pro requesting fullHd1080p to hd720p with watermark true',
      () async {
        final harness = _createHarness();
        final result = await harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.fullHd1080p,
          isPro: false,
          frameCount: 3,
        );

        expect(
          result,
          const Ok<String, VideoExportFailure>('/tmp/led_banner.mp4'),
        );
        expect(harness.gateway.lastBeginArgs?['width'], 1280);
        expect(harness.gateway.lastBeginArgs?['height'], 720);
        expect(harness.renderer.calls, hasLength(3));
        for (final call in harness.renderer.calls) {
          expect(call.resolution, VideoExportResolution.hd720p);
          expect(call.includeWatermark, isTrue);
        }
        expect(harness.state.resolution, VideoExportResolution.hd720p);
      },
    );

    test(
      'cancelExport mid-loop aborts deterministically via Completer, invokes cancelSession, and sets phase cancelled',
      () async {
        final harness = _createHarness();
        final frame1Started = Completer<void>();
        final frameGate = Completer<void>();
        harness.gateway
          ..frameGate = frameGate
          ..onAppendFrameStarted = (frameIndex) {
            if (frameIndex == 1 && !frame1Started.isCompleted) {
              frame1Started.complete();
            }
          };

        final pendingExport = harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.hd720p,
          isPro: false,
          frameCount: 10,
        );

        await frame1Started.future;
        expect(harness.state.phase, VideoExportPhase.exporting);

        // selectResolution and concurrent exportBanner are rejected while exporting.
        harness.notifier.selectResolution(VideoExportResolution.fullHd1080p);
        expect(harness.state.resolution, VideoExportResolution.hd720p);
        final concurrentResult = await harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.hd720p,
          isPro: false,
          frameCount: 2,
        );
        expect(
          concurrentResult,
          const Err<String, VideoExportFailure>(ExportCancelled()),
        );
        expect(harness.gateway.beginCount, 1);

        await harness.notifier.cancelExport();
        expect(harness.gateway.cancelCount, 1);

        frameGate.complete();
        final result = await pendingExport;

        expect(
          result,
          const Err<String, VideoExportFailure>(ExportCancelled()),
        );
        expect(harness.gateway.finishCount, 0);
        expect(harness.gateway.cancelCount, 1);
        expect(harness.state.phase, VideoExportPhase.cancelled);
        expect(harness.state.progress, 0.0);
      },
    );

    test(
      'ExportStorageInsufficient on frame 3 aborts loop, invokes cancelSession, and sets failed state',
      () async {
        final harness = _createHarness();
        harness.gateway.failAppendOnFrame = 3;

        final result = await harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.hd720p,
          isPro: false,
          frameCount: 10,
        );

        expect(
          result,
          const Err<String, VideoExportFailure>(ExportStorageInsufficient()),
        );
        expect(harness.renderer.calls, hasLength(3));
        expect(harness.gateway.appendedFrames, hasLength(2));
        expect(harness.gateway.cancelCount, 1);
        expect(harness.gateway.finishCount, 0);
        expect(harness.state.phase, VideoExportPhase.failed);
        expect(harness.state.failure, const ExportStorageInsufficient());

        harness.notifier.reset();
        expect(harness.state.phase, VideoExportPhase.idle);
        expect(harness.state.failure, isNull);
      },
    );

    test(
      'renderer throw transitions to failed, cancels active session, and allows retry',
      () async {
        final harness = _createHarness();
        harness.renderer.errorToThrow = StateError('GPU surface lost');

        final failedResult = await harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.hd720p,
          isPro: false,
          frameCount: 4,
        );

        expect(
          failedResult,
          const Err<String, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(harness.gateway.cancelCount, 1);
        expect(harness.gateway.finishCount, 0);
        expect(harness.state.phase, VideoExportPhase.failed);
        expect(harness.state.failure, const ExportEncoderUnavailable());

        // Subsequent export succeeds cleanly instead of staying wedged.
        harness.renderer.errorToThrow = null;
        final retryResult = await harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.hd720p,
          isPro: true,
          frameCount: 2,
        );
        expect(
          retryResult,
          const Ok<String, VideoExportFailure>('/tmp/led_banner.mp4'),
        );
        expect(harness.state.phase, VideoExportPhase.completed);
      },
    );

    test(
      'handles beginSession failure, invalid frameCount, and finishSession failure',
      () async {
        final harness = _createHarness();

        final invalidFrames = await harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.hd720p,
          isPro: true,
          frameCount: 0,
        );
        expect(
          invalidFrames,
          const Err<String, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(harness.gateway.beginCount, 0);

        harness.gateway.beginOutcome = const Err<String, VideoExportFailure>(
          ExportStorageInsufficient(),
        );
        final beginFailed = await harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.hd720p,
          isPro: true,
          frameCount: 2,
        );
        expect(
          beginFailed,
          const Err<String, VideoExportFailure>(ExportStorageInsufficient()),
        );
        expect(harness.state.phase, VideoExportPhase.failed);
        expect(harness.state.failure, const ExportStorageInsufficient());

        harness.gateway
          ..beginOutcome = const Ok<String, VideoExportFailure>('session-2')
          ..finishOutcome = const Err<String, VideoExportFailure>(
            ExportEncoderUnavailable(),
          );
        final finishFailed = await harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.hd720p,
          isPro: true,
          frameCount: 2,
        );
        expect(
          finishFailed,
          const Err<String, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(harness.gateway.finishCount, 1);
        expect(harness.gateway.cancelCount, 1);
        expect(harness.state.phase, VideoExportPhase.failed);
      },
    );

    test(
      'shareExportedVideo handles missing outputFilePath and gateway Err',
      () async {
        final harness = _createHarness();

        expect(
          await harness.notifier.shareExportedVideo(),
          const Err<void, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(harness.gateway.shareCount, 0);

        final exportResult = await harness.notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.hd720p,
          isPro: true,
          frameCount: 1,
        );
        expect(
          exportResult,
          const Ok<String, VideoExportFailure>('/tmp/led_banner.mp4'),
        );

        harness.gateway.shareOutcome = const Err<void, VideoExportFailure>(
          ExportEncoderUnavailable(),
        );
        expect(
          await harness.notifier.shareExportedVideo(),
          const Err<void, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(harness.gateway.shareCount, 1);
      },
    );

    test(
      'disposing ProviderContainer mid-export cancels session and post-dispose calls are safe',
      () async {
        final harness = _createHarness();
        final frame1Started = Completer<void>();
        final frameGate = Completer<void>();
        harness.gateway
          ..frameGate = frameGate
          ..onAppendFrameStarted = (frameIndex) {
            if (frameIndex == 1 && !frame1Started.isCompleted) {
              frame1Started.complete();
            }
          };

        final notifier = harness.notifier;
        final pendingExport = notifier.exportBanner(
          config: harness.config,
          resolution: VideoExportResolution.hd720p,
          isPro: false,
          frameCount: 5,
        );

        await frame1Started.future;
        harness.container.dispose();
        expect(harness.gateway.cancelCount, 1);

        frameGate.complete();
        final result = await pendingExport;
        expect(
          result,
          const Err<String, VideoExportFailure>(ExportCancelled()),
        );

        // Calling notifier methods after container.dispose() does not throw.
        notifier.selectResolution(VideoExportResolution.fullHd1080p);
        await notifier.cancelExport();
        notifier.reset();
        expect(
          await notifier.exportBanner(
            config: harness.config,
            resolution: VideoExportResolution.hd720p,
            isPro: true,
            frameCount: 1,
          ),
          const Err<String, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(
          await notifier.shareExportedVideo(),
          const Err<void, VideoExportFailure>(ExportEncoderUnavailable()),
        );
      },
    );
  });

  group('SystemOffscreenFrameRenderer', () {
    test(
      'renders 1 hd720p frame with watermark and returns width * height * 4 RGBA bytes',
      () async {
        final shaders = await ShaderBundle.load();
        const renderer = SystemOffscreenFrameRenderer();
        final config = BannerConfig.initial().copyWith(
          cues: const <CueItem>[CueItem(id: '1', text: 'OFFSCREEN MP4')],
        );
        final strip = await GlyphMatrixRasterizer.rasterize(
          text: config.activeText,
          matrixRows: 20,
          fontWeight: FontWeight.w800,
        );
        final shader = shaders.shaderFor(config.surfaceType);

        try {
          final bytes = await renderer.renderFrame(
            config: config,
            shaders: shaders,
            resolution: VideoExportResolution.hd720p,
            elapsedSeconds: 0.25,
            includeWatermark: true,
            cachedStrip: strip,
            cachedShader: shader,
          );
          expect(bytes.length, 1280 * 720 * 4);
        } finally {
          shader.dispose();
          strip.dispose();
        }
      },
    );

    test(
      'renders empty/whitespace text without crashing and disposes internal resources',
      () async {
        final shaders = await ShaderBundle.load();
        const renderer = SystemOffscreenFrameRenderer();
        final config = BannerConfig.initial().copyWith(
          cues: const <CueItem>[CueItem(id: '1', text: '   ')],
          scrollDirection: ScrollDirection.right,
        );

        final bytes = await renderer.renderFrame(
          config: config,
          shaders: shaders,
          resolution: VideoExportResolution.hd720p,
          elapsedSeconds: 0.5,
          includeWatermark: false,
        );
        expect(bytes.length, 1280 * 720 * 4);
      },
    );

    test(
      'binds shader uniforms without RangeError across all 4 LedSurfaceType shaders',
      () async {
        final shaders = await ShaderBundle.load();
        const renderer = SystemOffscreenFrameRenderer();

        for (final surface in LedSurfaceType.values) {
          for (final dotShape in DotMaskShape.values) {
            if (surface != LedSurfaceType.dotMask &&
                dotShape != DotMaskShape.diamond) {
              continue;
            }
            final config = BannerConfig.initial().copyWith(
              cues: const <CueItem>[CueItem(id: '1', text: 'UNIFORM TEST')],
              surfaceType: surface,
              dotMaskShape: dotShape,
              isMirrored: true,
            );
            final bytes = await renderer.renderFrame(
              config: config,
              shaders: shaders,
              resolution: VideoExportResolution.hd720p,
              elapsedSeconds: 0.1,
              includeWatermark: true,
            );
            expect(bytes.length, 1280 * 720 * 4);
          }
        }
      },
    );
  });
}
