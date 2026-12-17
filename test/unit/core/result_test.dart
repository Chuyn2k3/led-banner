import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/result/result.dart';

final class _SampleFailure extends Failure {
  const _SampleFailure([super.code = 'sample_error']);
}

final class _OtherFailure extends Failure {
  const _OtherFailure([super.code = 'sample_error']);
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

    test('Failure value equality compares runtimeType and code', () {
      const a = _SampleFailure();
      const b = _SampleFailure();
      const differentCode = _SampleFailure('other_error');
      const differentType = _OtherFailure();

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(differentCode)));
      expect(a, isNot(equals(differentType)));
      expect(differentType, isNot(equals(a)));
    });

    test('Ok equality is symmetric across type args and mixes wrapper hashCode',
        () {
      const wide = Ok<int, Failure>(42);
      const narrow = Ok<int, _SampleFailure>(42);
      const differentValue = Ok<int, Failure>(7);

      expect(wide, equals(narrow));
      expect(narrow, equals(wide));
      expect(wide.hashCode, equals(narrow.hashCode));
      expect(wide.hashCode, isNot(equals(42.hashCode)));
      expect(wide, isNot(equals(differentValue)));
      expect(wide, isNot(equals(const Err<int, Failure>(_SampleFailure()))));
    });

    test(
        'Err equality is symmetric across type args and mixes wrapper hashCode',
        () {
      const intErr = Err<int, _SampleFailure>(_SampleFailure());
      const strErr = Err<String, _SampleFailure>(_SampleFailure());
      const differentFailure = Err<int, _SampleFailure>(
        _SampleFailure('other_error'),
      );

      expect(intErr, equals(strErr));
      expect(strErr, equals(intErr));
      expect(intErr.hashCode, equals(strErr.hashCode));
      expect(intErr.hashCode, isNot(equals(const _SampleFailure().hashCode)));
      expect(intErr, isNot(equals(differentFailure)));
      expect(intErr, isNot(equals(const Ok<int, _SampleFailure>(42))));
    });
  });
}
