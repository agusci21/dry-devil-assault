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
Por eso el esquema Hive sigue en `schemaVersion: 1` y no se añaden campos al
documento. El backend se deduce del entorno instalado al arrancar y nunca se
lee de Hive ni de `AppSettings`.

## Documento `HandshakeRecord`

| Campo | Tipo | Notas |
|---|---|---|
| `schemaVersion` | int | Hoy `1`. |
| `id` | string | Clave de la caja. |
| `interfaceName` | string | Interfaz usada (`wlan1`, …). |
| `outcome` | string | `completed`, `failed`, `cancelled` o `none`. |
| `passive` | bool | Modo pasivo/activo. |
| `startedAt` | ISO-8601 | Inicio real. |
| `finishedAt` | ISO-8601 | Fin real. |
| `durationMs` | int | Duración. |
| `targetBssid` | string? | AP objetivo, normalizado con `:`. |
| `targetSsid` | string? | SSID observado. |
| `channel` | int? | Canal del AP objetivo. |
| `exitCode` | int? | Código del proceso. |
| `hashPath` | string? | Ruta del `.22000`; `null` si no hubo hashes. |
| `hashCount` | int | Hashes escritos para el objetivo. |
| `eapolCount` | int | Líneas `WPA*02`. |
| `pmkidCount` | int | Líneas `WPA*01`. |
| `accessPointCount` | int | APs únicos vistos en eventos. |
| `clientCount` | int | Clientes únicos vistos. |
| `networks` | list | Resumen por AP. |
| `error` | string? | Error de conversión/guardado legible. |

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
    int hashCount
    int eapolCount
    int pmkidCount
    int accessPointCount
    int clientCount
    string error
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
  <id>.hc22000                  # hashes persistidos
  tmp/<id>.pcapng               # HCX: volcado temporal, se borra al convertir
  tmp/<id>-01.cap               # airmon: volcado de airodump-ng, se borra
  tmp/<id>-01.csv               # airmon: auxiliares ignorados (también .kismet.netxml)
```

- El `.hc22000` se genera con `hcxpcapngtool -o` para los tres backends.
- **HCX** escribe `tmp/<id>.pcapng` y lo convierte directamente.
- **airmon** usa el prefijo `<id>`: `airodump-ng --write` genera
  `tmp/<id>-01.cap` y auxiliares (`*.csv`, `*.kismet.netxml`) que no se leen ni
  se persisten. La app convierte el `.cap` con `hcxpcapngtool`.
- Si hay AP objetivo, el repositorio reescribe el `.22000` dejando solo las
  líneas cuyo `MAC_AP` coincide. Así el archivo guardado no contiene hashes de
  otras redes.
- Si no se capturó ningún hash, se borra el `.22000` y `hashPath` queda `null`.
- El volcado temporal (`.pcapng` o `.cap`) **siempre** se borra al terminar la
  conversión (éxito o error). Los auxiliares de `airodump-ng` no se usan y no
  forman parte del modelo.

## Acceso

- `HandshakeRepository` orquesta procesos y archivos.
- `HandshakeHistoryRepository` mapea `HandshakeRecord.toMap/fromMap`; descarta
  documentos sin `id`/interfaz/fechas.
- `HandshakeHistoryService` expone `save`/`load` con `XxxOutput`.
- El historial se ordena por `finishedAt` descendente.

## Retención

No hay purga automática todavía. Los `.22000` son pequeños, pero el historial
puede crecer con el uso; añadir retención o exportación es una decisión de
producto pendiente. No se guardan claves en claro ni contraseñas.
