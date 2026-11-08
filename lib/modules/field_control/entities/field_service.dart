/// Opciones del equipo que la app puede leer o accionar desde su UI.
///
/// Cada valor corresponde a un script de `packaging/usr/local/sbin` que, en
/// producción, vive bajo `/usr/local/sbin`. El contrato general es
/// `<script> {on|off|status} [--json]`; la excepción es `data-port`, que
/// además de `status` acepta las acciones `gadget|host`.
///
/// No son un “modo”: son toggles independientes. Activar uno no debe activar
/// los demás.
enum FieldService {
  bluetooth('bluetooth', 'Bluetooth'),
  terminal('terminal', 'Terminal'),
  control('control', 'Control remoto'),
  autostart('autostart', 'Inicio automático'),
  pairing('pairing', 'Pareo'),
  display('display', 'Pantalla'),
  dataPort('data-port', 'Puerto de datos'),
  poweroff('poweroff', 'Apagar', supportsStatus: false);

  const FieldService(this.id, this.label, {this.supportsStatus = true});

  /// Identificador estable usado en JSON y como sufijo del script.
  final String id;

  /// Etiqueta corta para la UI táctil.
  final String label;

  /// `false` cuando el script no implementa `status --json`.
  final bool supportsStatus;

  /// Nombre del ejecutable instalado en `/usr/local/sbin`.
  String get scriptName => 'dry-devil-$id';
}
