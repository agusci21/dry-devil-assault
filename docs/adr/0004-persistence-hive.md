# ADR 0004 — Persistencia: Hive (NoSQL)

- **Estado**: aceptada.
- **Fecha**: 2026-10-21.

## Contexto

La app guardará resultados de escaneo, handshakes y ajustes. Se evaluó SQLite
(drift) y Hive.

## Decisión

Se usa **Hive** (NoSQL). Las cajas se abren dentro del repositorio; cada cambio
de persistencia se documenta con un **diagrama de modelo de datos** (equivalente
al ER, adaptado a cajas/documentos).

## Consecuencias

- Sin migraciones SQL; documentos flexibles para resultados de escaneo.
- El "ER" se sustituye por el diagrama de cajas/documentos de Hive.
- `HiveBootstrap.init(path)` inicializa el directorio; cada feature abre su caja.
