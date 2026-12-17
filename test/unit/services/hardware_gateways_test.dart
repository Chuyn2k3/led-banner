import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/services/sync/qr_scanner_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SystemDisplayHardwareGateway', () {
    const displayChannel = MethodChannel('com.ledstudio.app/display_hardware');

    test(
      'enterStageFullscreen returns Ok when native channel throws MissingPluginException',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final platformCalls = <MethodCall>[];

        messenger
          ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
            platformCalls.add(call);
            return null;
          })
          ..setMockMethodCallHandler(
            displayChannel,
            (call) => throw MissingPluginException('missing'),
          );
        addTearDown(() {
          messenger
            ..setMockMethodCallHandler(SystemChannels.platform, null)
            ..setMockMethodCallHandler(displayChannel, null);
        });

        final gateway = SystemDisplayHardwareGateway();
        final result = await gateway.enterStageFullscreen();

        expect(result, const Ok<void, DisplayHardwareFailure>(null));
        expect(
          platformCalls.map((c) => c.method),
          [
            'SystemChrome.setPreferredOrientations',
            'SystemChrome.setEnabledSystemUIMode',
          ],
        );
      },
    );

    test(
      'enterStageFullscreen rolls back SystemChrome and returns Err on PlatformException',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final platformCalls = <MethodCall>[];

        messenger
          ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
            platformCalls.add(call);
            return null;
          })
          ..setMockMethodCallHandler(
            displayChannel,
            (call) => throw PlatformException(code: 'hardware_error'),
          );
        addTearDown(() {
          messenger
            ..setMockMethodCallHandler(SystemChannels.platform, null)
            ..setMockMethodCallHandler(displayChannel, null);
        });

        final gateway = SystemDisplayHardwareGateway();
        final result = await gateway.enterStageFullscreen();

        expect(
          result,
          const Err<void, DisplayHardwareFailure>(
            DisplayHardwareFailure('stage_enter_failed'),
          ),
        );
        expect(
          platformCalls.map((c) => c.method),
          [
            'SystemChrome.setPreferredOrientations',
            'SystemChrome.setEnabledSystemUIMode',
            'SystemChrome.setEnabledSystemUIMode',
            'SystemChrome.setPreferredOrientations',
          ],
        );
        expect(
          platformCalls[2].arguments,
          SystemUiMode.edgeToEdge.toString(),
        );
        expect(
          platformCalls[3].arguments,
          const <String>[],
        );
      },
    );

    test(
      'restoreNormalDisplay returns Ok on MissingPluginException and Err on PlatformException',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
                return null;
              })
              ..setMockMethodCallHandler(
                displayChannel,
                (call) => throw MissingPluginException('missing'),
              );
        addTearDown(() {
          messenger
            ..setMockMethodCallHandler(SystemChannels.platform, null)
            ..setMockMethodCallHandler(displayChannel, null);
        });

        final gateway = SystemDisplayHardwareGateway();
        expect(
          await gateway.restoreNormalDisplay(),
          const Ok<void, DisplayHardwareFailure>(null),
        );

        messenger.setMockMethodCallHandler(
          displayChannel,
          (call) => throw PlatformException(code: 'restore_error'),
        );
        expect(
          await gateway.restoreNormalDisplay(),
          const Err<void, DisplayHardwareFailure>(
            DisplayHardwareFailure('stage_restore_failed'),
          ),
        );
      },
    );

    test(
      'openAppSettings invokes native channel and tolerates MissingPluginException and PlatformException',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final calls = <MethodCall>[];

        messenger.setMockMethodCallHandler(displayChannel, (call) async {
          calls.add(call);
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(displayChannel, null),
        );

        final gateway = SystemDisplayHardwareGateway();
        await gateway.openAppSettings();
        expect(calls.map((c) => c.method), ['openAppSettings']);

        messenger.setMockMethodCallHandler(
          displayChannel,
          (call) => throw MissingPluginException('missing'),
        );
        await gateway.openAppSettings();

        messenger.setMockMethodCallHandler(
          displayChannel,
          (call) => throw PlatformException(code: 'unavailable'),
        );
        await gateway.openAppSettings();
      },
    );
  });

  group('SystemHardwareInputGateway', () {
    const inputChannelName = 'com.ledstudio.app/hardware_input_stream';
    const inputEventChannel = MethodChannel(inputChannelName);

    test(
      'maps volume keys to cue events and stops emitting after idempotent dispose',
      () async {
        final gateway = SystemHardwareInputGateway();
        final received = <PhysicalCueEvent>[];
        final sub = gateway.events.listen(received.add);

        addTearDown(() async {
          await sub.cancel();
          gateway.dispose();
          HardwareKeyboard.instance.clearState();
        });

        final downHandled = HardwareKeyboard.instance.handleKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.audioVolumeDown,
            logicalKey: LogicalKeyboardKey.audioVolumeDown,
            timeStamp: Duration(milliseconds: 10),
          ),
        );
        HardwareKeyboard.instance.handleKeyEvent(
          const KeyUpEvent(
            physicalKey: PhysicalKeyboardKey.audioVolumeDown,
            logicalKey: LogicalKeyboardKey.audioVolumeDown,
            timeStamp: Duration(milliseconds: 20),
          ),
        );

        final upHandled = HardwareKeyboard.instance.handleKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.audioVolumeUp,
            logicalKey: LogicalKeyboardKey.audioVolumeUp,
            timeStamp: Duration(milliseconds: 30),
          ),
        );
        HardwareKeyboard.instance.handleKeyEvent(
          const KeyUpEvent(
            physicalKey: PhysicalKeyboardKey.audioVolumeUp,
            logicalKey: LogicalKeyboardKey.audioVolumeUp,
            timeStamp: Duration(milliseconds: 40),
          ),
        );

        // Allow broadcast stream microtasks to deliver events
        await Future<void>.delayed(Duration.zero);

        expect(downHandled, isTrue);
        expect(upHandled, isTrue);
        expect(received, hasLength(2));
        expect(received[0], isA<VolumeNextCue>());
        expect(received[1], isA<VolumePreviousCue>());

        // Idempotent dispose stops further emissions
        gateway
          ..dispose()
          ..dispose();

        final afterDisposeHandled = HardwareKeyboard.instance.handleKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.audioVolumeDown,
            logicalKey: LogicalKeyboardKey.audioVolumeDown,
            timeStamp: Duration(milliseconds: 50),
          ),
        );
        HardwareKeyboard.instance.handleKeyEvent(
          const KeyUpEvent(
            physicalKey: PhysicalKeyboardKey.audioVolumeDown,
            logicalKey: LogicalKeyboardKey.audioVolumeDown,
            timeStamp: Duration(milliseconds: 60),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(afterDisposeHandled, isFalse);
        expect(received, hasLength(2));
      },
    );

    test(
      'maps native EventChannel cues, ignores unknown payloads, and cancels cleanly on dispose',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final channelCalls = <String>[];

        messenger.setMockMethodCallHandler(inputEventChannel, (call) async {
          channelCalls.add(call.method);
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(inputEventChannel, null);
          HardwareKeyboard.instance.clearState();
        });

        final gateway = SystemHardwareInputGateway();
        addTearDown(gateway.dispose);

        final received = <PhysicalCueEvent>[];
        final errors = <Object>[];
        final sub = gateway.events.listen(
          received.add,
          onError: errors.add,
        );
        addTearDown(sub.cancel);

        await Future<void>.delayed(Duration.zero);
        expect(channelCalls, ['listen']);

        Future<void> emitNative(Object? payload) async {
          await messenger.handlePlatformMessage(
            inputChannelName,
            const StandardMethodCodec().encodeSuccessEnvelope(payload),
            (_) {},
          );
          await Future<void>.delayed(Duration.zero);
        }

        await emitNative('volume_down');
        await emitNative('volume_up');
        await emitNative('wrist_shake');
        await emitNative('unknown_event');
        await emitNative('');
        await emitNative(42);
        await emitNative(null);

        expect(errors, isEmpty);
        expect(received, hasLength(3));
        expect(received[0], isA<VolumeNextCue>());
        expect(received[1], isA<VolumePreviousCue>());
        expect(received[2], isA<WristShakeNextCue>());

        // Dispose cancels native subscription and ignores subsequent messages.
        gateway.dispose();
        await Future<void>.delayed(Duration.zero);
        expect(channelCalls, ['listen', 'cancel']);

        await emitNative('wrist_shake');
        expect(received, hasLength(3));
      },
    );

    test(
      'handles MissingPluginException and PlatformException on native EventChannel gracefully',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              ..setMockMethodCallHandler(
                inputEventChannel,
                (call) => throw MissingPluginException('missing'),
              );
        addTearDown(() {
          messenger.setMockMethodCallHandler(inputEventChannel, null);
          HardwareKeyboard.instance.clearState();
        });

        final gateway = SystemHardwareInputGateway();
        addTearDown(gateway.dispose);

        final received = <PhysicalCueEvent>[];
        final errors = <Object>[];
        final sub1 = gateway.events.listen(
          received.add,
          onError: errors.add,
        );
        await Future<void>.delayed(Duration.zero);
        expect(errors, isEmpty);
        await sub1.cancel();
        await Future<void>.delayed(Duration.zero);

        // Also test PlatformException on listen and re-subscribe cycle.
        messenger.setMockMethodCallHandler(
          inputEventChannel,
          (call) => throw PlatformException(code: 'sensor_unavailable'),
        );
        final sub2 = gateway.events.listen(
          received.add,
          onError: errors.add,
        );
        await Future<void>.delayed(Duration.zero);
        expect(errors, isEmpty);

        // HardwareKeyboard fallback still delivers events even when native channel errors.
        HardwareKeyboard.instance
          ..handleKeyEvent(
            const KeyDownEvent(
              physicalKey: PhysicalKeyboardKey.audioVolumeDown,
              logicalKey: LogicalKeyboardKey.audioVolumeDown,
              timeStamp: Duration(milliseconds: 15),
            ),
          )
          ..handleKeyEvent(
            const KeyUpEvent(
              physicalKey: PhysicalKeyboardKey.audioVolumeDown,
              logicalKey: LogicalKeyboardKey.audioVolumeDown,
              timeStamp: Duration(milliseconds: 25),
            ),
          );
        await Future<void>.delayed(Duration.zero);

        expect(received, hasLength(1));
        expect(received.single, isA<VolumeNextCue>());

        await sub2.cancel();
      },
    );
  });

  group('SystemQrScannerGateway', () {
    const methodChannel = MethodChannel('com.ledstudio.app/qr_scanner');
    const eventChannelName = 'com.ledstudio.app/qr_scanner_stream';
    const eventChannel = MethodChannel(eventChannelName);

    test(
      'startQrScan maps MissingPluginException and PlatformException codes',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() {
          messenger
            ..setMockMethodCallHandler(methodChannel, null)
            ..setMockMethodCallHandler(eventChannel, null);
        });

        final gateway = SystemQrScannerGateway();
        addTearDown(gateway.dispose);

        messenger.setMockMethodCallHandler(
          methodChannel,
          (call) => throw MissingPluginException('missing'),
        );
        expect(
          await gateway.startQrScan(),
          const Err<Stream<String>, QrScannerFailure>(QrCameraUnavailable()),
        );

        messenger.setMockMethodCallHandler(
          methodChannel,
          (call) => throw PlatformException(code: 'camera_permission_denied'),
        );
        expect(
          await gateway.startQrScan(),
          const Err<Stream<String>, QrScannerFailure>(
            QrCameraPermissionDenied(),
          ),
        );

        messenger.setMockMethodCallHandler(
          methodChannel,
          (call) => throw PlatformException(code: 'camera_unavailable'),
        );
        expect(
          await gateway.startQrScan(),
          const Err<Stream<String>, QrScannerFailure>(QrCameraUnavailable()),
        );

        messenger.setMockMethodCallHandler(
          methodChannel,
          (call) => throw PlatformException(code: 'unexpected_error'),
        );
        expect(
          await gateway.startQrScan(),
          const Err<Stream<String>, QrScannerFailure>(QrCameraUnavailable()),
        );
      },
    );

    test(
      'startQrScan streams payloads only while active and handles stopQrScan and idempotent dispose',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final methodCalls = <String>[];
        final eventCalls = <String>[];

        messenger
          ..setMockMethodCallHandler(methodChannel, (call) async {
            methodCalls.add(call.method);
            return null;
          })
          ..setMockMethodCallHandler(eventChannel, (call) async {
            eventCalls.add(call.method);
            return null;
          });
        addTearDown(() {
          messenger
            ..setMockMethodCallHandler(methodChannel, null)
            ..setMockMethodCallHandler(eventChannel, null);
        });

        final gateway = SystemQrScannerGateway();
        final startResult = await gateway.startQrScan();
        expect(startResult, isA<Ok<Stream<String>, QrScannerFailure>>());

        final received = <String>[];
        final sub = (startResult as Ok<Stream<String>, QrScannerFailure>)
            .value
            .listen(received.add);
        addTearDown(sub.cancel);

        await Future<void>.delayed(Duration.zero);
        expect(methodCalls, ['startQrScan']);
        expect(eventCalls, ['listen']);

        Future<void> emitNative(Object? payload) async {
          await messenger.handlePlatformMessage(
            eventChannelName,
            const StandardMethodCodec().encodeSuccessEnvelope(payload),
            (_) {},
          );
          await Future<void>.delayed(Duration.zero);
        }

        await emitNative('{"v":1,"r":"AB23"}');
        await emitNative('');
        await emitNative(42);
        expect(received, ['{"v":1,"r":"AB23"}']);

        await gateway.stopQrScan();
        expect(methodCalls, ['startQrScan', 'stopQrScan']);
        expect(eventCalls, ['listen', 'cancel']);

        // Events arriving while inactive must not be forwarded.
        await emitNative('{"v":1,"r":"IGNORED"}');
        expect(received, ['{"v":1,"r":"AB23"}']);

        gateway
          ..dispose()
          ..dispose();
        expect(
          await gateway.startQrScan(),
          const Err<Stream<String>, QrScannerFailure>(QrCameraUnavailable()),
        );
      },
    );
  });
}
