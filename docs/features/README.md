# Documentación de features

Cada feature implementada vive en `docs/features/<feature>/` con, al menos:

- `flow.md` — **diagrama de flujo** (Mermaid) de la cadena completa y las ramas
  de error.
- `data-model.md` — **diagrama de modelo de datos** (Hive), solo si la feature
  persiste datos.

## Features documentadas

- [`nmap/`](nmap/flow.md) — escaneo de redes.
- [`handshake/`](handshake/flow.md) — captura de handshakes.
- [`hashcat/`](hashcat/flow.md) — recuperación de hashes.
- [`bettercap/`](bettercap/flow.md) — motor de auditoría en tiempo real
  ([modelo de datos](bettercap/data-model.md)).
- [`debug-http/`](debug-http/flow.md) — consola `/debug`.
- [`home/`](home/flow.md) — información del sistema y software requerido.
- [`settings/`](settings/flow.md) — ajustes persistentes.
- [`remote-control/`](remote-control/flow.md) — switch del shell Bluetooth.
- [`control-api/`](control-api/flow.md) — API de control remoto (NDJSON por
  Bluetooth, TCP y HTTP/WS; ver [`protocol.md`](control-api/protocol.md)).
- [`wifi-hotspot/`](wifi-hotspot/overview.md) — red WiFi propia bajo demanda
  ([flujo](wifi-hotspot/flow.md), [modelo de datos](wifi-hotspot/data-model.md)).
- [`field-ready/`](field-ready/overview.md) — modo campo, kiosco y
  plug-and-play (decisiones, scripts por botón, roadmap y errores resueltos;
  ver también [`remote-bootstrap.md`](field-ready/remote-bootstrap.md)).
- [`software/`](software/flow.md) — requisitos e instalación de herramientas.
- [`remote-ui/`](remote-ui/flow.md) — UI server-driven para operar Dry Devil
  desde `dry_devil_client` por BT/WiFi
  ([contrato](remote-ui/schema.md), [plan](remote-ui/plan.md)).

## Plantilla de `flow.md`

```markdown
# Feature: <nombre>

## Flujo de usuario

1. El usuario pulsa … en el shell.
2. El componente … carga … con el D-pad / botones.
3. …

## Cadena

\`\`\`mermaid
flowchart LR
  C[<Componente>] -->|BlocBuilder| CU[<Xxx>Cubit]
  CU -->|IXxxService| S[XxxService]
  S -->|IXxxRepository| R[XxxRepository]
  R -->|IXxxSource| I[XxxSource]
\`\`\`

## Estados

\`\`\`mermaid
stateDiagram-v2
  [*] --> Initial
  Initial --> Loading
  Loading --> Loaded
  Loading --> Failed
\`\`\`

## Errores

| Falla | AppError | UI |
|---|---|---|
| … | CouldNotExecute('…') | DdAlert + retry |
```

## Plantilla de `data-model.md`

```markdown
# Modelo de datos: <feature>

## Caja Hive

- Nombre: `<box_name>`
- Clave: `<tipo de clave>`

## Documento

\`\`\`mermaid
erDiagram
  SCAN_RESULT {
    string id PK
    string target
    int port
    string state
    string service
  }
\`\`\`

## Acceso

- `XxxRepository` abre `Box<Xxx>` y mapea documento ↔ entidad.
```
