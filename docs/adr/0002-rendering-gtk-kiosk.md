# ADR 0002 — Render: GTK desktop (kiosk)

- **Estado**: aceptada.
- **Fecha**: 2026-10-21.

## Contexto

El target principal es una Raspberry Pi Zero 2 W con LCD SPI 3.5", pero la app
debe correr también en Pi 5 y x86_64. Se evaluó `flutter-pi` (framebuffer) y
GTK desktop.

## Decisión

Se usa **solo GTK desktop** (`flutter run -d linux`). Un único codebase para
todos los targets. La presentación es automática: si el monitor detectado mide
480x320 o menos, la ventana se abre fullscreen y sin decoraciones; en un monitor
normal se abre como ventana de escritorio. No es un modo configurable; el
autostart es una opción independiente.

## Consecuencias

- La Pi Zero 2 W requiere **Raspberry Pi OS 64-bit** (arm64), porque Flutter
  Linux desktop no soporta 32-bit ARM.
- Menos superficie de plataforma que `flutter-pi`; a cambio, el desarrollo y CI
  en x86 son triviales.
