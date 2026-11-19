import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';

/// `.ddshare` presente en la bandeja de entrada.
///
/// Es solo un resumen de filesystem: el paquete no se abre ni se descifra al
/// listar. El manifest se obtiene al previsualizar o importar.
final class IncomingBundleFile extends Equatable {
  const IncomingBundleFile({
    required this.name,
    required this.path,
    required this.sizeBytes,
    required this.modifiedAt,
  });

  final String name;
  final String path;
  final int sizeBytes;
  final DateTime modifiedAt;

  @override
  List<Object?> get props => [name, path, sizeBytes, modifiedAt];
}

/// Resultado de `ListIncomingBundles`.
sealed class ListIncomingBundlesOutput {
  const ListIncomingBundlesOutput();
}

final class ListIncomingBundlesSuccess extends ListIncomingBundlesOutput {
  const ListIncomingBundlesSuccess({required this.files});

  final List<IncomingBundleFile> files;
}

final class ListIncomingBundlesFailed extends ListIncomingBundlesOutput {
  const ListIncomingBundlesFailed(this.error);

  final AppError error;
}
