# Feature: Captura de handshakes — modelo de datos

## Caja Hive

- Nombre: `handshake_captures`
- Clave: `id` de la captura (`microsecondsSinceEpoch` al iniciar).
- Valor: documento JSON-like pequeño; **nunca** contiene el binario pcapng.
- Apertura: perezosa dentro de `HiveHandshakeHistoryStore`, nunca en UI/cubit.

## Backend de captura (no persistido)

`HandshakeRecord` **no** guarda el backend (`HCX 6.x`, `HCX 7.x` o airmon).
El backend es estado efímero del `HandshakeCubit`: se elige en el paso
Adaptador, se usa para construir el comando y se descarta al cerrar la sesión.
El backend se deduce del entorno instalado al arrancar y nunca se lee de Hive
ni de `AppSettings`.

El esquema pasó a `schemaVersion: 2` para añadir la procedencia opcional de una
captura importada (ver [`../sharing/data-model.md`](../sharing/data-model.md)).
Un documento v1 se sigue leyendo; los cuatro campos nuevos quedan `null` y una
captura local no se distingue de antes.

## Inyección de deauth (no persistida)

`HandshakeSession.injectionStatus` es un `HandshakeInjectionStatusNotifier` que
publica `active` o `retrying` mientras corre el worker de deauth; no hay
`testing` ni paso automático a `passive`. Es **estado efímero de la sesión**: no
se persiste en Hive, no añade campos a `HandshakeRecord` ni cambia
`schemaVersion`. `HandshakeRecord` no cambia; la evidencia que queda es la
captura (`hashPath`/`capturePath`) y los eventos de la sesión.

## Documento `HandshakeRecord`

| Campo | Tipo | Notas |
|---|---|---|
| `schemaVersion` | int | Hoy `2`; se aceptan `1`, `2` o ausente al leer. |
| `id` | string | Clave de la caja. |
| `interfaceName` | string | Interfaz usada (`wlan1`, …). |
| `outcome` | string | `completed`, `failed`, `cancelled` o `none`. |
| `passive` | bool | Modo pasivo/activo. |
| `startedAt` | ISO-8601 | Inicio real. |
| `finishedAt` | ISO-8601 | Fin real. |
| `durationMs` | int | Duración. |
| `targetBssid` | string? | BSSID solo si hay **exactamente un** objetivo; `null` en multi/global. |
| `targetSsid` | string? | SSID si hay uno; `N redes` si hay varios; `Todas las redes` si es global. |
| `channel` | int? | Canal solo con un objetivo; `null` en multi/global. |
| `exitCode` | int? | Código del proceso. |
| `hashPath` | string? | Ruta del `.22000`; `null` si no hubo hashes. |
| `capturePath` | string? | Volcado crudo conservado (cancelado, fallo, sin hashes o sin `hcxpcapngtool`); `null` si se convirtió y se borró. |
| `hashCount` | int | Hashes escritos para el objetivo. |
| `eapolCount` | int | Líneas `WPA*02`. |
| `pmkidCount` | int | Líneas `WPA*01`. |
| `accessPointCount` | int | APs únicos vistos en eventos. |
| `clientCount` | int | Clientes únicos vistos. |
| `networks` | list | Resumen por AP. |
| `error` | string? | Error de conversión/guardado legible. |
| `originDeviceId` | string? | Solo en capturas importadas; `null` en propias. |
| `originDeviceLabel` | string? | Etiqueta legible del equipo de origen. |
| `originBundleId` | string? | `bundleId` del `.ddshare` que la importó. |
| `importedAt` | ISO-8601? | Momento de la importación; `null` en propias. |

### `networks[]`

| Campo | Tipo |
|---|---|
| `bssid` | string |
| `ssid` | string |
| `eapolCount` | int |
| `pmkidCount` | int |

```mermaid
erDiagram
  HANDSHAKE_CAPTURES ||--o{ HANDSHAKE_RECORD : contains
  HANDSHAKE_RECORD ||--o{ HANDSHAKE_NETWORK : groups
  HANDSHAKE_RECORD {
    string id PK
    string interfaceName
    string outcome
    bool passive
    string startedAt
    string finishedAt
    int durationMs
    string targetBssid
    string targetSsid
    int channel
    int exitCode
    string hashPath
    string capturePath
    int hashCount
    int eapolCount
    int pmkidCount
    int accessPointCount
    int clientCount
    string error
    string originDeviceId
    string originDeviceLabel
    string originBundleId
    string importedAt
  }
  HANDSHAKE_NETWORK {
    string bssid
    string ssid
    int eapolCount
    int pmkidCount
  }
```

## Archivos en disco

```
<application-support>/dry_devil/handshakes/
  <id>.hc22000                  # hashes persistidos si hay conversión
  captures/<id>.pcapng          # HCX: se escribe desde el inicio; se conserva si se cancela/falla
  captures/<id>-01.cap          # airmon: se conserva si se cancela/falla o falta hcxpcapngtool
  captures/<id>-01.csv          # airmon: auxiliares ignorados (también .kismet.netxml)
  <id>.hc22000.live             # airmon: sonda temporal de hashes; se borra al parar
```

- El `.hc22000` se genera con `hcxpcapngtool -o` cuando está instalado. Si falta, airmon conserva el `.cap` y `capturePath` lo apunta.
- **HCX** escribe `captures/<id>.pcapng` desde el arranque y lo convierte directamente.
- **airmon** usa el prefijo `<id>`: `airodump-ng --write` genera
  `captures/<id>-01.cap` y auxiliares (`*.csv`, `*.kismet.netxml`) que no se leen
  ni se persisten. La app convierte el `.cap` con `hcxpcapngtool` si está; si no,
  deja el `.cap` y lo registra en `capturePath`.
- En airmon, mientras el `.cap` crece, una sonda best-effort ejecuta
  `hcxpcapngtool -o <id>.hc22000.live <id>-01.cap` cada 3 s. Si hay hashes,
  emite el progreso al cubit (evento, métricas y auto-stop) y borra el archivo
  `.live` al detener. La conversión final sigue generando el `.hc22000`
  definitivo.
- Si hay **un** AP objetivo, el repositorio filtra el `.22000` por su `MAC_AP`.
  Con varios objetivos o captura global no filtra: conserva todos los hashes
  capturados.
- Si no se capturó ningún hash, se borra el `.22000` y `hashPath` queda `null`.
- El volcado (`.pcapng` o `.cap`) se borra **solo** si la captura terminó
  normalmente y la conversión produjo hashes. Se conserva y queda como
  `capturePath` cuando se cancela, falla el proceso/conversión, no hay hashes o
  falta `hcxpcapngtool`. Así un corte de energía no pierde la captura. Los
  auxiliares de `airodump-ng` no se usan y no forman parte del modelo.

## Acceso

- La selección múltiple/global no se persiste como lista: el record guarda un
  resumen (`targetBssid` solo si hay uno, `targetSsid` con el conteo/etiqueta).
- `HandshakeRepository` orquesta procesos y archivos.
- `HandshakeHistoryRepository` mapea `HandshakeRecord.toMap/fromMap`; descarta
  documentos sin `id`/interfaz/fechas.
- `HandshakeHistoryService` expone `save`/`load` con `XxxOutput`.
- El historial se ordena por `finishedAt` descendente.

## Retención

No hay purga automática todavía. Los `.22000` son pequeños, pero el historial
puede crecer con el uso; añadir retención o exportación es una decisión de
producto pendiente. No se guardan claves en claro ni contraseñas.
