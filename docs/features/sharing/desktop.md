# Compartir auditorías — flujo con PC y GPU

Esta guía cubre el camino manual entre un equipo Dry Devil (por ejemplo la Pi)
y un PC con GPU: exportar el paquete en la Pi, crackearlo en el PC con hashcat,
anotar los hallazgos y devolver el `.ddshare`. No requiere que la Pi siga
encendida ni que el PC ejecute la app.

La herramienta es `scripts/sharing/ddshare_tool.py` (Python 3; solo stdlib
para paquetes sin cifrar). `cryptography` es opcional y solo hace falta para
paquetes cifrados (`pip install cryptography`):

```bash
pip install cryptography
```

Tratá el `.ddshare` como un secreto: contiene los hashes de las capturas y,
cuando tiene resultados, las contraseñas recuperadas en claro.

## 1. Exportar en la Pi

En la app: **Compartir → Exportar**. Elegí las capturas, los jobs y los
resultados que viajan. En el diálogo:

- **Cifrar desmarcado**: el paquete es un ZIP legible por cualquiera que tenga
  el archivo. Es lo más cómodo si el `.ddshare` va directo del PC a la Pi por
  USB o `scp` en un equipo de confianza.
- **Cifrar + passphrase**: AES-256-GCM con PBKDF2-SHA256. La misma contraseña
  se pasa a la herramienta con `--passphrase` al extraer y al empaquetar.

El paquete queda en disco con un `bundleId` estable; el historial lo muestra.
No se borra solo: el operador decide cuándo eliminarlo.

## 2. Llevar el paquete al PC

Por USB o `scp`:

```bash
scp faci@<pi>:/path/a/<bundleId>.ddshare .
```

O por HTTP, con el token del control API de la Pi:

```bash
curl -H "Authorization: Bearer <token>" \
  "http://<pi>:8766/v1/artifacts/<bundleId>" -o bundle.ddshare
```

Para ver qué paquetes ofrece la Pi:

```bash
curl -H "Authorization: Bearer <token>" "http://<pi>:8766/v1/artifacts"
```

La descarga trae `Content-Length` y `X-Dd-Sha256`; si el archivo corta o el
digest no coincide, repetí la descarga.

## 3. Extraer en el PC

```bash
python3 scripts/sharing/ddshare_tool.py extract bundle.ddshare -o trabajo/ \
  [--passphrase 'la misma del export']
```

Queda un directorio de trabajo con `manifest.json`, `results.json` y
`artifacts/`. Cada artefacto se verifica contra el `sha256` y el tamaño del
manifest antes de publicarse. Los archivos se escriben con permisos `0600` y
los directorios con `0700`.

Para mirar el contenido sin extraer:

```bash
python3 scripts/sharing/ddshare_tool.py info bundle.ddshare [--passphrase ...]
```

## 4. Crackear con hashcat

```bash
hashcat -m 22000 trabajo/artifacts/*.hc22000 diccionario.txt
```

`trabajo/artifacts/` puede tener más de un `.hc22000` (uno por captura); pasalos
todos. Un `.pcapng` u otro artefacto no sirve como entrada de `-m 22000`.

## 5. Anotar los hallazgos

```bash
hashcat --show -m 22000 trabajo/artifacts/*.hc22000 > cracked.txt
```

Cada línea del potfile es `hash:password`. La herramienta calcula
`hashKey = sha256(hash.trim().toLowerCase())`, conserva el `rawHash`, firma los
hallazgos con `sourceDeviceId` y UTC, y asigna `sourceJobId` cuando el hash
aparece en el artefacto de un job del manifest:

```bash
python3 scripts/sharing/ddshare_tool.py results trabajo/ \
  --potfile cracked.txt [--source-device desktop]
```

Fusiona por `hashKey` con la política del proyecto (gana el `crackedAt` más
nuevo; un empate conserva el existente; un password vacío no pisa uno
existente) y reescribe `manifest.json` y `results.json`. Imprime solo conteos
(`added`, `updated`, `conflicts`, `skipped`), nunca las claves.

## 6. Empaquetar el resultado

```bash
python3 scripts/sharing/ddshare_tool.py pack trabajo/ -o resultados.ddshare \
  [--passphrase '...']
```

Se empaquetan `manifest.json`, `results.json` y `artifacts/*` con
`ZIP_DEFLATED`. Sin `--passphrase` el paquete sale plano; con passphrase, con
la cabecera cifrada. El `.ddshare` se escribe con permisos `0600` y no puede
superar 64 MiB.

## 7. Devolver el paquete a la Pi

```bash
sha=$(sha256sum resultados.ddshare | cut -d' ' -f1)
curl -X POST -H "Authorization: Bearer <token>" -H "X-Dd-Sha256: $sha" \
  --data-binary @resultados.ddshare \
  "http://<pi>:8766/v1/artifacts?name=resultados.ddshare"
```

El servidor exige `X-Dd-Sha256` (64 hex) y `Content-Length`, y responde `409`
si ya hay una transferencia en curso. También se puede copiar el archivo por
USB/`scp` y elegirlo desde la Pi.

## 8. Importar en la Pi

En la app: **Compartir → Importar** y elegí el paquete de la bandeja (o el
archivo subido). La vista previa muestra origen, capturas y resultados sin
escribir nada; al confirmar se materializan las capturas y se fusionan los
resultados por `hashKey` con los locales (gana el local; si no hay local, se
guarda el importado con su procedencia).

Por control API, la misma importación:

```json
{"v":1,"id":"i1","type":"execute","module":"sharing","action":"import","arguments":{"path":"/ruta/resultados.ddshare","passphrase":"..."}}
```

`passphrase` se omite en un paquete plano. El mismo `execute` sirve por
NDJSON (TCP `127.0.0.1:8765`) o por `POST /v1/control`; un paquete cifrado sin
`passphrase` responde `sharing_passphrase_required`.

## Notas

- **Solo lectura de datos**: la herramienta y la app nunca ejecutan ni
  interpretan el contenido del paquete. Los artefactos se verifican por digest
  y se guardan como archivos.
- **Rutas no confiables**: al extraer se rechazan rutas absolutas, `..`,
  nombres duplicados y enlaces simbólicos (zip-slip).
- **Autorización**: el paquete puede incluir notas de alcance, pero la
  autorización real sigue siendo responsabilidad del operador.
- **Reimportación**: el mismo `bundleId` no duplica capturas; los resultados se
  fusionan por `hashKey`.
