# Feature: módulo de depuración HTTP

## Objetivo

Exponer una consola de depuración en la LAN para seguir el log de la app desde
un navegador, sin SSH y sin teclado en la Pi. El servidor vive **dentro del
proceso Flutter**: no hay servicio externo ni assets en disco. Solo para redes
de confianza (ver [Seguridad](#seguridad)).

## Flujo de usuario

1. La app arranca con `LoggingBootstrap` ya inicializado (`IAppLogger` con
   `TeeLogSink`).
2. `AppBootstrap` lanza el servidor con `unawaited(...)`: **no bloquea** el
   arranque ni la UI.
3. El operador abre `http://<ip-de-la-pi>/debug` desde otro equipo de la LAN.
4. La página pinta el backlog inicial y se suscribe a `/debug/events` (SSE)
   para recibir entradas nuevas en vivo.
5. Si el puerto no se puede abrir (EACCES sin root en desarrollo), se registra
   `debug_http.bind_failed` como `error` y **la app sigue arrancando** sin
   servidor.

## Arranque

```mermaid
sequenceDiagram
  participant M as main
  participant LB as LoggingBootstrap
  participant B as AppBootstrap
  participant S as DebugHttpService
  participant L as IAppLogger
  M->>LB: init(directory, minLevel)
  LB-->>M: IAppLogger
  M->>B: run(settings)
  B->>S: start(port) con unawaited (si debugHttpEnabled)
  alt bind OK
    S-->>B: StartDebugHttpSuccess
    S->>L: info debug_http.started
  else bind falla (EACCES)
    S-->>B: StartDebugHttpFailed(CouldNotExecute('debug_http_bind_failed'))
    S->>L: error debug_http.bind_failed
    Note over B: la app continúa sin servidor
  end
```

Sin fallback automático de puerto: si el bind falla, no se prueba otro puerto.

## Cadena de capas

```mermaid
flowchart LR
  B["AppBootstrap"] -->|start, unawaited| S["DebugHttpService<br/>IDebugHttpService"]
  S -->|ReadDebugEventsQuery| R["DebugEventsRepository<br/>IDebugEventsRepository"]
  R -->|backlog + stream| F["ILogFeed"]
  F -.implementado por.-> M["InMemoryLogSink"]
  M -.también implementa.-> K["ILogSink"]
  K --> T["TeeLogSink"]
  T --> FI["FileLogSink<br/>JSONL rotado"]
  T --> SE["StderrLogSink<br/>journald"]
  L["IAppLogger"] -->|write(AppLogEntry)| T
  T -->|write(AppLogEntry)| M
  S -->|HttpServer.bind| OS["dart:io"]
  S -->|HTML| H["buildDebugPage()<br/>debug_page_builder.dart"]
```

- `InMemoryLogSink` es la **única fuente** del backlog: actúa como `ILogSink`
  dentro de `TeeLogSink` y expone ese mismo buffer como `ILogFeed`.
- `DebugEventsRepository` **no mapea** el feed a una entidad propia: devuelve
  `AppLogEntry` del core tal cual, envuelto en `Result`; el servicio traduce a
  output y escribe la respuesta HTTP.
- El HTML lo genera una función pura y testeable (`buildDebugPage` en
  `debug_page_builder.dart`), sin leer ficheros ni cargar assets.

## Rutas HTTP

| Método y ruta | Respuesta |
|---|---|
| `GET /debug` | `200 text/html; charset=utf-8`. Página embebida + script que abre `EventSource('/debug/events')`. |
| `GET /debug/events` | `200 text/event-stream`. Primero el backlog del ring buffer y después el flujo en vivo. Heartbeat cada 15 s para detectar clientes muertos. |
| `GET /debug/events.json` | `200 application/json`. Snapshot del backlog actual (sin streaming). |
| Otros métodos (`POST`, `PUT`, `DELETE`, …) sobre esas rutas | `405` con cabecera `Allow: GET`. |
| Cualquier otra ruta | `404`. |

Resolución por coincidencia exacta de las tres rutas. Los clientes SSE se
limitan a **4 simultáneos**; al abrir el quinto se cierra el más antiguo y se
registra `debug_http.client_evicted` (`warning`). No se usa `503` porque una
conexión muerta no es detectable de forma fiable en una respuesta de solo
escritura: unos pocos tabs viejos bloquearían la consola hasta reiniciar. Un
error de escritura o el cierre del stream también eliminan al cliente sin
afectar al resto.

## Estados

```mermaid
stateDiagram-v2
  [*] --> Idle
  Idle --> Starting: start()
  Starting --> Running: bind OK
  Starting --> Failed: SocketException (EACCES)
  Running --> Stopped: close()
  Failed --> [*]: la app sigue
  Stopped --> [*]
```

## Errores

| Falla | Representación | Efecto |
|---|---|---|
| Bind falla (p. ej. EACCES en desarrollo sin root) | `StartDebugHttpFailed(CouldNotExecute('debug_http_bind_failed'))` + `error debug_http.start_failed` con el detalle en `data` | La app continúa; no hay reintento ni puerto alternativo |
| Más de 4 clientes SSE | `warning debug_http.client_evicted` | Se cierra la conexión más antigua y se atiende la nueva |
| Cliente SSE desconectado | Limpieza del slot, sin error de dominio | Se registra a `debug` |
| Ruta o método no soportado | `404` / `405` (`Allow: GET`) | Sin log de error |

La UI no interviene: el módulo no tiene componente ni cubit; toda la superficie
es HTTP.

## Decisiones fijadas

- Servidor embebido en el proceso Flutter, arranque **no bloqueante**
  (`unawaited`) tras inicializar el logger.
- Bind `0.0.0.0`; puerto y on/off vienen de **Ajustes** (Hive). Por defecto la
  consola está **desactivada** y el puerto es 80. Sin variables de entorno.
- Backlog en memoria: **500 entradas máximo** en ring buffer (las más antiguas
  se descartan).
- SSE: máximo **4 clientes** simultáneos y heartbeat cada **15 s**.
- Backlog y `/debug/events.json` salen del ring buffer; el `.log` JSONL sigue
  siendo el registro persistente y rotado.
- HTML como constante generada por un builder, con escapado de `& < > " '`.
- Sin auth, sin TLS y sin fallback de puerto.

## Seguridad

Sin autenticación: cualquiera que alcance el puerto en la LAN puede leer el log
(IPs, BSSID, rutas y mensajes de error). Es aceptable **solo** en una LAN de
confianza y con la Pi como root. El riesgo, el firewall y la variable de puerto
se documentan en [deployment](../../deployment.md); el contenido expuesto y su
redacción, en [logging](../../logging.md).

## No persistencia

No hay caja Hive ni `data-model.md`: el backlog es un ring buffer efímero que se
pierde al reiniciar. El formato de cada entrada es el ya definido en
[logging](../../logging.md); este módulo solo lo sirve, no lo reescribe.

## Referencias

- [docs/logging.md](../../logging.md) — formato, niveles y redacción.
- [docs/deployment.md](../../deployment.md) — root, systemd y puerto/riesgo.
- [docs/features/README.md](../README.md) — plantilla de `flow.md`.
