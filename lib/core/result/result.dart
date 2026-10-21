import 'package:dry_devil/core/errors/app_error.dart';

/// A normalized result of an operation that can succeed with [T] or fail with
/// an [AppError].
///
/// Repositories return `Result<T>`; services translate it into their typed
/// `XxxOutput` (`XxxSuccess` / `XxxFailed`).
sealed class Result<T> {
  const Result();

  bool get isSuccess => this is Success<T>;

  bool get isFailure => this is Failure<T>;

  T? get valueOrNull => switch (this) {
    Success<T>(:final value) => value,
    Failure<T>() => null,
  };

  AppError? get errorOrNull => switch (this) {
    Failure<T>(:final error) => error,
    Success<T>() => null,
  };

  R fold<R>({
    required R Function(T value) onSuccess,
    required R Function(AppError error) onFailure,
  }) => switch (this) {
    Success<T>(:final value) => onSuccess(value),
    Failure<T>(:final error) => onFailure(error),
  };
}

final class Success<T> extends Result<T> {
  const Success(this.value);

  final T value;
}

final class Failure<T> extends Result<T> {
  const Failure(this.error);

  final AppError error;
}
