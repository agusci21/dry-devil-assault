import 'package:equatable/equatable.dart';

/// Input for [ISettingsService.listDirectories].
final class ListDirectoriesInput extends Equatable {
  const ListDirectoriesInput(this.path);

  /// Absolute directory path supplied by the picker.
  final String path;

  @override
  List<Object?> get props => [path];
}
