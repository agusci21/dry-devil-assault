import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/settings/entities/directory_entry.dart';

/// Filesystem boundary used by the touch directory picker.
abstract interface class IDirectoryBrowser {
  /// Lists the immediate subdirectories of [path].
  ///
  /// Symlinks to directories are not followed, so they never appear in the
  /// result. A missing path yields `NotFound`; a non-directory yields
  /// `InvalidOperation`.
  Future<Result<List<DirectoryEntry>>> list(String path);

  /// Whether [path] is an existing directory that accepts a new file.
  ///
  /// A missing path, a file or a read-only directory yields `Success(false)`.
  Future<Result<bool>> isWritable(String path);

  /// Returns the normalized parent of [path]; the root is its own parent.
  String parentOf(String path);
}
