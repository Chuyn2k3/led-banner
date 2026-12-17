import 'package:flutter/foundation.dart';

@immutable
abstract base class Failure {
  const Failure(this.code);

  final String code;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Failure &&
          runtimeType == other.runtimeType &&
          code == other.code;

  @override
  int get hashCode => Object.hash(runtimeType, code);
}

@immutable
sealed class Result<T, F extends Failure> {
  const Result();
}

final class Ok<T, F extends Failure> extends Result<T, F> {
  const Ok(this.value);

  final T value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Ok && other.value == value;

  @override
  int get hashCode => Object.hash(Ok, value);
}

final class Err<T, F extends Failure> extends Result<T, F> {
  const Err(this.failure);

  final F failure;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Err && other.failure == failure;

  @override
  int get hashCode => Object.hash(Err, failure);
}
