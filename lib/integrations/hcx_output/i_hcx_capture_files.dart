import 'package:equatable/equatable.dart';

/// Files created for one capture session.
final class HcxCaptureFilesPaths extends Equatable {
  const HcxCaptureFilesPaths({
    required this.pcapngPath,
    required this.hashPath,
  });

  final String pcapngPath;
  final String hashPath;

  @override
  List<Object?> get props => [pcapngPath, hashPath];
}

/// Filesystem boundary for capture dumps and converted hash files.
///
/// The pcapng is temporary and deleted after conversion; the `.22000` file is
/// kept because it is tiny compared with the raw dump.
abstract interface class IHcxCaptureFiles {
  /// Creates the support directories and returns the paths for [captureId].
  Future<HcxCaptureFilesPaths> prepare(String captureId);

  Future<bool> exists(String path);

  Future<List<String>> readLines(String path);

  Future<void> writeLines(String path, List<String> lines);

  /// Copia [sourcePath] en [destPath] por stream, creando el directorio padre y
  /// dejando el destino con permisos `0600`.
  Future<void> copyInto(String sourcePath, String destPath);

  Future<void> deleteFile(String path);
}
