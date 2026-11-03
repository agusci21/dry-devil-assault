/// Archivo `.rc` temporal que Metasploit ejecuta con `msfconsole -r`.
///
/// Es el único límite que toca el filesystem para la explotación: el archivo se
/// escribe fuera del repositorio, con permisos 0600, y se borra siempre al
/// terminar la corrida (incluida la cancelación).
abstract interface class IMsfRcOutput {
  /// Escribe [content] en un `.rc` temporal y devuelve su ruta absoluta.
  ///
  /// El archivo queda con permisos 0600 (sólo lectura/escritura del operador).
  Future<String> write(String content);

  /// Lee [path] y borra el archivo (y su directorio temporal) en `finally`.
  ///
  /// Devuelve `null` cuando el archivo faltaba, era ilegible o superaba el
  /// límite de memoria. Los fallos de borrado se ignoran: son best-effort.
  Future<String?> readAndDelete(String path);
}
