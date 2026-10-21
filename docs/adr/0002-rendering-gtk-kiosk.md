# ADR 0002 — Render: GTK desktop (kiosk)

- **Estado**: aceptada.
- **Fecha**: 2026-10-21.

## Contexto

El target principal es una Raspberry Pi Zero 2 W con LCD SPI 3.5", pero la app
debe correr también en Pi 5 y x86_64. Se evaluó `flutter-pi` (framebuffer) y
GTK desktop.

## Decisión

Se usa **solo GTK desktop** (`flutter run -d linux`, fullscreen). Un único
codebase para todos los targets. El modo kiosk se consigue con `gtk_window_fullscreen`
y un systemd service.

## Consecuencias

- La Pi Zero 2 W requiere **Raspberry Pi OS 64-bit** (arm64), porque Flutter
  Linux desktop no soporta 32-bit ARM.
- Menos superficie de plataforma que `flutter-pi`; a cambio, el desarrollo y CI
  en x86 son triviales.
