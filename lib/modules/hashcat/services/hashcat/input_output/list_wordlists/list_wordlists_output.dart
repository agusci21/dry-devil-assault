import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist_catalog.dart';

/// Resultado de listar diccionarios y candidatos SSID.
sealed class ListHashcatWordlistsOutput {
  const ListHashcatWordlistsOutput();
}

final class HashcatWordlistsSuccess extends ListHashcatWordlistsOutput {
  const HashcatWordlistsSuccess(this.catalog);

  final HashcatWordlistCatalog catalog;
}

final class HashcatWordlistsFailed extends ListHashcatWordlistsOutput {
  const HashcatWordlistsFailed(this.error);

  final AppError error;
}
