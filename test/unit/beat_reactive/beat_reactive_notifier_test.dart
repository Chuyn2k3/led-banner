import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/beat_reactive_notifier.dart';
import 'package:led_banner_studio/services/audio/audio_beat_gateway.dart';

List<double> _generateSineWave({
  required double frequencyHz,
  required int sampleRateHz,
  required int sampleCount,
  double amplitude = 0.5,
}) {
  return List<double>.generate(
    sampleCount,
    (index) =>
        amplitude *
        math.sin(2.0 * math.pi * frequencyHz * index / sampleRateHz),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SystemAudioBeatGateway', () {
    const methodChannel = MethodChannel('com.ledstudio.app/audio_pcm');
    const eventChannel = EventChannel('com.ledstudio.app/audio_pcm_stream');

    test(
      'maps MissingPluginException and PlatformException codes to AudioBeatFailure',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() {
          messenger.setMockMethodCallHandler(methodChannel, null);
        });

        final gateway = SystemAudioBeatGateway();
        addTearDown(gateway.dispose);

        messenger.setMockMethodCallHandler(
          methodChannel,
          (call) => throw MissingPluginException('missing'),
        );
        expect(
          await gateway.startPcmStream(),
          const Err<Stream<List<double>>, AudioBeatFailure>(
            AudioInputUnavailable(),
          ),
        );

        messenger.setMockMethodCallHandler(
          methodChannel,
          (call) => throw PlatformException(code: 'permission_denied'),
        );
        expect(
          await gateway.startPcmStream(),
          const Err<Stream<List<double>>, AudioBeatFailure>(
            MicPermissionDenied(),
          ),
        );

        messenger.setMockMethodCallHandler(
          methodChannel,
          (call) => throw PlatformException(code: 'device_busy'),
        );
        expect(
          await gateway.startPcmStream(),
          const Err<Stream<List<double>>, AudioBeatFailure>(
            AudioInputUnavailable(),
          ),
        );
      },
    );

    test(
      'maps EventChannel List<dynamic> items safely to List<double> and stopPcmStream is safe no-op on channel errors',
      () async {
        final messenger = TestDefaultBinaryMessengerBinding
            .instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(methodChannel, (call) async => null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockStreamHandler(
          eventChannel,
          MockStreamHandler.inline(
            onListen: (arguments, events) {
              events
                ..success(<dynamic>[0, 0.5, -1, 'ignored'])
                ..endOfStream();
            },
          ),
        );
        addTearDown(() {
          messenger
            ..setMockMethodCallHandler(methodChannel, null)
            ..setMockStreamHandler(eventChannel, null);
        });

        final gateway = SystemAudioBeatGateway();
        addTearDown(gateway.dispose);

        final result = await gateway.startPcmStream();
        expect(result, isA<Ok<Stream<List<double>>, AudioBeatFailure>>());
        final stream =
            (result as Ok<Stream<List<double>>, AudioBeatFailure>).value;

        final frames = await stream.toList();
        expect(frames, [
          <double>[0, 0.5, -1],
        ]);

        messenger.setMockMethodCallHandler(
          methodChannel,
          (call) => throw MissingPluginException('missing'),
        );
        await gateway.stopPcmStream();

        messenger.setMockMethodCallHandler(
          methodChannel,
          (call) => throw PlatformException(code: 'err'),
        );
        await gateway.stopPcmStream();
      },
    );

    test(
      'passes Float32List EventChannel frames through directly without unboxing',
      () async {
        final messenger = TestDefaultBinaryMessengerBinding
            .instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(methodChannel, (call) async => null);
        final expected = Float32List.fromList(<double>[0, 0.5, -0.75, 1]);
        messenger.setMockStreamHandler(
          eventChannel,
          MockStreamHandler.inline(
            onListen: (arguments, events) {
              events
                ..success(expected)
                ..endOfStream();
            },
          ),
        );
        addTearDown(() {
          messenger
            ..setMockMethodCallHandler(methodChannel, null)
            ..setMockStreamHandler(eventChannel, null);
        });

        final gateway = SystemAudioBeatGateway();
        addTearDown(gateway.dispose);

        final result = await gateway.startPcmStream();
        expect(result, isA<Ok<Stream<List<double>>, AudioBeatFailure>>());
        final stream =
            (result as Ok<Stream<List<double>>, AudioBeatFailure>).value;

        final frames = await stream.toList();
        expect(frames, hasLength(1));
        expect(frames.single, isA<Float32List>());
        expect(frames.single, orderedEquals(expected));
      },
    );

    test(
      'returns AudioInputUnavailable and stops cleanly when disposed before or mid-await startPcmStream',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final invokedMethods = <String>[];
        final startCompleter = Completer<void>();

        messenger.setMockMethodCallHandler(methodChannel, (call) async {
          invokedMethods.add(call.method);
          if (call.method == 'startPcmStream') {
            await startCompleter.future;
          }
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(methodChannel, null);
        });

        final gateway = SystemAudioBeatGateway();
        final pendingStart = gateway.startPcmStream();
        await Future<void>.delayed(Duration.zero);

        gateway.dispose();
        startCompleter.complete();

        expect(
          await pendingStart,
          const Err<Stream<List<double>>, AudioBeatFailure>(
            AudioInputUnavailable(),
          ),
        );
        expect(invokedMethods, ['startPcmStream', 'stopPcmStream']);

        // Calling startPcmStream after already disposed returns Err immediately
        expect(
          await gateway.startPcmStream(),
          const Err<Stream<List<double>>, AudioBeatFailure>(
            AudioInputUnavailable(),
          ),
        );
        expect(invokedMethods, ['startPcmStream', 'stopPcmStream']);
      },
    );
  });

  group('BeatReactiveState', () {
    test('supports copyWith including clearFailure and value equality', () {
      const a = BeatReactiveState.inactive();
      const b = BeatReactiveState(
        mode: BeatMode.inactive,
        beatLevel: 0,
        bpm: 120,
      );
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));

      final withFailure = a.copyWith(
        mode: BeatMode.tapTempoFallback,
        failure: const MicPermissionDenied(),
      );
      expect(withFailure.failure, const MicPermissionDenied());
      expect(withFailure, isNot(equals(a)));

      final cleared = withFailure.copyWith(clearFailure: true);
      expect(cleared.failure, isNull);
    });
  });

  group('BeatReactiveNotifier', () {
    testWidgets(
      'live PCM stream triggers beatLevel 1.0 on 80 Hz bass frame and decays smoothly on 16ms ticks',
      (tester) async {
        var now = DateTime.utc(2026, 12, 17, 12);
        final gateway = FakeAudioBeatGateway();
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(Clock(() => now)),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          expect(
            container.read(beatReactiveProvider),
            const BeatReactiveState.inactive(),
          );

          final notifier = container.read(beatReactiveProvider.notifier);
          await notifier.setEnabled(true);

          final activeState = container.read(beatReactiveProvider);
          expect(activeState.mode, BeatMode.microphoneLive);
          expect(activeState.failure, isNull);
          expect(activeState.isPaused, isFalse);
          expect(gateway.startCount, 1);
          expect(gateway.isRunning, isTrue);

          final quietFrame = _generateSineWave(
            frequencyHz: 80,
            sampleRateHz: 16000,
            sampleCount: 512,
            amplitude: 0.02,
          );
          for (var i = 0; i < 10; i++) {
            now = now.add(const Duration(milliseconds: 32));
            await tester.pump(const Duration(milliseconds: 32));
            gateway.emitFrame(quietFrame);
            await tester.pump();
          }
          expect(container.read(beatReactiveProvider).beatLevel, 0.0);

          final bassFrame = _generateSineWave(
            frequencyHz: 80,
            sampleRateHz: 16000,
            sampleCount: 512,
          );
          now = now.add(const Duration(milliseconds: 32));
          await tester.pump(const Duration(milliseconds: 32));
          gateway.emitFrame(bassFrame);
          await tester.pump();

          expect(container.read(beatReactiveProvider).beatLevel, 1.0);

          // 16ms decay ticks reduce beatLevel smoothly down toward 0.0.
          final expectedFirstDecay =
              math.pow(0.86, 16 / (1000 / 60)).toDouble();
          now = now.add(const Duration(milliseconds: 16));
          await tester.pump(const Duration(milliseconds: 16));
          final afterFirstDecay =
              container.read(beatReactiveProvider).beatLevel;
          expect(afterFirstDecay, closeTo(expectedFirstDecay, 1e-6));

          now = now.add(const Duration(milliseconds: 16));
          await tester.pump(const Duration(milliseconds: 16));
          final afterSecondDecay =
              container.read(beatReactiveProvider).beatLevel;
          expect(afterSecondDecay, lessThan(afterFirstDecay));
          expect(
            afterSecondDecay,
            closeTo(
              math.pow(0.86, 32 / (1000 / 60)).toDouble(),
              1e-6,
            ),
          );

          for (var i = 0; i < 40; i++) {
            now = now.add(const Duration(milliseconds: 16));
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(container.read(beatReactiveProvider).beatLevel, 0.0);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'MicPermissionDenied degrades smoothly to tapTempoFallback at 120.0 BPM and pulses on BPM interval',
      (tester) async {
        var now = DateTime.utc(2026, 12, 17, 12);
        final gateway = FakeAudioBeatGateway()
          ..startOutcome = const Err(MicPermissionDenied());
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(Clock(() => now)),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          final notifier = container.read(beatReactiveProvider.notifier);
          await notifier.setEnabled(true);

          final state = container.read(beatReactiveProvider);
          expect(state.mode, BeatMode.tapTempoFallback);
          expect(state.bpm, 120.0);
          expect(state.failure, const MicPermissionDenied());
          expect(state.isPaused, isFalse);
          expect(state.beatLevel, 1.0);

          // Decays over 16ms steps before next 500ms pulse.
          now = now.add(const Duration(milliseconds: 16));
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            container.read(beatReactiveProvider).beatLevel,
            closeTo(math.pow(0.86, 16 / (1000 / 60)), 1e-6),
          );

          now = now.add(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));
          final decayedBeforeBeat =
              container.read(beatReactiveProvider).beatLevel;
          expect(decayedBeforeBeat, lessThan(0.1));

          // Reach 500ms (60000 / 120 = 500ms) -> pulses back to 1.0
          now = now.add(const Duration(milliseconds: 84));
          await tester.pump(const Duration(milliseconds: 84));
          expect(container.read(beatReactiveProvider).beatLevel, 1.0);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'recordTapTempo with Clock updates bpm to 150.0 on 400ms taps and triggers immediate beatLevel 1.0',
      (tester) async {
        var now = DateTime.utc(2026, 12, 17, 12);
        final gateway = FakeAudioBeatGateway();
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(Clock(() => now)),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          final notifier = container.read(beatReactiveProvider.notifier)
            ..recordTapTempo();

          expect(
            container.read(beatReactiveProvider).mode,
            BeatMode.tapTempoFallback,
          );
          expect(container.read(beatReactiveProvider).bpm, 120.0);
          expect(container.read(beatReactiveProvider).beatLevel, 1.0);

          // Let it decay first
          now = now.add(const Duration(milliseconds: 64));
          await tester.pump(const Duration(milliseconds: 64));
          expect(container.read(beatReactiveProvider).beatLevel, lessThan(1.0));

          // Second tap 400ms after first (64ms already elapsed) -> 150.0 BPM
          now = now.add(const Duration(milliseconds: 336));
          await tester.pump(const Duration(milliseconds: 336));
          notifier.recordTapTempo();

          final afterSecondTap = container.read(beatReactiveProvider);
          expect(afterSecondTap.mode, BeatMode.tapTempoFallback);
          expect(afterSecondTap.bpm, closeTo(150.0, 1e-6));
          expect(afterSecondTap.beatLevel, 1.0);

          // Verify pulse fires on 400ms interval (60000 / 150 = 400ms)
          now = now.add(const Duration(milliseconds: 384));
          await tester.pump(const Duration(milliseconds: 384));
          expect(container.read(beatReactiveProvider).beatLevel, lessThan(0.1));

          now = now.add(const Duration(milliseconds: 16));
          await tester.pump(const Duration(milliseconds: 16));
          expect(container.read(beatReactiveProvider).beatLevel, 1.0);

          // setBpm clamps to [40, 220]
          notifier.setBpm(500);
          expect(container.read(beatReactiveProvider).bpm, 220.0);
          notifier.setBpm(10);
          expect(container.read(beatReactiveProvider).bpm, 40.0);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'pauseForLifecycle stops mic stream and sets isPaused; resumeFromLifecycle restarts cleanly; setEnabled(false) resets to inactive',
      (tester) async {
        var now = DateTime.utc(2026, 12, 17, 12);
        final gateway = FakeAudioBeatGateway();
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(Clock(() => now)),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          final notifier = container.read(beatReactiveProvider.notifier);
          await notifier.setEnabled(true);
          expect(gateway.isRunning, isTrue);
          expect(gateway.startCount, 1);

          await notifier.pauseForLifecycle();
          final paused = container.read(beatReactiveProvider);
          expect(paused.isPaused, isTrue);
          expect(paused.mode, BeatMode.microphoneLive);
          expect(paused.beatLevel, 0.0);
          expect(gateway.stopCount, greaterThanOrEqualTo(1));
          expect(gateway.isRunning, isFalse);

          await notifier.resumeFromLifecycle();
          final resumed = container.read(beatReactiveProvider);
          expect(resumed.isPaused, isFalse);
          expect(resumed.mode, BeatMode.microphoneLive);
          expect(gateway.startCount, 2);
          expect(gateway.isRunning, isTrue);

          // Also verify tapTempoFallback pause/resume preserves bpm & failure
          gateway.startOutcome = const Err(MicPermissionDenied());
          await notifier.setEnabled(false);
          expect(
            container.read(beatReactiveProvider),
            const BeatReactiveState.inactive(),
          );
          expect(gateway.isRunning, isFalse);

          await notifier.setEnabled(true);
          now = now.add(const Duration(milliseconds: 400));
          notifier.recordTapTempo();
          now = now.add(const Duration(milliseconds: 400));
          notifier.recordTapTempo();
          expect(
            container.read(beatReactiveProvider).bpm,
            closeTo(150.0, 1e-6),
          );

          final stopCountBeforeFallbackPause = gateway.stopCount;
          await notifier.pauseForLifecycle();
          final fallbackPaused = container.read(beatReactiveProvider);
          expect(fallbackPaused.isPaused, isTrue);
          expect(fallbackPaused.mode, BeatMode.tapTempoFallback);
          expect(fallbackPaused.bpm, closeTo(150.0, 1e-6));
          expect(fallbackPaused.failure, const MicPermissionDenied());
          expect(fallbackPaused.beatLevel, 0.0);
          expect(gateway.stopCount, stopCountBeforeFallbackPause);

          await notifier.resumeFromLifecycle();
          final fallbackResumed = container.read(beatReactiveProvider);
          expect(fallbackResumed.isPaused, isFalse);
          expect(fallbackResumed.mode, BeatMode.tapTempoFallback);
          expect(fallbackResumed.bpm, closeTo(150.0, 1e-6));
          expect(fallbackResumed.failure, const MicPermissionDenied());

          await notifier.setEnabled(false);
          expect(
            container.read(beatReactiveProvider),
            const BeatReactiveState.inactive(),
          );
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'async race: setEnabled(false) while startPcmStream is pending stops stream cleanly and stays inactive',
      (tester) async {
        final startGate = Completer<void>();
        final gateway = FakeAudioBeatGateway(startGate: startGate);
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(
              Clock.fixed(DateTime.utc(2026, 12, 17, 12)),
            ),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          final notifier = container.read(beatReactiveProvider.notifier);
          final pendingStart = notifier.setEnabled(true);

          // Disable while startPcmStream() is still awaiting
          await notifier.setEnabled(false);
          expect(
            container.read(beatReactiveProvider),
            const BeatReactiveState.inactive(),
          );

          // Now resolve the pending native start
          startGate.complete();
          await pendingStart;

          expect(
            container.read(beatReactiveProvider),
            const BeatReactiveState.inactive(),
          );
          expect(gateway.isRunning, isFalse);
          expect(gateway.stopCount, greaterThanOrEqualTo(1));
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'async race: pauseForLifecycle while startPcmStream is pending aborts stale start and stops stream',
      (tester) async {
        final startGate = Completer<void>();
        final gateway = FakeAudioBeatGateway(startGate: startGate);
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(
              Clock.fixed(DateTime.utc(2026, 12, 17, 12)),
            ),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          final notifier = container.read(beatReactiveProvider.notifier);
          final pendingStart = notifier.setEnabled(true);

          await notifier.pauseForLifecycle();
          startGate.complete();
          await pendingStart;

          expect(
            container.read(beatReactiveProvider),
            const BeatReactiveState.inactive(),
          );
          expect(gateway.isRunning, isFalse);
          expect(gateway.stopCount, greaterThanOrEqualTo(1));
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'pauseForLifecycle during pending start resumes mic session on resumeFromLifecycle',
      (tester) async {
        final startGate = Completer<void>();
        final gateway = FakeAudioBeatGateway(startGate: startGate);
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(
              Clock.fixed(DateTime.utc(2026, 12, 17, 12)),
            ),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          final notifier = container.read(beatReactiveProvider.notifier);
          final pendingStart = notifier.setEnabled(true);

          await notifier.pauseForLifecycle();
          startGate.complete();
          await pendingStart;
          expect(gateway.isRunning, isFalse);

          await notifier.resumeFromLifecycle();
          expect(
            container.read(beatReactiveProvider).mode,
            BeatMode.microphoneLive,
          );
          expect(gateway.isRunning, isTrue);
          expect(gateway.startCount, 2);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'deduplicates concurrent setEnabled(true) calls so startPcmStream runs once and stays running',
      (tester) async {
        final startGate = Completer<void>();
        final gateway = FakeAudioBeatGateway(startGate: startGate);
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(
              Clock.fixed(DateTime.utc(2026, 12, 17, 12)),
            ),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          final notifier = container.read(beatReactiveProvider.notifier);
          final firstStart = notifier.setEnabled(true);
          final secondStart = notifier.setEnabled(true);

          expect(gateway.startCount, 1);

          startGate.complete();
          await Future.wait([firstStart, secondStart]);

          expect(gateway.startCount, 1);
          expect(gateway.stopCount, 0);
          expect(gateway.isRunning, isTrue);
          expect(
            container.read(beatReactiveProvider).mode,
            BeatMode.microphoneLive,
          );
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'PCM stream onError transitions to tapTempoFallback and stops gateway stream',
      (tester) async {
        final controller = StreamController<List<double>>.broadcast();
        final gateway = FakeAudioBeatGateway()
          ..startOutcome = Ok(controller.stream);
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(
              Clock.fixed(DateTime.utc(2026, 12, 17, 12)),
            ),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          final notifier = container.read(beatReactiveProvider.notifier);
          await notifier.setEnabled(true);
          expect(
            container.read(beatReactiveProvider).mode,
            BeatMode.microphoneLive,
          );
          expect(gateway.isRunning, isTrue);

          controller.addError(StateError('mic disconnected'));
          await tester.pump();

          final state = container.read(beatReactiveProvider);
          expect(state.mode, BeatMode.tapTempoFallback);
          expect(state.failure, const AudioInputUnavailable());
          expect(state.beatLevel, 1.0);
          expect(gateway.isRunning, isFalse);
          expect(gateway.stopCount, 1);
        } finally {
          container.dispose();
          await controller.close();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'PCM stream onDone transitions to tapTempoFallback and stops gateway stream',
      (tester) async {
        final controller = StreamController<List<double>>.broadcast();
        final gateway = FakeAudioBeatGateway()
          ..startOutcome = Ok(controller.stream);
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(
              Clock.fixed(DateTime.utc(2026, 12, 17, 12)),
            ),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          final notifier = container.read(beatReactiveProvider.notifier);
          await notifier.setEnabled(true);
          expect(
            container.read(beatReactiveProvider).mode,
            BeatMode.microphoneLive,
          );
          expect(gateway.isRunning, isTrue);

          await controller.close();
          await tester.pump();

          final state = container.read(beatReactiveProvider);
          expect(state.mode, BeatMode.tapTempoFallback);
          expect(state.failure, const AudioInputUnavailable());
          expect(state.beatLevel, 1.0);
          expect(gateway.isRunning, isFalse);
          expect(gateway.stopCount, 1);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'async race: recordTapTempo while startPcmStream is pending cancels mic start and stays in tapTempoFallback',
      (tester) async {
        final startGate = Completer<void>();
        final gateway = FakeAudioBeatGateway(startGate: startGate);
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(
              Clock.fixed(DateTime.utc(2026, 12, 17, 12)),
            ),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          final notifier = container.read(beatReactiveProvider.notifier);
          final pendingStart = notifier.setEnabled(true);

          notifier.recordTapTempo();
          expect(
            container.read(beatReactiveProvider).mode,
            BeatMode.tapTempoFallback,
          );
          expect(container.read(beatReactiveProvider).beatLevel, 1.0);

          startGate.complete();
          await pendingStart;

          final state = container.read(beatReactiveProvider);
          expect(state.mode, BeatMode.tapTempoFallback);
          expect(gateway.isRunning, isFalse);
          expect(gateway.stopCount, greaterThanOrEqualTo(1));
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'beat trigger anchors decay clock so next 16ms timer tick decays only elapsed time since beat',
      (tester) async {
        var now = DateTime.utc(2026, 12, 17, 12);
        final gateway = FakeAudioBeatGateway();
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(Clock(() => now)),
            audioBeatGatewayProvider.overrideWithValue(gateway),
          ],
        );

        try {
          final notifier = container.read(beatReactiveProvider.notifier);
          await notifier.setEnabled(true);

          final quietFrame = _generateSineWave(
            frequencyHz: 80,
            sampleRateHz: 16000,
            sampleCount: 512,
            amplitude: 0.02,
          );
          for (var i = 0; i < 6; i++) {
            now = now.add(const Duration(milliseconds: 16));
            await tester.pump(const Duration(milliseconds: 16));
            gateway.emitFrame(quietFrame);
            await tester.pump();
          }

          // Trigger an initial beat so the demand-driven 16ms decay timer starts.
          final bassFrame = _generateSineWave(
            frequencyHz: 80,
            sampleRateHz: 16000,
            sampleCount: 512,
          );
          gateway.emitFrame(bassFrame);
          await tester.pump();
          expect(container.read(beatReactiveProvider).beatLevel, 1.0);

          // Advance 12 * 16ms = 192ms (>180ms refractory, beatLevel still > 0).
          for (var i = 0; i < 12; i++) {
            now = now.add(const Duration(milliseconds: 16));
            await tester.pump(const Duration(milliseconds: 16));
            gateway.emitFrame(quietFrame);
            await tester.pump();
          }
          expect(
            container.read(beatReactiveProvider).beatLevel,
            greaterThan(0.1),
          );

          // Advance 10ms between 16ms decay ticks and trigger a second beat.
          now = now.add(const Duration(milliseconds: 10));
          await tester.pump(const Duration(milliseconds: 10));
          gateway.emitFrame(bassFrame);
          await tester.pump();
          expect(container.read(beatReactiveProvider).beatLevel, 1.0);

          // 6ms later, the active 16ms periodic timer fires; decay must be for 6ms, not 16ms.
          now = now.add(const Duration(milliseconds: 6));
          await tester.pump(const Duration(milliseconds: 6));
          final decayed = container.read(beatReactiveProvider).beatLevel;
          expect(
            decayed,
            closeTo(math.pow(0.86, 6 / (1000 / 60)).toDouble(), 1e-6),
          );
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );
  });
}
