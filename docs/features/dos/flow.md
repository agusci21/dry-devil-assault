# Feature: DoS

## Objetivo

Permitir seleccionar una técnica de denegación de servicio de un catálogo,
configurar el objetivo y sus parámetros, confirmar el riesgo, ejecutarla y
detenerla en cualquier momento. La UI local es touch-first (480x320) y el mismo
contrato `IDosService` (hoy `MockDosService`) alimentará SDUI y la control API.

> **Uso autorizado únicamente.** Redes propias, auditorías contratadas o
> réplicas de laboratorio. El operador conserva la autorización escrita.

## Cadena de responsabilidades

```mermaid
flowchart TD
    UI[DosPanel<br/>UI local] --> C[DosCubit]
    SDUI[SDUI dos_ui_screen futuro] --> S[IDosService]
    API[dos.capabilities/start/stop futuro] --> S
    C --> S
    S --> CAT[DosTechniqueCatalog]
    CAT --> SPEC[DosTechniqueSpec]
    CAT --> AVAIL[DosTechniqueAvailability]
    CAT -->|builderFor| B[IDosArgvBuilder]
    B --> ARGV[List String argv]
    S -. fase actual .-> M[MockDosService]
    S -. fase futura .-> SUP[DosProcessSupervisor]
    SUP --> RUN[IProcessRunner]
    M --> H[Historial en memoria]
```

- **Fase actual (UI con backend simulado):** `IDosService` está definido y
  `MockDosService` lo implementa. La UI local usa el mismo contrato que usarán
  la SDUI y la control API. El mock simula capacidades, una sesión de 12 s,
  logs, parada e historial en memoria; no lanza procesos.
- **Catálogo:** `DosTechniqueCatalog` es la única fuente de técnicas, familias,
  requisitos, parámetros y defaults.
- **Disponibilidad:** se calcula con `DosCapabilities` (root, binarios,
  interfaces, modo monitor) y devuelve un motivo legible.
- **Builders:** traducen `DosRunConfig` a `Result<List<String>>`; no lanzan
  procesos y nunca usan un shell.
- **Servicio actual:** `MockDosService` implementa `IDosService`; simula
  capacidades, sesión, logs e historial y rechaza una segunda sesión.
- **Servicio futuro:** hará el preflight real, elegirá el builder y delegará en
  el supervisor.
- **Supervisor futuro:** impondrá el corte por duración, SIGINT → 5 s → SIGKILL
  y limpieza de descendientes.
- **Historial:** en esta fase es en memoria; Hive `dos_history` llegará con el
  repositorio.

## Estados del wizard

```mermaid
stateDiagram-v2
    [*] --> loadingCapabilities
    loadingCapabilities --> selectingFamily: capacidades listas
    loadingCapabilities --> failed: error de capacidades
    selectingFamily --> selectingTechnique: familia elegida
    selectingTechnique --> configuringTarget: técnica elegida
    configuringTarget --> configuringParams: objetivo válido
    configuringParams --> confirming: parámetros válidos
    confirming --> configuringParams: editar
    confirming --> running: Iniciar prueba
    running --> finished: completed
    running --> failed: failed / error de arranque
    running --> finished: cancelled / interrupted
    finished --> selectingFamily: nuevo
    failed --> selectingFamily: reintentar
```

`DosOutcome` distingue `none`, `completed`, `failed`, `cancelled` e
`interrupted`. Solo puede existir una sesión DoS activa; un segundo `start` se
rechaza con `CouldNotExecute('dos_session_active')`.

## Errores

| Falla | `AppError` | UI |
|---|---|---|
| Técnica desconocida | `InvalidOperation('dos_invalid_technique')` | `DdAlert` y sin ejecución |
| Objetivo vacío o inválido | `InvalidOperation('dos_invalid_target')` | Campo marcado, avance deshabilitado |
| Puerto fuera de rango | `InvalidOperation('dos_invalid_port')` | `DdAlert` con el campo |
| Tasa inválida | `InvalidOperation('dos_invalid_rate')` | `DdAlert` |
| Concurrencia inválida | `InvalidOperation('dos_invalid_concurrency')` | `DdAlert` |
| Duración inválida | `InvalidOperation('dos_invalid_duration')` | `DdAlert` |
| Intervalo inválido | `InvalidOperation('dos_invalid_interval')` | `DdAlert` |
| Ruta HTTP inválida | `InvalidOperation('dos_invalid_path')` | `DdAlert` |
| Interfaz inválida/ausente | `InvalidOperation('dos_invalid_interface')` | Selector deshabilitado con motivo |
| BSSID/cliente inválido | `InvalidOperation('dos_invalid_bssid' / 'dos_invalid_client')` | `DdAlert` |
| Fuente spoofeada inválida | `InvalidOperation('dos_invalid_spoof_source')` | `DdAlert` |
| Payload no permitido | `InvalidOperation('dos_invalid_payload')` | Selector restringido a la allowlist |
| Cantidad inválida | `InvalidOperation('dos_invalid_count')` | `DdAlert` |
| Binario ausente | `DosTechniqueAvailability.unavailable` | Técnica deshabilitada con motivo |
| Falta root | `DosTechniqueAvailability.unavailable` | Técnica deshabilitada con motivo |
| Falta modo monitor | `DosTechniqueAvailability.unavailable` | Instructivo y bloqueo |
| Sesión activa | `CouldNotExecute('dos_session_already_running')` | Aviso, no inicia otra |
| Confirmación ausente | `InvalidOperation('dos_confirmation_required')` | Bloqueo del `start` |
| Riesgo alto no aceptado | `InvalidOperation('dos_high_risk_unacknowledged')` | Botón deshabilitado |
| El proceso no arranca | `CouldNotExecute('dos_start_failed')` (futuro) | Consola con error |

Los builders actuales **solo** emiten `dos_invalid_<campo>`; los errores de
capacidad y de proceso los añadirá el servicio en los pasos 6–7.

## Flujo de usuario previsto

1. **Familia:** cinco tarjetas con icono y descripción. La advertencia de uso
   autorizado vive en el README, no se duplica en la UI.
2. **Técnica:** lista filtrada por familia; las no disponibles se deshabilitan
   con el motivo devuelto por `availability`. El avance es un botón icónico
   (flecha/check/bloqueo) en la misma fila que «Riesgo …», sin texto redundante;
   el `Semantics` conserva la etiqueta accesible.
3. **Objetivo:** host/puerto/ruta para HTTP, IP para L4 y amplificación,
   interfaz y BSSID/cliente para inalámbrico.
4. **Parámetros:** se renderizan desde `DosParamSpec` con defaults conservadores
   (duración 30 s, tasa 100, concurrencia 10).
5. **Confirmación:** resumen plegable de técnica, objetivo, puerto, duración,
   tasa e interfaz. Amplificación exige confirmación extra de spoofing.
6. **Ejecución:** consola viva, elapsed, PID, estado y STOP grande. Al terminar,
   resultado, motivo y acceso al historial.

**Navegación:** «Atrás» vive en el app bar del shell (chevron izquierdo), no en
el footer. El footer solo muestra «Continuar» en objetivo/parámetros; el STOP
permanece visible durante la ejecución. Esta regla es global y está documentada
en `AGENTS.md` y en el skill `design-system`.
