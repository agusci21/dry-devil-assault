/// Acción de energía que puede ejecutar el equipo.
enum PowerAction {
  /// Stops the host (`systemctl poweroff`).
  shutdown,

  /// Reboots the host (`systemctl reboot`).
  reboot,

  /// Restarts only the Dry Devil service (`systemctl restart
  /// dry_devil.service`).
  restartApp,
}
