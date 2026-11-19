/// Identificador local para una captura importada.
///
/// Se deriva de la marca de tiempo en microsegundos más un índice para evitar
/// colisiones cuando se importan varias capturas del mismo paquete en el mismo
/// instante. El índice lo aporta el caso de uso, que recorre las capturas del
/// manifest en orden estable.
library;

/// `now.microsecondsSinceEpoch + index` como texto.
String importId(DateTime now, int index) {
  return '${now.microsecondsSinceEpoch + index}';
}
