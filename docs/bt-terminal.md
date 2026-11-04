# Terminal por Bluetooth (RFCOMM + pty)

Terminal interactiva sobre Bluetooth clásico, sin red IP, sin `sshd` y sin
`rfcomm watch`/`agetty`. Un daemon propio (`scripts/bt/btshell.py`) acepta una
conexión RFCOMM y la puentea contra un pseudo-terminal cuyo hijo ejecuta una
shell real.

> Uso autorizado únicamente: equipos propios o con permiso explícito.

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
        CTL["canal 2 (futuro)<br/>control JSON"]
        GUIC["Cubits / servicios<br/>de Dry Devil"]
    end

    APP -- "bytes crudos" --> RF
    RF --> BR
    BR -- "os.write" --> PTY
    PTY --> SH
    SH -- "stdout/stderr" --> PTY
    PTY -- "os.read" --> BR
    BR --> RF
    APP -. "JSON {module, action, arguments}" .-> CTL
    CTL -.-> GUIC
```

### Componentes

| Pieza | Responsabilidad |
|---|---|
| `RfcommListener` | `socket(AF_BLUETOOTH, SOCK_STREAM, BTPROTO_RFCOMM)`, `bind`, `listen`, `accept` |
| `Session` | `pty.fork()`, `execve` de la shell, bucle `select` socket ⇄ pty |
| `write_all` | escritura completa en la pty (puede ser parcial) |
| `_reap` | cierre ordenado: SIGHUP → SIGTERM → SIGKILL, `waitpid` |

### Ciclo de una sesión

1. El teléfono se conecta al canal 1 (ya emparejado y `trusted`).
2. `pty.fork()` crea el par maestro/esclavo; el hijo hace `setsid` y toma la
   pty como terminal de control.
3. El hijo baja privilegios al usuario configurado y ejecuta `bash -l`.
4. El padre fija `TIOCSWINSZ` (30×120 por defecto) y entra en `select`.
5. Bytes del socket → `os.write` en la pty. Salida de la pty → `sendall` al
   socket.
6. Al cerrar el cliente, el shell o la conexión, se cierra la pty (SIGHUP) y
   se espera al hijo. El listener vuelve a aceptar.

El shell ve una TTY real: `tail -f`, `top`, colores ANSI, `Ctrl-C`, `Ctrl-Z`,
`jobs`, `less`, editores de línea, etc.

## Canal 1 — TTY (implementado)

- Perfil **Serial Port** (`0x1101`), canal RFCOMM **1**.
- Flujo **crudo**: la app envía y recibe bytes tal cual, sin framing.
- Codificación UTF-8; `TERM=xterm-256color`.
- `Enter` debe enviarse como `\r` (0x0D): la disciplina de línea de la TTY lo
  traduce a `\n`. Si la app manda `\r\n`, aparece un `^M` y una línea vacía.
- `Ctrl-C` = `0x03`, `Ctrl-D` = `0x04`, flechas = secuencias ANSI.
- Tamaño fijo 30×120. El redimensionado queda para el canal 2 (ver abajo).
- Una sesión a la vez. Una segunda conexión espera en el backlog hasta que
  termine la primera.

### Cliente Android

Vive en un **proyecto separado**, fuera de este repo: `../dry_devil_client`.
Es una app Flutter/Android con canal nativo Kotlin (SPP) y `xterm`, que lista
los equipos Bluetooth, se conecta al canal 1 y abre la shell. No comparte
código con la app de explotación: son dos aplicaciones independientes.

```bash
cd ../dry_devil_client
flutter build apk --release
# build/app/outputs/flutter-apk/app-release.apk
```

## Canal 2 — control de Dry Devil (diseñado, no implementado)

Mismo transporte, **otro canal RFCOMM** y otro registro SDP (UUID privado).
No se multiplexa sobre el canal 1: la TTY es un flujo de bytes sin framing y
mezclar JSON obligaría a escapar datos y rompería el control de flujo de la
terminal.

### Envoltorio

Una línea = un objeto JSON en UTF-8 (NDJSON), máximo 4096 bytes por línea.

```json
{"v":1,"id":"7f3c","module":"nmap","action":"scan","arguments":["-vv","-O"]}
```

Respuesta:

```json
{"v":1,"id":"7f3c","status":"ok","result":{"hosts":3}}
{"v":1,"id":"7f3c","status":"error","error":{"code":"invalid_operation","message":"..."}}
```

Salidas grandes por fragmentos, con `seq` y cierre explícito:

```json
{"v":1,"id":"7f3c","seq":0,"chunk":"<base64>"}
{"v":1,"id":"7f3c","end":true}
```

Acciones largas responden primero `{"status":"accepted"}` y después emiten
eventos `{"id":"7f3c","event":"progress","percent":40}`.

### Semántica

- **No ejecuta shell.** `module`/`action` se resuelven contra un registro
  (allowlist) y se despachan al **mismo caso de uso que usa la GUI**.
- Efecto en la interfaz: idéntico a que el usuario lo hubiera hecho a mano.
  El comando se envía al cubit/servicio correspondiente, el estado se propaga
  y la UI se actualiza.
- Historial: cada comando se registra con `origin: "bluetooth"`, timestamp,
  `module`, `action`, `arguments`, resultado y duración. Aparece en el
  historial de la app como cualquier otra ejecución.
- Sin acoplamiento con el canal 1: una sesión de terminal abierta no ve ni
  bloquea los comandos de control, y viceversa.
- Errores normalizados con los mismos tipos que `AppError`
  (`not_found`, `invalid_operation`, `could_not_execute`, `unexpected`).
- Versionado por el campo `v`; una versión desconocida devuelve
  `{"status":"error","error":{"code":"unsupported_protocol"}}`.

### Registro SDP del canal 2

El canal 1 usa el registro estándar (`sdptool add SP`). El canal 2 necesita un
registro propio con UUID privado para que la app lo descubra sin hardcodear el
número de canal. Opciones, en orden de preferencia cuando se implemente:

1. `ProfileManager1` por D-Bus: BlueZ abre el socket y entrega el `fd`; es la
   vía moderna y elimina la dependencia de `--compat`.
2. Registro SDP en archivo (`sdptool add --channel=2 <archivo>`), mientras
   sigamos con el socket propio.

## Seguridad

- Solo dispositivos **emparejados y `trusted`**. La Pi queda con
  `Discoverable: no` fuera del pareo inicial.
- El enlace Bluetooth clásico va cifrado por el pareo; no hay autenticación
  adicional a nivel de aplicación.
- El daemon corre como root para el `bind`, pero la shell baja a `--user`
  (`faci`). Ojo: `sudo` está configurado sin contraseña en esta Pi, así que en
  la práctica el shell equivale a root.
- El canal 2 no amplía privilegios: no hay shell, solo acciones registradas.
- Cualquier equipo emparejado obtiene terminal. Ante duda, `bluetoothctl
  remove <MAC>`.

## Instalación y operación

```bash
sudo ./scripts/bt/install.sh                 # usuario = SUDO_USER
sudo BTSHELL_USER=faci ./scripts/bt/install.sh
sudo ./scripts/bt/install.sh --channel=1
sudo ./scripts/bt/install.sh --uninstall
```

Deja `/usr/local/sbin/dry-devil-btshell` y
`/etc/systemd/system/dry-devil-btshell.service`, más el drop-in
`bluetooth.service.d/compat.conf` (necesario para `sdptool add SP` en BlueZ
≥ 5.66).

```bash
systemctl status dry-devil-btshell
journalctl -u dry-devil-btshell -f
sdptool browse local | grep -A6 "Serial Port"   # debe mostrar Channel: 1
```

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
  error) y el switch queda deshabilitado.

El daemon sigue siendo el mismo proceso **Python** (`scripts/bt/btshell.py`)
instalado por `scripts/bt/install.sh`; la app **solo lo habilita o
deshabilita**, no implementa la terminal. Apagar el switch corta la terminal
por Bluetooth y deja sin acceso remoto al operador conectado; no hay un canal
alternativo desde la app. Detalle de capas y estados en
[`docs/features/remote-control/flow.md`](features/remote-control/flow.md).

## Troubleshooting

| Síntoma | Causa probable | Acción |
|---|---|---|
| La app conecta pero no hay salida | la app envía `\n` en vez de `\r` | configurar *line ending* = CR |
| `connection refused` / no aparece el perfil | falta el registro SDP | `sdptool add SP`; verificar `--compat` |
| `no se pudo escuchar en el canal 1` | canal ocupado (p. ej. `bt-console.service`) | `systemctl disable --now bt-console` |
| `Permission denied` al hacer `bind` | el daemon no corre como root | `systemctl cat dry-devil-btshell` |
| La sesión muere al apagar la pantalla | *doze* de Android | mantener la app en primer plano / wakelock |
| Salida con `^M` o basura | CRLF o ANSI sin renderizar | line ending = CR; terminal con soporte ANSI |
| El shell arranca como root | `--user` vacío | reinstalar con `BTSHELL_USER=faci` |

## Hoja de ruta

1. **Canal 2 + app móvil**: registrar el perfil de control y despachar por el
   registro de módulos.
2. **Redimensionado**: mensaje `{"event":"resize","cols":80,"rows":24}` por el
   canal 2 y `TIOCSWINSZ` en la sesión.
3. **Reconexión**: sesión persistente (tmux) o `--session` con detach.
4. **Múltiples sesiones**: un `select` por conexión en vez de aceptar en serie.
