# Feature: Compartir auditorías — formato `.ddshare`

Especificación normativa del contenedor que escriben y leen
`BundleService` y `BundleEnvelopeHeader`. El formato es **v1** y cualquier
cambio incompatible exige subir `version` y documentar la migración.

## Layout

Un `.ddshare` es una cabecera binaria `DDSE` seguida de un cuerpo. Si
`flags=0`, el cuerpo es un ZIP plano; si `flags=1`, el cuerpo son frames
AES-256-GCM que descifran a ese ZIP.

El ZIP contiene exactamente:

```text
manifest.json
results.json
artifacts/<sha256>.<ext>
```

- `manifest.json` es obligatorio y es la fuente autoritativa (ver
  [`data-model.md`](data-model.md#manifestjson-v1)).
- `results.json` es obligatorio en v1 y debe coincidir con `manifest.results`.
- `artifacts/` contiene los binarios referenciados por `manifest.entries`.
- Los documentos JSON internos no superan **1 MiB** cada uno.

## Cabecera `DDSE` (47 bytes)

Todos los enteros multi-byte son **big-endian** (network order).

| Offset | Tamaño | Campo | Tipo | Regla |
|---|---|---|---|---|
| 0 | 4 | `magic` | ASCII | `"DDSE"` (`0x44 0x44 0x53 0x45`). Otro valor → `sharing_bundle_corrupt`. |
| 4 | 1 | `version` | uint8 | Solo `1`. Otro valor → `sharing_schema_unsupported`. |
| 5 | 1 | `flags` | uint8 | Bit 0 = cifrado AES-256-GCM. Bits 1..7 reservados y deben ser `0`. |
| 6 | 1 | `kdf` | uint8 | `0` = ninguno, `1` = PBKDF2-SHA256. Otro valor → `sharing_schema_unsupported`. |
| 7 | 4 | `iterations` | uint32 BE | Iteraciones PBKDF2. Si `flags` cifrado: `1..2000000`. |
| 11 | 16 | `salt` | bytes | Sal PBKDF2. Ceros si el envelope es plano. |
| 27 | 12 | `nonceBase` | bytes | Base del nonce GCM. Ceros si el envelope es plano. |
| 39 | 8 | `cipherLength` | uint64 BE | Bytes del cuerpo que siguen a la cabecera (frames incluidos si está cifrado). |

Reglas de validación:

- Menos de 47 bytes → `sharing_bundle_corrupt`.
- `flags` con bits 1..7 distintos de cero → `sharing_schema_unsupported`.
- Envelope cifrado: `kdf` debe ser `1` y `iterations` debe estar en
  `1..2000000`; `0` o un valor mayor → `sharing_schema_unsupported`.
- Envelope plano: `kdf` puede ser `0` o `1`; `iterations` se ignora.
- El archivo debe medir exactamente `47 + cipherLength`; si no,
  `sharing_bundle_corrupt`.

## Cuerpo

### `flags = 0` — ZIP plano

El cuerpo es el ZIP tal cual, sin frames. `cipherLength` es el tamaño del ZIP.

### `flags = 1` — ZIP cifrado

- `iterations` por defecto: **210000**.
- Clave: `PBKDF2-HMAC-SHA256(passphrase, salt, iterations, 32 bytes)`.
- Cifrado: **AES-256-GCM** por chunks de **1 MiB** de texto plano.
- Frame:

  ```text
  u32 BE payloadLength
  payloadLength bytes: ciphertext | tag(16)
  ```

  `payloadLength = len(ciphertext) + 16`. El payload máximo es
  `chunkSize + 16` y el mínimo `17`.
- `nonce` (12 bytes) = `nonceBase[0..4)` + contador `index` como **uint64 BE**.
- `AAD` (51 bytes) = los 47 bytes de la cabecera + `index` como **uint32 BE**.
- `frameCount = ceil(zipSize / chunkSize)`. Todos los frames intermedios
  descifran exactamente 1 MiB; el último puede ser más corto.
- `cipherLength = zipSize + frameCount * (4 + 16)`.
- Sin contraseña para leer un envelope cifrado → `sharing_passphrase_required`.
- Tag GCM inválido → `sharing_decrypt_failed`.

## Límites y verificación

- Tamaño máximo del `.ddshare` completo (cabecera incluida): **64 MiB**
  (`sharing_bundle_too_large`).
- Se verifica `sha256` y `size` de cada artefacto contra `manifest.entries`
  antes de materializarlo. Discrepancia → `sharing_bundle_corrupt`.
- `manifest.entries` no admite ids duplicados ni rutas repetidas con tamaño
  distinto.
- Las rutas del ZIP se consideran **no confiables**: se rechazan nombres
  vacíos, absolutos, con `\`, con segmentos vacíos o `..`, y entradas
  duplicadas. La ruta de un artefacto debe ser exactamente
  `artifacts/<sha256>.<ext>` con `sha256` en minúsculas (64 hex) y `ext`
  alfanumérica en minúsculas de hasta 16 caracteres.
- Los archivos locales se escriben con permisos **0600**: el `.ddshare` se
  escribe en un temporal, se aplica `chmod 0600` y recién entonces se
  renombra al destino. `manifest.json`, `results.json` y cada artefacto
  extraído también se fijan a 0600.
- La extracción se hace en un directorio de staging y se publica al final;
  un fallo a mitad de camino no deja archivos parciales en el destino.

## Errores

| Código | Causa |
|---|---|
| `sharing_passphrase_required` | Se pidió exportar cifrado sin contraseña o importar un envelope cifrado sin contraseña. |
| `sharing_decrypt_failed` | Tag GCM inválido: contraseña incorrecta o cuerpo manipulado. |
| `sharing_schema_unsupported` | `version`, `flags`, `kdf` o `iterations` fuera de contrato; `schemaVersion` de manifest/results desconocido. |
| `sharing_bundle_corrupt` | Magic inválido, archivo truncado, longitud inconsistente, frame inválido, ZIP ilegible, manifest ausente, digest/tamaño de artefacto distinto o ruta no canónica. |
| `sharing_bundle_too_large` | El `.ddshare` supera 64 MiB. |

`BundleService` traduce estos códigos a `InvalidOperation` o `CouldNotExecute`
según corresponda; el dominio (`bundle_envelope.dart`) solo devuelve el código
estable.
