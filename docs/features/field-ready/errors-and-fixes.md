# Errores encontrados y cómo se resolvieron

Registro de la puesta en marcha del control por Bluetooth desde un portátil
Debian y un celular Android. Cada caso: síntoma, causa, solución aplicada,
verificación y pendiente.

> Contexto: Pi Zero 2 W (`faci-pi-zero`, `B8:27:EB:02:09:92`), portátil
> `faci-portatil` (`60:FF:9E:01:8A:8B`), celular `40:DE:24:C5:11:2A`.

---

## 1. El pareo del portátil terminaba en `AuthenticationTimeout`

**Síntoma**

```text
Attempting to pair with B8:27:EB:02:09:92
Request confirmation
[agent] Confirm passkey 164491 (yes/no):
Failed to pair: org.bluez.Error.AuthenticationTimeout
```

`bluetoothctl info` seguía en `Paired: no`. A veces el comando ni siquiera
llegaba a la Pi.

**Causa**

- La política D-Bus de BlueZ en Raspberry Pi OS solo permite registrar
  `org.bluez.Agent1` al usuario **root**
  (`/usr/share/dbus-1/system.d/bluetooth.conf`, bloque `policy user="root"`).
  `faci` no puede registrar un agente; sin agente, la Pi no confirma el pareo.
- El agente levantado con un pipe (`printf "agent ..."; printf "default-agent"`)
  ejecutaba `default-agent` **antes** de que el registro terminara, así que
  quedaba registrado pero no como default.

**Solución aplicada**

1. Agente root temporal en la Pi:

   ```bash
   ssh -t faci@faci-pi-zero \
     'sudo systemd-run --unit=bt-agent --collect /usr/bin/python3 /tmp/bt_agent.py'
   ```

   El script registra `NoInputNoOutput` y llama a `RequestDefaultAgent`.

2. Verificar:

   ```bash
   systemctl is-active bt-agent
   journalctl -u bt-agent -n 5 --no-pager   # "agent ready"
   ```

3. Parear desde el portátil manteniendo `bluetoothctl` vivo (el pareo es
   asíncrono; un `quit` inmediato lo aborta):

   ```bash
   (printf 'pair B8:27:EB:02:09:92\n'; sleep 40) \
     | bluetoothctl --agent NoInputNoOutput --timeout 50
   bluetoothctl info B8:27:EB:02:09:92 | grep -E 'Paired|Trusted'
   ```

**Verificación**: `Paired: yes`, `Trusted: yes`, `Connected: yes` y el
`RFCOMM canal 1` funcionando.

**Pendiente**: `/tmp/bt_agent.py` se borra al reiniciar; el pareo nuevo no es
plug-and-play. Ver [`kiosk-functions.md`](kiosk-functions.md) (`dry-devil-pairing`).

---

## 2. El portátil no veía la Pi para parear

**Síntoma**

```text
Device B8:27:EB:02:09:92 not available
```

**Causa**: `Discoverable: no` (el discoverable dura 180 s y se apaga solo; tras
un reinicio vuelve a `no`). El adaptador seguía `Pairable: yes` y `Connectable:
yes`.

**Solución aplicada**

```bash
ssh faci@faci-pi-zero 'bluetoothctl discoverable on'
bluetoothctl --timeout 20 scan on   # desde el portátil
```

Con el equipo ya pareado, el portátil no necesita discoverable: conecta por MAC.
El diseño de campo usa una **ventana de pareo** solo para equipos nuevos.

---

## 3. El celular bloqueaba al portátil (`br-connection-canceled`)

**Síntoma**

```text
Attempting to connect to B8:27:EB:02:09:92
[CHG] Device ... Connected: yes
Failed to connect: org.bluez.Error.Failed br-connection-canceled
```

El RFCOMM devolvía `EHOSTDOWN` o timeout.

**Causa**: el celular tenía un ACL activo. La Pi sostiene **un enlace ACL** y el
daemon atiende **una sesión**; el segundo cliente se cancela o queda en backlog.

**Solución aplicada**

```bash
ssh faci@faci-pi-zero 'bluetoothctl disconnect 40:DE:24:C5:11:2A'
```

Después el portátil conectó (`Connection successful`) y el RFCOMM funcionó.

**Pendiente**: documentar y mostrar en la app que hay un solo cliente; no se
puede usar celular y portátil a la vez.

---

## 4. El daemon abría una shell TTY en vez del catálogo

**Síntoma**

```text
[16:42:20] conexión desde 60:FF:9E:01:8A:8B
[16:42:22] sin byte de modo; se abre TTY
[16:42:22] shell pid=2517 usuario=faci
```

El cliente recibía el prompt `faci@faci-pi-zero:~$` en vez del catálogo y la app
mostraba “La Pi no respondió al catálogo”.

**Causa**: `MODE_TIMEOUT = 2.0` era demasiado corto para un enlace RFCOMM frío
(recién pareado o tras despertar el adaptador). El byte `0x01` podía tardar más
de 2 s; el daemon vencía y abría la shell. El cliente además esperaba solo 6 s el
catálogo.

**Solución aplicada**

- `scripts/bt/btshell.py`: `MODE_TIMEOUT = 6.0`.
- Cliente: timeout del catálogo de 6 s → 15 s.
- Desplegar y reiniciar:

  ```bash
  scp scripts/bt/btshell.py faci@faci-pi-zero:/tmp/btshell.py
  ssh -t faci@faci-pi-zero \
    'sudo install -m 755 /tmp/btshell.py /usr/local/sbin/dry-devil-btshell \
     && sudo systemctl restart dry-devil-btshell'
  ```

**Verificación**

```bash
systemctl show -p MainPID -p ActiveEnterTimestamp dry-devil-btshell
grep -n 'MODE_TIMEOUT = ' /usr/local/sbin/dry-devil-btshell   # 6.0
journalctl -u dry-devil-btshell -n 5 --no-pager               # "modo control (0x01)"
```

---

## 5. El celular entraba en control pero no recibía el catálogo

**Síntoma**: el daemon registraba `modo control (0x01)`, el servidor de control
tenía una conexión `ESTAB` en `127.0.0.1:8765`, pero la app seguía “Pidiendo
catálogo a la Raspberry…”.

**Causa**: `BtClassic.instance.events` llamaba a
`receiveBroadcastStream()` en **cada** acceso. Cada llamada crea un stream nativo
nuevo y el último reemplaza el `EventSink` anterior. En `OperationsPage` el
`NdjsonClient` se suscribía primero y el listener de estado después; la respuesta
del catálogo se entregaba al listener de estado, que la ignoraba.

**Solución aplicada** (`dry_devil_client/lib/bt_classic.dart`): cachear un único
stream broadcast:

```dart
static final Stream<BtEvent> _eventStream = _events
    .receiveBroadcastStream()
    .map((raw) { /* ... */ })
    .asBroadcastStream();

Stream<BtEvent> get events => _eventStream;
```

**Verificación**: el catálogo apareció en la app y el ping se ejecutó.

---

## 6. `invalid_argument:count` al ejecutar `system.ping`

**Síntoma**

```text
> system.ping {count: 2}
✖ invalid_argument:count: invalid_argument:count
```

**Causa**: el catálogo de la Pi declara `"type":"int"` y `"type":"bool"`, pero el
cliente comparaba con `integer`/`boolean`. `count` caía en el caso `default` y se
enviaba como texto (`"2"`).

**Solución aplicada** (`operations_page.dart`): normalizar en
`CatalogArgument.fromJson`:

```dart
type: switch (rawType) {
  'int' => 'integer',
  'bool' => 'boolean',
  _ => rawType,
},
```

**Verificación**: el servidor aceptó `count` entero y devolvió el `PING` completo.

**Pendiente**: alinear el contrato de tipos en la documentación del catálogo
(`int`/`bool` vs `integer`/`boolean`).

---

## 7. El formulario conservaba el valor de la acción anterior

**Síntoma**: al pasar de Nmap a Sistema, el campo “Paquetes” mostraba
`192.168.1.0/24` (el objetivo anterior) en vez de `3`.

**Causa**: el `TextField` reutilizaba el estado/controlador anterior porque el
argumento `int` no creaba controlador (se comparaba con `integer`) y el árbol no
tenía una `key` que forzara la recreación al cambiar de acción.

**Solución aplicada**:

- controladores también para enteros (tras normalizar `int` → `integer`);
- `key: ValueKey('${_module?.id}/${_action?.id}')` en el `Column` del formulario.

**Verificación**: el formulario mostró `3` y el rango `1..10` al cambiar a
Sistema.

---

## 8. Visibilidad del socket en el hilo de escritura

**Síntoma**: sospecha de que los `write` se ejecutaran con `socket == null`
(no había logs y el catálogo no llegaba).

**Causa probable**: el campo `socket` se escribe en el hilo de conexión y se lee
en el executor de escritura; sin `@Volatile` no hay garantía de visibilidad.

**Solución aplicada** (`BtClassicPlugin.kt`):

- `@Volatile private var socket: BluetoothSocket?`;
- logs `DryDevilBT` en `write`, `write ok` y `write sin socket`.

**Verificación**

```text
D DryDevilBT: connect listo; socket asignado
D DryDevilBT: write call len=80 socket=true
D DryDevilBT: write exec len=60 socket=true
D DryDevilBT: write ok len=60
D DryDevilBT: write exec len=34 socket=true
D DryDevilBT: write ok len=34
```

La causa principal era el `EventSink` del punto 5; `@Volatile` es defensivo.

**Pendiente**: quitar o bajar los logs de diagnóstico cuando se cierre la
depuración.

---

## 9. El daemon seguía corriendo con el código viejo

**Síntoma**: el archivo en disco ya tenía el modo control, pero el log seguía
mostrando `shell pid=...` y el cliente no recibía el catálogo. El proceso tenía
un PID anterior (1857) y `systemctl` seguía activo.

**Causa**: el despliegue copiaba el archivo pero no reiniciaba un servicio que ya
estaba activo.

**Solución aplicada**: reiniciar explícitamente después de instalar:

```bash
ssh -t faci@faci-pi-zero \
  'sudo install -m 755 /tmp/btshell.py /usr/local/sbin/dry-devil-btshell \
   && sudo systemctl restart dry-devil-btshell'
```

`scripts/bt/install.sh` se corrigió para reiniciar una unit ya activa.

**Verificación**: `MainPID` nuevo, `MODE_TIMEOUT = 6.0` y
`modo control (0x01)` en el journal.

---

## 10. La Pi no arrancaba el escritorio (kiosco)

**Síntoma**: `systemctl get-default` → `multi-user.target`; lightdm inactivo;
`display-autostart.timer` deshabilitado; no existía `/etc/dry_devil/kiosk`.

**Causa** (contrato anterior, ya reemplazado):

- `scripts/raspberry-pi/setup_dry_devil.sh` ejecutaba
  `systemctl set-default multi-user.target` como default de campo (headless).
- El mismo script intentaba `dry-devil-kiosk on`, pero el chequeo
  `command -v dry-devil-kiosk` falla porque el binario está en
  `/usr/local/sbin` y ese directorio no está en el `PATH` de `faci`. Resultado:
  sin marcador, sin timer habilitado.

**Solución aplicada**

```bash
ssh -t faci@faci-pi-zero 'sudo /usr/local/sbin/dry-devil-kiosk on'
ssh -t faci@faci-pi-zero 'sudo systemctl start display-autostart.service'
```

`dry-devil-kiosk on` crea `/etc/dry_devil/kiosk`, fija `graphical.target` y
habilita `dry_devil.service` + `display-autostart.timer`;
`display-autostart.service` asegura el escritorio ahora, sin reiniciar.

**Regla que queda**: `graphical.target` es el default; la Pi arranca siempre con
escritorio y nunca vuelve a TTY. Ningún script elimina ni deshabilita el
`display-autostart.timer` como efecto colateral; solo gestiona el apagado del
panel por inactividad. `dry-devil-kiosk off` desactiva app y screensaver pero no
cambia el target ni apaga el panel; `dry-devil-display off` solo apaga la
pantalla.

**Pendiente**: corregir el script de provisión para usar la ruta absoluta
(`/usr/local/sbin/dry-devil-kiosk`), verificar marcador/timer y fijar
`graphical.target` (no `multi-user.target`).

---

## 11. El `.deb` no incluye el daemon Bluetooth

**Síntoma**: una instalación limpia solo tiene `dry-devil-control`; `btshell`
no existe salvo que se corra `scripts/bt/install.sh`. En Ajustes, el switch de
terminal queda muerto (`LoadState=not-found`).

**Causa**: el `Dockerfile` empaqueta `packaging/` + app + `dry_devil_control`;
`scripts/bt/*`, la unit y el drop-in `compat.conf` quedan fuera.

**Pendiente**: mover `btshell.py`, la unit y el drop-in a `packaging/`,
habilitar en `postinst` y agregar `Depends: python3, bluez`. Ver
[`kiosk-functions.md`](kiosk-functions.md#empaquetado).

---

## 12. `systemctl start graphical.target` pedía autenticación

**Síntoma**

```text
Failed to start graphical.target: Interactive authentication required.
```

**Causa**: `faci` no tiene permiso para iniciar unidades de sistema.

**Solución aplicada**: ejecutar con `sudo`, o desde el kiosco (que corre como
root). El botón “Pantalla” del kiosco debe encapsularlo en
`dry-devil-display`.

---

## 13. APK viejo tras los fixes

**Síntoma**: la app seguía con el comportamiento anterior aunque el código
estuviera corregido.

**Solución aplicada**

```bash
cd ../dry_devil_client
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Para distribución por HTTP, usar un query de cache (`?v=N`) y verificar que el
servidor sirva el APK nuevo. La versión instalada se puede comprobar con
`adb shell dumpsys package dev.drydevil.dry_devil_bt | grep versionName`.

---

## 14. El `default-agent` se ejecutaba antes del registro

**Síntoma**

```text
agent NoInputNoOutput
Failed to register agent object
default-agent
No agent is registered
Agent registered
```

**Causa**: el pipe envía `agent` y `default-agent` seguidos; el registro es
asíncrono y `default-agent` corre antes de que el agente exista.

**Solución aplicada**: esperar `Agent registered` antes de `default-agent`
(interactivo), o usar el agente Python que hace `RegisterAgent` y
`RequestDefaultAgent` en secuencia.

---

## 15. `Discoverable` y `Pairable` tras reiniciar

**Síntoma**: tras un reboot, `Discoverable: no` y `Pairable: yes`. El celular
pareado conecta igual; un equipo nuevo no aparece.

**Causa**: el discoverable es temporal (180 s) y no se persiste; el pareo sí
persiste en `/var/lib/bluetooth`.

**Solución de campo**: ventana de pareo bajo demanda (`dry-devil-pairing on`),
que enciende `discoverable` + agente solo unos minutos. No dejar discoverable
permanente.

---

## 16. `bt-terminal.md` decía que el control requería la app corriendo

**Síntoma**: la documentación contradecía el despliegue real: el `.deb` instala
`dry-devil-control` como servicio headless; la app Flutter no necesita estar
abierta.

**Solución aplicada**: corregir la sección “Modo control” de
[`../../bt-terminal.md`](../../bt-terminal.md) para decir que requiere
`dry-devil-control.service` activo, no la GUI.

---

## 17. El AP aparecía y desaparecía (dnsmasq ocupaba el puerto 53)

**Síntoma**: `dry-devil-hotspot start` devolvía éxito y el AP se veía un
instante, pero desaparecía; `journalctl -u dry-devil-hotspot` mostraba
`failed to create listening socket for 10.42.0.1: La dirección ya se está usando`.
El QR WiFi seguía visible, pero no había red a la que unirse.

**Causa**: el `.deb` recomendaba `dnsmasq` (con daemon) y el `dnsmasq.service`
del sistema arrancaba con `bind-interfaces` en `10.42.0.1:53`. Al levantar el
AP, el `dnsmasq` del hotspot no podía abrir el socket y `hostapd` terminaba
saliendo. Además, `wlan0` seguía gestionada por NetworkManager.

**Diagnóstico**:

```bash
journalctl -u dry-devil-hotspot -n 50 --no-pager
systemctl status dnsmasq --no-pager
ss -lunp | grep ':53'
```

**Solución aplicada**:

- `Recommends: hostapd, dnsmasq-base, network-manager, iw`: `dnsmasq-base`
  aporta el binario sin el daemon del sistema.
- El script detiene `dnsmasq.service` mientras el AP está arriba (libera el
  puerto 53) y lo vuelve a arrancar al parar o si el arranque falla.
- Antes de levantar el AP, el script libera `wlan0` de NetworkManager
  (`managed no`), hace flush de IPs y asigna `10.42.0.1/24`; al parar restaura
  `managed yes` y borra la IP.

**Verificación**:

```bash
systemctl status dry-devil-hotspot --no-pager
pgrep -a hostapd
ip -4 addr show wlan0          # debe mostrar 10.42.0.1/24
# desde el celular unido al AP:
curl http://10.42.0.1:8766/v1/health
```

---

## 18. El arranque ya no vuelve a TTY

**Síntoma**: tras adoptar el escritorio permanente, la Pi seguía quedándose en
consola o volvía a TTY después de un tiempo sin toques; `systemctl get-default`
mostraba `multi-user.target` o `display-autostart.service` hacía
`isolate multi-user.target`.

**Causa**: el contrato anterior usaba `multi-user.target` como default y el
screensaver volvía a headless. Ese comportamiento ya no existe:
`graphical.target` es el default y el apagado por inactividad solo baja el panel
(`dry-devil-screen off`), sin detener X, lightdm ni el kiosco.

**Solución**:

- `setup_dry_devil.sh` y `dry-devil-kiosk on` fijan `graphical.target`.
- `display-autostart.service` asegura `graphical.target` (idempotente), detecta
  LCD/táctil y ejecuta el bucle de screensaver; nunca hace
  `isolate multi-user.target` ni toca getty/tty1.
- `dry-devil-display off` y `dry-devil-screen off` solo apagan el panel.

**Diagnóstico**:

```bash
systemctl get-default                    # graphical.target
journalctl -u display-autostart -b --no-pager
dry-devil-screen status
```

---

## Comandos de diagnóstico usados

```bash
# Pi: estado del Bluetooth y del daemon
ssh faci-pi-zero 'systemctl show -p MainPID -p ActiveEnterTimestamp dry-devil-btshell'
ssh faci-pi-zero 'journalctl -u dry-devil-btshell -n 20 --no-pager'
ssh faci-pi-zero 'hcitool con'
ssh faci-pi-zero 'bluetoothctl show | grep -E "Powered|Discoverable|Pairable"'
ssh faci-pi-zero 'ss -ltn | grep 8765'
ssh faci-pi-zero 'btmgmt info'

# Portátil: pareo y RFCOMM
bluetoothctl info B8:27:EB:02:09:92
(printf 'pair B8:27:EB:02:09:92\n'; sleep 40) | bluetoothctl --agent NoInputNoOutput --timeout 50

# Android: logs del plugin nativo
adb logcat -d -s DryDevilBT
adb shell dumpsys package dev.drydevil.dry_devil_bt | grep versionName
```

## Lecciones

- El pareo de BlueZ necesita un agente **root** y un `default-agent` efectivo.
- El `pair` es asíncrono: no cerrar `bluetoothctl` antes del resultado.
- Un enlace ACL y una sesión a la vez; desconectar el otro cliente.
- El primer byte de control puede tardar en un enlace frío: 6 s de margen.
- En Android, un `EventChannel` tiene un solo `EventSink`; compartir el stream.
- El catálogo usa `int`/`bool`; normalizar en el cliente.
- El timer de pantalla es sagrado: no se elimina ni se deshabilita como efecto
  colateral; solo gestiona el apagado del panel por inactividad. El default es
  `graphical.target` y el escritorio no vuelve a TTY. Solo `dry-devil-kiosk off`
  es el opt-out explícito (app + screensaver, no el target).
