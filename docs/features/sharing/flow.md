# Feature: Compartir auditorías (sharing)

## Objetivo

Permitir que una auditoría viaje entre equipos Dry Devil sin depender de la nube:
capturas de handshake, trabajos de hashcat y contraseñas recuperadas se empaquetan
en un `.ddshare`, se transfieren por archivo, HTTP o Bluetooth y se importan en
otro equipo. Una captura importada queda como una captura propia: mismo
`HandshakeRecord`, mismo historial, mismo flujo de hashcat. La diferencia es una
procedencia discreta (`originDeviceId`, `originDeviceLabel`, `originBundleId`,
`importedAt`) que `null` en las capturas locales y no activa ningún modo distinto.

## Actores y canales

| Actor/canal | Rol |
|---|---|
| Peer A | Equipo que exporta. |
| Peer B | Equipo que importa. |
| PC / USB | Almacenamiento intermedio: el `.ddshare` se copia como un archivo más. |
| HTTP | Transferencia directa peer A → peer B en la red local. |
| Bluetooth SPP | Canal NDJSON/SPP para un cliente Bluetooth; el peer-to-peer automático entre dos Dry Devil usa HTTP/WS (deuda P21). |

No hay autoconxión ni descubrimiento permanente: el operador elige el peer, el
archivo o la oferta que acepta. El transporte solo mueve bytes; la lógica de
validación, importación y persistencia vive en los casos de uso.

## Exportar → PC → importar

```mermaid
sequenceDiagram
  autonumber
  actor Op as Operador (peer A)
  participant UI as UI / SDUI / control API
  participant UC as ExportSharingBundle
  participant Repo as SharingRepository
  participant Disk as Sistema de archivos

  Op->>UI: elegir capturas, jobs y resultados
  UI->>UC: ExportSharingBundleInput(selección, notas)
  UC->>UC: validar selección y autorización
  UC->>Repo: cargar HandshakeRecord / HashcatJob
  UC->>UC: calcular hashKey y sha256 de artefactos
  UC->>UC: armar manifest v1 + results.json
  UC->>Repo: escribir ZIP + envelope DDSE
  Repo->>Disk: sharing/<bundleId>.ddshare
  Repo-->>UC: tamaño y digest
  UC->>Repo: guardar SharingBundle (direction=export)
  UC-->>UI: ExportSharingBundleSuccess(ruta, resumen)
  UI-->>Op: "Paquete listo" + ruta
  Op->>Disk: copiar el .ddshare a un PC / USB
```

1. El operador elige qué viaja. Como mínimo una captura o un resultado; los jobs
   viajan como contexto y en el destino se materializan como jobs locales
   `completed` con sus `findings` (o se anexan a un job existente con el mismo
   `hashPath`), sin re-ejecutar hashcat ni copiar wordlists/reglas.
2. El caso de uso calcula `hashKey = sha256(trim+lowercase(rawHashLine))` para
   cada resultado y `sha256` para cada artefacto. Los duplicados por `hashKey` o
   por digest se colapsan.
3. Se arma `manifest.json` v1 con origen, notas de autorización, capturas, jobs,
   inventario de artefactos y resultados. El `record` de cada captura se copia
   **sin** `hashPath`/`capturePath` locales (ver `data-model.md`).
4. Se escribe el ZIP y, si el operador puso contraseña, se envuelve en el
   envelope `DDSE` con AES-256-GCM por chunks.
5. Se guarda el historial en `sharing_bundles` (`direction=export`,
   `status=ready`). El `.ddshare` queda en disco; no se borra al terminar.
6. El archivo se copia a un PC o se transfiere por HTTP/WS (o por un canal
   NDJSON/SPP). Es un archivo autocontenido: no requiere que el peer A siga
   encendido.

El recorrido manual por PC (extraer, crackear con GPU, fusionar hallazgos y
volver a empaquetar) y la herramienta `scripts/sharing/ddshare_tool.py` están
en [`desktop.md`](desktop.md).

## Importar en el peer B

```mermaid
sequenceDiagram
  autonumber
  actor Op as Operador (peer B)
  participant UI as UI / SDUI / control API
  participant UC as ImportSharingBundle
  participant Repo as SharingRepository
  participant Disk as Sistema de archivos
  participant Hive as Hive

  Op->>UI: elegir .ddshare u oferta recibida
  UI->>UC: ImportSharingBundleInput(ruta o IncomingBundle)
  UC->>Repo: abrir y leer cabecera DDSE
  alt cifrado
    UC->>UC: derivar clave PBKDF2 + AES-GCM por chunk
  end
  UC->>UC: validar magic, versión, tamaños y sha256 del ZIP
  UC->>UC: parsear manifest.json (SchemaVersion 1)
  UC->>UC: verificar entries[] y results.json
  UC->>Repo: materializar artefactos con id local
  UC->>UC: reconstruir HandshakeRecord v2 + provenance
  UC->>Hive: guardar handshake_captures
  UC->>Hive: fusionar SharingResultEntry en sharing_results
  UC->>Hive: crear/anexar HashcatJob completed con findings
  UC->>Hive: guardar ImportedRef (idempotencia)
  UC->>Hive: guardar SharingBundle (direction=import)
  UC-->>UI: ImportSharingBundleSuccess(importados, omitidos)
  UI-->>Op: historial propio con las capturas importadas
```

Reglas de la importación:

- **Importación directa**: `ImportBundle` valida y materializa en una sola
  llamada; devuelve el resumen al final. No hay vista previa con confirmación
  separada (deuda de UX, no de seguridad: el manifest se puede inspeccionar con
  `ddshare_tool.py info` antes de importar).
- **Idempotencia**: `sharing_imports` usa las claves
  `bundleId:capture:sourceRecordId` y `bundleId:job:sourceJobId`. Si ya existe,
  la captura o el job se omiten; reimportar un paquete no duplica historial.
- **Id local**: `importId(now, index)` genera el nuevo `HandshakeRecord.id`. El
  `sourceRecordId` original queda solo en `ImportedRef` y `originBundleId`.
- **Rutas locales**: el importador reemplaza el `hashPath`/`capturePath`
  ausentes del `record` por las rutas materializadas de `hashEntryId` y
  `captureEntryId`. Nunca usa rutas absolutas que vengan del paquete.
- **Resultados**: cada `SharingResultEntry` se convierte en `CrackedNetwork` con
  clave `hashKey`. Si ya existe un resultado local para ese hash, gana el
  `crackedAt` más reciente; un empate conserva el existente y una contraseña
  vacía nunca pisa una existente.
- **Procedencia**: `originDeviceId`, `originDeviceLabel` y `originBundleId`
  salen del manifest; `importedAt` es el instante local. En capturas propias los
  cuatro campos son `null`.
- **Sin ejecución**: ningún artefacto del paquete se ejecuta, se copia a un
  directorio del sistema ni se interpreta como script. Solo se guardan datos.

## Peer A ⇄ peer B

El flujo es simétrico: ambos peers pueden exportar e importar. La libreta de
`sharing_peers` recuerda device id, etiqueta, hostname, dirección, transporte y
protocolo, pero **no conecta sola**; el operador elige el peer.

```mermaid
sequenceDiagram
  autonumber
  participant A as Peer A
  participant B as Peer B
  actor OpA as Operador A
  actor OpB as Operador B

  OpA->>A: exportar auditoría
  A->>A: escribir <bundleId>.ddshare
  OpA->>B: subir/descargar <bundleId>.ddshare (HTTP/WS)
  B->>B: importar directo y guardar procedencia
  B-->>OpB: historial propio
  Note over A,B: más tarde, B exporta sus resultados
  OpB->>B: exportar resultados
  B->>A: enviar paquete inverso (HTTP/WS)
  A->>A: importar y fusionar resultados por hashKey
```

## HTTP y Bluetooth

```mermaid
flowchart TD
  Start([Operador quiere compartir]) --> Choice{¿Hay red IP?}
  Choice -->|Sí| Http[Peer A sube el paquete por HTTP/WS<br/>o Peer B lo descarga]
  Choice -->|No| Bt[Canal NDJSON/SPP<br/>cliente Bluetooth externo]
  Http --> Transfer[Transferencia por chunks<br/>con verificación de sha256]
  Bt --> Transfer
  Transfer -->|Error de red/BT| Failed[status failed + AppError]
  Transfer -->|Completo| Import[ImportSharingBundle directo]
  Import --> Done([sharing_bundles + sharing_imports])
```

- HTTP/WS se usa en la red local; no requiere nube ni puerto abierto a Internet.
- El peer-to-peer automático entre dos Dry Devil usa HTTP/WS. El canal Bluetooth
  SPP (NDJSON) sirve a un cliente Bluetooth externo; el cliente de pares no
  implementa RFCOMM y devuelve `sharing_bluetooth_client_unavailable` si se
  declara `transport=bluetooth` (deuda P21).
- La transferencia no es reanudable a mitad de paquete: si se corta, se reintenta
  el paquete completo; la importación idempotente evita duplicados.

## Estados

```mermaid
stateDiagram-v2
  [*] --> pending: crear/recibir paquete
  pending --> ready: exportar o importar completo
  pending --> failed: validación, digest, cifrado o transferencia
  ready --> [*]: historial
  failed --> pending: reintentar con el mismo bundleId
```

`SharingBundle` usa `pending`, `ready` y `failed`. `IncomingBundle`
(`offered/accepted/rejected`) existe como entidad para una futura oferta con
vista previa, pero el flujo implementado importa directo desde la bandeja o la
API.

## Errores

| Falla | `AppError` | UI |
|---|---|---|
| Fuente no encontrada al exportar | `NotFound('sharing_source_not_found')` | Aviso + volver a elegir |
| Hash local ausente al exportar | `NotFound('sharing_hash_missing')` | Aviso + recapturar |
| Paquete no existe | `NotFound('sharing_bundle_not_found')` | Aviso + elegir otro |
| Magic/estructura DDSE inválida | `CouldNotExecute('sharing_bundle_corrupt')` | Aviso + descartar |
| Schema/manifest no soportado | `InvalidOperation('sharing_schema_unsupported')` | Aviso de versión |
| Manifest inválido | `InvalidOperation('sharing_manifest_invalid')` | Aviso + detalle |
| Falta un artefacto referenciado | `CouldNotExecute('sharing_artifact_missing')` | Aviso + no importar |
| sha256/tamaño no coincide | `CouldNotExecute('sharing_bundle_corrupt')` | Aviso + descartar |
| Falta la passphrase | `InvalidOperation('sharing_passphrase_required')` | Pedir clave |
| Passphrase incorrecta / GCM inválido | `CouldNotExecute('sharing_decrypt_failed')` | Pedir clave de nuevo |
| Paquete > 64 MiB | `InvalidOperation('sharing_bundle_too_large')` | Aviso |
| Peer sin token | `InvalidOperation('sharing_peer_token_required')` | Aviso + editar peer |
| Peer inalcanzable / 401 / 409 | `sharing_peer_unreachable` / `_unauthorized` / `_busy` | Aviso + reintentar |
| Peer declarado Bluetooth | `InvalidOperation('sharing_bluetooth_client_unavailable')` | Usar HTTP/WS |
| Error de importación/escritura | `CouldNotExecute('sharing_import_failed')` | Aviso + reintentar |
| No se puede escribir el `.ddshare` | `CouldNotExecute('sharing_export_failed', details: …)` | Aviso + reintentar |
| Peer no alcanzable | `CouldNotExecute('sharing_peer_unreachable')` | Aviso + elegir otro peer |
| Transferencia HTTP/BT cortada | `CouldNotExecute('sharing_transfer_failed')` | Progreso detenido + reintentar |
| Peer desconocido | `NotFound('sharing_peer_not_found')` | Aviso + volver a la libreta |

Los códigos son estables y se mapean a texto en presentation; el detalle de
infraestructura no se muestra crudo.

## Seguridad y límites

- Las notas de autorización viajan en el manifest, pero la app no puede
  verificarlas: el operador conserva la autorización escrita de la auditoría.
- El cifrado es opcional. Sin contraseña el `.ddshare` es un ZIP legible; la UI
  debe avisarlo. Con contraseña se usa AES-256-GCM por chunks y la clave no se
  guarda en Hive ni en logs.
- El paquete se trata como dato no confiable: se validan rutas relativas, se
  rechazan `..`, rutas absolutas y entradas fuera de `artifacts/`, y jamás se
  ejecuta contenido.
- Los resultados contienen contraseñas en claro, igual que `hashcat_jobs`; la UI
  las enmascara salvo que el operador pida verlas y no se escriben en logs.
- El límite de memoria se mantiene: los artefactos se procesan por chunks
  (1 MiB por defecto) y nunca se cargan completos en la Pi Zero 2 W.
- La paridad es total: el mismo caso de uso se invoca desde la UI local, SDUI,
  HTTP/BT y la control API. Este paso solo define modelos; las operaciones del
  catálogo y los casos de uso llegan en los pasos siguientes.
