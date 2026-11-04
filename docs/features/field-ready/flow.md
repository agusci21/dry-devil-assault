# Feature: modo campo — diagramas

## 1. Arranque, pantalla y kiosco

El timer de pantalla es el mecanismo permanente. **Ningún script lo elimina ni
lo deshabilita**; `multi-user.target` sigue siendo el default.

```mermaid
flowchart TD
    A["Batería / encendido"] --> B["multi-user.target (headless)"]
    B --> C["dry-devil-control\n127.0.0.1:8765"]
    B --> D["dry-devil-btshell\nRFCOMM canal 1"]
    B --> E["display-autostart.timer\n5 s después del boot"]
    E --> F{"¿Hay pantalla?"}
    F -- "No (sin LCD / sin GPIO)" --> B
    F -- "Sí (LCD declarada o GPIO)" --> G["systemctl start graphical.target"]
    G --> H["lightdm + dry_devil (kiosco)"]
    H --> I{"¿Toque en CONFIRM_SECONDS (60 s)?"}
    I -- "Sí" --> J["Se conserva escritorio + kiosco"]
    I -- "No" --> K["Volver a multi-user.target\nlibera X/lightdm/kiosco"]
    K --> B
```

Reglas:

- `display-autostart.timer` **nunca** se borra. Los scripts de instalación,
  provisión y campo no lo deshabilitan ni reemplazan como efecto colateral; el
  único opt-out explícito es `dry-devil-kiosk off` (`on` lo restaura).
- `systemctl set-default graphical.target` no es configuración de campo: solo
  diagnóstico temporal.
- Una pantalla conectada debe poder usarse; sin confirmación, la Pi vuelve a
  headless para ahorrar batería.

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
