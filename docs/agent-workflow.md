# Flujo de agentes y presupuesto de contexto

Este documento describe el pipeline de subagentes de Dry Devil. El objetivo es
que el hilo principal vea **resúmenes** y no código, logs ni archivos completos.
El contrato normativo sigue siendo [`AGENTS.md`](../AGENTS.md).

## Por qué

Medición sobre sesiones reales del proyecto (`opencode.db`):

| Sesión | Turnos | Edits | Shell | `flutter test` | Contexto máx | Cache read |
|---|---:|---:|---:|---:|---:|---:|
| Handshakes | 541 | 346 | 309 | 53 | 706k | 243M |
| Nmap | 382 | 215 | 131 | 42 | — | 68M |
| Total proyecto | 1.788 | — | — | — | — | 483M |

La mayor parte del coste no vino del tamaño del repo, sino de **reenviar el
historial completo en cada turno** y de un bucle de verificación que corría la
suite entera después de cada edición. Este pipeline ataca esas dos causas.

## Roles

| Agente | Modo | Edita | Shell | Tests | Salida máxima |
|---|---|---|---|---|---|
| `orchestrator` | primary | No | Solo `git status/diff/log` y compactar | No | Reporte final |
| `explore` | subagent | No | No | No | 40 líneas |
| `planner` | subagent | No | No | No | 30 líneas |
| `implementer` | subagent | Sí | `dart format`, `flutter analyze`, `git diff/status` | No | 12 líneas |
| `ui-reviewer` | subagent | No | No | No | 12 líneas |
| `headless-reviewer` | subagent | No | No | No | 12 líneas |
| `sdui-reviewer` | subagent | No | No | No | 12 líneas |
| `verifier` | subagent | No | Gate completo | Sí, al final | 20 líneas |
| `test-fixer` | subagent | Sí | Solo el test afectado | Sí, dirigido | 12 líneas |

Definiciones: [`.opencode/agents/`](../.opencode/agents/).

## Flujo de debug (bugs, regresiones, “no funciona”)

No se usa el pipeline de feature hasta tener una causa. Cargá
[`debug`](../.opencode/skills/debug/SKILL.md) y seguí este orden:

```mermaid
flowchart TD
    B[Usuario: bug] --> D0[Fase 0: preguntas y datos reales]
    D0 --> D1[Fase 1: detección fehaciente]
    D1 -->|sin causa| D0
    D1 -->|causa confirmada| I[Informar + plan]
    I -->|cambio grande| A[Esperar aprobación]
    I --> T[Escribir test que falla]
    T --> S[Subagente implementer: cambio mínimo]
    S --> V[Test de reproducción + vecinos]
    V -->|PASS| R[Reporte final]
    V -->|FAIL| F[test-fixer / volver al implementer]
```

Reglas del flujo:

1. **Detección antes que código.** Backend real, comando real, versión, logs,
   adaptador y primera discontinuidad de la línea de tiempo. Empezá con el
   comando único `./scripts/audit_handshake.sh` (genera
   `audit-handshake-<UTC>.md` en la raíz, sin tocar la interfaz ni capturar).
2. **Informar antes de editar.** `DETECCIÓN` + `PLAN`; si toca varias capas,
   contratos o UI + remoto, esperar aprobación.
3. **Test primero.** El test debe fallar por la causa detectada antes del
   cambio.
4. **Subagentes**: `explore` (evidencia), `planner` (pasos), `implementer` (uno
   por vez), `test-fixer` (solo el fallo) y `verifier` (cierre).
5. **Progreso visible**: un bloque `## PROGRESO` por fase; nada de “ya está”
   sin evidencia.
6. **Sin ruido**: no formatear todo el repo, no construir `.deb` ni correr la
   suite completa durante la detección.

## Flujo

```mermaid
flowchart TD
    U[Usuario: feature en sesión nueva] --> O[orchestrator]
    O -->|pedido + preguntas| E[explore]
    E -->|resumen ≤40 líneas| O
    O -->|pedido + resumen| P[planner]
    P -->|plan 3-8 pasos| O
    O -->|paso 1 + archivos + contratos| I1[implementer]
    I1 -->|DONE / BLOCKED| O
    O -->|paso 2| I2[implementer]
    I2 --> O
    O -->|todos los pasos| UR[ui-reviewer]
    UR -->|PASS| HR[headless-reviewer]
    UR -->|FAIL| I1
    HR -->|PASS| SR[sdui-reviewer]
    HR -->|FAIL| I1
    SR -->|PASS| V[verifier]
    SR -->|FAIL| I1
    V -->|PASS| F[Reporte final]
    V -->|FAIL| T[test-fixer]
    T -->|cambio mínimo| V
    O -.->|cada 2 pasos, >150k| C[oc_compact.sh]
```

1. **Explorar.** El orquestador lanza `explore` con el pedido y preguntas
   concretas. El explorador devuelve archivos clave (`path:line`), contratos,
   tests existentes y riesgos. No copia código.
2. **Planificar.** `planner` recibe el pedido y el resumen. Devuelve 3-8 pasos;
   cada uno con archivos, criterio de "done" y tests. Si falta un contrato,
   marca el bloqueo en vez de inventar.
3. **Implementar.** Un `implementer` por paso, con contexto fresco y **solo** el
   paso, sus archivos y los contratos relevantes. No recibe el plan completo ni
   el resumen completo. Devuelve `DONE` o `BLOCKED` en 12 líneas.
4. **Revisar UI, headless y SDUI.** Al terminar los pasos, `ui-reviewer`
   valida textos redundantes, acciones duplicadas, «Atrás» y «Siguiente» en el
   app bar, footer sin navegación y overflow en 480x320; después
   `headless-reviewer` y `sdui-reviewer` validan
   que el cambio funcione sin Flutter y que sea visible por la UI remota. Un
   `FAIL` vuelve al `implementer`.
5. **Verificar al final.** `verifier` corre `./scripts/check_full.sh` (analyze +
   suite completa + cobertura 100 %) y `git diff --stat`. No corrige nada.
6. **Reparar si falla.** `test-fixer` recibe los fallos, lee el test y el código,
   hace el cambio mínimo y corre **solo** ese test. Después se repite el gate.
   Máximo 3 ciclos; si no se resuelve, se reporta el bloqueo.

## Revisión obligatoria de UI + headless + SDUI

Todo cambio de UI o funcionalidad pasa por tres revisores antes del `verifier`:

- **`ui-reviewer`**: revisa el diff de UI y detecta textos redundantes junto a
  botones/iconos, acciones duplicadas, «Atrás»/«Siguiente» fuera del app bar,
  footer con navegación, overflow en 480x320 y widgets crudos. Checklist:
  [`.opencode/agents/ui-reviewer.md`](../.opencode/agents/ui-reviewer.md).
- **`headless-reviewer`**: comprueba que el camino daemon/CLI funcione sin
  Flutter, sin X y sin variables de la UI. Checklist:
  [`.opencode/agents/headless-reviewer.md`](../.opencode/agents/headless-reviewer.md).
- **`sdui-reviewer`**: comprueba que la funcionalidad sea visible y ejecutable
  por la UI remota. Checklist:
  [`.opencode/agents/sdui-reviewer.md`](../.opencode/agents/sdui-reviewer.md).

Se lanzan al cerrar la implementación, antes de `verifier`. Si un agente custom
no está disponible, el orquestador usa `general`/`explore` con el mismo
checklist. Un `FAIL` en cualquiera vuelve al `implementer` con los hallazgos y
bloquea el cierre. La revisión de UI se documenta en el reporte final.

Salida de cada revisor (máximo 12 líneas): `PASS`/`FAIL`, hallazgos `path:line`
(máximo 5), cómo probarlo (UI, headless o por SDUI) y bloqueos.

## Uso

Cada feature empieza en una **sesión nueva**:

```text
/feature Añadir exportación CSV al historial de escaneos
```

Comandos auxiliares:

```text
/explore cómo funciona el registro de features en app_shell
/verify
/compactar
```

- `/feature` cambia la sesión al agente `orchestrator`.
- `/explore` lanza un subagente y devuelve solo el resumen.
- `/verify` lanza el gate en un subagente.
- `/compactar` fuerza la compactación de la sesión actual.

## Exploración eficiente

- Localizar un símbolo: `grep -rn "class Foo" lib test`.
- Ver el alcance de una feature:
  `git ls-files lib/modules/<feature> test/modules/<feature>`.
- Leer por rangos con `offset`/`limit`; nunca un archivo de 900 líneas.
- Antes de leer, preguntarse: ¿puede responder `explore` en 40 líneas?
- El explorador devuelve `path:line`, no código. Si hace falta un bloque,
  máximo 5 líneas.

## Presupuesto de contexto

- **Una feature = una sesión.** No mezcles features ni tareas de investigación.
- **Compactá a ~150k tokens**, no esperes al límite. El orquestador lo hace cada
  dos pasos con:

  ```bash
  ./scripts/oc_compact.sh <session-id> 150000
  ```

  El ID figura en el system prompt. Con `0` fuerza la compactación.
- **No leas archivos completos.** Usá `grep` y `read` por rangos; si hace falta
  contexto amplio, pedíselo a `explore`.
- **No repitas resúmenes.** El hilo principal paga cada token que se queda.
- **Salidas filtradas.** `check_fast.sh` y `check_full.sh` imprimen solo el
  resultado y los fallos; no vuelcan la suite completa.
- **`tool_output` acotado** en `opencode.jsonc` (400 líneas / 24 KB).

## Verificación

Chequeo rápido durante el desarrollo (analyze + tests dirigidos):

```bash
./scripts/check_fast.sh test/modules/<feature>
```

Gate final (analyze + suite completa + cobertura 100 %):

```bash
./scripts/check_full.sh
```

El gate es el mismo de CI: no se baja la cobertura. Lo que cambia es **cuándo**
se corre: al final, no después de cada edición.

## Mantenimiento

- Si cambiás nombres de agentes, actualizá las reglas de `orchestrator` y este
  documento.
- Si cambiás el modelo y su ventana de contexto, ajustá
  `compaction.buffer` en `opencode.jsonc`.
- Si OpenCode no lista los agentes nuevos, reiniciá la app/servicio. Los
  comandos se recargan solos; los agentes pueden requerir recarga.
