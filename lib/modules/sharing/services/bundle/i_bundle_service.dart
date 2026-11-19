import 'package:dry_devil/modules/sharing/services/bundle/input_output/compose_bundle/compose_bundle_input.dart';
import 'package:dry_devil/modules/sharing/services/bundle/input_output/compose_bundle/compose_bundle_output.dart';
import 'package:dry_devil/modules/sharing/services/bundle/input_output/read_bundle/read_bundle_input.dart';
import 'package:dry_devil/modules/sharing/services/bundle/input_output/read_bundle/read_bundle_output.dart';

/// Empaquetado y lectura de `.ddshare`.
///
/// Operación técnica atómica: calcula digests, arma el ZIP, aplica el envelope
/// `DDSE` y, al leer, valida y extrae. No decide el flujo de negocio (eso es
/// del caso de uso) ni toca Hive.
abstract interface class IBundleService {
  /// Calcula `sha256`/`size` de [ComposeBundleInput.sources], arma
  /// `manifest.json` y `results.json`, escribe el ZIP y lo envuelve en un
  /// envelope `DDSE` (plano o cifrado) con permisos `0600`.
  Future<ComposeBundleOutput> compose(ComposeBundleInput input);

  /// Lee un envelope `DDSE`, lo descifra si hace falta, valida el ZIP, verifica
  /// cada artefacto contra el manifest y extrae solo
  /// `manifest.json`, `results.json` y `artifacts/*`.
  Future<ReadBundleOutput> read(ReadBundleInput input);
}
