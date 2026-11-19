/// Identidad estable de este equipo para el intercambio entre dispositivos.
///
/// El identificador es un valor aleatorio de 16 bytes (32 caracteres hex en
/// minúsculas) generado una sola vez y persistido en
/// `<appSupport>/dry_devil/device_id`.
abstract interface class IDeviceIdentity {
  /// Devuelve el `deviceId` local, generándolo la primera vez.
  Future<String> deviceId();

  /// Hostname del equipo (`Platform.localHostname`); vacío si no se puede leer.
  Future<String> hostname();

  /// Etiqueta legible del equipo: valor configurado o el hostname por defecto.
  ///
  /// No se hardcodea un usuario: el operador puede configurarla por entorno.
  Future<String> deviceLabel();
}
