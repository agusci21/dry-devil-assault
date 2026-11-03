import 'package:dry_devil/modules/openvas/entities/openvas_requirements.dart';

/// Comprueba los requisitos del entorno para ejecutar OpenVAS.
///
/// Los resultados nunca bloquean la acción: `block` indica que falta algo
/// importante, pero la decisión final queda en el operador.
abstract class IOpenVasRequirementsProbe {
  Future<OpenVasRequirements> probe();
}
