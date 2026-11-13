# Modelo de datos: DoS

## Estado actual: historial en memoria

Esta fase **no persiste nada**. El historial de ejecuciones vive en memoria en
`MockDosService` durante la sesión de la app y se pierde al cerrarla. `DosCubit`
lo consume para mostrarlo al terminar. La entidad `DosRunRecord` ya define el
documento que se guardará cuando exista backend; su `toJson()` es la
representación estable para Hive.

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
    }
```

| Campo | Tipo | Notas |
|---|---|---|
| `id` | `String` | Identificador de la ejecución. |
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
| `errorCode` | `String?` | Código normalizado cuando falla. |

`outcome = none` solo se usa en la sesión viva antes de terminar; un registro de
historial debería tener un resultado final.

## Hive futuro: `dos_history`

- **Caja:** `dos_history`.
- **Clave:** `DosRunRecord.id` (String).
- **Valor:** `DosRunRecord.toJson()` (mapa JSON-like), con `family` y `outcome`
  serializados por `.name` y fechas en ISO-8601 UTC.
- **Retención:** 50 registros, los más recientes primero. Al superar el límite se
  elimina el más antiguo.
- **Apertura:** en el repositorio de historial, nunca en la UI ni en el cubit.
- **Sin payloads:** el documento no incluye bytes, hex ni rutas de payload. Si
  se necesita auditoría del tamaño, se agrega un contador (`payloadBytes`), no
  el contenido.

## Acceso previsto

```text
DosHistoryService
  → IDosHistoryRepository.save(record) / findAll(query)
    → HiveDosHistoryStore
      → Box<Map> 'dos_history'
```

La serialización de la entidad ya está en `DosRunRecord.toJson()`; el mapeo
inverso (`fromJson`) se añadirá junto con la caja Hive en el paso de
repositorio/historial.
