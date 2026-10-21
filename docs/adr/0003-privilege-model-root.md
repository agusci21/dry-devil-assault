# ADR 0003 — Modelo de privilegios: app como root

- **Estado**: aceptada.
- **Fecha**: 2026-10-21.

## Contexto

`nmap`, `hcxtools` y `aircrack-ng` requieren privilegios (raw sockets, modo
monitor). Se evaluó `sudo` por comando y un daemon helper con capabilities.

## Decisión

La app corre **como root** en el dispositivo dedicado. `IProcessRunner` ejecuta
los comandos directamente, sin escalado. Es el modelo típico de herramientas
kiosk de auditoría y mantiene la implementación simple.

## Consecuencias

- **Riesgo**: correr como root amplía el impacto de un bug. Se documenta y se
  recomienda un dispositivo dedicado y aislado.
- La abstracción `IProcessRunner` permite cambiar el mecanismo de privilegios
  más adelante sin tocar las capas superiores.
