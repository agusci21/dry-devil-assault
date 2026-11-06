# Feature: modo campo — diagramas

## 1. Arranque, pantalla y kiosco

`graphical.target` es el default: la Pi arranca siempre con escritorio.
**Ningún script elimina ni deshabilita** `display-autostart.timer`; solo gestiona
el apagado del panel por inactividad.

```mermaid
flowchart TD
    A["Batería / encendido"] --> B["graphical.target\n(escritorio siempre)"]
    B --> C["dry-devil-control\n127.0.0.1:8765"]
    B --> D["dry-devil-btshell\nRFCOMM canal 1"]
    B --> E["display-autostart.timer\n5 s después del boot"]
    E --> F["display-autostart.service\nasegura graphical (idempotente)"]
    F --> G{"¿LCD y táctil\nADS7846?"}
    G -- "No" --> H["Sigue el escritorio\nsin apagado automático"]
    G -- "Sí" --> I["Screensaver\nCONFIRM_SECONDS sin toques"]
    I --> J["dry-devil-screen off\n(no cambia el target)"]
    J --> K["Toque en la pantalla"]
    K --> L["dry-devil-screen on"]
    L --> I
```

Reglas:

- `graphical.target` es el default de campo; lightdm y el kiosco arrancan en el
  boot y el escritorio nunca vuelve a TTY.
- `display-autostart.timer` **nunca** se borra. Los scripts de instalación,
  provisión y campo no lo deshabilitan ni reemplazan como efecto colateral; el
  único opt-out explícito es `dry-devil-kiosk off` (`on` lo restaura).
- `dry-devil-kiosk off` desactiva app y screensaver, pero no cambia el target ni
  apaga el panel. `dry-devil-display off` solo apaga la pantalla.
- Sin uso se apaga la pantalla (blank), no el equipo; un toque la enciende. El
  LCD SPI no tiene control de retroiluminación por software.
- Si no hay LCD o no hay táctil, el escritorio sigue y no hay apagado
  automático. Nunca se hace `isolate multi-user.target`.

## 2. Pareo bajo demanda

No hay agente permanente. La ventana la abre un botón del kiosco (o
`dry-devil-pairing on`).

```mermaid
sequenceDiagram
    participant K as "Kiosco: botón Modo pareo"
    participant S as "dry-devil-pairing"
    participant BT as "BlueZ (Pi)"
    participant AG as "Agente root NoInputNoOutput"
    participant P as "Celular"

    K->>S: on (ventana 120 s)
    S->>BT: power on / pairable on
    S->>BT: discoverable on
    S->>AG: iniciar agente (solo ventana)
    P->>BT: scan + pair
    BT->>AG: RequestConfirmation
    AG-->>BT: aceptar (NoInputNoOutput)
    BT-->>P: Paired: yes
    S->>BT: trust del equipo pareado
    S->>BT: discoverable off
    S->>AG: detener agente
    P->>BT: conectar SPP canal 1 (control)
```

Condiciones:

- El agente corre como **root** por la política D-Bus de BlueZ.
- `discoverable` solo está encendido durante la ventana.
- Al cerrar la ventana se apaga `discoverable` y se detiene el agente.
- El pareo queda persistido en `/var/lib/bluetooth`; los siguientes usos no
  necesitan la ventana.

## 3. Control remoto desde el celular

```mermaid
sequenceDiagram
    participant P as "Celular (app Flutter)"
    participant BT as "dry-devil-btshell (Pi)"
    participant C as "dry-devil-control (Pi)"

    P->>BT: RFCOMM canal 1
    P->>BT: primer byte 0x01 (modo control)
    BT->>C: TCP 127.0.0.1:8765
    P->>BT: {"type":"hello"}
    P->>BT: {"type":"catalog"}
    BT->>C: relay NDJSON
    C-->>P: catalog (módulos/acciones/argumentos)
    P->>BT: {"type":"execute", ...}
    BT->>C: relay
    C-->>P: accepted / output / result
```

Notas:

- `MODE_TIMEOUT = 6 s`: en un enlace RFCOMM frío el `0x01` puede tardar; si no
  llega, el daemon abre la shell TTY y el cliente se queda sin catálogo.
- El cliente espera **15 s** el catálogo (el daemon puede tardar hasta 6 s en
  leer el byte de modo).
- Una sesión por vez: el segundo cliente espera en el backlog o debe esperar a
  que el primero cierre.
- El catálogo es la fuente de verdad y debe cubrir **todas** las funciones de la
  app (alcance total).

## 4. Kiosco: panel de funciones

Cada botón es un script idempotente `on|off|status`, empaquetado en el `.deb`.
No hay shell genérica ni comandos manuales.

```mermaid
flowchart LR
    K["Kiosco: pantalla Funciones"] --> B1["Bluetooth"]
    K --> B2["Terminal Bluetooth"]
    K --> B3["Control remoto"]
    K --> B4["Modo pareo"]
    K --> B5["Pantalla"]
    K --> B6["Apagado seguro"]

    B1 --> S1["dry-devil-bluetooth on|off|status"]
    B2 --> S2["dry-devil-terminal on|off|status"]
    B3 --> S3["dry-devil-control on|off|status"]
    B4 --> S4["dry-devil-pairing on|off|status"]
    B5 --> S5["dry-devil-display on|off|status"]
    B6 --> S6["dry-devil-poweroff (confirmación)"]
```

Detalle de contratos, estados y empaquetado en
[`kiosk-functions.md`](kiosk-functions.md).

## 5. Decisiones de la app

- **Sin autoconectar**: la app no conecta sola; la operadora elige el equipo.
- El último equipo puede recordarse solo para mostrarlo primero, nunca para
  conectar automáticamente.
- Si no hay pareo, la app guía al modo pareo del kiosco (o muestra el error
  claro); no intenta parear sola con un agente permanente.
