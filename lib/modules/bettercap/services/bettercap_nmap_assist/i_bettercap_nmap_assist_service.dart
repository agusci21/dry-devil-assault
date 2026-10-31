import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/input_output/run_nmap_assist/run_nmap_assist_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/input_output/run_nmap_assist/run_nmap_assist_output.dart';

/// Ayuda Nmap en segundo plano para completar el inventario de Bettercap.
///
/// Reutiliza el constructor de comandos, el servicio y el parser del módulo
/// Nmap: no ejecuta procesos ni interpreta XML por su cuenta.
abstract interface class IBettercapNmapAssistService {
  /// Ejecuta el nivel solicitado. Solo hay una ejecución a la vez.
  Future<RunNmapAssistOutput> run(RunNmapAssistInput input);

  /// Cancela la ejecución activa, si la hay.
  void cancel();
}
