import 'package:equatable/equatable.dart';

/// One directory offered by the touch directory picker.
///
/// [name] is the last path segment (used as the label) and [path] is the
/// absolute path the picker navigates to.
final class DirectoryEntry extends Equatable {
  const DirectoryEntry({required this.name, required this.path});

  final String name;
  final String path;

  @override
  List<Object?> get props => [name, path];
}
