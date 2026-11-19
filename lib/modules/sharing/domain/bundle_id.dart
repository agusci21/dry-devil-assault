/// Identificador global de un paquete `.ddshare`.
///
/// Es puro: no toca disco ni depende de Flutter. Combina la marca de tiempo en
/// microsegundos con 8 caracteres hex de [Random.secure] para que dos equipos
/// que exportan en el mismo instante no colisionen.
library;

import 'dart:math';

/// `b_<microsegundos>_<8 hex>` a partir de [now].
String newBundleId(DateTime now) {
  final random = Random.secure();
  final suffix = List<int>.generate(
    4,
    (_) => random.nextInt(256),
  ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  return 'b_${now.microsecondsSinceEpoch}_$suffix';
}
