import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/settings/entities/directory_entry.dart';

/// Result of listing the immediate subdirectories of a path.
sealed class ListDirectoriesOutput extends Equatable {
  const ListDirectoriesOutput();
}

final class ListDirectoriesSuccess extends ListDirectoriesOutput {
  const ListDirectoriesSuccess({required this.path, required this.directories});

  /// The requested path; the picker always provides absolute paths.
  final String path;

  final List<DirectoryEntry> directories;

  @override
  List<Object?> get props => [path, directories];
}

final class ListDirectoriesFailed extends ListDirectoriesOutput {
  const ListDirectoriesFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
