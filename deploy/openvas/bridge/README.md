# Dry Devil OpenVAS bridge

Puente HTTP mínimo entre Dry Devil y `gvmd`. Usa `ThreadingHTTPServer` de la
stdlib y `python-gvm`; no ejecuta shell. Abre **una conexión GMP corta por
request** sobre `/run/gvmd/gvmd.sock` y se autentica como `dd-admin`.

## Endpoints

| Método | Ruta | Respuesta |
|---|---|---|
| `GET` | `/live` | `200 {"status":"ok"}` (liveness, no toca gvmd) |
| `GET` | `/health` | `200` con `gvmd:"ok"` o `503` con `gvmd:"unreachable"|"auth_failed"` |
| `POST` | `/api/scans` | `202 {scanId, reportId, targetId, status:"running"}` |
| `GET` | `/api/scans/{id}` | `200 {scanId, status, progress, reportId?}` |
| `GET` | `/api/scans/{id}/report` | `200 {finished:true, findings:[...]}` o `409` |
| `POST` | `/api/scans/{id}/cancel` | `200 {scanId, status}` (idempotente) |
| `DELETE` | `/api/scans/{id}` | `200 {deleted:true, scanId}` (best-effort) |

Errores: `{"error":{"code":"...","message":"..."}}`. Cuerpo máximo 4 KB;
método incorrecto `405`; target inválido `400`; feeds no listos `409`.

### POST /api/scans

```bash
curl -s -X POST http://127.0.0.1:9391/api/scans \
  -H 'Content-Type: application/json' \
  -d '{"target":"192.168.1.10"}'
```

Acepta IPv4 (`ipaddress.IPv4Address`) o un hostname simple (regex de labels).
Rechaza espacios, barras y cualquier cosa que no sea IPv4/hostname. El target
se valida **antes** de llegar a GMP.

Respuesta:

```json
{"scanId":"...","reportId":"...","targetId":"...","status":"running"}
```

Usa la config `daba56c8-73ec-11df-a475-002264764cea`, el scanner
`08b69003-5fc2-4037-a479-93b440211c73` y la lista de puertos
`33d0cd82-57c6-11e1-8ed1-406186ea4fc5` (override por variables de entorno).

### Seguimiento

```bash
curl -s http://127.0.0.1:9391/health
curl -s http://127.0.0.1:9391/api/scans/<scanId>
curl -s http://127.0.0.1:9391/api/scans/<scanId>/report
```

`/report` devuelve `409 report_not_ready` hasta que la tarea está `done` (o
`stopped`/`interrupted`) y tiene reporte. La severidad se normaliza a `0–10`
y `port`/`protocol` se parsean de `"443/tcp"`; si el puerto es `general`, queda
`port:null`.

Finding:

```json
{
  "host": "192.168.1.10",
  "port": 443,
  "protocol": "tcp",
  "nvtOid": "1.3.6.1.4.1.25623.1.0.12345",
  "title": "Example",
  "severity": 7.5,
  "cves": ["CVE-2024-0001"],
  "details": "…",
  "solution": "…"
}
```

### Cancelar y borrar

```bash
curl -s -X POST http://127.0.0.1:9391/api/scans/<scanId>/cancel
curl -s -X DELETE http://127.0.0.1:9391/api/scans/<scanId>
```

`cancel` es idempotente: si la tarea ya terminó devuelve `status:"stopped"` sin
fallar. `delete` borra tarea y target best-effort y limpia el registro en
memoria.

## Variables de entorno

| Variable | Default |
|---|---|
| `BRIDGE_HOST` | `0.0.0.0` |
| `BRIDGE_PORT` | `9391` |
| `GMP_SOCKET` | `/run/gvmd/gvmd.sock` |
| `GMP_USERNAME` | `dd-admin` |
| `GMP_PASSWORD` | **obligatorio** |
| `GMP_TIMEOUT` | `30` (segundos) |
| `SCAN_CONFIG_ID` | `daba56c8-73ec-11df-a475-002264764cea` |
| `SCANNER_ID` | `08b69003-5fc2-4037-a479-93b440211c73` |
| `PORT_LIST_ID` | `33d0cd82-57c6-11e1-8ed1-406186ea4fc5` |
| `TZ` | `UTC` |

## Seguridad

- **Sin autenticación propia**: exponé solo en la LAN de laboratorio. El
  compose publica `0.0.0.0:9391`; restringí por firewall si hace falta.
- El password GMP no se loguea, no se devuelve y no se pasa por shell.
- El socket gvmd se monta `:ro`; el contenedor corre como root en el compose
  solo para poder abrirlo (el GID del socket lo define gvmd). Alternativa: un
  grupo con el GID del socket y `user:` con ese grupo.
- El registro `scanId → {targetId, reportId, name}` es **en memoria**: se pierde
  al reiniciar el bridge. `GET /api/scans/{id}` sigue funcionando porque
  consulta gvmd; `DELETE` puede no conocer el target si se reinició.
- No hay persistencia de reportes en el bridge; Dry Devil los consume y guarda.
