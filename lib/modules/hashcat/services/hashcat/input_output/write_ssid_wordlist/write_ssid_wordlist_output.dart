import 'package:dry_devil/core/errors/app_error.dart';

/// Resultado de escribir el diccionario derivado del SSID.
sealed class WriteSsidWordlistOutput {
  const WriteSsidWordlistOutput();
}

final class HashcatWordlistWriteSuccess extends WriteSsidWordlistOutput {
  const HashcatWordlistWriteSuccess(this.path);

  final String path;
}

final class HashcatWordlistWriteFailed extends WriteSsidWordlistOutput {
  const HashcatWordlistWriteFailed(this.error);

  final AppError error;
}
