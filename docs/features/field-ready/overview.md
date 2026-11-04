# Feature: modo campo (plug-and-play)

## Objetivo

Que la operadora pueda:

1. sacar la Raspberry Pi del bolsillo,
2. conectarla a una batería,
3. abrir la app del celular,
4. conectarse por Bluetooth,
5. ejecutar operaciones de auditoría,

sin tocar la Pi, sin SSH y sin recordar comandos. Una **Pi nueva** debe poder
habilitar sus funciones desde el kiosco/táctil con botones.

Este documento fija las decisiones y el alcance. La implementación se hará en
pasos posteriores (pipeline `explore → planner → implementer → verifier`).

## Decisiones normativas

### 1. Sin autoconectar

La app **no** debe conectar sola al abrir. Puede recordar el último equipo y
mostrarlo primero, pero la conexión la inicia la operadora con un toque. No se
implementa auto-conexión ni reconexión automática silenciosa.

### 2. Pareo bajo demanda

No hay un agente de pareo permanente auto-aceptando dispositivos. El pareo se
habilita con una **ventana** (botón del kiosco o `dry-devil-pairing on`):

- `bluetoothctl power on` + `pairable on`,
- `discoverable on` **solo durante la ventana** (por defecto 120 s),
- agente root `NoInputNoOutput` activo solo durante la ventana,
- al terminar: `discoverable off`, agente detenido, `trust` aplicado al equipo
  que se haya pareado.

El agente debe correr como **root** porque la política D-Bus de BlueZ
(`/usr/share/dbus-1/system.d/bluetooth.conf`) solo permite registrar
`org.bluez.Agent1` al usuario `root`. `faci` no puede.

### 3. Pantalla: el timer nunca se elimina

Regla dura:

- El `display-autostart.timer` **no se elimina** nunca. Los scripts de
  instalación, provisión y campo **no lo deshabilitan ni reemplazan** como
  efecto colateral.
- El único opt-out explícito es `dry-devil-kiosk off` (deshabilita kiosco +
  timer); `dry-devil-kiosk on` los restaura. `dry-devil-display` nunca toca el
  timer.
- `multi-user.target` es el target por defecto.
- Si hay pantalla conectada (LCD declarada por overlay o GPIO de presencia), el
  timer arranca `graphical.target`.
- Si en `CONFIRM_SECONDS` (60 s por defecto) nadie toca la pantalla, la Pi vuelve
  a `multi-user.target` y libera X/lightdm/kiosco; el panel queda en consola (no
  se apaga el hardware).
- Si se usa, el escritorio y el kiosco quedan.
- `systemctl set-default graphical.target` **no** es la configuración de campo:
  anula el mecanismo de “sin uso → headless”. Solo se admite como diagnóstico
  temporal y debe revertirse a `multi-user.target`.

El celular es el control principal. La LCD es opcional: si está conectada debe
poder usarse; si no se usa, se desconecta sola.

### 4. Alcance remoto total

Toda función de la app debe poder ejecutarse por el canal de control. El
**catálogo de la Pi es la fuente de verdad** y debe reflejar el 100 % de las
funciones de la app. Hoy solo expone `nmap.scan` y `system.ping`; el resto es
deuda de implementación, no una limitación de diseño.

### 5. Pi nueva sin SSH

Una Pi recién instalada debe poder habilitar funciones desde el kiosco con
botones grandes:

- Bluetooth (adaptador encendido, pareable),
- Terminal Bluetooth (daemon `dry-devil-btshell`),
- Control remoto (servidor `dry-devil-control`),
- Modo pareo (ventana + discoverable),
- Pantalla (arrancar/ocultar escritorio sin tocar el timer),
- Apagado seguro / reinicio.

Los botones llaman a scripts idempotentes empaquetados en el `.deb`; no exponen
una shell genérica.

### 6. Un cliente a la vez

El adaptador de la Zero 2 W sostiene un enlace ACL y el daemon atiende una
sesión por vez. Celular y portátil **no** pueden estar conectados
simultáneamente; hay que desconectar uno.

## Flujo objetivo

```text
Batería → boot multi-user
          ├─ dry-devil-control (127.0.0.1:8765)
          ├─ dry-devil-btshell (RFCOMM canal 1)
          └─ display-autostart.timer (5 s)
                ├─ hay pantalla + toque → graphical + kiosco
                └─ sin toque / sin pantalla → headless

Celular → app → elegir Pi (sin autoconectar)
          ├─ no pareado → modo pareo (botón/ventana) → parear
          └─ pareado → Operaciones → catálogo → ejecutar
```

Diagramas detallados en [`flow.md`](flow.md).

## Estado actual (lo que ya funciona)

- La Pi arranca headless y `dry-devil-control` + `dry-devil-btshell` arrancan
  solos **en la Pi de referencia** (instalados con `scripts/bt/install.sh`).
- El celular ya está pareado; el catálogo y `system.ping`/`nmap.scan` funcionan
  por Bluetooth (canal 1, byte `0x01`).
- El daemon espera 6 s el byte de modo (`MODE_TIMEOUT`) y el cliente 15 s el
  catálogo.
- El APK con los fixes está compilado e instalado en el celular de referencia.

## Datos y persistencia

- No hay caja Hive para esta feature.
- El pareo persiste en `/var/lib/bluetooth` (BlueZ); no hace falta repetir la
  ventana para el mismo equipo.
- El estado de los servicios lo lleva systemd; los scripts `status` lo consultan.
- La app **no** guarda el último equipo para autoconectar (decisión). Si en el
  futuro se guarda para mostrarlo primero, no debe disparar conexión.

## Pendientes (roadmap)

| Prioridad | Pendiente | Por qué |
|---|---|---|
| P0 | Empaquetar `btshell.py`, su unit y `bluetooth.service.d/compat.conf` en el `.deb`; habilitarlo en `postinst`; agregar `Depends: python3, bluez`. | Hoy una Pi limpia no queda plug-and-play: `btshell` se instala aparte con `scripts/bt/install.sh`. |
| P0 | Panel “Funciones” en el kiosco + scripts `dry-devil-*` (Bluetooth, terminal, control, pareo, pantalla, apagado). | Una Pi nueva debe habilitar todo con botones, sin SSH. |
| P0 | Corregir `scripts/raspberry-pi/setup_dry_devil.sh`: usar `/usr/local/sbin/dry-devil-kiosk` (ruta absoluta) y verificar marcador/timer; nunca borrar el timer. | El chequeo `command -v` falla si `/usr/local/sbin` no está en `PATH` y deja el kiosco/timer apagados. |
| P1 | Servicio/CLI de pareo bajo demanda (ventana de 120 s) empaquetado; ya no depender de `/tmp/bt_agent.py`. | El agente actual se pierde al reiniciar; un celular nuevo no puede parear. |
| P1 | Apagado seguro desde el kiosco/celular + overlay read-only o botón GPIO. | Sacar la batería sin apagar puede corromper la SD. |
| P1 | Catálogo total: exponer todas las funciones de la app por control remoto. | Requisito explícito de alcance total. |
| P1 | Quickstart “solo celular” en docs. | Los docs actuales describen laptop/SSH. |
| P2 | Unificar historial del daemon headless (root) con el kiosco (`faci`). | Coherencia si se usan ambas interfaces. |
| P2 | Reloj/RTC y hora tras apagón. | Timestamps de historial/journal. |
| P2 | Bettercap/Wi-Fi en el catálogo (si “auditar redes” lo incluye). | Hoy solo Nmap/ping. |

## Criterios de aceptación

- [ ] Instalación limpia: `.deb` + batería; `dry-devil-control` y
      `dry-devil-btshell` activos sin comandos.
- [ ] Pi nueva: un botón/ventana de pareo permite emparejar un celular nuevo.
- [ ] Celular ya pareado: abrir app → elegir Pi → Operaciones → catálogo, sin
      auto-conexión y sin comandos en la Pi.
- [ ] Pantalla conectada: el timer la habilita; si no se toca, vuelve a headless;
      ningún script lo elimina/deshabilita como efecto colateral (solo el
      opt-out explícito `dry-devil-kiosk off`).
- [ ] Kiosco: panel de funciones con botones idempotentes y estado visible.
- [ ] Control remoto: el catálogo cubre todas las funciones de la app.
- [ ] Apagado seguro disponible antes de desenchufar la batería.

## Prohibiciones

- No autoconectar en la app.
- No agente de pareo permanente auto-aceptando.
- No eliminar `display-autostart.timer`; no deshabilitarlo como efecto colateral
  (solo el opt-out explícito `dry-devil-kiosk off`).
- No usar `systemctl set-default graphical.target` como configuración de campo.
- No exponer shell genérica por el canal de control.
- No asumir dos clientes Bluetooth simultáneos.

## Referencias

- [`flow.md`](flow.md) — diagramas de arranque, pareo, pantalla y control.
- [`kiosk-functions.md`](kiosk-functions.md) — repertorio de scripts y botones.
- [`errors-and-fixes.md`](errors-and-fixes.md) — errores encontrados y cómo se
  resolvieron.
- [`../../bt-terminal.md`](../../bt-terminal.md) — canal RFCOMM/SPP.
- [`../control-api/protocol.md`](../control-api/protocol.md) — protocolo NDJSON.
