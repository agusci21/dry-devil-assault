# Feature: Bettercap — modelo de datos

El módulo usa **dos cajas Hive** y **archivos de auditoría opcionales**. No
guarda eventos crudos, credenciales ni el estado del motor. La técnica
`arp.ban` **no añade cajas nuevas**: reutiliza el borrador y el historial.

> **UI vigente.** El borrador se sigue persistiendo en `bettercap_settings`,
> pero la UI ya no expone el asistente de plan: la pantalla de ataques usa sus
> **valores por defecto** y la configuración avanzada queda pendiente.
> `allTargets`/`targetMacs` son estado efímero del cubit y el run guarda el
> snapshot de lo ejecutado.

## Cajas Hive

| Caja | Clave | Contenido | Apertura |
|---|---|---|---|
| `bettercap_runs` | `run_<id>` | JSON de `BettercapRun` + `schema_version: 1` | `HiveBettercapStore` (integración) |
| `bettercap_settings` | `config` | Último borrador saneado (`BettercapPlanDraft`) + `schema_version: 3` | `HiveBettercapStore` (integración) |

- Las cajas se abren de forma perezosa dentro de `HiveBettercapStore`, nunca en
  la UI ni en el cubit.
- No se usan adapters: los documentos se guardan como mapas JSON-like
  normalizados.
- `bettercap_settings` **nunca** contiene objetivos,
  credenciales ni `Authorization`. El repositorio de settings elimina además
  claves sensibles (`password`, `username`, `secret`, `token`, etc.) a cualquier
  profundidad como defensa en profundidad.

## Diagrama ER (cajas/documentos)

```mermaid
erDiagram
  BETTERCAP_RUNS ||--o{ BETTERCAP_RUN : "clave run_<id>"
  BETTERCAP_RUN ||--o{ BETTERCAP_RUN_TARGET : "snapshot de objetivos"
  BETTERCAP_SETTINGS ||--|| BETTERCAP_PLAN_DRAFT : "clave config"

  BETTERCAP_RUNS {
    string key PK "run_<id>"
    int schema_version "1"
    string payload_json
  }

  BETTERCAP_RUN {
    string id PK "yyyyMMdd-HHmmss-4hex"
    string started_at "ISO-8601 UTC"
    string ended_at "ISO-8601 UTC"
    string interface_name
    string techniques "ids ordenados"
    int duration_seconds
    string reason "manual|timeout|engineLost|appExit|failed"
    string result "stopped|failed"
    string event_counts "tag -> contador"
    string export_path "opcional"
    string error_code "opcional"
  }

  BETTERCAP_RUN_TARGET {
    string mac
    string ipv4
    string hostname "puede ir vacío"
  }

  BETTERCAP_SETTINGS {
    string key PK "config"
    int schema_version "3"
    string payload_json
  }

  BETTERCAP_PLAN_DRAFT {
    string interface_name "opcional"
    int duration_minutes "0 = sin límite; sin máximo"
    string techniques "ids ordenados; arp.spoof XOR arp.ban"
    string arp "full_duplex, internal, interval_ms, exclude_device, power_save_off"
    string sniff "verbose, local, filter, save_pcap, light_capture"
    string dns "domains, address_mode, all, ttl"
    string http "port, redirect, sslstrip"
    string https "port, redirect, sslstrip"
    bool export_events
  }
```

`BETTERCAP_RUN_TARGET` no es una caja: se serializa dentro del array `targets`
del run. `BETTERCAP_PLAN_DRAFT` tampoco es una caja: es el payload decodificado
de `bettercap_settings`. Los objetivos **no** se persisten en
`bettercap_settings`: el run guarda el snapshot en `targets[]` (todos los IPv4 o
solo los seleccionados, según `allTargets`).

## Objetivos en memoria (estado efímero de UI)

| Campo | Tipo | Regla |
|---|---|---|
| `allTargets` | bool | Default `true`. Con `true` el plan usa **todos** los hosts con IPv4 (`effectiveTargetHosts`) y todos sus checkboxes se ven marcados. |
| `targetMacs` | set | Solo la **selección explícita** cuando `allTargets` es `false`. |
| `implicitTargets` | bool | Entra a la validación; con `true` se omite `targets_max` (>16). |

- `targetMacs` se poda al desaparecer un host; `allTargets` no se toca.
- Tocar un host con `allTargets: true` lo **excluye**: pasa a selección
  explícita con todos los demás. Volver a tocarlo lo incluye.
- `selectAllTargets()` marca todos (`allTargets: true`, `targetMacs` vacío).
- `deselectAllTargets()` (tacho) deja `allTargets: false` y `targetMacs` vacío:
  cero objetivos, todos los checkboxes desmarcados. Desde ahí se puede marcar
  uno solo.
- Ninguno de los dos vive en Hive ni en `bettercap_settings`: solo existen en el
  cubit y mueren con él. El run conserva el snapshot inmutable `targets[]`.

## Exclusividad ARP spoof / ARP ban

- `techniques[]` puede contener `arpSpoof` **o** `arpBan`, nunca ambos: activar
  una en el borrador retira la otra (`BettercapPlanDraft.toggleTechnique`).
- Ambas comparten el bloque `arp` (`internal`, `interval_ms`) y el requisito de
  gateway. `full_duplex` solo lo usa `arp.spoof`; `arp.ban` fuerza
  `set arp.spoof.forwarding false` y `set arp.spoof.fullduplex false`.
- `arp.ban` emite `arp.ban on`; `arp.spoof` emite `arp.spoof on`.
- No hay clave, caja ni `schema_version` nuevos para `arp.ban`.

## Documento `BettercapRun`

| Campo | Tipo | Notas |
|---|---|---|
| `schema_version` | int | Hoy `1`. |
| `id` | string | `yyyyMMdd-HHmmss-<4hex>`; también es la clave (`run_<id>`). |
| `started_at` | ISO-8601 UTC | Inicio real, tras arrancar el último módulo. |
| `ended_at` | ISO-8601 UTC | Fin de la ejecución. |
| `interface_name` | string | Interfaz usada. |
| `targets[]` | list | Snapshot inmutable: `{mac, ipv4, hostname}`. Contiene todos los IPv4 si el plan usó «todos», o solo los seleccionados. |
| `techniques[]` | list | Ids en orden declarado (`arpSpoof` **o** `arpBan`, `netSniff`, …). |
| `duration_seconds` | int | Duración efectiva; 0 en fallo de arranque. |
| `reason` | string | `manual`, `timeout`, `engineLost`, `appExit` o `failed`. |
| `result` | string | `stopped` o `failed`. |
| `event_counts` | map | Contadores por tag (sin eventos crudos). |
| `export_path` | string? | Ruta del `.jsonl` si se exportó. |
| `error_code` | string? | Código normalizado del fallo. |

### Reglas del historial

- Se guarda **una sola vez** por ejecución (flag `_persisted` en
  `BettercapPlanRunner`), incluso si luego se detiene el motor.
- Al guardar se **purga a 50**: se ordenan por `startedAt` ascendente y se
  eliminan las más antiguas.
- Los documentos corruptos, sin `id` o sin `started_at`, o con
  `schema_version` desconocida se **ignoran** y se cuentan/loguean
  (`bettercap.history_corrupt_ignored`). Nunca rompen la app.
- Un fallo de arranque del plan registra duración 0, `result: failed`,
  `reason: failed` y `error_code: bettercap_module_start_failed`.

## Documento `bettercap_settings`

`BettercapDraftCodec` serializa solo los valores reutilizables del borrador
(aunque la UI vigente no exponga su edición):

| Campo | Tipo | Default / regla |
|---|---|---|
| `schema_version` | int | `3`. |
| `interface_name` | string? | Se restaura solo si la interfaz sigue presente. |
| `duration_minutes` | int | Presets 0,1,2,5,10,20,30,45,60,120,180,240,360,480,720; `0` = sin límite. |
| `techniques[]` | list | Ids válidos; desconocidos se descartan. `arpSpoof` y `arpBan` se excluyen. |
| `arp.full_duplex` | bool | `true` por defecto en el codec. |
| `arp.internal` | bool | `true` (migración v3). |
| `arp.interval_ms` | int | `250`, `500`, `1000`, `2000` o `3000`; default `1000`. |
| `sniff.verbose` | bool | `false`. |
| `sniff.local` | bool | `false`. |
| `sniff.filter` | string | Preset válido o vacío. |
| `sniff.save_pcap` | bool | `false`. |
| `sniff.light_capture` | bool | `true` (sin verbose, filtro `not arp`, sin PCAP). |
| `arp.exclude_device` | bool | `true`: excluye la IP propia y la agrega al whitelist. |
| `arp.power_save_off` | bool | `true`: apaga power-save Wi-Fi mientras corre el ataque. |
| `dns.domains[]` | list | Presets permitidos, 1–3; default `lab.test`. |
| `dns.address_mode` | string | `iface`, `gateway` o `target`. |
| `dns.all` | bool | `false`. |
| `dns.ttl` | int | `64` o `1024`; default `1024`. |
| `http.port` | int | `8080` u `8082`. |
| `http.redirect` | bool | `false`. |
| `http.sslstrip` | bool | `false`. |
| `https.port` | int | `8083` u `8084`. |
| `https.redirect` | bool | `false`. |
| `https.sslstrip` | bool | `false`. |
| `export_events` | bool | `false`. |

- El guardado se hace con **debounce de 500 ms** al cambiar una técnica o un
  valor y al iniciar un ataque.
- Un documento ausente, corrupto o con versión desconocida devuelve los valores
  por defecto y registra `bettercap.settings_missing` /
  `bettercap.settings_corrupt`, sin fallar.
- **No se persisten**: objetivos (`allTargets`/`targetMacs` viven solo en el
  cubit y en el snapshot del run), credenciales, estado de ejecución ni eventos.
- `arp.ban` no requiere un campo nuevo: usa el mismo bloque `arp` y el mismo
  `techniques[]`. **Nunca** hay fila/estado ARP con ambas técnicas a la vez.

## Nivel de ayuda Nmap

El nivel de ayuda Nmap de Bettercap **no** vive en `bettercap_settings`: es un
ajuste global del operador y se guarda en la caja
`dry_devil_settings` (`app_settings`) como `bettercapNmapAssistLevel`
(`0`/`1`/`2`, defecto `1`). Ver
[`settings/data-model.md`](../settings/data-model.md).

## Archivos fuera de Hive

| Ruta | Permisos | Contenido |
|---|---|---|
| `/var/log/dry_devil/bettercap/` | `0750` | Directorio de exportación y capturas. |
| `/var/log/dry_devil/bettercap/<runId>.jsonl` | `0600` | Una línea JSON cruda por evento (opt-in). |
| `/var/log/dry_devil/bettercap/capture-<runId>.pcap` | Creado por Bettercap | Captura si `savePcap` está activo. |

- El exportador crea el directorio (`0750`) y el archivo (`0600`) al abrirlo,
  después de que todos los módulos arranquen. Si el plan hace rollback no se
  crea un archivo vacío.
- Formato JSONL: una línea por evento, flush cada 1 s o 50 eventos. Tope
  **5 MiB** por ejecución; al alcanzarlo deja de escribir y la UI avisa
  `Exportación truncada (5 MiB)`.
- El `.pcap` lo crea Bettercap y **no** se rota ni se borra automáticamente:
  queda para el operador. El `.jsonl` tampoco se purga con el historial.
- Un fallo de exportación no aborta el plan; se registra y se avisa.

## Acceso

```
BettercapCubit
  → IBettercapPlanService / IBettercapHistoryService
    → IBettercapSettingsRepository / IBettercapHistoryRepository
      → IBettercapStore
        → HiveBettercapStore → Hive
```

- `BettercapHistoryRepository` mapea `BettercapRun.toJson/fromJson`, ordena por
  `startedAt` descendente y aplica la purga.
- `BettercapSettingsRepository` delega el saneado en `BettercapDraftCodec` y
  filtra claves sensibles antes de escribir.
- El repositorio del motor entrega la ejecución a `IBettercapRunRecorder`; el
  cubit solo recarga la lista con `IBettercapHistoryService.listRuns`.
