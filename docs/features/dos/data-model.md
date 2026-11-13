# Modelo de datos: DoS

## Estado actual: Hive implementado (2026-11-13)

El historial de ejecuciones se persiste en Hive. `DosService` entrega cada
sesión finalizada a `IDosHistoryRepository`; `DosHistoryRepository` escribe el
documento, aplica la retención y lo lee de vuelta con `DosRunRecord.fromJson`.
`DosCubit` consume el historial a través del servicio y lo muestra al terminar,
también después de reiniciar la app.

No se persisten payloads completos, credenciales, claves ni rutas locales. Solo
se registra la técnica, el objetivo y los parámetros operativos necesarios para
auditar la prueba.

## Documento `DosRunRecord`

```mermaid
erDiagram
    DOS_RUN_RECORD {
        string id PK
        datetime startedAt
        datetime finishedAt
        string techniqueId
        string family
        string target
        int port
        int durationSeconds
        int rate
        int concurrency
        string interfaceName
        string bssid
        string spoofSource
        int exitCode
        string outcome
        string errorCode
        map options
    }
```

| Campo | Tipo | Notas |
|---|---|---|
| `id` | `String` | Identificador de la ejecución y clave en Hive. |
| `startedAt` | `DateTime` | Inicio en UTC al serializar. |
| `finishedAt` | `DateTime?` | Puede faltar si la app se cerró abruptamente. |
| `techniqueId` | `String` | Id del catálogo (`syn_flood`, `slowloris`, …). |
| `family` | `DosFamily` | Familia declarativa de la técnica. |
| `target` | `String` | Host, resolver o objetivo normalizado. |
| `port` | `int?` | Puerto cuando aplica. |
| `durationSeconds` | `int?` | Duración configurada. |
| `rate` | `int?` | Tasa configurada (pps o conn/s). |
| `concurrency` | `int?` | Concurrencia configurada. |
| `interfaceName` | `String?` | Interfaz usada por recursos/inalámbrico. |
| `bssid` | `String?` | BSSID del AP en inalámbrico. |
| `spoofSource` | `String?` | Víctima spoofeada en amplificación. |
| `exitCode` | `int?` | Código de salida del binario. |
| `outcome` | `DosOutcome` | `completed`, `failed`, `cancelled` o `interrupted`. |
| `errorCode` | `String?` | Código normalizado cuando falla (`dos_process_failed`, …). |
| `options` | `Map<String,Object?>` | Flags primitivos de L4 y L7 (`flood`, `randSource`, `portSweep`, `tcpFlag`, `dataSize`, `ttl`, `sourcePort`, `window`, `fragment`, `tos`, `sourceIp`, `dataLength`, `path`, `concurrency`, `interval`, `tls`, `rate`). Sin payloads. |

`outcome = none` solo se usa en la sesión viva antes de terminar; un registro de
historial debe tener un resultado final.

## Hive: caja `dos_history`

- **Caja:** `dos_history`.
- **Clave:** `DosRunRecord.id` (String).
- **Valor:** `DosRunRecord.toJson()` (mapa JSON-like), con `family` y `outcome`
  serializados por `.name` y fechas en ISO-8601 UTC.
- **Retención:** 50 registros, los más recientes primero. Al superar el límite,
  `DosHistoryRepository` elimina los más antiguos.
- **Apertura:** lazy dentro de `HiveDosHistoryStore` (la integración), nunca en
  la UI ni en el cubit.
- **Lectura:** `fromJson` es tolerante. Un documento con campos requeridos
  faltantes o inválidos se descarta; los campos opcionales se degradan a `null`.
  La lista se ordena por `startedAt` descendente y se aplica el `limit` de la
  query.
- **Sin payloads:** el documento no incluye bytes, hex ni rutas de payload. Si
  se necesita auditoría del tamaño, se puede agregar un contador
  (`payloadBytes`), nunca el contenido.
- **`options` tolerante:** un documento viejo sin `options` carga con `{}`. El
  reader solo acepta valores primitivos (String/num/bool/null) y descarta el
  resto.

## Acceso real

```text
DosService
  → IDosHistoryRepository
    → DosHistoryRepository
      → IDosHistoryStore
        → HiveDosHistoryStore
          → Box<dynamic> 'dos_history'
```

`DosHistoryRepository.save(SaveDosRunCommand)` escribe con la clave del registro
y luego aplica la retención; `findAll(FindDosHistoryQuery)` devuelve los
registros más recientes hasta el límite pedido. Los fallos se normalizan como
`dos_history_save_failed` / `dos_history_load_failed` y se registran en el log;
una lectura fallida no rompe la UI (el servicio devuelve una lista vacía).
