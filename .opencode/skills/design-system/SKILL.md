---
name: design-system
description: "Widgets genéricos Dd* del design system, kiosk fullscreen, botones grandes, scroll con controles y reglas de memoria. Carga al tocar UI."
license: AGPL-3.0
---

# Design system (UI)

## Cuándo cargar

Al crear o modificar cualquier widget, componente, pantalla o estilo.

## Reglas duras

- **Agnóstico al hardware y a la resolución**: la UI debe funcionar en cualquier
  Linux de escritorio (ventana, teclado y ratón) y en el LCD 3.5" 480x320
  (fullscreen, touch). Diseñá con 480x320 como mínimo, pero no hardcodees
  tamaños absolutos de pantalla ni asumas touch: usá `DdLayout.isCompact`,
  `MediaQuery` y `DdScrollArea`. Toda pantalla debe ser navegable con teclado.
- **Usa SIEMPRE los widgets `Dd*`** de `lib/core/widgets/`:
  `DdText`, `DdButton`, `DdIconButton`, `DdPanel`, `DdInfoRow`,
  `DdStatusIndicator`, `DdDivider`, `DdProgress`, `DdAlert`, `DdDpad`,
  `DdSpeedDial`, `DdScaffold`. No uses `Text`/`ElevatedButton`/`ListView`
  crudos.
- **Scroll con controles**: se permite scroll táctil y con rueda, pero todo
  contenido que no cabe debe usar `DdScrollArea` (barra visible + botones
  arriba/abajo). Cada pulsación avanza **1/3 de la velocidad anterior**
  (`DdScrollArea.buttonStepFraction`). No uses `SingleChildScrollView` directo
  en la UI. La navegación de listas también puede hacerse con `DdDpad` o botones.
- **Una sola appbar**: no apiles una segunda barra de navegación. Los controles
  de una pantalla se acoplan a la cabecera existente y, si están relacionados,
  se agrupan en un `DdSpeedDial` (consola, vista, topología, apagado, …). El
  disparador se transforma en `X` al abrirse y las acciones se despliegan sin
  scrim ni popup.
- **Listas ancladas**: la selección debe quedar siempre completa en pantalla
  (`Scrollable.ensureVisible`); los cambios de detalle reinician el scroll.
- **Contenido granular**: usa `DdExpansionPanel` por sección e incluso por
  elemento (puerto, vulnerabilidad, script) para plegar salidas NSE largas.
- **Botones grandes**: `AppConstants.minTouchTarget` (48 lpx) como mínimo;
  `AppConstants.largeControlSize` (56) para acciones principales.
- **Kiosk**: la raíz es `DdScaffold` (fullscreen). No añadas AppBar ni menús de
  ventana.
- **Paleta y tipografía** vienen de `application/theme/app_theme.dart`
  (`AppColors`, `AppTheme.dark()`, `DdSpacing`, `DdTextStyles`). No hardcodees
  colores ni tamaños de fuente en los widgets.
- **Formatters** para mostrar valores (`core/formatters/format.dart`):
  `Format.bytes`, `Format.uptime`, `Format.temperature`, `Format.percent`,
  `Format.ipList`, `Format.load`. No formatees en el widget.
- **Memoria**: widgets lo más `const` posible; `DdText`/`DdButton` reciben datos
  simples, no reconstruyen árboles pesados. Usa `BlocBuilder(buildWhen:)` cuando
  reduzca rebuilds reales.

## Widget vs componente

- **Widget** = `StatelessWidget` (o `StatefulWidget` con `setState` simple).
- **Componente** = `StatefulWidget` cuyo estado lo maneja un `Cubit`
  (ver `state-management`). El componente recibe su cubit por constructor y, si
  es `null`, lo resuelve con `IoCManager.get<XxxCubit>()`.

## Verificación

Cada widget `Dd*` tiene un widget test en `test/core/widgets/`. Al añadir un
widget nuevo, añade su test con la misma granularidad.

Devuelve: `widgets_tocados`, `reglas_aplicadas` y `next_action`.
