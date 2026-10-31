import 'dart:io';
import 'dart:math';

import 'package:dry_devil/integrations/bettercap/i_bettercap_caplet_store.dart';

/// Aplica un modo POSIX a [path]. Inyectable para no depender de `chmod` en los
/// tests que no verifican permisos.
typedef CapletModeSetter = Future<void> Function(String path, String mode);

/// [IBettercapCapletStore] respaldado por `dart:io`.
///
/// El caplet se escribe con `flush: true` y se fuerza `0700` en el directorio y
/// `0600` en el archivo. El contenido incluye credenciales, por lo que la clase
/// no lo guarda en campos ni lo incluye en [BettercapCaplet.toString].
final class BettercapCapletStore implements ICapletStore {
  BettercapCapletStore({
    Directory? baseDirectory,
    CapletModeSetter? setMode,
    Random? random,
  }) : _baseDirectory = baseDirectory,
       _setMode = setMode ?? _chmod,
       _random = random ?? Random.secure();

  final Directory? _baseDirectory;
  final CapletModeSetter _setMode;
  final Random _random;

  @override
  Future<BettercapCaplet> write(String content) async {
    final base = _baseDirectory ?? Directory.systemTemp;
    final directory = Directory(
      '${base.path}/dd_bettercap_${pid}_${_suffix()}',
    );
    await directory.create(recursive: true);
    await _setMode(directory.path, '700');

    // Bettercap resuelve `-caplet` añadiendo `.cap` cuando la ruta no lo
    // incluye; usar `engine.cap` evita que busque `engine.caplet.cap`.
    //
    // Nota: el nombre debe terminar en `.cap` exactamente.
    final file = File('${directory.path}/engine.cap');
    await file.writeAsString(content, flush: true);
    await _setMode(file.path, '600');

    var deleted = false;
    Future<void> delete() async {
      if (deleted) return;
      deleted = true;
      try {
        await directory.delete(recursive: true);
      } on FileSystemException {
        // Best-effort: el caplet pudo borrarse ya o el directorio no existir.
      }
    }

    return BettercapCaplet(path: file.path, delete: delete);
  }

  /// Sufijo hexadecimal de 8 caracteres, impredecible entre sesiones.
  String _suffix() {
    final value = _random.nextInt(0x7fffffff);
    return value.toRadixString(16).padLeft(8, '0');
  }

  static Future<void> _chmod(String path, String mode) async {
    await Process.run('chmod', [mode, path]);
  }
}
