# Feature: Compartir auditorías — modelo de datos

## Estado de este paso

Modelos puros de `lib/modules/sharing/`, el SHA-256 propio del dominio y el
formato del contenedor. El envelope (`DDSE`) y el cifrado AES-256-GCM los
implementa `BundleService` sobre `archive` y `cryptography`; la spec binaria
exacta vive en [`format.md`](format.md). Los casos de uso y las operaciones de
catálogo se añaden en los pasos siguientes.

## Cajas Hive

| Caja | Clave | Valor | Apertura |
|---|---|---|---|
| `sharing_peers` | `id` del peer | Libreta de equipos recordados. | Perezosa en el repositorio, nunca en UI/cubit. |
| `sharing_bundles` | `id` del bundle local | Historial de paquetes exportados/importados + resumen del manifest. | Igual. |
| `sharing_results` | `hashKey` | Contraseñas recuperadas, propias o importadas. | Igual. |
| `sharing_imports` | `bundleId:kind:sourceRecordId` | Mapa id-origen → id-local (captura o job) para idempotencia. | Igual. |

Ninguna caja contiene binarios: los `.ddshare`, los `.22000` y los `.pcapng`
viven en disco y el documento solo guarda rutas y metadatos pequeños.

### `SharingPeer` (`sharing_peers`)

| Campo | Tipo | Notas |
|---|---|---|
| `schemaVersion` | int | `1`. |
| `id` | string | Clave local; si falta al leer se usa `deviceId`. |
| `deviceId` | string | Identidad estable del equipo. |
| `deviceLabel` | string | Etiqueta legible; por defecto `''`. |
| `hostname` | string | Hostname anunciado; por defecto `''`. |
| `address` | string? | Host/IP HTTP o dirección BT. |
| `port` | int? | Puerto HTTP. |
| `token` | string? | Bearer token del control API del peer, reutilizado para su `/execute`. Secreto: se redacta en logs/`toString` y se guarda en Hive plano 0600 (cifrado en reposo es deuda). |
| `transport` | string | `http` o `bluetooth`; desconocido cae en `http`. |
| `tls` | bool | `true` si el listener del peer usa HTTPS/WSS con certificado autofirmado. Por defecto `false` (el QR guarda `tls=0|1`). |
| `protocolVersion` | int | Por defecto `1`. |
| `pairedAt` | ISO-8601? | Cuándo se guardó/pareó. |
| `lastSeenAt` | ISO-8601? | Última oferta o transferencia. |
| `trusted` | bool | El operador aceptó explícitamente el equipo. |

No hay autoconconexión: `trusted` solo evita volver a preguntar; la conexión la
inicia siempre una acción del operador.

### `SharingBundle` (`sharing_bundles`)

| Campo | Tipo | Notas |
|---|---|---|
| `schemaVersion` | int | `1`. |
| `id` | string | Clave local. |
| `bundleId` | string | Id global del paquete (el mismo del manifest). |
| `createdAt` | ISO-8601 | Creación del paquete o recepción de la oferta. |
| `direction` | string | `export` o `import`; obligatorio, si es desconocido se descarta el documento. |
| `status` | string | `pending`, `ready` o `failed`; desconocido cae en `pending`. |
| `peerId` | string? | Peer destino/origen. |
| `peerLabel` | string? | Etiqueta recordada del peer. |
| `path` | string? | Ruta del `.ddshare` local; `null` si solo queda el resumen. |
| `sizeBytes` | int | Tamaño del envelope. |
| `captureCount` | int | Capturas del manifest. |
| `entryCount` | int | Artefactos del manifest. |
| `resultCount` | int | Resultados del manifest. |
| `manifest` | map? | Manifest embebido para mostrar el historial sin abrir el archivo. |
| `importedAt` | ISO-8601? | Solo en `direction=import` completado. |
| `error` | string? | Código legible; no guarda stderr crudo. |

### `CrackedNetwork` (`sharing_results`)

| Campo | Tipo | Notas |
|---|---|---|
| `schemaVersion` | int | `1`. |
| `hashKey` | string | Clave de la caja y de deduplicación. |
| `rawHash` | string | Línea `.22000` original para mostrar/exportar. |
| `password` | string | En claro, igual que `HashcatFinding`. |
| `crackedAt` | ISO-8601 | Cuándo se recuperó. |
| `sourceDeviceId` | string | Equipo que la recuperó. |
| `sourceJobId` | string? | Job de origen, si lo hubo. |
| `ssid` | string? | Metadato opcional de UI; no viaja en `results.json`. |
| `bssid` | string? | Metadato opcional de UI; no viaja en `results.json`. |

`id` es un alias de `hashKey`. `maskedPassword` enmascara el valor para listados.

### `ImportedRef` (`sharing_imports`)

| Campo | Tipo | Notas |
|---|---|---|
| `schemaVersion` | int | `1`. |
| `id` | string | Derivado: `bundleId:kind:sourceRecordId`. |
| `bundleId` | string | Paquete de origen. |
| `kind` | string | `capture` o `job`; ausente cae en `capture` (documentos previos). |
| `sourceDeviceId` | string | Equipo que exportó. |
| `sourceRecordId` | string | `id` del `HandshakeRecord` en A o `sourceJobId` del job. |
| `localRecordId` | string | `id` local materializado (captura o job). |
| `sourceJobId` | string? | Job de origen cuando `kind=job`. |
| `localJobId` | string? | Job local materializado cuando `kind=job`. |
| `importedAt` | ISO-8601? | Instante de importación. |

## Relaciones con lo existente

```mermaid
erDiagram
  SHARING_BUNDLES ||--o{ SHARING_IMPORTS : registers
  SHARING_BUNDLES ||--o{ SHARING_RESULTS : carries
  SHARING_IMPORTS }o--|| HANDSHAKE_CAPTURES : maps_to
  HANDSHAKE_CAPTURES ||--o{ HASHCAT_JOBS : feeds
  HASHCAT_JOBS ||--o{ SHARING_RESULTS : produces
  SHARING_PEERS ||--o{ SHARING_BUNDLES : exchanges

  SHARING_BUNDLES {
    string id PK
    string bundleId
    string direction
    string status
    string path
    string importedAt
  }
  SHARING_IMPORTS {
    string id PK
    string bundleId
    string sourceRecordId
    string localRecordId
    string sourceJobId
  }
  SHARING_RESULTS {
    string hashKey PK
    string rawHash
    string password
    string sourceDeviceId
    string sourceJobId
  }
  SHARING_PEERS {
    string id PK
    string deviceId
    string transport
    string address
  }
  HANDSHAKE_CAPTURES {
    string id PK
    string originDeviceId
    string originBundleId
    string importedAt
  }
  HASHCAT_JOBS {
    string id PK
    string hashPath
  }
```

- `sharing_imports.localRecordId` apunta a la clave de `handshake_captures`.
- `sharing_results.hashKey` se calcula con la misma función que usará el
  catálogo de hashcat, de modo que un resultado importado se fusione con uno
  propio del mismo hash.
- `sharing_bundles.manifest.jobs[]` se materializa en el destino como un
  `HashcatJob` local `completed` con sus `findings` (o se anexan a un job
  existente con el mismo `hashPath`). No se copian wordlist, device ni reglas;
  `sourceJobId` y `localJobId` quedan en `ImportedRef` para trazabilidad.

## `HandshakeRecord` v2 (procedencia)

La captura importada es indistinguible de una propia en tipo y comportamiento.
Solo cambian cuatro campos opcionales; en una captura local son `null`.

| Campo | Tipo | Escritura |
|---|---|---|
| `originDeviceId` | string? | Solo si no es `null`. |
| `originDeviceLabel` | string? | Solo si no es `null`. |
| `originBundleId` | string? | Solo si no es `null`. |
| `importedAt` | ISO-8601? | Solo si no es `null`. |

- `HandshakeRecord.schemaVersion = 2` al escribir.
- `fromMap` acepta `schemaVersion` `1`, `2` o ausente. Una versión desconocida
  devuelve `null` como documento inválido.
- Los documentos v1 no necesitan migración: se leen con los cuatro campos en
  `null`.
- No existe un flag `isImported` ni una caja separada. La UI puede mostrar una
  etiqueta discreta con `originLabel`, pero el historial, hashcat y las acciones
  son las mismas que para una captura propia.

## Formato `.ddshare` (versión 1)

Un `.ddshare` es un **envelope `DDSE`** que contiene un ZIP, opcionalmente
cifrado. El ZIP contiene:

```text
manifest.json
results.json
artifacts/<sha256>.<ext>
```

### Envelope `DDSE`

Cabecera binaria fija de **47 bytes**, enteros big-endian:

```text
Offset  Tamaño  Campo
0       4       magic "DDSE" (ASCII)
4       1       version = 1
5       1       flags: bit 0 = cifrado AES-256-GCM; bits 1..7 = 0
6       1       kdf: 0 = ninguno, 1 = PBKDF2-SHA256
7       4       iterations (uint32 BE)
11      16      salt
27      12      nonceBase
39      8       cipherLength (uint64 BE) — bytes del cuerpo tras la cabecera
```

- `flags=0`: el cuerpo es el ZIP plano; `cipherLength` es su tamaño.
- `flags=1`: el cuerpo son frames `u32 BE payloadLength | ciphertext | tag(16)`
  con AES-256-GCM por chunks de 1 MiB. Clave
  PBKDF2-HMAC-SHA256(contraseña, `salt`, `iterations`, 32 bytes), 210000
  iteraciones por defecto y cota `1..2000000`. `nonce` de 12 bytes =
  `nonceBase[0..4)` + contador uint64 BE. `AAD` = los 47 bytes de la cabecera +
  índice uint32 BE. `cipherLength = zipSize + frames * (4 + 16)`.
- Tamaño máximo del `.ddshare`: 64 MiB. Los artefactos se verifican por
  `sha256` y `size` antes de materializarse.

La spec completa (frames, límites, saneamiento de rutas, permisos 0600 y tabla
de errores) está en [`format.md`](format.md).

### `manifest.json` v1

Contrato exacto que escriben y leen las entidades:

```json
{
  "schemaVersion": 1,
  "bundleId": "b_...",
  "createdAt": "2026-11-18T12:00:00.000Z",
  "origin": {
    "deviceId": "dd-...",
    "deviceLabel": "Dry Devil de Ana",
    "hostname": "ana-pi",
    "appVersion": "0.1.2",
    "protocolVersion": 1
  },
  "authorization": {
    "scopeNote": "Auditoría contratada 2026-11",
    "operatorNote": "Réplica de laboratorio"
  },
  "captures": [
    {
      "sourceRecordId": "1760000000000000",
      "record": {
        "schemaVersion": 2,
        "id": "1760000000000000",
        "interfaceName": "wlan1"
      },
      "hashEntryId": "a_...",
      "captureEntryId": "a_..."
    }
  ],
  "jobs": [
    {
      "sourceJobId": "dd_...",
      "hashEntryId": "a_...",
      "hashMode": 22000,
      "ssid": "MiRed",
      "targetLabel": "MiRed",
      "createdAt": "2026-11-18T12:10:00.000Z",
      "finishedAt": "2026-11-18T12:40:00.000Z",
      "findingsCount": 1
    }
  ],
  "entries": [
    {
      "id": "a_...",
      "path": "artifacts/<sha256>.22000",
      "role": "hash",
      "sha256": "<64 hex>",
      "size": 1234,
      "ext": "22000"
    }
  ],
  "results": [
    {
      "hashKey": "<64 hex>",
      "rawHash": "WPA*02*...",
      "password": "contraseña",
      "crackedAt": "2026-11-18T12:40:00.000Z",
      "sourceDeviceId": "dd-...",
      "sourceJobId": "dd_..."
    }
  ]
}
```

| Campo | Tipo | Regla |
|---|---|---|
| `schemaVersion` | int | Solo `1`; ausente se asume `1`; otro valor → `sharing_manifest_schema_unsupported`. |
| `bundleId` | string | Obligatorio y estable. |
| `createdAt` | ISO-8601 UTC | Obligatorio. |
| `origin` | objeto | `deviceId` obligatorio; el resto degrada a `''`/`1`. |
| `authorization` | objeto | Opcional; notas pueden faltar. |
| `captures[]` | lista | `sourceRecordId`, `record`, `hashEntryId` obligatorios; `captureEntryId` opcional. |
| `record` | mapa | `HandshakeRecord` v2 **sin** `hashPath`/`capturePath` locales. |
| `jobs[]` | lista | `sourceJobId`, `hashEntryId` obligatorios; `createdAt` degrada a época. |
| `entries[]` | lista | `id`, `path`, `sha256` obligatorios; `role` desconocido cae en `report`. |
| `results[]` | lista | `hashKey`, `rawHash` obligatorios; `password` puede ser vacío. |

Roles admitidos: `hash`, `capture`, `potfile`, `report`. `path` es siempre
relativo, con `/`, dentro de `artifacts/`; el importador rechaza `..`, rutas
absolutas y entradas duplicadas por `id` o por `sha256` con contenido distinto.

### `results.json`

Espejo de `manifest.results` para herramientas externas:

```json
{"schemaVersion": 1, "results": [ /* mismas entradas que manifest.results */ ]}
```

- `manifest.results` es la fuente autoritativa al importar.
- `results.json` debe existir en v1 y coincidir; una discrepancia falla con
  `sharing_results_mismatch`. Si el manifest no trae resultados,
  `results.json` contiene `[]`.

## `hashKey`

```text
hashKey = sha256( rawHashLine.trim().toLowerCase() )
```

- Implementación pura en `lib/modules/sharing/domain/sha256.dart` (FIPS 180-4,
  sin dependencias), expuesta por `domain/hash_key.dart`.
- Se usa para deduplicar `results[]`, para la clave de `sharing_results` y para
  fusionar un cracking local con uno importado.
- `rawHash` se conserva sin normalizar para mostrarlo y reexportarlo.

## Importación, fusión e idempotencia

```mermaid
flowchart TD
  Read[Leer .ddshare] --> Header[Validar DDSE + digest]
  Header --> Parse[Parsear manifest v1]
  Parse --> Entries{¿entries y results válidos?}
  Entries -->|No| Error[InvalidOperation / CouldNotExecute]
  Entries -->|Sí| Preview[Vista previa sin escribir]
  Preview --> Confirm{¿Operador confirma?}
  Confirm -->|No| Cancelled[Sin cambios]
  Confirm -->|Sí| Loop[Recorrer captures]
  Loop --> Exists{¿sharing_imports existe?}
  Exists -->|Sí| Skip[Omitir, contador ya importada]
  Exists -->|No| Materialize[Materializar artefactos con id local]
  Materialize --> Record[HandshakeRecord v2 + provenance]
  Record --> Save[Guardar handshake_captures + ImportedRef]
  Save --> Results[Fusionar results por hashKey]
  Results --> Bundle[Guardar SharingBundle import]
```

- **Orden**: se materializan primero los artefactos en un directorio temporal,
  se verifica su digest y recién entonces se escribe Hive. Un fallo a mitad de
  camino no deja documentos que apunten a archivos inexistentes.
- **Nombres**: `importId(now, index)` evita colisiones entre capturas del mismo
  paquete. El nombre del artefacto local se deriva de ese id, no del nombre que
  traía el ZIP.
- **`hashPath`/`capturePath`**: se resuelven desde `entries[]` por
  `hashEntryId`/`captureEntryId` y se escriben en el `record` antes de guardar.
  Si el `record` traía esas claves, se ignoran.
- **Reimportación**: `bundleId:capture:sourceRecordId` o
  `bundleId:job:sourceJobId` ya importado → se omite. Mismo `bundleId` con otro
  contenido no se detecta por digest; la idempotencia es por clave de origen.
- **Resultados duplicados**: por `hashKey` gana el `crackedAt` más reciente;
  empate conserva el existente y una contraseña vacía no pisa una existente. Se
  conserva `sourceDeviceId`/`sourceJobId`.
- **Paquete fallido**: si falla la lectura, el descifrado o la verificación, no
  se escribe ninguna captura ni resultado; se devuelve `ImportBundleFailed` con
  el `AppError`.

## Archivos en disco

```text
<application-support>/dry_devil/
  sharing/
    <bundleId>.ddshare            # paquete exportado o recibido
    incoming/<bundleId>.part      # transferencia en curso
    tmp/<bundleId>/               # descompresión/verificación temporal
  handshakes/
    <localRecordId>.hc22000       # artifact role=hash materializado
    captures/<localRecordId>.<ext># artifact role=capture materializado
  hashcat/
    jobs/<localJobId>/…           # solo si un paso posterior materializa jobs
```

- Los artefactos `potfile`/`report` se conservan bajo
  `sharing/<bundleId>/<sha256>.<ext>`; no se mezclan con el potfile activo.
- No se confía en ninguna ruta del ZIP: todos los nombres locales se generan.
- El `.ddshare` se conserva tras importar para poder reenviarlo; el operador
  puede borrarlo manualmente. No hay purga automática en v1.

## Acceso (previsto)

- `SharingRepository` abrirá las cuatro cajas de forma perezosa y mapeará
  `toMap`/`fromMap`; la UI nunca toca Hive.
- `SharingService` traducirá `Result` a `XxxSuccess`/`XxxFailed(AppError)`.
- `ExportSharingBundle` e `ImportSharingBundle` serán los casos de uso; el
  cubit/UI y las operaciones de catálogo solo los invocarán.
- `archive` y `cryptography` los usa `BundleService` para ZIP y GCM; el dominio
  (`bundle_envelope.dart`) permanece puro.

## Seguridad

- `sharing_results` contiene contraseñas en claro, igual que `findings` de
  hashcat. La UI las enmascara y no se escriben en logs ni telemetría.
- El cifrado del envelope es opcional y lo elige el operador; sin contraseña el
  ZIP es legible por cualquiera que tenga el archivo.
- `SharingPeer.token` reutiliza el token del control API del peer y es un
  secreto: el `toString`/`props` lo redacta y no se escribe en logs. Se guarda
  en Hive **plano** con permisos 0600; cifrarlo en reposo es deuda documentada.
- El paquete es dato no confiable: se valida estructura, tamaños, digests,
  rutas relativas y tipos antes de persistir. Nunca se ejecuta ni se importa
  código.
- Las notas de autorización son informativas; la autorización real sigue siendo
  responsabilidad del operador.
