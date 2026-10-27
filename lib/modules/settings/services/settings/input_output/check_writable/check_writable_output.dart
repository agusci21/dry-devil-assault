import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';

/// Result of probing whether a directory accepts a new file.
sealed class CheckWritableOutput extends Equatable {
  const CheckWritableOutput();
}

final class CheckWritableSuccess extends CheckWritableOutput {
  const CheckWritableSuccess(this.writable);

  final bool writable;

  @override
  List<Object?> get props => [writable];
}

final class CheckWritableFailed extends CheckWritableOutput {
  const CheckWritableFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
