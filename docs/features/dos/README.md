# Feature: DoS (pruebas de denegación de servicio autorizadas)

> **Uso autorizado únicamente.** Este módulo se usa contra redes propias, de un
> cliente que contrató la auditoría o réplicas de laboratorio. La
> responsabilidad del alcance es del operador.

## Estado actual

**Fase UI con backend simulado.** Están implementados el modelo de dominio, el
catálogo de las 18 técnicas, los builders de argv, el contrato `IDosService` con
su implementación `MockDosService`, el `DosCubit`, la pantalla local `DosPanel`
y el registro en DI/shell. El mock simula capacidades, una sesión de 12 s,
logs, parada e historial en memoria; **no lanza procesos reales**.

Todavía **no** hay repositorio, supervisor de procesos, Hive, SDUI, control API
ni provisioning de binarios. Ver [`plan.md`](plan.md) para el pipeline completo.

## Flujo de usuario previsto

1. El operador elige la familia (L4, L7, recursos, inalámbrico o amplificación).
2. El catálogo filtra las técnicas. Las no disponibles aparecen deshabilitadas
   con el motivo (root, binario ausente, interfaz o modo monitor).
3. Se configura el objetivo: host/puerto/ruta para HTTP, IP para L4 y
   amplificación, BSSID y cliente para inalámbrico.
4. Se ajustan los parámetros declarativos (`DosParamSpec`): duración, tasa,
   concurrencia, intervalo, payload, etc.
5. La confirmación muestra técnica, objetivo, duración, tasa, interfaz y la
   advertencia de uso autorizado (documentada en este README, no duplicada en
   la UI). Amplificación exige una confirmación extra de spoofing.
6. La ejecución muestra la consola en vivo y un STOP siempre visible. El
   supervisor futuro corta con SIGINT y, a los 5 s, SIGKILL.
7. Al terminar queda un registro en el historial **sin payloads**.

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
    S -. fase actual .-> M[MockDosService<br/>capacidades + sesión + historial]
    S -. fase futura .-> SUP[DosProcessSupervisor]
    SUP --> RUN[IProcessRunner]
    M --> H[Historial en memoria]
```

`IDosService` ya existe y `MockDosService` lo implementa. La UI y el cubit
consumen ese contrato; SDUI y control API podrán usar el mismo servicio cuando
se implementen. El mock devuelve capacidades, logs y resultados ficticios; no
lanza procesos ni toca el sistema. Los builders de argv ya están listos para el
supervisor real.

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
`interrupted`. Una única sesión puede estar activa; el segundo `start` se
rechaza.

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

## Catálogo v1

| Familia | Técnicas |
|---|---|
| Transporte | `syn_flood`, `udp_flood`, `icmp_flood`, `tcp_connect_flood` |
| Aplicación | `http_flood`, `slowloris`, `slow_read`, `slow_post` |
| Recursos | `dhcp_starvation`, `arp_flood`, `mac_flood`, `tcp_exhaustion` |
| Inalámbrico | `deauth_flood`, `auth_flood`, `beacon_flood` |
| Amplificación | `dns_amplification`, `ntp_amplification`, `memcached_amplification` |

Defaults conservadores: **duración 30 s**, **tasa 100 pps**, **concurrencia
10**. El operador puede subirlos; no hay topes duros de producto.

## Builders y seguridad

- Cada builder devuelve `Result<List<String>>`: argv como tokens separados,
  nunca una cadena para un shell.
- En hping3 la tasa se traduce a `-i u<microsegundos>`; solo sin tasa se usa
  `--flood`.
- L7 no acepta una URL libre: se compone `http://<target>:<port><path>` a partir
  de `port` y un `path` con choices (`/`, `/login`, `/api`, `/search`).
- `slowhttptest` usa `-H|-X|-B -c -r -i -l -u`, **sin** `-p` de puerto.
- Amplificación no acepta hex libre: un `payload` de tipo payload elige
  `dns_any`, `ntp_monlist` o `memcached_stats` y el builder emite `-E` con una
  ruta simulada (`dry-devil-payloads/<payload>.bin`). El archivo real lo
  materializará el supervisor en una fase posterior; no se persiste el payload.
- El objetivo de amplificación es el resolver/amplificador; `spoofSource` es la
  víctima.

## Qué falta

1. Probe real de herramientas/root/interfaces/monitor (hoy simulado).
2. Repositorio, supervisor de procesos e historial Hive.
3. Preflight real y ejecución de argv en `IDosService` (hoy `MockDosService`).
4. SDUI y control API.
5. Revisión headless/SDUI y gate opcional.

## Cómo probar la fase actual

1. Abrir el shell y elegir **DoS** en el menú.
2. Elegir una familia y una técnica disponible. Las técnicas que dependen de
   `siege` o `macof` aparecen deshabilitadas en el mock.
3. Configurar el objetivo con los spinners (sin teclado), revisar parámetros y
   confirmar. Las técnicas de alto riesgo piden aceptar el riesgo.
4. `Iniciar prueba` arranca la simulación de 12 s; la consola muestra líneas
   periódicas y `Detener (STOP)` cancela. Al terminar, el historial queda
   disponible en memoria.
