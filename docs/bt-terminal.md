# Terminal por Bluetooth (RFCOMM + pty)

Terminal interactiva sobre Bluetooth clásico, sin red IP, sin `sshd` y sin
`rfcomm watch`/`agetty`. Un daemon propio (`scripts/bt/btshell.py`) acepta una
conexión RFCOMM y la puentea contra un pseudo-terminal cuyo hijo ejecuta una
shell real.

> Uso autorizado únicamente: equipos propios o con permiso explícito.

> **Estado actual y reglas de campo (2026-11):** el primer byte de modo se
> espera hasta **6 s** (`MODE_TIMEOUT = 6.0`); una sesión por vez; el pareo es
> **bajo demanda** (ventana con agente root, no agente permanente); el servidor
> de control es un servicio headless (`dry-devil-control`), no requiere la GUI.
> Reglas de pantalla/servicios, botones y roadmap en
> [`deployment.md`](deployment.md).

## Por qué no `rfcomm watch` + `agetty`

- `rfcomm watch` sólo crea el dispositivo y lanza un programa; no hay control
  del ciclo de vida ni del tamaño de la TTY.
- `agetty` añade login, PAM y utmp: más piezas para un enlace que ya está
  autenticado por el pareo Bluetooth.
- Con `sdptool add SP` + `--compat` la conexión dependía de un modo
  deprecado de BlueZ y el resultado era frágil.

El daemon propio hace exactamente tres cosas: `bind`/`listen` RFCOMM,
`pty.fork` y un bucle `select`. Nada más.

## Arquitectura

```mermaid
flowchart LR
    subgraph Android
        APP[App / Serial Bluetooth Terminal]
    end

    subgraph Pi["Raspberry Pi"]
        RF["socket RFCOMM<br/>canal 1 (SPP)"]
        BR["bucle select"]
        PTY["pty master"]
        SH["bash -l<br/>(usuario faci)"]
        CTL["servidor de control<br/>127.0.0.1:8765 (NDJSON)"]
        GUIC["Cubits / servicios<br/>de Dry Devil"]
    end

    APP -- "0x00 / bytes crudos" --> RF
    RF --> BR
    BR -- "os.write" --> PTY
    PTY --> SH
    SH -- "stdout/stderr" --> PTY
    PTY -- "os.read" --> BR
    BR --> RF
    APP -. "0x01 + NDJSON" .-> CTL
    CTL -.-> GUIC
```

### Componentes

| Pieza | Responsabilidad |
|---|---|
| `RfcommListener` | `socket(AF_BLUETOOTH, SOCK_STREAM, BTPROTO_RFCOMM)`, `bind`, `listen`, `accept` |
| `Session` | `pty.fork()`, `execve` de la shell, bucle `select` socket ⇄ pty |
| `ControlBridge` | puente cliente ⇄ `127.0.0.1:8765` con `select` |
| `write_all` | escritura completa en la pty (puede ser parcial) |
| `_reap` | cierre ordenado: SIGHUP → SIGTERM → SIGKILL, `waitpid` |

### Ciclo de una sesión

1. El teléfono se conecta al canal 1 (ya emparejado y `trusted`).
2. El daemon lee el primer byte: `0x01` deriva a control, `0x00` (o nada) a
   la shell y cualquier otro byte se reenvía como primera tecla.
3. `pty.fork()` crea el par maestro/esclavo; el hijo hace `setsid` y toma la
   pty como terminal de control.
4. El hijo baja privilegios al usuario configurado y ejecuta `bash -l`.
5. El padre fija `TIOCSWINSZ` (30×120 por defecto) y entra en `select`.
6. Bytes del socket → `os.write` en la pty. Salida de la pty → `sendall` al
   socket.
7. Al cerrar el cliente, el shell o la conexión, se cierra la pty (SIGHUP) y
   se espera al hijo. El listener vuelve a aceptar.

El shell ve una TTY real: `tail -f`, `top`, colores ANSI, `Ctrl-C`, `Ctrl-Z`,
`jobs`, `less`, editores de línea, etc.

## Canal 1 — SPP con byte de modo (implementado)

Todo viaja por el **mismo** canal SPP, el **canal RFCOMM 1**: no hay canal 2.
El primer byte de la conexión elige el modo y el resto es flujo crudo:

| Primer byte | Modo |
|---|---|
| `0x01` | **control**: el daemon se puentea a `127.0.0.1:8765` (NDJSON) |
| `0x00` | **TTY**: descarta el byte y arranca la shell |
| cualquier otro | **TTY**: arranca la shell y reenvía ese byte como primera tecla |
| nada (conexión vacía) | se cierra |

Los clientes TTY que no mandan byte de modo siguen funcionando igual: el
primer byte que teclean se reenvía a la pty sin pérdida.

El modo control requiere `dry-devil-control.service` activo; si el puerto 8765
no responde, el daemon cierra la conexión y vuelve a aceptar.

### Modo TTY

- Perfil **Serial Port** (`0x1101`), canal RFCOMM **1**.
- Flujo **crudo**: la app envía y recibe bytes tal cual, sin framing.
- Codificación UTF-8; `TERM=xterm-256color`.
- `Enter` debe enviarse como `\r` (0x0D): la disciplina de línea de la TTY lo
  traduce a `\n`. Si la app manda `\r\n`, aparece un `^M` y una línea vacía.
- `Ctrl-C` = `0x03`, `Ctrl-D` = `0x04`, flechas = secuencias ANSI.
- Tamaño fijo 30×120. El redimensionado queda para el modo control (ver abajo).
- Una sesión a la vez. Una segunda conexión espera en el backlog hasta que
  termine la primera.

### Cliente Android

Vive en un **proyecto separado**, fuera de este repo: `../dry_devil_client`.
Es una app Flutter/Android con canal nativo Kotlin (SPP) que lista los equipos
Bluetooth, permite elegir **Terminal** o **Operaciones** (catálogo NDJSON) y se
conecta al canal 1. **No autoconecta**: la operadora elige el equipo y el modo.
No comparte código con la app de explotación: son dos aplicaciones
independientes.

```bash
cd ../dry_devil_client
flutter build apk --release
# build/app/outputs/flutter-apk/app-release.apk
```

## Modo control (byte 0x01)

El cliente manda `0x01` como primer byte por el **mismo canal RFCOMM 1** y el
daemon reenvía el resto en ambos sentidos contra el servidor de control local
de la app (`127.0.0.1:8765`). No hay otro canal ni otro registro SDP: el canal
SPP sigue siendo el **1**.

- **Requiere `dry-devil-control.service` activo** (lo instala el `.deb` y
  arranca solo; no requiere la GUI). Si el puerto 8765 no escucha, el daemon
  registra el error y cierra la conexión Bluetooth; el listener sigue aceptando
  conexiones TTY.
- `ControlBridge` es un proxy transparente: el cliente no ve el servidor.
- Una conexión de control y una TTY no se mezclan; el daemon atiende las
  conexiones en serie.
- `--control-port` cambia el puerto (default 8765); `--no-control` deshabilita
  el modo (un `0x01` cierra la conexión).

### Framing

NDJSON en UTF-8: una línea = un objeto JSON, máximo 64 KiB. El campo `v` es la
versión del protocolo (hoy `1`). Mensajes (`hello`, `catalog`, `execute`,
`cancel`, `ping`), salidas en vivo y códigos de error están en
[`docs/features/control-api/protocol.md`](features/control-api/protocol.md).

```json
{"v":1,"id":"7f3c","type":"execute","module":"nmap","action":"scan",
 "arguments":{"target":"192.168.54.0/24"}}
```

### Semántica

- **No ejecuta shell.** `module`/`action` se resuelven contra un registro
  (allowlist) y se despachan al **mismo caso de uso que usa la GUI**.
- Historial: cada comando se registra con `origin: "remote"`, timestamp,
  `module`, `action`, argumentos, resultado y duración.
- Sin acoplamiento con la TTY: una sesión de terminal abierta no ve ni bloquea
  los comandos de control, y viceversa.
- Errores normalizados con los mismos tipos que `AppError`
  (`not_found`, `invalid_operation`, `could_not_execute`, `unexpected`).
- Versionado por el campo `v`; una versión desconocida devuelve
  `{"type":"error","code":"unsupported_protocol"}`.

## Seguridad

- Solo dispositivos **emparejados**; el `trust` se aplica en la ventana de
  pareo. La Pi queda con `Discoverable: no` fuera de la ventana.
- El agente de pareo corre como **root** solo durante la ventana
  (`dry-devil-pairing`); no hay un agente permanente auto-aceptando.
- El enlace Bluetooth clásico va cifrado por el pareo; no hay autenticación
  adicional a nivel de aplicación.
- El daemon corre como root para el `bind`, pero la shell baja a `--user`
  (`faci`). Ojo: `sudo` está configurado sin contraseña en esta Pi, así que en
  la práctica el shell equivale a root.
- El modo control no amplía privilegios: no hay shell, solo acciones
  registradas.
- Cualquier equipo emparejado obtiene terminal. Ante duda, `bluetoothctl
  remove <MAC>`.

## Instalación y operación

En una **Pi de campo** la terminal ya viene en el `.deb`:
`/usr/local/sbin/dry-devil-btshell`, `/lib/systemd/system/dry-devil-btshell.service`
y el conffile `/etc/default/dry-devil-btshell` (`BTSHELL_USER`,
`BTSHELL_CHANNEL`). El `.deb` **no** instala el drop-in `--compat` ni habilita
la unit: usa RFCOMM raw en el canal 1 y queda como opción individual. Se
enciende con `sudo dry-devil-terminal on` o **Ajustes → Control remoto →
Terminal**.

`scripts/bt/install.sh` queda **solo para desarrollo** (compilar/probar el
daemon sin reinstalar el paquete):

```bash
sudo ./scripts/bt/install.sh                 # usuario = SUDO_USER
sudo BTSHELL_USER=faci ./scripts/bt/install.sh
sudo ./scripts/bt/install.sh --channel=1
sudo ./scripts/bt/install.sh --uninstall
```

Deja `/usr/local/sbin/dry-devil-btshell` y
`/etc/systemd/system/dry-devil-btshell.service`, más el drop-in
`bluetooth.service.d/compat.conf` **solo para el modo SDP genérico de
desarrollo** (`sdptool add SP` en BlueZ ≥ 5.66). No es necesario en una Pi de
campo: el `.deb` usa RFCOMM raw y no toca BlueZ globalmente. Ver
[`deployment.md`](deployment.md).

```bash
systemctl status dry-devil-btshell
journalctl -u dry-devil-btshell -f
sdptool browse local | grep -A6 "Serial Port"   # debe mostrar Channel: 1
```

El modo control usa `127.0.0.1:8765` por defecto; `--control-port=N` lo cambia
y `--no-control` lo deshabilita (queda solo TTY). Requiere que la app esté
corriendo: si el puerto no escucha, el daemon cierra la conexión de control.

Prueba local sin Bluetooth:

```bash
python3 -m unittest scripts/bt/test_btshell.py -v
```

## Control desde Ajustes

La sección **Control remoto** de Ajustes expone un switch **Shell por
Bluetooth** que gestiona `dry-devil-btshell.service` sin teclado:

- Activar: `systemctl enable --now dry-devil-btshell.service`.
- Desactivar: `systemctl disable --now dry-devil-btshell.service`.
- Estado real: `systemctl show -p LoadState -p ActiveState -p UnitFileState`.
  `LoadState=not-found` significa que la unit no está instalada (no es un
  error) y el switch queda deshabilitado. En una Pi de campo el `.deb` instala
  la unit y el binario; ver
  [`deployment.md`](deployment.md).

El daemon sigue siendo el mismo proceso **Python** (`scripts/bt/btshell.py`)
empaquetado en `/usr/local/sbin/dry-devil-btshell`; `scripts/bt/install.sh` es
solo la vía de desarrollo. La app **solo lo habilita o deshabilita**, no
implementa la terminal. Apagar el switch corta la terminal
por Bluetooth y deja sin acceso remoto al operador conectado; no hay un canal
alternativo desde la app. Detalle de capas y estados en
[`docs/features/remote-control/flow.md`](features/remote-control/flow.md).

## Troubleshooting

| Síntoma | Causa probable | Acción |
|---|---|---|
| La app conecta pero no hay salida | la app envía `\n` en vez de `\r` | configurar *line ending* = CR |
| `connection refused` / no aparece el perfil | el cliente busca SDP en vez del canal raw | conectar al **canal RFCOMM 1**; `sdptool add SP` + `--compat` es solo para el instalador de desarrollo |
| `no se pudo escuchar en el canal 1` | canal ocupado (p. ej. `bt-console.service`) | `systemctl disable --now bt-console` |
| `Permission denied` al hacer `bind` | el daemon no corre como root | `systemctl cat dry-devil-btshell` |
| La sesión muere al apagar la pantalla | *doze* de Android | mantener la app en primer plano / wakelock |
| Salida con `^M` o basura | CRLF o ANSI sin renderizar | line ending = CR; terminal con soporte ANSI |
| El shell arranca como root | `--user` vacío | reinstalar con `BTSHELL_USER=faci` |
| El modo control se cierra al conectar | `dry-devil-control` no escucha en 8765 | `systemctl status dry-devil-control`; revisar `journalctl -u dry-devil-btshell` |
| `0x01` no hace nada | daemon arrancado con `--no-control` | reiniciar sin `--no-control` |

## Hoja de ruta

1. **App móvil**: implementada (v1) en `../dry_devil_client`: manda `0x01`,
   consume el catálogo y ejecuta operaciones. **No autoconecta** (decisión de
   campo): la operadora elige el equipo.
2. **Redimensionado**: pendiente (`{"type":"resize","cols":80,"rows":24}` por el
   modo control y `TIOCSWINSZ` en la sesión).
3. **Reconexión**: no hay autoconexión; el reintento es manual. Una sesión
   persistente (tmux/detach) queda para más adelante.
4. **Múltiples sesiones**: no; el adaptador sostiene un enlace ACL y el daemon
   una sesión. Un segundo cliente espera en backlog.
5. **Servicios del equipo**: botones para Bluetooth, terminal, control, pareo
   bajo demanda, pantalla y apagado seguro; catálogo total. Ver
   [`deployment.md`](deployment.md).
