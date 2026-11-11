// SPDX-License-Identifier: AGPL-3.0-or-later

/// Arquitectura soportada por los releases de herramientas descargables.
enum AuditToolPlatform { amd64, arm64, armv7 }

/// Traduce `uname -m` a la arquitectura usada por los assets oficiales.
///
/// No se hardcodea el modelo de equipo: el mismo binario resuelve amd64,
/// arm64 y armv7 en cualquier Linux.
final class AuditToolPlatformResolver {
  const AuditToolPlatformResolver();

  AuditToolPlatform? fromUnameMachine(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'x86_64' || 'amd64' => AuditToolPlatform.amd64,
      'aarch64' || 'arm64' => AuditToolPlatform.arm64,
      'armv7l' || 'armv7' || 'armv6l' || 'armv6' => AuditToolPlatform.armv7,
      _ => null,
    };
  }
}

extension AuditToolPlatformAssets on AuditToolPlatform {
  /// Sufijo del asset de Nuclei (`nuclei_<ver>_linux_<suffix>.zip`).
  String get nucleiAssetSuffix => switch (this) {
    AuditToolPlatform.amd64 => 'amd64',
    AuditToolPlatform.arm64 => 'arm64',
    AuditToolPlatform.armv7 => 'arm',
  };

  /// Sufijo del asset de Naabu.
  ///
  /// ProjectDiscovery no publica un binario armv7 glibc: para esa arquitectura
  /// se usa el build musl, que es estático y funciona en Raspberry Pi OS.
  String get naabuAssetSuffix => switch (this) {
    AuditToolPlatform.amd64 => 'amd64',
    AuditToolPlatform.arm64 => 'arm64',
    AuditToolPlatform.armv7 => 'armv7_musl',
  };
}
