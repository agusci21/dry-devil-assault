# Feature: puerto de datos USB (gadget u host)

## Propósito

Elegir el rol del **único puerto USB de datos** en los equipos que no tienen un
puerto host separado (Raspberry Pi Zero, Zero W y Zero 2 W). El operador decide
entre:

- **gadget**: la Pi se presenta como dispositivo y expone una red USB
  (`usb0`, `g_ether`) para que el celular o el portátil se conecten.
- **host**: la Pi actúa como host y el puerto queda libre para conectar un
  dispositivo externo (por ejemplo, tethering por USB).

En equipos con varios puertos o sin controlador USB gadget el cambio no aplica:
se informa `supported=false` y la UI oculta el elemento.

## Detección

`dry-devil-data-port` decide si el equipo soporta el cambio por el modelo:

- `/proc/device-tree/model`: debe contener `Raspberry Pi Zero` (cubre Zero,
  Zero W y Zero 2 W). Es la señal de que hay un único puerto de datos.
- `/sys/class/udc` se informa en `detail` (`udc_present`) pero **no se exige**:
  en modo host dwc2 puede no registrar la UDC y el equipo debe seguir pudiendo
  volver a gadget.

Si el modelo no es Pi Zero, `supported=false`. El resto de Linux (portátil de
desarrollo incluido) muestra la app normalmente, pero el elemento de Ajustes
no aparece y las acciones `gadget`/`host` fallan con código `3` (no soportado).

## Modos

| Modo | `config.txt` | `cmdline.txt` |
|---|---|---|
| `gadget` | `dtoverlay=dwc2,dr_mode=peripheral` | `modules-load=dwc2,g_ether`, `g_ether.dev_addr=02:dd:dd:dd:dd:01`, `g_ether.host_addr=02:dd:dd:dd:dd:02` |
| `host` | `dtoverlay=dwc2,dr_mode=host` | sin `modules-load=dwc2,g_ether` ni tokens `g_ether.*` |

El modo `otg` es válido en `config.txt`/`running`, pero la UI no lo ofrece: al
elegir gadget u host se reescribe el overlay. Detalle del formato persistido en
[`data-model.md`](data-model.md).

## Flujo

```mermaid
flowchart TD
    UI["Ajustes → Puerto único USB<br/>UsbPortSection"] --> C[FieldControlCubit]
    C --> S[IFieldControlService]
    S --> R[FieldControlRepository]
    R --> P[dry-devil-data-port]
    P --> CFG["/boot/firmware/config.txt"]
    P --> CMD["/boot/firmware/cmdline.txt"]

    H["daemon / CLI headless"] -->|"field.data_port"| S
    U["SettingsUiScreen (SDUI)<br/>field data-port-mode + button data-port-apply"] --> S

    S -->|"reboot_required = true"| D[Diálogo de reinicio]
```

- **Ajustes táctil**: el apartado **Puerto único USB** (`UsbPortSection`) muestra
  los botones Gadget/Host solo si `supported=true`. Tras aplicar, si
  `reboot_required` es verdadero, pide confirmación y ofrece reiniciar.
- **Headless**: la operación `field.data_port` del catálogo de control acepta
  `mode=gadget|host` y responde `{mode, reboot_required}`. También existe el
  script `dry-devil-data-port {gadget|host|status} [--json]`.
- **SDUI**: la pantalla `settings` incluye el campo `data-port-mode`
  (`kind=enum`), el botón `data-port-apply`, la alerta de reinicio y los botones
  `data-port-reboot` / `data-port-reboot-confirm` (con confirmación explícita)
  para reiniciar la Pi desde el celular. Ver
  [`../remote-ui/schema.md`](../remote-ui/schema.md).

## Aplicación y reinicio

- El cambio **no se aplica en caliente**: modifica el arranque y requiere
  reiniciar el equipo. El script **nunca** reinicia por su cuenta; solo informa
  `reboot_required`.
- Antes de escribir, crea `config.txt.bak` y `cmdline.txt.bak` **una sola vez**
  (no pisa un backup previo).
- `cmdline.txt` queda en una sola línea, sin tokens duplicados.
- `status` compara el modo configurado con el modo en ejecución
  (`/proc/device-tree/soc/usb@*/dr_mode`). Si difieren, `reboot_required=true`.

## Casos borde

| Caso | Comportamiento |
|---|---|
| Equipo no soportado | `supported=false`, elemento oculto en Ajustes; acciones salen con código `3`. |
| Ya está en el modo pedido | La escritura es idempotente; si `running` coincide, `reboot_required=false`. |
| Modo `otg` | `status` lo reporta como `otg`; elegir gadget/host reescribe el overlay. |
| Fallo de escritura o archivo ausente | El script sale con código `4`; la capa superior lo normaliza como `CouldNotExecute`. |
| `g_ether` activo con modo host | `host` retira `modules-load=dwc2,g_ether` y las MACs; si no, el gadget reclama el controlador y el host no se activa. |
| Prueba fuera de la Pi | `DRY_DEVIL_BOOT_DIR`, `DRY_DEVIL_MODEL_FILE`, `DRY_DEVIL_UDC_DIR` y `DRY_DEVIL_DT_DIR` permiten simular rutas. |

## Referencias

- [`data-model.md`](data-model.md) — estado persistido y transiciones.
- [`../field-ready/kiosk-functions.md`](../field-ready/kiosk-functions.md) —
  contrato de los scripts de campo.
- [`../../usb-gadget.md`](../../usb-gadget.md) — enlace USB con portátil y
  Android.
- [`../control-api/protocol.md`](../control-api/protocol.md) — operaciones del
  catálogo headless.
