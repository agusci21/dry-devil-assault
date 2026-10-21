/// Normalized application errors.
///
/// Mirrors the backend `BaseError` hierarchy (see the dr-call reference
/// repository): failures are *typed* domain values, never exceptions used for
/// routine branching. They are mapped at the boundary (service / repository /
/// UI) and never leak raw infrastructure details.
library;

sealed class AppError {
  const AppError(this.code);

  /// Stable, machine-readable code (snake_case). Never user-facing.
  final String code;

  /// Short human-readable description (used for logs and developer tooling).
  String get message => code;

  @override
  String toString() => '$runtimeType($code)';
}

/// A resource, entity or row was not found.
final class NotFound extends AppError {
  const NotFound(super.code);
}

/// The entity exists but its current state forbids the requested operation.
final class InvalidOperation extends AppError {
  const InvalidOperation(super.code);
}

/// A command or integration call failed (non-zero exit, timeout, IO error).
final class CouldNotExecute extends AppError {
  const CouldNotExecute(super.code, {this.details});

  final String? details;

  @override
  String get message => details == null ? code : '$code: $details';
}

/// Generic fallback for an unexpected failure with no recoverable detail.
final class GenericError extends AppError {
  const GenericError() : super('unexpected_error');
}

/// An unexpected failure carrying diagnostic detail (never shown to users).
final class UnexpectedError extends AppError {
  const UnexpectedError(this.details) : super('unexpected_error');

  final String details;

  @override
  String get message => 'unexpected_error: $details';
}
