/// Descarga un diccionario HTTPS al directorio compartido de wordlists.
abstract interface class IRouterWordlistDownloader {
  /// [id] debe ser un identificador seguro; [url] sólo HTTPS permitido.
  Future<String> download({required String id, required String url});
}
