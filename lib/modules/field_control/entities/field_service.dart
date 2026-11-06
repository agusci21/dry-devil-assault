/// Funciones de campo que la app puede leer o accionar desde el kiosco.
///
/// Cada valor corresponde a un script de `packaging/usr/local/sbin` que, en
/// producción, vive bajo `/usr/local/sbin`. El contrato general es
/// `<script> {on|off|status} [--json]`; la excepción es `data-port`, que
/// además de `status` acepta las acciones `gadget|host`.
enum FieldService {
  bluetooth('bluetooth', 'Bluetooth'),
  terminal('terminal', 'Terminal'),
  control('control', 'Control remoto'),
  kiosk('kiosk', 'Kiosco'),
  pairing('pairing', 'Pareo'),
  display('display', 'Pantalla'),
  dataPort('data-port', 'Puerto de datos'),
  poweroff('poweroff', 'Apagar', supportsStatus: false),
  field('field', 'Preparar para campo', supportsStatus: false);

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
