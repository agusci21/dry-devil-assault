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

### 3. Pantalla: escritorio siempre, apagado por inactividad

Regla dura:

- `graphical.target` es el default de campo: la Pi arranca siempre con escritorio
  y nunca vuelve a TTY.
- El `display-autostart.timer` **no se elimina** nunca. Los scripts de
  instalación, provisión y campo **no lo deshabilitan ni reemplazan** como
  efecto colateral; solo gestiona el apagado del panel por inactividad.
- El único opt-out explícito es `dry-devil-kiosk off` (deshabilita app y
  screensaver, pero **no** cambia el target ni apaga el panel); `dry-devil-kiosk
  on` los restaura. `dry-devil-display off` solo apaga la pantalla.
- `display-autostart.service` asegura `graphical.target` (idempotente), detecta
  LCD (GPIO o `fb_ili9486`) y táctil `ADS7846 Touchscreen`, y gestiona el
  screensaver: tras `CONFIRM_SECONDS` (60 s) sin toques ejecuta
  `dry-devil-screen off`; el siguiente toque ejecuta `dry-devil-screen on` y el
  bucle se repite.
- Si no hay LCD o no hay táctil, no gestiona el apagado: el escritorio sigue.
  Nunca hace `isolate multi-user.target` ni toca getty/tty1.
- Sin uso se apaga la pantalla (blank), no el equipo; un toque la enciende. El
  LCD SPI no tiene control de retroiluminación por software (el overlay no
  declara `led-gpios`), así que la retroiluminación puede quedar encendida.

El celular es el control principal. La LCD es opcional: si está conectada debe
poder usarse; si no se usa, la pantalla se apaga por inactividad.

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
- Pantalla (encender/apagar el panel sin tocar el timer),
- Puerto de datos USB (gadget u host en el único puerto; requiere reinicio),
- Apagado seguro / reinicio.

Los botones llaman a scripts idempotentes empaquetados en el `.deb`; no exponen
una shell genérica.

### 6. Un cliente a la vez

El adaptador de la Zero 2 W sostiene un enlace ACL y el daemon atiende una
sesión por vez. Celular y portátil **no** pueden estar conectados
simultáneamente; hay que desconectar uno.

## Flujo objetivo

```text
Batería → boot graphical.target (escritorio siempre)
          ├─ dry-devil-control (127.0.0.1:8765)
          ├─ dry-devil-btshell (RFCOMM canal 1)
          └─ display-autostart.timer (5 s)
                ├─ asegura graphical + detecta LCD/táctil
                └─ sin toque 60 s → dry-devil-screen off
                      └─ toque → dry-devil-screen on (repite)

Celular → app → elegir Pi (sin autoconectar)
          ├─ no pareado → modo pareo (botón/ventana) → parear
          └─ pareado → Operaciones → catálogo → ejecutar
```

Diagramas detallados en [`flow.md`](flow.md).

## Estado actual (lo que ya funciona)

- El `.deb` empaqueta `dry-devil-btshell` (desde `scripts/bt/btshell.py`), su
  unit, `bluetooth.service.d/compat.conf`, `dry-devil-firstboot.service`, los
  conffiles `/etc/default/dry-devil{,-btshell}`, `dry_devil_provision` y los
  scripts `/usr/local/sbin/dry-devil-{bluetooth,terminal,control,pairing,btagent,display,poweroff,field,kiosk}`.
- `postinst` habilita `dry-devil-control`, `dry-devil-btshell` y
  `dry-devil-firstboot` sin activar el kiosco. `setup_dry_devil.sh` usa
  `/usr/local/sbin/dry-devil-kiosk` absoluto, verifica marcador + timer y llama
  `/usr/local/sbin/dry-devil-field prepare`.
- En Raspberry Pi, `dry-devil-firstboot` ejecuta `prepare` + pareo de 300 s y
  escribe `/etc/dry-devil/field-configured` (`0600`); respeta
  `DRY_DEVIL_AUTOPROVISION=0`.
- La API por WiFi la sirve `dry-devil-control` (root, mismo Hive que el kiosco)
  en `8766`/`8767`; la app delega con `systemctl restart` + probe TCP y ya no
  falla por `EADDRINUSE` en la Pi. El token se genera con CSPRNG sin UI.
- El QR/URI usa la IP real (`ILocalAddressSource`): prefiere `10.42.0.1`, si no
  la primera IPv4 no link-local.
- El panel **Ajustes → Control remoto → Funciones de campo**
  (`FieldControlSection`) permite preparar para campo, alternar
  Bluetooth/Terminal/Control/Iniciar con el sistema/Pantalla, abrir modo pareo
  120 s y apagar/reiniciar con confirmación.
- **Ajustes → Puerto único USB** (`UsbPortSection`) elige **gadget** o **host**
  en la Pi Zero/Zero 2 W, con aviso de reinicio; en equipos sin un único puerto
  de datos el apartado explica que no aplica.
- La Pi arranca con escritorio (`graphical.target`); el catálogo y
  `system.ping`/`nmap.scan` funcionan por Bluetooth (canal 1, byte `0x01`). El
  daemon espera 6 s el byte de modo (`MODE_TIMEOUT`) y el cliente 15 s el
  catálogo.
- El APK con los fixes está compilado e instalado en el celular de referencia.

> El gate global de analyze/tests/cobertura tiene **deuda previa**. El estado de
> esta feature no implica cobertura 100 % global.

## Datos y persistencia

- No hay caja Hive para esta feature.
- El pareo persiste en `/var/lib/bluetooth` (BlueZ); no hace falta repetir la
  ventana para el mismo equipo.
- El estado de los servicios lo lleva systemd; los scripts `status` lo consultan.
- La app **no** guarda el último equipo para autoconectar (decisión). Si en el
  futuro se guarda para mostrarlo primero, no debe disparar conexión.

## Pendientes (roadmap)

P0 resueltos (ver [`remote-bootstrap.md`](remote-bootstrap.md)):

- `btshell.py` + unit + `bluetooth.service.d/compat.conf` empaquetados y
  habilitados en `postinst`; `Depends: python3, python3-dbus, python3-gi, bluez`.
- Scripts de campo `dry-devil-*` + panel **Funciones de campo** en Ajustes.
- `setup_dry_devil.sh` con ruta absoluta, verificación de marcador/timer y
  llamada a `dry-devil-field prepare`.
- Autoprovisión WiFi con token y `dry_devil_provision`, más firstboot en Pi.

| Prioridad | Pendiente | Por qué |
|---|---|---|
| P1 | Catálogo total: exponer todas las funciones de la app por control remoto. | Requisito explícito de alcance total. |
| P1 | Quickstart “solo celular” en docs. | [`remote-bootstrap.md`](remote-bootstrap.md) cubre el arranque; falta el flujo completo de operación diaria. |
| P2 | Unificar historial del daemon headless (root) con el kiosco (`faci`). | Coherencia si se usan ambas interfaces. |
| P2 | Reloj/RTC y hora tras apagón. | Timestamps de historial/journal. |
| P2 | Bettercap/Wi-Fi en el catálogo (si “auditar redes” lo incluye). | Hoy solo Nmap/ping. |

## Criterios de aceptación

- [ ] Instalación limpia: `.deb` + batería; `dry-devil-control` y
      `dry-devil-btshell` activos sin comandos.
- [ ] Pi nueva: un botón/ventana de pareo permite emparejar un celular nuevo.
- [ ] Celular ya pareado: abrir app → elegir Pi → Operaciones → catálogo, sin
      auto-conexión y sin comandos en la Pi.
- [ ] Pantalla conectada: el escritorio arranca siempre; tras 60 s sin toques el
      panel se apaga (`dry-devil-screen off`) y un toque lo enciende. Ningún
      script elimina/deshabilita el timer como efecto colateral (solo el opt-out
      explícito `dry-devil-kiosk off`, que no cambia el target ni apaga el panel).
- [ ] Kiosco: panel de funciones con botones idempotentes y estado visible.
- [ ] Control remoto: el catálogo cubre todas las funciones de la app.
- [ ] Apagado seguro disponible antes de desenchufar la batería.

## Prohibiciones

- No autoconectar en la app.
- No agente de pareo permanente auto-aceptando.
- No eliminar `display-autostart.timer`; no deshabilitarlo como efecto colateral
  (solo el opt-out explícito `dry-devil-kiosk off`, que no cambia el target).
- No volver a `multi-user.target` ni dejar el arranque en TTY como configuración
  de campo: el default es `graphical.target`.
- No exponer shell genérica por el canal de control.
- No asumir dos clientes Bluetooth simultáneos.

## Referencias

- [`flow.md`](flow.md) — diagramas de arranque, pareo, pantalla y control.
- [`kiosk-functions.md`](kiosk-functions.md) — repertorio de scripts y botones.
- [`errors-and-fixes.md`](errors-and-fixes.md) — errores encontrados y cómo se
  resolvieron.
- [`../../bt-terminal.md`](../../bt-terminal.md) — canal RFCOMM/SPP.
- [`../control-api/protocol.md`](../control-api/protocol.md) — protocolo NDJSON.
