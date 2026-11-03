# OpenVAS / Greenbone Community Edition para Dry Devil

Stack de **Greenbone Community Edition** (rolling, feed `24.10`) sin GSA. La
única superficie expuesta es el **bridge HTTP** que consume Dry Devil en
`0.0.0.0:9391`. Uso exclusivo en redes propias o bajo autorización escrita.

Fuente del compose: adaptado de
<https://raw.githubusercontent.com/greenbone/docs/main/src/_static/compose.yaml>
(consultado 2026-11). Se quitaron `gsa`, `gsad`, `gvm-config`, `nginx` y
`gvm-tools`; se agregaron `gvmd-setup` y `bridge`.

## Requisitos

| Recurso | Mínimo práctico |
|---|---|
| RAM | **8 GB recomendados** (los feeds y `openvasd` no caben cómodos en 512 MB) |
| Disco | **20–40 GB** para feeds, base Postgres y reportes |
| CPU | 2 vCPU; el escaneo es intensivo |
| SO | Linux x86_64 o arm64 con Docker Engine + plugin Compose v2 |

> **Pi Zero 2 W (512 MB) no es viable** para este stack. El target Pi Zero es
> para la app kiosk; OpenVAS corre en un servidor de laboratorio.

El **primer arranque** descarga feeds y tarda **20–45 min** (puede más según
red). Hasta que el feed NVT esté listo, `POST /api/scans` responde `409`.

## Puertos y exposición

- `9391/tcp` — bridge HTTP (LAN de laboratorio). **Sin autenticación**, ver
  seguridad abajo.
- No se exponen `9392` ni `443`; no hay GSA/nginx en este compose.
- `openvasd` queda solo en la red interna de Docker.

## Puesta en marcha

```bash
cd deploy/openvas
cp .env.example .env

# Generar un password fuerte y guardarlo con permisos 0600.
# (El runtime de Dry Devil hace esto automáticamente; a mano:)
openssl rand -base64 32 | tr -d '\n' > /tmp/gmp.pass
printf 'GMP_PASSWORD=%s\n' "$(cat /tmp/gmp.pass)" > .env
printf 'TZ=UTC\n' >> .env
rm -f /tmp/gmp.pass
chmod 600 .env

docker compose -f openvas-docker-compose.yaml up -d
docker compose -f openvas-docker-compose.yaml ps
```

`gvmd-setup` es one-shot: espera el socket, crea `dd-admin` y, si ya existe, le
actualiza el password. No imprime el password (la salida de `gvmd` se descarta).

### Verificación

```bash
cd deploy/openvas
GMP_PASSWORD=test docker compose -f openvas-docker-compose.yaml config >/dev/null && echo OK
python3 -m py_compile bridge/app.py && echo PY_OK
rg -n "password" .   # solo placeholders/comentarios, sin secretos reales
```

Con el stack arriba:

```bash
curl -s http://127.0.0.1:9391/live
curl -s http://127.0.0.1:9391/health
```

`/health` puede devolver `503` con `gvmd:"ok"` y `feedsReady:false` mientras el
feed termina; eso es esperado. `/live` siempre responde `200` si el proceso vive.

## Operación

```bash
# logs
docker compose -f openvas-docker-compose.yaml logs -f gvmd bridge

# detener conservando datos
docker compose -f openvas-docker-compose.yaml down

# actualizar imágenes (revisar antes el compose)
docker compose -f openvas-docker-compose.yaml pull
docker compose -f openvas-docker-compose.yaml up -d
```

**Nunca** uses `down -v`: borra los volúmenes persistentes y obliga a bajar
todos los feeds de nuevo. Volúmenes: `gvmd_data_vol`, `psql_data_vol`,
`vt_data_vol`, `notus_data_vol`, `scap_data_vol`, `cert_data_vol`,
`data_objects_vol`, `gpg_data_vol`, `openvas_data_vol`, `openvas_log_data_vol`
y los sockets (`gvmd_socket_vol`, `ospd_openvas_socket_vol`,
`redis_socket_vol`, `psql_socket_vol`).

## Tags de imagen

- `:stable` en `gvmd`, `pg-gvm`, `pg-gvm-migrator`, `openvas-scanner`,
  `ospd-openvas` y `redis-server`.
- **Excepción documentada**: los feeds (`vulnerability-tests`, `notus-data`,
  `scap-data`, `cert-bund-data`, `dfn-cert-data`, `data-objects`,
  `report-formats`, `gpg-data`) **no publican tag estable**; se usan sin tag,
  como en el compose oficial. Esto implica que un `pull` puede traer otra
  revisión del feed.

## Seguridad

- El bridge **no tiene autenticación**. Solo debe escucharse en la LAN de
  laboratorio; no lo publiques a Internet. Si hace falta, restringí con
  firewall (`nft`/`iptables`) a las IPs de los operadores.
- El password GMP vive en `.env` (0600) y se inyecta por variable de entorno.
  No aparece en la línea de comandos del host ni se loguea.
- El socket `gvmd.sock` se monta **solo lectura** en el bridge. `gvmd` lo crea
  como root; para no depender del GID, el servicio `bridge` corre como
  `user: "0:0"` en el compose. Si preferís no usar root, creá un grupo con el
  GID del socket, agregá el usuario `app` y quitá el override `user`.
- El bridge no ejecuta shell: valida el target (IPv4 o hostname simple) y usa
  python-gvm.
- Los reportes contienen IPs y vulnerabilidades: tratalos como datos sensibles.

## Alcance autorizado

Este stack realiza escaneos activos. Usalo únicamente contra redes propias o
con autorización escrita del cliente. La app Dry Devil es la que confirma la
autorización antes de disparar un scan.
