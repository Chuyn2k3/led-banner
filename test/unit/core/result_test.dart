import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/result/result.dart';

final class _SampleFailure extends Failure {
  const _SampleFailure() : super('sample_error');
}

void main() {
  group('Result', () {
    test('switches exhaustively over Ok and Err', () {
      const Result<int, _SampleFailure> ok = Ok(42);
      const Result<int, _SampleFailure> err = Err(_SampleFailure());

      final okLabel = switch (ok) {
        Ok(:final value) => 'val:$value',
        Err(:final failure) => failure.code,
      };
      final errLabel = switch (err) {
        Ok(:final value) => 'val:$value',
        Err(:final failure) => failure.code,
      };

      expect(okLabel, 'val:42');
      expect(errLabel, 'sample_error');
    });

    test('clockProvider uses injected fake clock when overridden', () {
      final fixed = Clock.fixed(DateTime.utc(2026, 12, 17, 10));
      final container = ProviderContainer(
        overrides: [clockProvider.overrideWithValue(fixed)],
      );
      addTearDown(container.dispose);

      expect(
        container.read(clockProvider).now(),
        DateTime.utc(2026, 12, 17, 10),
      );
    });
  });
}
