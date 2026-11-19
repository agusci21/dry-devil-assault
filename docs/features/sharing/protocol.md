# Protocolo de artefactos `sharing`

Este documento define los dos caminos para intercambiar paquetes `.ddshare`:

1. **NDJSON**: mensajes `artifact.*` por la misma conexión de la control API
   (TCP `127.0.0.1:8765`, WebSocket o `POST /v1/control`). Los implementa
   `ControlSession` sobre `IArtifactTransferService`.
2. **HTTP de artefactos**: endpoints dedicados `GET`/`HEAD`/`POST
   /v1/artifacts` con streaming binario, pensados para LAN/HTTPS. Los sirve
   `ControlHttpServer` y los consume `IPeerClientService`.

Ambos caminos comparten el mismo servicio y el mismo lease: una transferencia a
la vez por proceso, sin importar el transporte.

## Carril separado del control

- Los mensajes `artifact.*` **no toman** `_active`: un `execute` puede seguir
  corriendo (o empezar) mientras se descarga o sube un paquete.
- El servicio sostiene **un lease único** (una descarga **o** una subida a la
  vez). Un segundo `artifact.get`/`artifact.put.begin` responde
  `artifact_busy`; `execute`, `ui.*` y `hello` no se ven afectados.
- El lease se libera con `artifact.abort`, con `cancel {target}` o al terminar
  la descarga/subida. Cerrar la sesión aborta las transferencias abiertas por
  ese peer.
- Un paquete nunca se envía en una sola línea: se parte en chunks de **32 KiB**
  (32768 bytes). En base64 cada chunk ocupa ~43.7 KiB y la línea completa queda
  por debajo de 64 KiB.
- La autenticación es la misma del control API: `Authorization: Bearer <token>`
  o `?token=<token>`. `GET /v1/health` sigue sin token.

## Endpoints HTTP de artefactos

| Método | Ruta | Respuesta |
|---|---|---|
| `GET` | `/v1/artifacts` | `200` JSON `{artifacts:[{id,name,size,sha256,createdAt,direction}]}` |
| `HEAD` | `/v1/artifacts/<id>` | `200` sin body; `Content-Length`, `X-Dd-Sha256`, `X-Dd-CreatedAt`, `Content-Disposition` |
| `GET` | `/v1/artifacts/<id>` | `200` streaming binario; mismos headers que `HEAD` |
| `POST` | `/v1/artifacts?name=<...>` | `200` JSON con el `ArtifactDescriptor` registrado |

- `Content-Type` de descarga: `application/octet-stream`.
- `GET` escribe el paquete en chunks de **32 KiB** leídos con
  `IArtifactTransferService.readChunk`; el `Content-Length` y el
  `X-Dd-Sha256` permiten al cliente verificar tamaño y digest.
- `POST` exige `X-Dd-Sha256` (hex de 64 caracteres) y `Content-Length`. El body
  se lee por stream, se parte en chunks de 32 KiB y se entrega a
  `beginUpload`/`appendChunk`/`finishUpload`. Si falta el header o el tamaño es
  inválido responde `400`; si supera **64 MiB**, `413`.
- El nombre de `POST` se sanea en el servidor (último segmento,
  `[A-Za-z0-9._-]`, sin `..`, extensión `.ddshare`). Nunca se devuelve una ruta
  absoluta.
- Códigos: `400 invalid_argument`, `401 unauthorized` (mismo body que el
  control), `404 artifact_not_found`, `409 artifact_busy`,
  `413 sharing_bundle_too_large` y `503 artifact_unavailable` (servidor sin
  servicio inyectado).

### Cliente peer (`IPeerClientService`)

| Operación | Llamadas |
|---|---|
| `ping` | `GET /v1/health` → `PeerInfo` |
| `listArtifacts` | `GET /v1/artifacts` → `RemoteArtifact[]` |
| `download` | `HEAD` para tamaño/sha256, luego `GET` por stream a `<dest>.part` 0600; verifica sha256 y tamaño y renombra. Un fallo borra el parcial. |
| `upload` | `POST /v1/artifacts?name=…` con `Content-Length` y `X-Dd-Sha256`; el body sale del archivo local por stream. |

- Base: `http(s)://<peer.address>:<peer.port>`. Sin token →
  `sharing_peer_token_required`; sin dirección/puerto →
  `sharing_peer_invalid_endpoint`.
- Errores de red mapeados a `sharing_peer_unreachable`; `401/403` a
  `sharing_peer_unauthorized`; `409` a `sharing_peer_busy`; `413` a
  `sharing_bundle_too_large`; digest/tamaño que no coincide a
  `sharing_bundle_corrupt`. No se filtran detalles crudos ni el token.
- Timeouts: conexión **5 s**, inactividad **30 s**. Tope de paquete: **64 MiB**.

## Seguridad

- El token del peer es el mismo Bearer del control API: se manda por
  `Authorization` (preferido) y nunca se escribe en logs ni en el descriptor.
- Con `SharingPeer.tls=true` el cliente habla `https`. El certificado de la Pi es
  **autofirmado**: `PeerClientService` lo acepta solo en un `HttpClient`
  dedicado a ese host/puerto, sin desactivar la verificación global. El pinning
  por huella (guardar el fingerprint del certificado en el peer) es deuda
  documentada; hasta entonces TLS aporta cifrado, no autenticación contra MITM.
- Los parciales de descarga/subida se crean con permisos `0600` y se borran
  ante cualquier fallo de verificación.

## Bluetooth

El SPP de `btshell` puentea el socket a `127.0.0.1:8765`: el carril NDJSON y los
mensajes `artifact.*` funcionan igual, pero comparten la línea y la sesión de
control (un cliente por vez, una operación en vuelo). Para paquetes grandes en
LAN, HTTP/WS es la vía recomendada: no bloquea `execute` y permite streaming
binario sin base64.

**Peer-to-peer automático por BT:** `IPeerClientService` implementa HTTP/WS; si
un peer declarado como `transport=bluetooth` intenta `peers.ping/bundles/send/
fetch`, la operación devuelve `sharing_bluetooth_client_unavailable` en vez de
intentar HTTP contra una dirección Bluetooth. El intercambio entre dos Dry Devil
usa hoy HTTP/WS sobre WiFi/AP; el cliente NDJSON sobre RFCOMM queda como deuda
P21. Un cliente Bluetooth externo sí puede usar `artifact.*` a través del puente
SPP.

## Mensajes

Todos los sobres usan el formato plano de `ControlEnvelope` (`v`, `id`, `type` y
campos del payload). El `id` correlaciona la respuesta; en una descarga todos
los `artifact.data` y el `artifact.done` final llevan el `id` del `artifact.get`.

| Mensaje | Payload de entrada | Respuestas |
|---|---|---|
| `artifact.list` | — | `result {artifacts:[{id,name,size,sha256,createdAt,direction}]}` |
| `artifact.get` | `{artifactId}` (o el `id` del sobre) | `accepted {transferId,total}`, N × `artifact.data`, `artifact.done {artifactId,sha256,size}` |
| `artifact.put.begin` | `{name,size,sha256}` | `accepted {transferId,artifactId}` |
| `artifact.put.chunk` | `{transferId,index,data:<base64>}` | `artifact.ack {transferId,index}` |
| `artifact.put.end` | `{transferId}` | `result {artifact:{...}}` |
| `artifact.abort` | `{transferId}` | `cancelled {target}` |
| `cancel` | `{target:<transferId>}` | `cancelled {target}` |

`artifact.data` incluye `{transferId,index,total,data}`. `index` va de `0` a
`total - 1`; el último chunk puede ser más corto. El cliente debe validar el
sha256 recibido en `artifact.done` contra el descriptor de `artifact.list`.

### `id`: sobre vs. artefacto

`ControlEnvelope` aplana `v`, `id` y `type` junto al payload, así que `id` está
reservado para correlacionar la respuesta y no puede viajar como campo del
payload. Por eso:

- `artifact.get` usa `artifactId` en el payload. Si no viene, el `id` del sobre
  se interpreta como id del artefacto (válido cuando no se necesita un id de
  correlación distinto).
- `artifact.done` devuelve `artifactId` (no `id`) y mantiene el `id` del sobre
  del `artifact.get` original.

### Dirección y estado

`ArtifactDescriptor.direction` usa los valores existentes del historial:
`export` para paquetes listos para enviar y `import` para los recibidos. El
paso 5a registra una subida como `SharingBundle(direction=import,
status=ready)` (el vocabulario del feature: «incoming/received» → `import/ready`;
la entidad solo define `export|import` y `pending|ready|failed`).

### Origen del inventario

`artifact.list` combina:

1. `ISharingBundlesRepository.findAll()` (documentos con `path` existente).
2. Archivos `.ddshare` sueltos en `ISharingFiles.prepare().bundlesPath` que
   todavía no tienen documento.

No se exponen rutas absolutas, tokens, contraseñas ni passphrases. El `sha256`
del descriptor se calcula por stream sobre el `.ddshare` (cacheado en memoria
por ruta + tamaño + mtime) y el cliente lo usa para verificar la descarga.

## Descarga

```text
C: {"v":1,"id":"g1","type":"artifact.get","artifactId":"<artifactId>"}
S: {"v":1,"id":"g1","type":"accepted","transferId":"get-…","total":3}
S: {"v":1,"id":"g1","type":"artifact.data","transferId":"get-…","index":0,"total":3,"data":"<base64>"}
S: … index 1, 2 …
S: {"v":1,"id":"g1","type":"artifact.done","artifactId":"<artifactId>","sha256":"<64 hex>","size":12345}
```

`total = ceil(size / 32768)`. Un error de lectura responde `error` y aborta la
transferencia para no dejar el lease tomado.

## Subida

```text
C: {"v":1,"id":"p1","type":"artifact.put.begin","name":"lab.ddshare","size":12345,"sha256":"<64 hex>"}
S: {"v":1,"id":"p1","type":"accepted","transferId":"put-…","artifactId":"incoming-…"}
C: {"v":1,"id":"p2","type":"artifact.put.chunk","transferId":"put-…","index":0,"data":"<base64>"}
S: {"v":1,"id":"p2","type":"artifact.ack","transferId":"put-…","index":0}
…
C: {"v":1,"id":"p3","type":"artifact.put.end","transferId":"put-…"}
S: {"v":1,"id":"p3","type":"result","artifact":{"id":"incoming-…","name":"lab.ddshare","size":12345,"sha256":"<64 hex>","createdAt":"…","direction":"import"}}
```

Reglas:

- El nombre se sanea (último segmento, `[A-Za-z0-9._-]`, sin `..`) y se fuerza
  la extensión `.ddshare`. El archivo parcial vive en `work/<transferId>.part`
  con permisos `0600`.
- `size` se limita a **64 MiB**. `sha256` debe ser hex de 64 caracteres.
- Los chunks son secuenciales (`index == siguiente esperado`) y no exceden
  `size`; un chunk corto solo es válido si completa el tamaño exacto.
- `finishUpload` verifica tamaño y sha256. Si no coinciden, borra el parcial y
  responde `sharing_bundle_corrupt`. Si coinciden, mueve el archivo a
  `incoming/` con un nombre único y registra `SharingBundle` (`direction=import`,
  `status=ready`, `importedAt`).
- `artifact.abort` borra el parcial y libera el lease; es idempotente (un id
  desconocido también responde `cancelled`).

## Errores

| Código | Tipo | Cuándo |
|---|---|---|
| `artifact_unavailable` | `InvalidOperation` | La sesión no tiene servicio de artefactos inyectado. |
| `artifact_busy` | `InvalidOperation` | Ya hay una descarga o subida con el lease. |
| `artifact_not_found` | `NotFound` | Id o `transferId` desconocido, archivo ausente. |
| `artifact_invalid_name` | `InvalidOperation` | Nombre que no deja un archivo utilizable. |
| `artifact_invalid_size` | `InvalidOperation` | `size` negativo o mayor a 64 MiB (también paquete fuera de rango). |
| `artifact_invalid_sha256` | `InvalidOperation` | SHA-256 que no es hex de 64 caracteres. |
| `artifact_bad_index` | `InvalidOperation` | Chunk fuera de orden o índice fuera de rango. |
| `artifact_invalid_chunk` | `InvalidOperation` | Chunk vacío, mayor a 32 KiB o corto antes de completar. |
| `artifact_size_mismatch` | `InvalidOperation` | El chunk excede el tamaño declarado. |
| `sharing_bundle_corrupt` | `CouldNotExecute` | Tamaño/sha256 no coinciden al cerrar la subida. |
| `artifact_list_failed` / `artifact_read_failed` / `artifact_write_failed` / `artifact_prepare_failed` / `artifact_register_failed` | `CouldNotExecute` | Fallo de filesystem o de persistencia; el detalle no se muestra crudo. |
| `invalid_message` | `InvalidOperation` | Campos ausentes o mal tipados, base64 inválido. |

`invalid_message` también cubre un `artifact.get` sin `artifactId` ni `id` de
sobre utilizable.

## Límites

- **32 KiB** por chunk NDJSON (`artifact.data`/`artifact.put.chunk`) y por
  lectura del endpoint HTTP.
- **64 MiB** por paquete `.ddshare` (subida, descarga y envelope).
- **Una transferencia a la vez** por proceso: el lease de
  `IArtifactTransferService` es único para NDJSON y HTTP. Un segundo intento
  recibe `artifact_busy` (NDJSON) o `409 artifact_busy` (HTTP).
- Línea NDJSON máxima: 64 KiB.

## Pendiente

- Registrar `IArtifactTransferService` (con `ISharingFiles` y
  `ISharingBundlesRepository`) en `ioc_manager.dart` y en la composición
  headless, y pasarlo a `ControlServer(artifacts: …)` y
  `ControlHttpServer(artifacts: …)`. Hasta entonces ambos caminos responden
  `artifact_unavailable` / `503`.
- Pinning por huella del certificado TLS autofirmado del peer (hoy se acepta el
  certificado solo para ese host/puerto, sin fijar la huella).
