---
name: product-vision
description: "Visión de producto de Dry Devil: app única UI-first para Linux de bajos recursos, sin modos duales, con opciones individuales y control remoto. Carga antes de diseñar features o tocar despliegue."
license: AGPL-3.0
---

# Visión de producto

## Qué es Dry Devil

Dry Devil es un **asistente de auditoría de seguridad** para Linux de escasos
recursos (x86_64/arm64), pensado para hacer auditorías discretas, rápidas y sin
memorizar comandos. Orquesta herramientas (Nmap, handshakes, hashcat, bettercap,
etc.) detrás de una UI propia.

La referencia física es una pantalla de 3,5" (480x320) **sin mouse ni teclado**,
pero la misma app corre como ventana normal en un portátil o PC de escritorio.
Es una reimaginación de un entorno de escritorio de auditoría: no un producto
para Pi exclusivamente ni una build especial para “campo”.

## Reglas de producto

1. **Una sola app, sin modos duales.** No existe “modo campo”, “modo escritorio”
   ni un `prepare`/`firstboot` que active todo junto. Tampoco hay un toggle de
   “modo kiosco”: el fullscreen se activa automáticamente si el monitor mide
   480x320 o menos; en un monitor normal la app es una ventana. Un cambio que
   introduzca un modo alternativo está mal encaminado.
2. **UI-first.** Toda función debe poder ejecutarse desde la UI local, con
   botones grandes y navegación táctil/teclado. La UI es la superficie
   principal; el remoto y la CLI son caminos adicionales, no sustitutos.
3. **La UI es opcional.** Si no hay pantalla o el operador quiere ahorrar
   recursos, se puede deshabilitar el escritorio y dejar la misma app/daemon
   accesible por SDUI, Bluetooth o API web. Eso no es otro “modo”.
4. **Control remoto completo.** SDUI, BT y web deben exponer las mismas
   capacidades que la UI local. Un feature sin camino remoto es deuda.
5. **Bajos recursos.** Pi Zero 2 W (512 MB) como referencia; evitar rebuilds,
   procesos y memoria innecesarios. Nada hardcodeado de hardware, usuario,
   resolución o interfaz.
6. **Portable y discreto.** Mismo binario en Pi, portátil o dispositivo pequeño.
   La discreción es operativa (pantalla apagada, sin teclado), no una build.
7. **Opciones individuales y desactivables.** Autostart, pantalla, Bluetooth,
   terminal, pareo, API web, apagado y headless por inactividad son toggles
   independientes. Nunca se agrupan en “preparar equipo” ni se activan como
   efecto colateral.
8. **Headless por inactividad.** Tras X tiempo sin teclado/ratón se puede
   detener el entorno de escritorio y dejar la app headless para ahorrar
   recursos. Es una opción, no un modo del producto. Apagar la pantalla es otra
   opción distinta.
9. **Autorización y límites.** Aplica el contrato de AGENTS.md: auditoría
   autorizada, sin ataques indiscriminados ni persistencia fuera del
   laboratorio.

## Checklist antes de implementar

- ¿La función se puede hacer desde la UI local? Si no, ¿por qué?
- ¿También se puede hacer por SDUI/BT/web? Si no, ¿queda documentado como deuda?
- ¿Introduce un “modo” o un botón que activa varias opciones juntas? **No.**
- ¿Asume Pi, LCD, usuario, resolución o interfaz concreta? **No.**
- ¿Añade un servicio o proceso que queda corriendo sin un toggle claro? **No.**
- ¿La opción se puede desactivar fácilmente y sin dejar el equipo sin control
  remoto? **Sí.**

Devuelve: `vision_aplicada`, `modos_introducidos` (debe ser vacío),
`opciones_independientes` y `next_action`.
