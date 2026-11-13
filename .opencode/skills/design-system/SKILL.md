---
name: design-system
description: "Widgets genéricos Dd* del design system, UI-first para 480x320, botones grandes, scroll con controles y reglas de memoria. Carga al tocar UI."
license: AGPL-3.0
---

# Design system (UI)

## Cuándo cargar

Al crear o modificar cualquier widget, componente, pantalla o estilo.

## Reglas duras

- **UI-first, sin modos duales**: la UI local es la superficie principal y debe
  poder hacer todo. No existe un “modo campo” ni un toggle de “modo kiosco”; la
  misma app corre en 480x320 touch (fullscreen automático) o como ventana de
  escritorio. Si no hay UI, el control remoto sigue disponible, pero eso es una
  opción operativa, no otro modo.
- **Agnóstico al hardware y a la resolución**: la UI debe funcionar en cualquier
  Linux de escritorio (ventana, teclado y ratón) y en el LCD 3.5" 480x320
  (fullscreen, touch). Diseñá con 480x320 como mínimo, pero no hardcodees
  tamaños absolutos de pantalla ni asumas touch: usá `DdLayout.isCompact`,
  `MediaQuery` y `DdScrollArea`. Toda pantalla debe ser navegable con teclado.
- **Paridad remota**: toda acción de UI debe tener su evento SDUI equivalente
  cuando el módulo esté expuesto por control remoto. La UI no es la única
  fuente de verdad, pero tampoco puede quedar por detrás del remoto.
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
- **Atrás y Siguiente en el app bar**: las acciones de volver y avanzar de un
  wizard o subpantalla viven en la cabecera del shell (chevrons
  izquierdo/derecho), nunca en el footer del panel. El footer solo lleva
  acciones primarias no navegables (iniciar, detener) cuando correspondan; en
  **DoS L4, `Iniciar` y `Detener` viven en el app bar**, no en el footer ni en el
  cuerpo. No dupliques «Atrás», «Continuar/Siguiente» ni las acciones primarias
  en el cuerpo.
- **Sin textos redundantes junto a controles**: si un botón o icono ya expresa
  la acción (flecha = siguiente, check = elegido, stop = detener), no repitas
  «Siguiente»/«Elegir»/«Atrás» en texto adyacente. Dejá solo metadatos que
  aporten información (riesgo, estado, motivo, contador).
- **Listas ancladas**: la selección debe quedar siempre completa en pantalla
  (`Scrollable.ensureVisible`); los cambios de detalle reinician el scroll.
- **Contenido granular**: usa `DdExpansionPanel` por sección e incluso por
  elemento (puerto, vulnerabilidad, script) para plegar salidas NSE largas.
- **Botones grandes**: `AppConstants.minTouchTarget` (48 lpx) como mínimo;
  `AppConstants.largeControlSize` (56) para acciones principales.
- **Cobertura de opciones**: toda opción operativa del binario que afecte la
  prueba debe poder seleccionarse desde la UI; las avanzadas van en
  `Opciones avanzadas`, con validación y conflictos resueltos. No ocultes
  opciones clave ni las dejes solo para la CLI.
- **Entrada híbrida**: todo campo de valor debe poder ajustarse con
  steppers/spinners y también editarse a mano; el teclado es opcional y nunca
  el único camino. La validación es la misma para ambas vías y el flujo 100 %
  táctil debe seguir existiendo. En los selectores de IP/MAC cada octeto/byte se
  edita directo al tocarlo; no agregues lápiz ni diálogo de dirección completa.
- **Pantalla completa automática**: si el monitor detectado es de 480x320 o
  menor, la raíz es `DdScaffold` y la ventana GTK va fullscreen sin
  decoraciones; en un monitor normal corre como ventana. No es un modo
  configurable ni un toggle de producto. No añadas AppBar ni menús de ventana en
  la variante compacta.
- **Paleta y tipografía** vienen de `application/theme/app_theme.dart`
  (`AppColors`, `AppTheme.dark()`, `DdSpacing`, `DdTextStyles`). No hardcodees
  colores ni tamaños de fuente en los widgets.
- **Formatters** para mostrar valores (`core/formatters/format.dart`):
  `Format.bytes`, `Format.uptime`, `Format.temperature`, `Format.percent`,
  `Format.ipList`, `Format.load`. No formatees en el widget.
- **Memoria**: widgets lo más `const` posible; `DdText`/`DdButton` reciben datos
  simples, no reconstruyen árboles pesados. Usa `BlocBuilder(buildWhen:)` cuando
  reduzca rebuilds reales.
- **Opciones individuales**: si agregás un toggle (autostart, pantalla,
  Bluetooth, headless, API web), no lo agrupes en un botón “preparar todo” ni lo
  actives como efecto colateral de otro.

## Widget vs componente

- **Widget** = `StatelessWidget` (o `StatefulWidget` con `setState` simple).
- **Componente** = `StatefulWidget` cuyo estado lo maneja un `Cubit`
  (ver `state-management`). El componente recibe su cubit por constructor y, si
  es `null`, lo resuelve con `IoCManager.get<XxxCubit>()`.

## Verificación

Cada widget `Dd*` tiene un widget test en `test/core/widgets/`. Al añadir un
widget nuevo, añade su test con la misma granularidad.

Devuelve: `widgets_tocados`, `reglas_aplicadas` y `next_action`.
