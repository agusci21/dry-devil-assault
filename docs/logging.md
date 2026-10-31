# Auditoría de logs por SSH

Dry Devil escribe un log persistente pensado para diagnosticar fallos en la
Raspberry Pi sin reproducirlos delante de la pantalla táctil.

## Dónde están

| Ruta | Contenido |
|---|---|
| `/var/log/dry_devil/dry_devil.log` | Log activo (JSON Lines). |
| `/var/log/dry_devil/dry_devil.log.1…3` | Rotaciones por tamaño (1 MiB cada una). |
| `journalctl -u dry_devil` | Copia en journald de todo lo escrito a stderr. |

La ruta, el nivel y la consola `/debug` se configuran desde **Ajustes** en la
propia app y se guardan en Hive (caja `dry_devil_settings`). Los cambios se
aplican al reiniciar.

- Sin ruta personalizada, el orden de candidatos es `/var/log/dry_devil`
  (el `.deb` corre como root), luego el directorio de datos de la app y, por
  último, `/tmp`.
- Si el directorio elegido no se puede abrir, la app sigue funcionando y usa el
  siguiente candidato; si ninguno sirve, escribe solo en stderr/journald
  (evento `logging.file_unavailable`).

## Consola web en vivo (`/debug`)

La app arranca un servidor HTTP embebido que sirve el mismo flujo de eventos
desde un **ring buffer en memoria de 500 entradas** (`InMemoryLogSink`). No hay
`print` en `lib/`: todo pasa por `IAppLogger`, que escribe al fichero, a stderr
y a ese buffer.

| URL | Contenido |
|---|---|
| `http://<pi>:80/debug` | Página HTML con los eventos en vivo (SSE). |
| `http://<pi>:80/debug/events` | Stream SSE (`text/event-stream`). |
| `http://<pi>:80/debug/events.json` | Snapshot JSON del backlog actual. |

- Desde el portátil: `http://faci-pi-zero.local/debug` o `http://<ip>/debug`.
- La consola está **desactivada por defecto**: se activa en **Ajustes** y se
  elige el puerto (80 por defecto). Tras guardar hay que reiniciar.
- Solo se muestran eventos con nivel `>=` el nivel configurado en Ajustes
  (`info` por defecto). Para ver `debug`, cámbialo en Ajustes y reinicia.
- Límites: 500 entradas, **4 clientes SSE** simultáneos (al abrir el quinto se
  cierra el más antiguo) y heartbeat cada 15 s.
- El backlog es *best effort*: se pierde al reiniciar y no sustituye al fichero.
  El fichero JSONL sigue siendo el registro persistente y rotado.
- **Sin autenticación ni TLS**: cualquiera en la misma LAN puede leer IPs,
  BSSIDs y errores. No lo expongas a Internet; si no lo necesitas, desactívalo
  en Ajustes.
- Si el puerto elegido falla (por ejemplo `EACCES` al ejecutar sin root), el log
  muestra `debug_http.start_failed` y la app sigue funcionando. En desarrollo
  usa un puerto alto (8080) o ejecuta como root.

## Formato

Una entrada JSON por línea. Ejemplo real de un fallo de nmap:

```json
{"ts":"2026-10-22T15:04:05.123Z","level":"warning","event":"process.finish","message":"nmap terminó con código 1.","pid":812,"session":"1934f2a91c0","data":{"executable":"nmap","args":["-sS","10.0.0.0/24"],"exitCode":1,"durationMs":1840,"stderr":"...mensaje del error..."}}
```

Campos:

| Campo | Significado |
|---|---|
| `ts` | Fecha/hora UTC en ISO-8601. |
| `level` | `debug`, `info`, `warning`, `error` o `fatal`. |
| `event` | Nombre estable del evento (filtrable). |
| `message` | Explicación legible en español. |
| `pid`, `session` | Proceso y sesión de arranque (permite agrupar un fallo concreto). |
| `data` | Detalles del evento (comando, código de salida, stderr, error…). |

Los argumentos de comandos se redactan antes de escribirse: valores de
`password`, `passwd`, `pass`, `token`, `secret`, `api-key`, `key` y las
credenciales embebidas en URLs se sustituyen por `***`.

## Comandos útiles

```bash
# Seguir el log en vivo
sudo tail -f /var/log/dry_devil/dry_devil.log

# Últimas 200 líneas legibles
sudo tail -n 200 /var/log/dry_devil/dry_devil.log

# Solo errores y fatales
sudo grep -E '"level":"(error|fatal)"' /var/log/dry_devil/dry_devil.log

# Filtrar por evento
sudo grep '"event":"process.finish"' /var/log/dry_devil/dry_devil.log

# Errores de una sesión concreta con jq
sudo jq -c 'select(.level=="error" or .level=="fatal")' \
  /var/log/dry_devil/dry_devil.log

# Fallos de herramientas nativas con su stderr
sudo jq -c 'select(.event=="process.finish" and .data.exitCode != 0) | {ts, message, data}' \
  /var/log/dry_devil/dry_devil.log

# Historial completo de journald para el servicio
sudo journalctl -u dry_devil -b --no-pager
sudo journalctl -u dry_devil -f
```

`jq` no viene instalado por defecto en Raspberry Pi OS: `sudo apt-get install -y jq`.

## Qué mirar según el síntoma

| Síntoma | Eventos a buscar |
|---|---|
| Un escaneo nmap falla | `process.finish` con `exitCode != 0` y `data.stderr`; `nmap.start_failed`. |
| No aparecen redes WiFi | `handshake.tools_missing`, `handshake.interfaces_failed`, `handshake.privilege_check_failed`. |
| La interfaz no vuelve a modo gestionado | `handshake.interface_restore_failed`, `handshake.optional_command_failed` (nmcli/systemctl). |
| No se guarda una captura | `handshake.conversion_failed`, `handshake.output_prepare_failed`, `handshake.history_save_failed`. |
| Falla la instalación de software | `software.install_failed`, `software.privilege_check_failed`; el detalle de apt-get está en `data`. |
| La app se cierra o queda en blanco | `flutter.error`, `platform.error`, `bloc.error`, `app.start_failed`. |
| El log no se crea | `logging.file_unavailable` (permisos o tarjeta montada como solo lectura). |

Cada línea incluye `pid` y `session`; para reconstruir un arranque concreto:

```bash
SESSION=$(sudo tail -n 1 /var/log/dry_devil/dry_devil.log | jq -r .session)
sudo jq -c --arg s "$SESSION" 'select(.session==$s)' /var/log/dry_devil/dry_devil.log
```

## Nivel de detalle

El nivel se elige en **Ajustes** entre `debug`, `info`, `warning` y `error`
(`fatal` no se ofrece como mínimo). Los cambios se aplican al reiniciar.

- `info` (por defecto): arranque, comandos ejecutados, resultados y fallos.
- `debug`: además, creación/cierre de cubits y detalles de sondeo de software.
  Úsalo solo mientras diagnosticas: genera más escrituras en la tarjeta SD.

Abre **Ajustes → Nivel de log**, elige el nivel y pulsa **Guardar**. Aparece el
popup **Reinicio necesario**: pulsa **Reiniciar ahora**. El servicio systemd
(`Restart=always`) vuelve a levantar la app con el nuevo nivel.

## Rotación y limpieza

- La app rota a 1 MiB y conserva `dry_devil.log.1`, `.2` y `.3`, así que el
  consumo máximo es de unos 4 MiB aunque logrotate no esté activo.
- El paquete instala `/etc/logrotate.d/dry_devil` (semanal, 8 copias fechadas
  con `dateext`, comprimidas) para una retención mayor en la tarjeta.
- Para vaciar el log sin parar la app: `sudo truncate -s 0 /var/log/dry_devil/dry_devil.log`.
- Para recoger evidencia antes de reiniciar:

```bash
sudo tar czf /tmp/dry_devil-logs.tgz -C /var/log dry_devil
scp faci@faci-pi-zero.local:/tmp/dry_devil-logs.tgz .
```

## Privacidad

El log no guarda contraseñas ni claves: los argumentos se redactan y el stdout
de las herramientas no se persiste (solo el final del stderr cuando un comando
falla). Aun así, contiene direcciones IP, BSSID, rutas y mensajes de error del
sistema: trátalo como material de auditoría y no lo publiques sin revisarlo.

## Bettercap

El motor Bettercap se ejecuta como proceso hijo y escribe sus propios eventos
en la vista **Eventos (crudo)** del panel. Dry Devil no persiste esos eventos
por defecto: el buffer en memoria es FIFO de 500, con una ventana visible de
120 y un tope de 2048 caracteres por línea (4096 en el detalle).

- **Exportación opt-in**: si el operador activa `Exportar eventos`, se escribe
  JSONL en `/var/log/dry_devil/bettercap/<runId>.jsonl` (directorio `0750`,
  archivo `0600`, flush cada 1 s o 50 eventos, tope 5 MiB).
- **Sin credenciales en logs**: el usuario/contraseña de la API se generan por
  ejecución, viven en el caplet temporal `0600` y se borran al parar. No se
  escriben en Hive, en el historial ni en el log de auditoría.
- **Historial**: caja Hive `bettercap_runs`, 50 ejecuciones como máximo. La UI
  muestra las últimas 5 en Sesión y el listado completo en Historial.
- **Eventos de auditoría**: los fallos de arranque, parada, restauración ARP y
  exportación usan los eventos `bettercap.*` del logger normalizado
  (`bettercap.engine_started`, `bettercap.engine_stopped`,
  `bettercap.run_record_failed`, etc.).

Para diagnosticar por SSH:

```bash
sudo journalctl -u dry_devil -b --no-pager | grep -i bettercap
sudo ls -l /var/log/dry_devil/bettercap
```
