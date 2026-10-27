import 'package:equatable/equatable.dart';

/// Input for [ISettingsService.checkWritable].
final class CheckWritableInput extends Equatable {
  const CheckWritableInput(this.path);

  /// Absolute directory path to probe.
  final String path;

  @override
  List<Object?> get props => [path];
}
