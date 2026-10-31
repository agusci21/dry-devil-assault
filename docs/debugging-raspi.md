# Depurar en la Raspberry Pi por SSH

Guía para ejecutar y depurar Dry Devil **en la Pi** desde VS Code en el
portátil, viendo en el portátil la terminal de `flutter run`, los `print`, los
errores de Flutter y el log de la app.

El objetivo es reproducir fallos que solo aparecen en la Pi (arm64, pantalla
pequeña, root, herramientas nativas, memoria) sin tener que teclear en el LCD.

## Cómo funciona

```mermaid
flowchart LR
  subgraph Portátil
    V[VS Code<br/>launch.json]
    T[Terminal de la tarea<br/>flutter run remoto]
    A[flutter attach local<br/>hot reload + breakpoints]
    L[127.0.0.1:8181]
  end
  subgraph Pi["Raspberry Pi"]
    R[flutter run -d linux<br/>build arm64]
    D[DDS / VM Service<br/>127.0.0.1:8181]
    G[App GTK en el LCD]
  end

  V -->|preLaunchTask| T
  T -->|rsync + SSH| R
  R --> G
  R --> D
  T -->|túnel SSH -L| L
  V -->|attach vmServiceUri| A
  A -->|compila en el portátil| L
  L --> D
```

- El **portátil** sincroniza el proyecto con `rsync` a la **misma ruta
  absoluta** en la Pi.
- La **Pi** compila y ejecuta `flutter run -d linux` en su pantalla.
- Un **túnel SSH** (`-L 8181:127.0.0.1:8181`) trae el VM Service al
  `127.0.0.1` del portátil. No se abre ningún puerto a la red.
- VS Code se **adjunta** con `flutter attach`. El hot reload se compila en el
  portátil y se envía a la app de la Pi; el build inicial sí se compila en la
  Pi.

La ruta remota debe coincidir con la local para que los breakpoints y las
pilas de llamadas apunten a los archivos correctos. Por eso el script usa
`RASPI_REMOTE_DIR=$PWD` (la misma ruta que en el portátil). Si tu usuario de la
Pi no es `faci`, crea esa ruta o define `RASPI_REMOTE_DIR` asumiendo que los
breakpoints pueden no resolverse.

## Preparación (una sola vez)

### 1. Clave SSH

Los lanzamientos de VS Code son más cómodos con clave SSH. Instálala:

```bash
./scripts/raspi_debug.sh setup-key
# o manualmente:
ssh-copy-id -i ~/.ssh/id_ed25519.pub faci@faci-pi-zero.local
```

Si no usas clave, también puedes escribir la contraseña en el terminal de la
tarea: `ControlMaster` la pide una sola vez por sesión y reutiliza la conexión
para el sync, la app y el stop.

### 2. Flutter en la Pi

Comprueba el estado:

```bash
./scripts/raspi_debug.sh doctor
```

Si falta Flutter o las dependencias de GTK:

```bash
./scripts/raspi_debug.sh setup-flutter
```

Esto instala `clang`, `cmake`, `ninja`, `libgtk-3-dev`, `liblzma-dev`, etc.,
clona el SDK en `~/flutter` **fijado a la misma versión que el portátil** y
descarga los artefactos `linux-arm64`. Puede tardar bastante y necesita unos
4 GB libres.

> **Memoria:** la Zero 2 W tiene 512 MB. Si `flutter run` se queda sin memoria,
> amplía el swap temporalmente (hasta reiniciar):
>
> ```bash
> sudo fallocate -l 2G /swapfile.drydevil
> sudo chmod 600 /swapfile.drydevil
> sudo mkswap /swapfile.drydevil
> sudo swapon /swapfile.drydevil
> ```
>
> El `doctor` avisa si el swap es menor de 512 MB.

### 3. Pantalla

La app se abre en el escritorio de la Pi. Debe haber una sesión gráfica activa
(X11 o Wayland). En Raspberry Pi OS lo normal es X11 en `:0`.

Si la Pi no tiene escritorio o no quieres mirar el LCD, usa la variante X11:

```bash
RASPI_X11=1 ./scripts/raspi_debug.sh run
```

Muestra la ventana en el portátil mediante SSH X11 forwarding (480x320). Es más
lento y no reproduce el renderizado de la Pi, pero sirve para ver errores de
arranque.

## Uso diario

Abre **Run and Debug** (F5) y elige una configuración:

| Configuración | Qué hace |
|---|---|
| **Raspberry Pi · depurar (SSH)** | Sincroniza, lanza la app en la Pi y adjunta el depurador. Uso normal. |
| **Raspberry Pi · depurar como root (SSH)** | Igual, con `sudo -n`. Necesario para reproducir el servicio systemd y los escaneos que requieren root. |
| **Raspberry Pi · depurar con X11 en el portátil** | Lanza la app remota pero muestra la ventana en el portátil. |
| **Raspberry Pi · adjuntar a app ya lanzada** | Solo adjunta al túnel 8181 existente (por ejemplo, si lanzaste la tarea `raspi: ejecutar en la Pi` a mano). |
| **Dry Devil · Linux …** | Las configuraciones locales de siempre. |

Al arrancar:

1. Se abre un **terminal dedicado** con la sincronización y el `flutter run`
   remoto. Ahí ves el build, los `print` y los errores de la app.
2. Cuando Flutter publica el VM Service, la tarea imprime
   `RASPI_DEBUG_READY` y VS Code adjunta el depurador.
3. Puedes poner breakpoints, inspeccionar variables y usar **Hot Reload** /
   **Hot Restart** desde VS Code. La tecla `r` en la terminal también funciona.

El **Hot Reload** recompila en el portátil el código Dart local. Los cambios en
`linux/`, `pubspec.yaml`, dependencias nativas o assets requieren parar y
volver a lanzar (F5) para que se reconstruyan en la Pi.

Al parar la sesión (botón rojo), la tarea `postDebugTask` detiene la app remota,
cierra el túnel y devuelve los permisos de `build/` y `.dart_tool/` si se
ejecutó como root.

### Terminal y logs

Desde **Terminal → Run Task**:

| Tarea | Para qué |
|---|---|
| `raspi: terminal` | Shell SSH interactiva en la Pi. |
| `raspi: logs en vivo` | `tail -F /tmp/dry_devil-debug/dry_devil.log` de la sesión de debug. |
| `raspi: errores del log` | Solo `error`/`fatal` del log. |
| `raspi: app instalada (journalctl)` | Reinicia el servicio `.deb` y sigue `journalctl -u dry_devil`. |
| `raspi: doctor` | Diagnóstico completo (SSH, Flutter, pantalla, deps, memoria, puertos). |
| `raspi: sincronizar` | Copia el proyecto sin lanzar la app. |
| `raspi: limpiar build remoto` | Borra `build/` y `.dart_tool/` en la Pi para forzar una compilación limpia. |
| `raspi: instalar Flutter en la Pi` | Preparación inicial del SDK. |

La sesión de debug escribe el log en el directorio configurado en **Ajustes**
(predeterminado: `/var/log/dry_devil` si hay permisos; si no, el directorio de
datos de la app o `/tmp`). `raspi: logs en vivo` lo localiza automáticamente.

Para el `.deb` instalado, el log predeterminado sigue en
`/var/log/dry_devil/dry_devil.log` (ver [`logging.md`](logging.md)).

### Consola web `/debug`

La consola está **desactivada por defecto**. Actívala en **Ajustes → Consola de
depuración**, elige el puerto y guarda. Durante una sesión de debug sin root, el
puerto 80 fallará con `EACCES`: elige 8080.

```bash
./scripts/raspi_debug.sh run
# Ajustes → activar consola, puerto 8080 → Guardar
# → popup Reinicio necesario → Reiniciar ahora
# → http://faci-pi-zero.local:8080/debug
```

Con `RASPI_SUDO=1` sí puedes usar el 80. La consola no tiene autenticación:
solo para LAN de confianza.

## Problemas frecuentes

| Síntoma | Causa / solución |
|---|---|
| `No se pudo conectar por SSH` | Ejecuta `./scripts/raspi_debug.sh setup-key` o comprueba `ssh faci@faci-pi-zero.local`. |
| `Flutter no está instalado en la Pi` | `./scripts/raspi_debug.sh setup-flutter` o define `RASPI_FLUTTER=/ruta/bin/flutter`. |
| `No hay sesión gráfica accesible` | Arranca el escritorio de la Pi o usa `RASPI_X11=1`. |
| El puerto 8181 está ocupado | `./scripts/raspi_debug.sh stop`; si persiste, `ss -ltnp \| grep 8181` en el portátil y en la Pi. |
| Se queda sin memoria al compilar | Amplía el swap (ver arriba) y evita compilar otras cosas a la vez. |
| El hot reload falla o la app queda inconsistente | Las versiones de Flutter del portátil y la Pi deben coincidir. `doctor` las muestra; reinstala con `setup-flutter` o haz un Hot Restart/F5. |
| Los breakpoints no se paran | Comprueba que la ruta remota es idéntica a la local (`RASPI_REMOTE_DIR`). |
| `sudo: a terminal is required` | La variante root necesita `ssh -t` (la tarea lo usa) y `sudo` interactivo o NOPASSWD. |
| La app sigue en la Pi tras cerrar VS Code | Cierra con el botón de stop para que se ejecute `postDebugTask`; si no, lanza `raspi: detener app en la Pi`. |
| La app funciona en el portátil pero no en la Pi | Usa la variante root y revisa `raspi: logs en vivo`; el log incluye `flutter.error`, `platform.error`, comandos y stderr. |

## Seguridad

`--disable-service-auth-codes` está desaconsejado por Flutter porque permite
conectarse al VM Service sin token. Aquí el VM Service escucha **solo en
`127.0.0.1` de la Pi** y se accede por un túnel SSH que también escucha solo en
`127.0.0.1` del portátil. No se expone a la red local. No uses este montaje en
una Pi compartida o expuesta a Internet.

## Variables de entorno

| Variable | Defecto | Uso |
|---|---|---|
| `RASPI_HOST` | `faci@faci-pi-zero.local` | Destino SSH. |
| `RASPI_PORT` | `22` | Puerto SSH. |
| `RASPI_REMOTE_DIR` | ruta local del repo | Ruta espejo en la Pi. |
| `RASPI_DDS_PORT` | `8181` | Puerto del VM Service y del túnel. Si lo cambias, cambia también `vmServiceUri` en `.vscode/launch.json`. |
| `RASPI_SUDO` | `0` | `1` para ejecutar la app como root. |
| `RASPI_X11` | `0` | `1` para X11 forwarding al portátil. |
| `RASPI_START_PAUSED` | `0` | `1` para arrancar la app pausada (breakpoints de arranque). |
| `RASPI_FLUTTER` | autodetectado | Ruta al `bin/flutter` de la Pi. |
| `RASPI_FLUTTER_VERSION` | versión del portátil | Versión a instalar con `setup-flutter` (por ejemplo `stable`). |
| `RASPI_SSH_KEY` | `~/.ssh/id_ed25519` | Clave privada para SSH. |
