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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SystemVideoExportGateway', () {
    const channel = MethodChannel('com.ledstudio.app/video_export');

    test(
      'maps MissingPluginException, PlatformException codes, and happy-path calls',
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
        // cancelSession swallows MissingPluginException safely.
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
        // cancelSession swallows PlatformException safely.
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

        final recordedCalls = <MethodCall>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          recordedCalls.add(call);
          return switch (call.method) {
            'beginSession' => 'session-42',
            'finishSession' => '/tmp/final.mp4',
            _ => null,
          };
        });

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
            rgbaBytes: Uint8List.fromList(const <int>[10, 20, 30, 255]),
          ),
          const Ok<void, VideoExportFailure>(null),
        );
        expect(
          await gateway.finishSession(sessionId: 'session-42'),
          const Ok<String, VideoExportFailure>('/tmp/final.mp4'),
        );
        expect(
          await gateway.shareVideoFile(filePath: '/tmp/final.mp4'),
          const Ok<void, VideoExportFailure>(null),
        );
        expect(
          recordedCalls.map((c) => c.method).toList(),
          <String>[
            'beginSession',
            'appendRgbaFrame',
            'finishSession',
            'shareVideoFile',
          ],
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
    late DateTime nowUtc;
    late Clock clock;
    late FakeVideoExportGateway gateway;
    late _FakeOffscreenFrameRenderer renderer;
    late ProviderContainer container;
    late BannerConfig config;

    setUp(() {
      nowUtc = DateTime.utc(2026, 7, 1, 14, 30);
      clock = Clock(() => nowUtc);
      gateway = FakeVideoExportGateway();
      renderer = _FakeOffscreenFrameRenderer();
      config = BannerConfig.initial().copyWith(
        cues: const <CueItem>[CueItem(id: '1', text: 'STAGE LIVE')],
      );
      container = ProviderContainer(
        overrides: [
          videoExportGatewayProvider.overrideWithValue(gateway),
          offscreenFrameRendererProvider.overrideWithValue(renderer),
          clockProvider.overrideWithValue(clock),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    test(
      'exports hd720p (Free) with 6 frames, 1/60s dt steps, watermark true, and shares output',
      () async {
        final progressLog = <double>[];
        container.listen(
          videoExportProvider,
          (_, next) => progressLog.add(next.progress),
        );

        final notifier = container.read(videoExportProvider.notifier);
        final result = await notifier.exportBanner(
          config: config,
          resolution: VideoExportResolution.hd720p,
          isPro: false,
          frameCount: 6,
        );

        expect(
          result,
          const Ok<String, VideoExportFailure>('/tmp/led_banner.mp4'),
        );
        expect(gateway.beginCount, 1);
        expect(gateway.lastBeginArgs, <String, Object?>{
          'width': 1280,
          'height': 720,
          'fps': 60,
          'outputFileName': 'led_banner_${nowUtc.millisecondsSinceEpoch}.mp4',
        });
        expect(gateway.appendedFrames, hasLength(6));
        expect(gateway.finishCount, 1);
        expect(gateway.cancelCount, 0);

        expect(renderer.calls, hasLength(6));
        for (var i = 0; i < 6; i++) {
          expect(renderer.calls[i].resolution, VideoExportResolution.hd720p);
          expect(renderer.calls[i].includeWatermark, isTrue);
          expect(renderer.calls[i].hasCachedStrip, isTrue);
          expect(
            renderer.calls[i].elapsedSeconds,
            closeTo(i / 60.0, 1e-9),
          );
        }

        final finalState = container.read(videoExportProvider);
        expect(finalState.phase, VideoExportPhase.completed);
        expect(finalState.progress, 1.0);
        expect(finalState.outputFilePath, '/tmp/led_banner.mp4');
        expect(finalState.failure, isNull);
        expect(progressLog.last, 1.0);

        final shareResult = await notifier.shareExportedVideo();
        expect(shareResult, const Ok<void, VideoExportFailure>(null));
        expect(gateway.shareCount, 1);
        expect(gateway.lastSharedPath, '/tmp/led_banner.mp4');
      },
    );

    test(
      'exports fullHd1080p (Pro) at 1920x1080 with includeWatermark false',
      () async {
        final notifier = container.read(videoExportProvider.notifier);
        final result = await notifier.exportBanner(
          config: config,
          resolution: VideoExportResolution.fullHd1080p,
          isPro: true,
          frameCount: 4,
        );

        expect(
          result,
          const Ok<String, VideoExportFailure>('/tmp/led_banner.mp4'),
        );
        expect(gateway.lastBeginArgs?['width'], 1920);
        expect(gateway.lastBeginArgs?['height'], 1080);
        expect(renderer.calls, hasLength(4));
        for (final call in renderer.calls) {
          expect(call.resolution, VideoExportResolution.fullHd1080p);
          expect(call.includeWatermark, isFalse);
        }
        expect(
          container.read(videoExportProvider).resolution,
          VideoExportResolution.fullHd1080p,
        );
      },
    );

    test(
      'downgrades non-Pro requesting fullHd1080p to hd720p with watermark true',
      () async {
        final notifier = container.read(videoExportProvider.notifier);
        final result = await notifier.exportBanner(
          config: config,
          resolution: VideoExportResolution.fullHd1080p,
          isPro: false,
          frameCount: 3,
        );

        expect(
          result,
          const Ok<String, VideoExportFailure>('/tmp/led_banner.mp4'),
        );
        expect(gateway.lastBeginArgs?['width'], 1280);
        expect(gateway.lastBeginArgs?['height'], 720);
        expect(renderer.calls, hasLength(3));
        for (final call in renderer.calls) {
          expect(call.resolution, VideoExportResolution.hd720p);
          expect(call.includeWatermark, isTrue);
        }
        expect(
          container.read(videoExportProvider).resolution,
          VideoExportResolution.hd720p,
        );
      },
    );

    test(
      'cancelExport mid-loop aborts cleanly, invokes cancelSession, and sets phase cancelled',
      () async {
        final gate = Completer<void>();
        gateway.frameGate = gate;

        final notifier = container.read(videoExportProvider.notifier);
        final pendingExport = notifier.exportBanner(
          config: config,
          resolution: VideoExportResolution.hd720p,
          isPro: false,
          frameCount: 10,
        );

        // Allow async export loop to reach frame 1 appendRgbaFrame and block on frameGate.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(
          container.read(videoExportProvider).phase,
          VideoExportPhase.exporting,
        );

        // selectResolution is ignored while exporting.
        notifier.selectResolution(VideoExportResolution.fullHd1080p);
        expect(
          container.read(videoExportProvider).resolution,
          VideoExportResolution.hd720p,
        );

        await notifier.cancelExport();
        expect(gateway.cancelCount, 1);

        gate.complete();
        final result = await pendingExport;

        expect(
          result,
          const Err<String, VideoExportFailure>(ExportCancelled()),
        );
        expect(gateway.finishCount, 0);
        expect(gateway.cancelCount, 1);
        final state = container.read(videoExportProvider);
        expect(state.phase, VideoExportPhase.cancelled);
        expect(state.progress, 0.0);
      },
    );

    test(
      'ExportStorageInsufficient on frame 3 aborts loop, invokes cancelSession, and sets failed state',
      () async {
        gateway.failAppendOnFrame = 3;

        final notifier = container.read(videoExportProvider.notifier);
        final result = await notifier.exportBanner(
          config: config,
          resolution: VideoExportResolution.hd720p,
          isPro: false,
          frameCount: 10,
        );

        expect(
          result,
          const Err<String, VideoExportFailure>(ExportStorageInsufficient()),
        );
        expect(renderer.calls, hasLength(3));
        expect(gateway.appendedFrames, hasLength(2));
        expect(gateway.cancelCount, 1);
        expect(gateway.finishCount, 0);

        final state = container.read(videoExportProvider);
        expect(state.phase, VideoExportPhase.failed);
        expect(state.failure, const ExportStorageInsufficient());

        notifier.reset();
        expect(
          container.read(videoExportProvider).phase,
          VideoExportPhase.idle,
        );
        expect(container.read(videoExportProvider).failure, isNull);
      },
    );

    test(
      'finishSession failure invokes cancelSession and sets failed state',
      () async {
        gateway.finishOutcome =
            const Err<String, VideoExportFailure>(ExportEncoderUnavailable());

        final notifier = container.read(videoExportProvider.notifier);
        final result = await notifier.exportBanner(
          config: config,
          resolution: VideoExportResolution.hd720p,
          isPro: true,
          frameCount: 2,
        );

        expect(
          result,
          const Err<String, VideoExportFailure>(ExportEncoderUnavailable()),
        );
        expect(gateway.finishCount, 1);
        expect(gateway.cancelCount, 1);
        expect(
          container.read(videoExportProvider).phase,
          VideoExportPhase.failed,
        );
        expect(
          container.read(videoExportProvider).failure,
          const ExportEncoderUnavailable(),
        );
      },
    );

    test(
      'disposing ProviderContainer mid-export cancels active gateway session',
      () async {
        final gate = Completer<void>();
        gateway.frameGate = gate;

        final notifier = container.read(videoExportProvider.notifier);
        final pendingExport = notifier.exportBanner(
          config: config,
          resolution: VideoExportResolution.hd720p,
          isPro: false,
          frameCount: 5,
        );

        await Future<void>.delayed(const Duration(milliseconds: 20));
        container.dispose();
        expect(gateway.cancelCount, 1);

        gate.complete();
        final result = await pendingExport;
        expect(
          result,
          const Err<String, VideoExportFailure>(ExportCancelled()),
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
      'renders frame when cachedStrip/cachedShader are omitted and disposes internal resources',
      () async {
        final shaders = await ShaderBundle.load();
        const renderer = SystemOffscreenFrameRenderer();
        final config = BannerConfig.initial().copyWith(
          cues: const <CueItem>[CueItem(id: '1', text: 'AUTO DISPOSE')],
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
  });
}
