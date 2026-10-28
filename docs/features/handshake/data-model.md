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
| `targetBssid` | string? | BSSID solo si hay **exactamente un** objetivo; `null` en multi/global. |
| `targetSsid` | string? | SSID si hay uno; `N redes` si hay varios; `Todas las redes` si es global. |
| `channel` | int? | Canal solo con un objetivo; `null` en multi/global. |
| `exitCode` | int? | Código del proceso. |
| `hashPath` | string? | Ruta del `.22000`; `null` si no hubo hashes. |
| `capturePath` | string? | `.cap` conservado cuando no hay `hcxpcapngtool`; `null` si se convirtió. |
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
    string capturePath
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
  <id>.hc22000                  # hashes persistidos si hay conversión
  tmp/<id>.pcapng               # HCX: volcado temporal, se borra al convertir
  tmp/<id>-01.cap               # airmon: se borra tras convertir; se conserva sin hcxpcapngtool
  tmp/<id>-01.csv               # airmon: auxiliares ignorados (también .kismet.netxml)
```

- El `.hc22000` se genera con `hcxpcapngtool -o` cuando está instalado. Si falta, airmon conserva el `.cap` y `capturePath` lo apunta.
- **HCX** escribe `tmp/<id>.pcapng` y lo convierte directamente.
- **airmon** usa el prefijo `<id>`: `airodump-ng --write` genera
  `tmp/<id>-01.cap` y auxiliares (`*.csv`, `*.kismet.netxml`) que no se leen ni
  se persisten. La app convierte el `.cap` con `hcxpcapngtool` si está; si no,
  deja el `.cap` y lo registra en `capturePath`.
- Si hay **un** AP objetivo, el repositorio filtra el `.22000` por su `MAC_AP`.
  Con varios objetivos o captura global no filtra: conserva todos los hashes
  capturados.
- Si no se capturó ningún hash, se borra el `.22000` y `hashPath` queda `null`.
- El volcado temporal (`.pcapng` o `.cap`) se borra al terminar la conversión
  (éxito o error), **salvo** el `.cap` de airmon cuando no hay
  `hcxpcapngtool`; en ese caso queda como `capturePath`. Los auxiliares de
  `airodump-ng` no se usan y no forman parte del modelo.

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
