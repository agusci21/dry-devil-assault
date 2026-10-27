import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/filesystem/i_directory_browser.dart';
import 'package:dry_devil/modules/settings/entities/directory_entry.dart';

/// Lists the immediate children of a directory (test seam).
typedef DirectoryLister = Stream<FileSystemEntity> Function(
  Directory directory,
);

/// Removes the writability probe file (test seam).
typedef ProbeDeleter = Future<void> Function(File file);

/// [IDirectoryBrowser] backed by `dart:io`.
///
/// The picker only needs shallow, non-recursive listings of real
/// subdirectories, so symlinks are deliberately not followed.
final class DirectoryBrowser implements IDirectoryBrowser {
  const DirectoryBrowser({DirectoryLister? lister, ProbeDeleter? deleter})
    : _lister = lister,
      _deleter = deleter;

  final DirectoryLister? _lister;
  final ProbeDeleter? _deleter;

  @override
  Future<Result<List<DirectoryEntry>>> list(String path) async {
    final normalized = _normalize(path);
    try {
      final type = await FileSystemEntity.type(normalized);
      if (type == FileSystemEntityType.notFound) {
        return const Failure(NotFound('directory_not_found'));
      }
      if (type != FileSystemEntityType.directory) {
        return const Failure(InvalidOperation('not_a_directory'));
      }

      final entries = <DirectoryEntry>[];
      final directory = Directory(normalized);
      final stream =
          _lister?.call(directory) ?? directory.list(followLinks: false);
      await for (final entity in stream) {
        if (entity is Directory) {
          entries.add(
            DirectoryEntry(name: _nameOf(entity.path), path: entity.path),
          );
        }
      }
      entries.sort(_compareEntries);
      return Success(List<DirectoryEntry>.unmodifiable(entries));
    } catch (error) {
      return Failure(
        CouldNotExecute(
          'directory_list_failed',
          details: error is FileSystemException ? error.message : '$error',
        ),
      );
    }
  }

  @override
  Future<Result<bool>> isWritable(String path) async {
    final normalized = _normalize(path);
    final directory = Directory(normalized);
    if (!await directory.exists()) return const Success(false);

    final probe = File(
      '$normalized/.dry_devil_write_probe_${pid}_'
      '${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await probe.writeAsString('', flush: true);
    } catch (_) {
      return const Success(false);
    }
    try {
      await (_deleter?.call(probe) ?? probe.delete());
    } catch (_) {
      // The file was created, so the directory is writable; cleanup is best
      // effort and must never turn a successful probe into a failure.
    }
    return const Success(true);
  }

  @override
  String parentOf(String path) {
    final normalized = _normalize(path);
    if (normalized == '/') return '/';
    return Directory(normalized).parent.path;
  }
}

String _normalize(String path) {
  var normalized = Directory(path).absolute.path;
  while (normalized.length > 1 && normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return normalized;
}

String _nameOf(String path) => path.substring(path.lastIndexOf('/') + 1);

int _compareEntries(DirectoryEntry a, DirectoryEntry b) {
  final byLowercaseName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return byLowercaseName != 0 ? byLowercaseName : a.name.compareTo(b.name);
}
