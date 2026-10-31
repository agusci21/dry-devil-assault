> **Nota de implementación (2026-10-31).** El **modo laboratorio** y el
> consentimiento por plan fueron eliminados de la app: la herramienta opera
> siempre en modo real y el disclaimer de uso autorizado vive en el
> [`README`](README.md). Se mantiene el hold de 1,5 s como protección contra
> toques accidentales. Las secciones históricas de este documento que mencionan
> laboratorio/consentimiento quedan como referencia de diseño, no como
> requisitos vigentes.

# SPEC — Módulo Bettercap (Spec-Driven Development)

| Campo | Valor |
|---|---|
| Documento | `SPEC_BETTERCAP.md` |
| Versión | 1.0 |
| Estado | Propuesta para revisión. **No implementada todavía.** |
| Fecha | 2026-10-30 |
| Autor | OpenCode (DeepSeek V4.1 Flash) |
| Alcance | Descripción, arquitectura, UX, requisitos y criterios de aceptación. **Sin plan de implementación por pasos.** |
| Gate obligatorio | `./scripts/check_full.sh` (analyze + suite + cobertura 100 %) |
| Documento fuente de verdad | Este archivo. Cualquier cambio de alcance se refleja aquí primero. |

**Cómo leer este documento.** `DEBE` es obligatorio, `DEBERÍA` es recomendado y
`PUEDE` es opcional. Los identificadores `RF-xx` (requisito funcional),
`AC-xx` (criterio de aceptación) y `ERR-xx` (error normalizado) son estables.

**Naturaleza del documento.** Este archivo describe **qué** debe hacer el módulo,
**cómo** se organiza y **qué** se acepta como terminado. No contiene un plan de
ejecución por pasos ni instrucciones de implementación: esos pasos se planifican
aparte, en una sesión de trabajo distinta, a partir de este contrato.

---

## 0. Resumen ejecutivo

Dry Devil incorpora un módulo **Bettercap** de primera clase, accesible desde el
panel lateral, con cuatro vistas pensadas para una pantalla táctil de
**480x320**:

1. **Sesión** (vista por defecto): ciclo de vida del motor, interfaz, estado,
   contadores y accesos rápidos.
2. **Hosts activos**: descubrimiento y listado paginado de hosts, con detalle y
   selección como objetivos.
3. **Plan**: asistente de 5 pasos para planificar una ejecución en un entorno
   de pruebas (objetivos, técnicas, parámetros, revisión y confirmación
   sostenida).
4. **Eventos (crudo)**: pantalla explícita y **no** activada por defecto, que
   muestra los eventos JSON de Bettercap sin agregación, con filtros, pausa,
   auto-seguimiento y buffer acotado.

La integración usa el **motor real de Bettercap** (`bettercap` en `PATH`) como
proceso hijo y se comunica con él por su **API REST + WebSocket en loopback**,
nunca por `stdin` ni por parseo de la consola interactiva. El módulo cubre las
técnicas de red cableada/LAN: descubrimiento, ARP spoofing, sniffing, DNS
spoofing y proxies HTTP/HTTPS. WiFi (recon/rogue AP/deauth), BLE, HID y caplets
personalizados quedan **explícitamente fuera** de esta entrega (ver §1.2).

Todo el módulo está sujeto a un **modo laboratorio** por sesión (siempre OFF al
arrancar la app), a un consentimiento por plan y a una confirmación por
pulsación sostenida de 1,5 s. El README incorpora un disclaimer legal explícito.

---

## 1. Objetivos y no objetivos

### 1.1 Objetivos

- **O1.** Entrada `Bettercap` en el panel lateral que abre un módulo integrado,
  no un placeholder.
- **O2.** Control total del ciclo de vida del motor desde la UI táctil.
- **O3.** Descubrimiento y listado de hosts activos con selección de objetivos.
- **O4.** Pantalla de eventos en crudo, bajo demanda, con memoria acotada.
- **O5.** Planificador táctil de ataques de laboratorio con validación previa,
  confirmación explícita, auto-parada y restauración de red.
- **O6.** Historial local de ejecuciones y exportación opcional de eventos.
- **O7.** Integración con el catálogo **Software requerido** y con el paquete
  `.deb` (detección, instalación y diagnóstico).
- **O8.** Cumplir las reglas duras del proyecto: 480x320, touch-first, `Dd*`,
  `DdScrollArea`, sin teclado, memoria acotada, errores normalizados y
  cobertura 100 %.

### 1.2 No objetivos (MVP)

| Fuera de alcance | Motivo / decisión |
|---|---|
| WiFi recon, deauth, rogue AP (`wifi.*`) | Requiere modo monitor y tiene alto impacto legal; se pospone a Fase 2. |
| BLE / HID / CAN (`ble.*`, `hid.*`, `can.*`) | Requiere hardware específico y no aporta al caso de auditoría LAN. |
| Caplets o scripts propios, `*-script.js`, `injectjs` | Superficie de ejecución arbitraria; el MVP solo usa comandos enumerados. |
| Envío de comandos libres por texto | Viola la regla “Nmap sin teclado” y abre inyección de comandos. |
| Programación/cron de planes | Un plan se ejecuta ahora y con el operador presente; no hay ejecución desatendida. |
| Ejecución en segundo plano al cerrar la app | Se detiene el motor y se restaura la red al salir. |
| Exposición de la API REST fuera de loopback | Riesgo de seguridad; bind exclusivo a `127.0.0.1`. |
| Persistencia de payloads/eventos crudos | Privacidad y memoria; solo exportación JSONL opt-in. |
| Multi-interfaz simultánea | Un motor = una interfaz. |
| Fase 2 | `wifi.recon`, `wifi.deauth`, BLE/HID, caplets, programación y métricas históricas. |

### 1.3 Decisiones cerradas

| # | Decisión | Razón |
|---|---|---|
| D1 | REST + WebSocket en loopback como único transporte | Salida estructurada, sin parsear ANSI ni prompts; la UI oficial de Bettercap usa el mismo canal. |
| D2 | Credenciales efímeras por sesión + caplet temporal 0600 | La API queda inaccesible desde LAN y no se persisten secretos. |
| D3 | Motor *app-scoped*: sobrevive al cambio de feature, se detiene al cerrar la app | Evita matar un plan por navegar; el cierre usa un coordinador de apagado + `ExecStop`/`ExecStopPost` de systemd. |
| D4 | Modo laboratorio por sesión (OFF en cada arranque) + consentimiento por plan + hold 1,5 s | Defensa en profundidad legal/operativa; no queda habilitado tras un reinicio. |
| D5 | Eventos en memoria (500) y sin persistencia por defecto | Memoria en Pi Zero 2 W y privacidad. |
| D6 | Exportación JSONL opt-in a `/var/log/dry_devil/bettercap/` | Auditoría sin inflar Hive. |
| D7 | “Planificar” = configurar y ejecutar ya, no agendar | Evita ejecuciones desatendidas. |
| D8 | Un solo motor por app; detección de huérfanos | Evita colisiones de puerto y spoofing duplicado. |
| D9 | WiFi managed permitido para LAN; monitor excluido del listado útil | Bettercap LAN funciona sobre `wlan0` managed; monitor no tiene IPv4. |
| D10 | Sin dependencias nuevas de Dart | `dart:io` cubre HTTP/WebSocket. |

### 1.4 Supuestos

- `bettercap` >= 2.30.0 instalado en `PATH` (probado contra 2.32.x).
- La app corre como `root` (ADR 0003) y el target es Raspberry Pi OS 64-bit.
- Existe al menos una interfaz no-loopback con IPv4.
- `iproute2` (`ip`) e `iw` están disponibles (este último ya es dependencia).
- La red de pruebas tiene un gateway IPv4 y hosts alcanzables por ARP.
- Un único operador usa el dispositivo; no hay concurrencia multiusuario.

### 1.5 Puntos de extensión para Fase 2 (no implementar ahora)

La arquitectura deja preparado el camino para ampliar cobertura sin rehacer el
módulo:

- **WiFi (`wifi.recon`, `wifi.deauth`)**: reutilizar la gestión de modo monitor
  del módulo Handshake, añadir una vista de APs/clientes sobre
  `GET /api/session/wifi`, una técnica nueva en el enum y su builder/validator,
  y un consentimiento adicional específico de deauth. Requiere hardware y
  pruebas en un AP de laboratorio.
- **BLE/HID**: exige hardware y no comparte el flujo LAN; módulo separado.
- **Caplets/inyección**: solo con caplets firmados y allowlist; hoy prohibido.
- **Programación**: exigiría watchdog, consentimiento persistente y ejecución
  desatendida; hoy prohibido por diseño.

Nada de esto se implementa en esta entrega ni debe añadirse “de paso”.

---

## 2. Marco legal, ético y de seguridad

### 2.1 Texto obligatorio para `README.md`

Insertar una sección nueva titulada **“Bettercap — uso exclusivo en entornos de
prueba autorizados”** con este contenido (puede ajustarse el formato, no el
fondo):

```markdown
> ⚠️ **Bettercap — solo entornos de prueba autorizados.**
> El módulo Bettercap ejecuta técnicas activas (ARP spoofing, sniffing, DNS
> spoofing y proxies HTTP/HTTPS) que **interceptan o modifican el tráfico**.
> Usalo **únicamente** en redes propias o en redes para las que tengas
> autorización escrita y explícita. Puede interrumpir la conectividad de los
> equipos objetivo y dejar su tabla ARP alterada hasta que se detenga el plan.
> Está prohibido usarlo contra redes de terceros, redes públicas, aeropuertos,
> hoteles, universidades o cualquier infraestructura sin permiso. El operador
> es el único responsable del uso y del cumplimiento de la ley aplicable.
> Dry Devil no se hace responsable de daños derivados de un uso no autorizado.

El módulo exige **Modo laboratorio** (apagado por defecto), un consentimiento
por plan y una confirmación por pulsación sostenida. Todo plan tiene
**auto-parada** (1–30 min) y botón **Detener todo**. La app no ejecuta planes
al cerrarse y restaura ARP al detener el motor.
```

Además, en la lista **Estado** del README se añade un bullet **Bettercap** con
una descripción de una línea y enlace a `docs/features/bettercap/flow.md`.

### 2.2 Controles de seguridad en la app

| Control | Implementación |
|---|---|
| Bind local | `api.rest.address 127.0.0.1`; nunca `0.0.0.0`. |
| Autenticación | Usuario y contraseña aleatorios (`Random.secure()`) por sesión; Basic Auth en cada request. |
| Secretos fuera de logs | El caplet se pasa por ruta; el contenido y las credenciales nunca se loguean ni se muestran. |
| Caplet temporal | Directorio `0700`, archivo `0600`, borrado al quedar listo el motor (y en error/stop). |
| Comandos | Lista blanca enumerada; sin `sh -c`, sin texto libre, sin `;`/saltos de línea en valores. |
| Objetivos | Solo MACs/IPs descubiertas por el motor; máximo 16; snapshot al iniciar. |
| Técnicas activas | Requieren Modo laboratorio + consentimiento + hold 1,5 s. |
| Auto-parada | Obligatoria, 1–30 min, por defecto 5 min. |
| Parada | “Detener plan” (módulos) y “Detener todo” (módulos + motor); emergencia sin confirmación. |
| Restauración | `arp.spoof.skip_restore false` siempre; parada ordenada; reintento manual. |
| Cierre | `IAppShutdownCoordinator` + `ExecStop=-pkill -INT -x bettercap` y `ExecStopPost` en systemd. |
| Sin secretos en Hive | El historial no guarda credenciales, contraseñas ni payloads. |
| Exportación | Opt-in, `0600`, tope 5 MiB, sin secretos. |

### 2.3 Modelo de amenazas (resumen)

| Amenaza | Mitigación |
|---|---|
| Otro proceso en la Pi accede a la API | Loopback + credenciales aleatorias + puerto efímero. |
| Fuga de credenciales por logs | Redacción y prohibición de loguear `-eval`/caplet; se loguea solo la ruta. |
| Inyección de comandos desde la UI | Sin campos de texto; valores de listas cerradas y sanitizador final. |
| Spoofing accidental fuera del laboratorio | Modo laboratorio OFF + consentimiento + hold + banner permanente. |
| Red rota tras un fallo | Parada ordenada, `skip_restore=false`, reintento de restauración y aviso al operador. |
| Proceso huérfano | Detección `pgrep -x bettercap`, botón de limpieza y `ExecStop`/`ExecStopPost`. |
| Consumo excesivo en Pi Zero | Ring buffers, ventana de render, batching 4 Hz y sin polling < 1 s. |
| Uso ilegal | Disclaimer en README + banner en la app + documentación. |

---

## 3. Requisitos funcionales

### RF-01 — Entrada en el panel lateral y navegación

- Añadir `FeatureOption.bettercap(label: 'Bettercap', icon: Icons.bolt)` al enum,
  **después** de `hashcat` y antes de `settings`.
- El panel lateral DEBE mostrar “Bettercap” y, al pulsarlo, abrir
  `BettercapPanel`, nunca `ComingSoon`.
- La vista inicial DEBE ser **Sesión**; la pantalla de eventos crudos nunca se
  abre automáticamente.
- El header del shell DEBE ofrecer: título `Bettercap`, subtítulo de estado,
  chevrones anterior/siguiente, `DdSpeedDial` con las 4 vistas y un botón rojo
  de **Detener todo** visible mientras haya un plan. Los chevrones cambian de
  vista fuera de `Plan`; dentro de `Plan` cambian de paso del wizard (y se
  ocultan durante la ejecución).
- **Indicador global de seguridad:** mientras haya un plan Bettercap en
  ejecución, cualquier feature DEBE mostrar en el header un indicador rojo
  compacto (`Bettercap activo`) con acción `Detener` de un toque
  (`bettercap-global-stop`). Navegar a otra feature no oculta la emergencia.
- Navegar a otra feature y volver DEBE conservar motor, hosts, objetivos,
  filtros y plan en curso (cubit cacheado por el shell).

### RF-02 — Preflight y prerrequisitos

Antes de arrancar el motor, el sistema DEBE verificar, en este orden:

1. `which bettercap` (vía `IProcessRunner.run`). Si falta → `NotFound('bettercap_unavailable')`.
2. `bettercap -version`; parsear `v?X.Y.Z`. Si < 2.30.0 → `InvalidOperation('bettercap_version_unsupported')`.
3. `id -u` == `0`; si no → `InvalidOperation('root_required')`.
4. `pgrep -x bettercap`; si hay un proceso → estado `orphan` con acción
   explícita “Detener proceso huérfano” (`pkill -INT -x bettercap`).
5. Interfaces disponibles; si no hay ninguna con IPv4 → `NotFound('interfaces_unavailable')`.

El preflight NO DEBE iniciar el motor ni modificar la red.

Códigos de salida: `which`/`pgrep` devuelven `1` cuando **no** hay binario/
proceso (no es un error de ejecución); `2` o superior sí es un fallo de la
herramienta. `pgrep` con `0` indica proceso existente. `id -u` debe imprimir
`0` exactamente.

### RF-03 — Selección de interfaz

- Listar interfaces con `ip -o link show`, `ip -o -4 addr show` e
  `ip -o -4 route show default`.
- Incluir solo interfaces con IPv4 no loopback; mostrar nombre, IPv4, prefijo,
  MAC, flags `wlan`/`monitor` y la marca `predeterminada`.
- Preseleccionar la interfaz de la ruta por defecto; si no hay, la primera.
- La interfaz queda bloqueada mientras el motor está listo/ejecutando. Cambiarla
  exige detener el motor (confirmación de dos toques).
- Si la interfaz es inalámbrica managed, mostrar el aviso: “WiFi: ARP puede ser
  inestable; usa Ethernet para resultados fiables”.

### RF-04 — Ciclo de vida del motor

- `Iniciar motor` DEBE ser idempotente: si ya está listo, no lanza otro proceso.
- El arranque DEBE: asignar puerto libre en loopback, crear caplet temporal con
  credenciales, lanzar `bettercap`, esperar readiness, abrir WebSocket, leer
  interfaz/gateway y borrar el caplet.
- El proceso DEBE lanzarse exactamente como:
  `bettercap -no-colors -no-history -iface <iface> -caplet <ruta-caplet>`.
- stdout/stderr DEBEN drenarse siempre a un ring buffer de 50 líneas (para
  evitar bloqueo del pipe y diagnósticos); no se muestran como eventos.
- Readiness: `GET /api/session/started-at` cada 250 ms, timeout 10 s. Un 401 se
  trata como colisión de puerto y se reintenta una vez con puerto nuevo.
- `Detener motor` DEBE: apagar módulos encendidos, enviar `interrupt()` (SIGINT),
  esperar salida 7 s, cerrar WebSocket/cliente, borrar el caplet y persistir el
  historial si había un plan. El buffer de eventos se conserva congelado hasta
  `Limpiar` o un nuevo arranque.
- Un arranque nuevo limpia hosts, objetivos, eventos, contadores y avisos; el
  borrador del plan conserva técnicas y parámetros válidos.
- Estados visibles: `sin instalar`, `huérfano`, `detenido`, `iniciando`, `listo`,
  `ejecutando`, `deteniendo`, `degradado`, `error`.

### RF-05 — Modo laboratorio

- Interruptor `Modo laboratorio` en la vista Sesión, **no persistido**: cada
  arranque de la app lo deja en OFF.
- Activarlo exige pulsación sostenida de 1,5 s (`DdHoldButton`).
- Con el modo OFF solo se permiten navegación, descubrimiento pasivo
  (`net.recon` + `net.probe`), listado de hosts y pantalla de eventos.
- Con el modo ON se muestra un banner rojo permanente.
- Desactivarlo con un plan en ejecución DEBE bloquearse con el mensaje
  “Detén el plan antes de desactivar el modo laboratorio”.
- El consentimiento por plan NO se persiste ni se reutiliza.

### RF-06 — Vista Sesión (por defecto)

DEBE mostrar, sin scroll anidado y con un único `DdScrollArea`:

- Banner legal de una línea.
- Estado del motor + versión detectada.
- Selector de interfaz (compacto) + IP/CIDR + gateway.
- Acciones: `Iniciar motor` / `Detener motor` / `Reintentar` / `Detener proceso
  huérfano`, según estado.
- Contadores: hosts, eventos totales, objetivos seleccionados, plan activo.
- Accesos directos a `Hosts`, `Eventos` y `Plan`.
- Panel plegable `Últimas ejecuciones` con las 5 más recientes.
- Aviso de restauración ARP pendiente si el último stop falló.

### RF-07 — Descubrimiento de hosts

- Acción `Descubrir` (solo con motor listo): ejecuta `net.recon on` y
  `net.probe on`, mantiene `net.probe` 15 s y lo apaga; deja `net.recon on`
  como escucha pasiva mientras el motor esté listo.
- Durante el descubrimiento: spinner, texto `Descubriendo… 15 s` y botón
  `Cancelar` (apaga `net.probe`).
- Al terminar: `Descubrimiento finalizado: N hosts`.
- Los eventos `endpoint.new` / `endpoint.lost` actualizan la lista sin refresco
  completo.
- Refresco manual (`Actualizar`) con throttle de 1 s.

### RF-08 — Vista Hosts activos

- Tabla/lista paginada de **3 filas por página** en 480x320.
- Orden: IPv4 ascendente (numérico), luego MAC. Sin IP: al final.
- Por host mostrar: IP (mono), hostname/alias, MAC, vendor (truncado), indicador
  de objetivo y botón `i` de detalle.
- Cabecera: `N hosts · M objetivos`.
- Acciones: `Actualizar`, `Descubrir`, `Limpiar objetivos`.
- Paginación con botones 40 px y texto `Página X/Y`; claves estables.
- Estados: vacío (“Sin hosts todavía”), cargando, error con `Reintentar`.
- Con el motor detenido: muestra el último listado y un banner; `Actualizar` y
  `Descubrir` quedan deshabilitados.
- Tope 512 hosts; si se supera, mostrar `+N no mostrados`.

### RF-09 — Selección de objetivos

- Tocar una fila alterna la selección (indicador ✓); el botón `i` abre detalle.
- Máximo **16** objetivos. Al intentar el 17 → `InvalidOperation('targets_max')`.
- Solo se pueden marcar hosts con IPv4 (ARP es IPv4); los IPv6-only se muestran
  pero el indicador de objetivo queda deshabilitado.
- La selección persiste entre vistas y pasos; se limpia al detener el motor o
  cambiar de interfaz.
- Si llega `endpoint.lost` de un objetivo, se elimina de la selección y se
  muestra `Objetivo ya no visible: <ip>`.
- Si un objetivo desaparece **durante** un plan, la ejecución continúa con el
  snapshot y se muestra un aviso; el plan no se aborta por ello.
- Al iniciar un plan se toma un **snapshot** de los objetivos; cambios
  posteriores no afectan la ejecución.
- `Limpiar objetivos` pide confirmación de dos toques.

### RF-10 — Vista Eventos (crudo)

- Título exacto `Eventos (crudo)`; **no** es la vista por defecto.
- Muestra el JSON recibido sin agregar ni reinterpretar:
  `HH:MM:SS.mmm TAG <json>`; se trunca a 2048 caracteres con sufijo
  `…[truncado]` (el detalle muestra hasta 4096).
- Para el render se escapan las secuencias de control ANSI (`\x1b` → `\u001b`);
  el JSON íntegro se conserva en memoria y en el detalle. No se reformatea ni se
  reordena nada más.
- Buffer FIFO de 500 eventos, `maxRawEventChars = 4096`; al desbordar se
  incrementa `descartados` y se muestra en la barra. Si `descartados > 0`, el
  texto sugiere `baja verbose` (el modo verbose de sniff puede saturar la Pi).
- Renderiza una ventana de 120 eventos; `Ver anteriores (N)` carga el bloque
  anterior (máximo 500). Sin `ListView`/`ScrollView`.
- Controles (48 px salvo paginación 40 px): `Pausar/Reanudar` (congela la vista,
  sigue buffereando y muestra `+N nuevos`), `Auto-seguir`, filtro cíclico,
  `Limpiar`, `Ir al final`.
- Filtros: `Todos`, `Hosts`, `Tráfico`, `Spoof`, `Sistema` (ver §6.4).
- Un evento malformado NO rompe la vista: se cuenta en `malformados` y se
  muestra `Evento no JSON (N)`.
- Tocar una línea abre el detalle con el JSON completo en `DdScrollArea`.
- La pantalla DEBE funcionar con el motor detenido (muestra el último buffer
  como “congelado” e indica `Motor detenido`).

### RF-11 — Asistente de plan (5 pasos)

Pasos: `Entorno`, `Objetivos`, `Técnicas`, `Parámetros`, `Revisión`.

- Navegación con chevrones del header y botones `Atrás`/`Siguiente` (48 px);
  los chevrones cambian de paso cuando la vista activa es `Plan`.
- `Siguiente` deshabilitado si el paso actual no valida.
- El estado del borrador persiste al cambiar de vista y al volver.
- Con el motor detenido se puede configurar el borrador, pero `Siguiente` en el
  último paso e `Iniciar` bloquean con `engine_not_ready`.
- `Salir`/`Nuevo plan` resetea el borrador (no afecta al motor).
- Paso 1: modo laboratorio (mismo estado compartido que en Sesión), interfaz,
  duración (stepper 1–30 min), exportar eventos (toggle), aviso legal.
- Paso 2: resumen de objetivos con quitar individual y botón `Ir a Hosts`.
- Paso 3: tarjetas de técnicas (5) con selección múltiple.
- Paso 4: parámetros condicionales por técnica; los nichos van en
  `DdExpansionPanel('Opciones avanzadas')` al final del paso.
- Paso 5: resumen, lista exacta de comandos, advertencias, consentimiento y
  `DdHoldButton('Mantener para iniciar', 1500 ms)`.

### RF-12 — Técnicas y parámetros

Técnicas activas (todas requieren Modo laboratorio):

| Técnica | Etiqueta | Parámetros (UI táctil) | Por defecto |
|---|---|---|---|
| `arpSpoof` | `ARP spoof` | `fullDuplex` (toggle), `internal` (toggle), `intervalMs` {500,1000,2000} | false, false, 1000 |
| `netSniff` | `Sniff` | `verbose`, `local`, `filter` {`not arp`, `tcp`, `udp`, `tcp port 80 or tcp port 443`, `udp port 53`}, `savePcap` | false, false, `not arp`, false |
| `dnsSpoof` | `DNS spoof` | `domains` (presets), `addressMode` {interfaz, gateway, un objetivo}, `all`, `ttl` {64,1024} | `lab.test`, interfaz, true, 1024 |
| `httpProxy` | `Proxy HTTP` | `port` {8080,8082}, `redirect`, `sslstrip` | 8080, true, false |
| `httpsProxy` | `Proxy HTTPS` | `port` {8083,8084}, `redirect`, `sslstrip` | 8083, true, false |

Dominios permitidos (presets, sin texto libre): `lab.test`, `drydevil.lab`,
`wpad.lab`. Mínimo 1, máximo 3. No se derivan dominios de eventos (evita
parsear mensajes humanos y spoofear dominios no previstos). El orden de los
dominios en el comando es el orden fijo de los presets.

Los objetivos se ordenan por IPv4 ascendente antes de construir el comando
(orden determinista para los tests golden).

Tras cada plan se ejecuta siempre `net.recon on` + `net.probe on` como setup
implícito (no es una tarjeta seleccionable).

### RF-13 — Validación del plan

Validaciones puras, sin red, ejecutadas al cambiar de paso y al iniciar:

| Regla | Error | Mensaje UI |
|---|---|---|
| Motor no listo | `InvalidOperation('engine_not_ready')` | `Inicia el motor antes de ejecutar un plan` |
| Modo laboratorio OFF | `InvalidOperation('lab_mode_off')` | `Activa el modo laboratorio` |
| Consentimiento ausente | `InvalidOperation('consent_missing')` | `Confirma la autorización del entorno` |
| 0 objetivos | `InvalidOperation('targets_empty')` | `Selecciona al menos un objetivo` |
| >16 objetivos | `InvalidOperation('targets_max')` | `Máximo 16 objetivos` |
| 0 técnicas | `InvalidOperation('techniques_empty')` | `Selecciona al menos una técnica` |
| Dominio inválido | `InvalidOperation('dns_domain_invalid')` | `Dominio no permitido` |
| 0 dominios | `InvalidOperation('dns_domains_empty')` | `Selecciona al menos un dominio` |
| Dirección DNS no disponible | `InvalidOperation('dns_address_unavailable')` | `Elige una dirección válida para DNS` |
| Puerto de proxy ocupado | `CouldNotExecute('proxy_port_busy')` | `Puerto 8080 ocupado; elige otro` |
| Puertos HTTP/HTTPS iguales | `InvalidOperation('proxy_same_port')` | `Los proxies no pueden usar el mismo puerto` |
| Duración fuera de rango | `InvalidOperation('plan_duration_invalid')` | `Duración entre 1 y 30 minutos` |
| Objetivo desaparecido | `InvalidOperation('target_stale')` | `Un objetivo ya no está visible` |
| ARP sin gateway | `InvalidOperation('gateway_unavailable')` | `La interfaz no tiene gateway; ARP no está disponible` (solo si `arpSpoof` está seleccionada) |

La validación de puertos usa `ServerSocket.bind(anyIPv4, port)` y cierra
inmediatamente. El puerto efímero de la API se excluye explícitamente.

**Decisión de seguridad:** todo plan exige al menos un objetivo, aunque la
técnica elegida no lo use directamente. Así el consentimiento queda acotado a
un conjunto concreto de equipos y el ARP spoof nunca se ejecuta “contra toda la
red” por accidente.

### RF-14 — Ejecución

- Antes de arrancar: `ensureCleanState()` apaga las 5 técnicas (ignorando
  errores de “no está corriendo”) y cancela un descubrimiento en curso
  (`net.probe off`) para que el setup sea determinista.
- Arranque secuencial en orden: `arpSpoof`, `netSniff`, `dnsSpoof`, `httpProxy`,
  `httpsProxy`, precedido por `net.recon on` + `net.probe on`.
- **Arranque idempotente:** si `net.recon` o `net.probe` ya están activos
  (escucha pasiva o descubrimiento), se omite el `on`; si el motor responde
  “already running”, se trata como éxito. Esto aplica a recon/probe y evita
  abortar un plan por un módulo que ya estaba encendido.
- Si un comando falla: abortar, apagar en orden inverso lo intentado, restaurar
  ARP y reportar `CouldNotExecute('bettercap_module_start_failed', details: '<módulo>: <mensaje>')`.
- La ejecución guarda el snapshot del plan y arranca el reloj **después** de que
  el último módulo arranque.
- Al iniciar un plan se asegura `/var/log/dry_devil/bettercap/` con `0750`. Si
  falla y `savePcap` está activo, el plan aborta con
  `CouldNotExecute('bettercap_capture_dir')`; si solo afecta a la exportación,
  se avisa y el plan continúa.
- La vista de ejecución muestra: estado, tiempo transcurrido/restante, chips de
  módulos activos, contadores por categoría, últimos 3 eventos y las acciones
  `Detener plan`, `Detener todo`, `Ver eventos`.
- Todo comando enviado se registra en el log de auditoría (sin secretos).

### RF-15 — Monitorización y auto-parada

- Ticker de 1 s para `elapsed`/`remaining`; sin polling de red. El ticker solo
  actualiza la UI.
- La **auto-parada la impone el repositorio del motor** con un `Timer` de
  duración, independiente de la UI; al vencer ejecuta `stopPlan(timeout)` y
  emite `planAutoStopped`. Así se cumple aunque la vista no esté montada.
- Aviso a los 60 s restantes: `El plan se detendrá en 1 minuto`.
- Al llegar a 0: `stopPlan(reason: timeout)` y banner
  `Plan detenido automáticamente (N min)`.
- No se puede extender la duración en caliente (MVP).
- El contador de eventos se actualiza solo con los eventos recibidos; si el
  WebSocket se cae, se muestra `Eventos desconectados` pero el plan continúa
  (los comandos de parada siguen disponibles por HTTP).

### RF-16 — Parada, restauración y emergencia

- `Detener plan`: apaga módulos en orden inverso, restaura ARP, deja el motor
  listo y guarda el historial con `manualStop`.
- `Detener todo`: hace lo anterior y además detiene el motor (SIGINT).
- Botón de emergencia en el header del módulo y **botón global**
  (`bettercap-global-stop`) visible desde cualquier feature: un solo toque, sin
  confirmación.
- Si `arp.spoof off` falla, mostrar banner persistente:
  `No se pudo confirmar la restauración ARP` + `Reintentar restauración`.
- Si la API no responde durante la parada, se envía `interrupt()` directamente:
  Bettercap restaura ARP al salir. Si los `off` fallan de forma repetida, se
  detiene el motor como medida de seguridad y se marca `degraded`.
- Si el proceso muere durante un plan: `engineLost`, guardar ejecución como
  `failed`, mostrar `El motor se detuvo inesperadamente` y la nota de
  restauración manual.
- Al cerrar la app: `IAppShutdownCoordinator` ejecuta la parada; systemd
  `ExecStop`/`ExecStopPost` envía SIGINT a cualquier `bettercap` restante.
- La app NUNCA usa `kill -9` directamente; `interrupt()` escala según el
  `ProcessRunner` existente.

### RF-17 — Historial

- Guardar una ejecución al terminar (manual, timeout, error, cierre, pérdida de
  motor). Un fallo de arranque del plan también se registra con duración 0,
  `result: failed` y `errorCode`. Tope **50**; se eliminan las más antiguas.
- **El repositorio del motor** es quien persiste la ejecución al terminarla
  (incluidos `appExit` y `engineLost`), mediante `IBettercapRunRecorder`; el
  cubit solo refresca la lista. Así el historial no depende de que la UI siga
  viva.
- Cada ejecución se persiste **una sola vez** (flag `persisted` por ejecución)
  para evitar duplicados entre `stopPlan` y `stopEngine`.
- Campos: id, inicio/fin, interfaz, objetivos (MAC/IP/hostname), técnicas,
  parámetros, duración, motivo, resultado, contadores por categoría y ruta de
  export si existe.
- Nunca guardar credenciales, eventos crudos, payloads ni contraseñas.
- Vista: panel plegable en Sesión (5 últimas) + detalle de ejecución.
- Fallo de Hive: no bloquea la operación; banner `No se pudo guardar el
  historial`.

### RF-18 — Exportación de eventos

- Toggle en el paso `Entorno`, OFF por defecto.
- Ruta: `/var/log/dry_devil/bettercap/<runId>.jsonl`, archivo `0600`, donde
  `runId = plan.id` (mismo id del historial).
- El exportador se abre **después** de que todos los módulos arranquen; si el
  plan hace rollback no se crea archivo vacío. Los eventos previos al arranque
  quedan solo en memoria.
- Escribe una línea JSON cruda por evento; flush cada 1 s o 50 eventos.
- Tope 5 MiB por ejecución; al alcanzarlo deja de escribir y muestra
  `Exportación truncada (5 MiB)`.
- El fallo de exportación no aborta el plan; se registra y se avisa.
- El directorio se crea con `0750` si no existe.

### RF-19 — Errores y reconexión

- Todos los fallos se mapean a `AppError` (§8); la UI nunca muestra excepciones
  crudas.
- WebSocket caído con motor vivo: reintentos 1 s, 2 s, 4 s (3 intentos). Luego
  estado `degraded`, banner `Eventos desconectados` y botón `Reconectar`.
- Pérdida de conexión de eventos: se marca `posible pérdida de eventos` (Bettercap
  limpia el buffer al conectar el WebSocket).
- HTTP caído: estado `error`; ofrecer `Reiniciar motor`.
- Timeout de comando: 10 s (20 s para `http.proxy on`/`https.proxy on`).
- Proceso que muere al arrancar: incluir las últimas 10 líneas de stderr en el
  detalle del log, nunca en la UI.

### RF-20 — Auditoría y logs

- Loguear: preflight, arranque/parada, comandos enviados, códigos de salida,
  motivo de parada, reconexiones y errores normalizados.
- Redactar cualquier aparición de `api.rest.password`, `api.rest.username`,
  `Authorization`, `Basic ` y el contenido del caplet.
- Los objetivos SÍ pueden registrarse (auditoría), documentado en
  `docs/logging.md`.
- Nunca loguear el contenido de eventos crudos con posibles credenciales.

### RF-21 — UX táctil 480x320

- Solo widgets `Dd*`; prohibido `Text`, `ElevatedButton`, `ListView`,
  `ScrollView` y `DdTextField`.
- Objetivos táctiles >= 48 lpx, salvo las excepciones documentadas: paginación,
  stepper y flechas de 36–40 px (igual que Nmap/Hashcat).
- Un único `DdScrollArea` por vista; la consola/eventos usa su propio scroll
  interno controlado. En `Eventos (crudo)` el único `DdScrollArea` es el de la
  lista: el toolbar queda fijo y no hay scroll exterior (evita scroll anidado).
- Sin overflow en 480x320 en ningún estado (test con `tester.takeException()`).
- Etiquetas en español; tipografía compacta automática del design system.
- Todas las acciones destructivas con confirmación de dos toques, salvo
  `Detener todo`/emergencia.

### RF-22 — Rendimiento y memoria

| Recurso | Límite |
|---|---|
| Eventos en memoria | 500 × hasta 4 KiB = ~2 MB |
| Eventos renderizados | 120 por ventana |
| Hosts en memoria | 512 |
| Actualizaciones de UI por eventos | <= 4 Hz (batching 250 ms) |
| Polling de red | Readiness 250 ms, refresco manual, comandos y fallback WS 2 s |
| Contadores por tag | Máximo 32 tags (resto `otros`) |
| Historial | 50 ejecuciones |
| Export | 5 MiB |
| Líneas de proceso | 50 por stream |
| Respuesta de comando en memoria | 4 KiB |

### RF-23 — Detección e instalación

- `Software requerido` (Home) DEBE detectar `bettercap` y su versión.
- Si falta, ofrecer `Instalar bettercap` con el mecanismo `apt-get` existente.
- `packaging/DEBIAN/control` DEBE declarar `bettercap` en `Depends` (regla de
  decisión: si `apt-cache policy bettercap` no tiene candidato en la distro
  objetivo, moverlo a `Recommends` y mantener la instalación desde la app,
  documentándolo en `docs/deployment.md`).
- `postinst` DEBE diagnosticar `bettercap -version`.
- `docs/deployment.md` DEBE explicar requisitos, root, CA de HTTPS y limpieza.

### RF-24 — Documentación y disclaimers

- Crear `docs/features/bettercap/flow.md` y `data-model.md` (contenido derivado
  de §5 y §7).
- Crear `docs/adr/0005-bettercap-rest-integration.md` con D1, D3, D4, D5 y el
  alcance excluido.
- README con el disclaimer de §2.1 y el bullet de estado.
- `docs/deployment.md` con instalación, puertos, CA y recuperación de ARP.

### RF-25 — Compatibilidad

- Soportar Bettercap >= 2.30.0; mostrar versión en Sesión.
- Parseo tolerante: campos faltantes/nulos no rompen; tags desconocidos se
  muestran en crudo y se agrupan en `otros`.
- Fixtures de contrato versionados (grabados de 2.32.x, sin datos sensibles).
- Si una versión futura cambia el contrato, el módulo degrada a “eventos en
  crudo” sin crash.

### RF-26 — Persistencia del último plan

- Guardar en Hive: interfaz, duración, técnicas y parámetros, toggle de export.
  Se persiste con debounce de 500 ms al cambiar de paso y al iniciar un plan.
- NO guardar: modo laboratorio, consentimiento, objetivos, credenciales,
  eventos ni estado de ejecución.
- Al abrir el módulo, restaurar solo valores válidos para las interfaces
  presentes; el resto vuelve a defaults.

### RF-27 — Instancia única y huérfanos

- Solo puede existir un motor gestionado por la app.
- Al detectar `pgrep -x bettercap`, bloquear el arranque y ofrecer
  `Detener proceso huérfano` con texto de advertencia. `pgrep` exit `1` = no hay
  proceso; exit `0` = hay uno; `>= 2` = fallo del comando (tratar como error).
- La acción ejecuta `pkill -INT -x bettercap` y espera 3 s; si sigue vivo,
  informa y no insiste con `-9`.

### RF-28 — Privacidad de datos

- Los eventos crudos viven solo en memoria; al limpiar o cerrar se descartan.
- La exportación es opt-in y el operador puede borrar el archivo.
- El historial no incluye payloads.
- Los logs no incluyen credenciales ni cuerpos de eventos.

---

## 4. Experiencia de usuario (480x320)

### 4.1 Reglas de layout

- Altura útil bajo el header del shell: ~260 lpx.
- Una vista = `DdScrollArea(key: ValueKey(vista), buttonSize: 40)` con
  `Column(crossAxisAlignment: stretch)`.
- Filas de host: 48 lpx. Página = 3 filas.
- Barra de herramientas: 48 lpx. Paginación: 40 lpx.
- Consola/eventos: altura fija 140 (compacta 108) con scroll propio y
  `Ir al final`, como el módulo Hashcat.
- Textos largos con `maxLines` y `overflow: TextOverflow.ellipsis`; nunca
  `FittedBox` agresivo que rompa la legibilidad.

### 4.2 Header del módulo

```
┌ Bettercap   [<]  Hosts · 12 hosts · 3 obj.  [>]        [☰] [■] ┐
│ ● Listo · eth0 · 192.168.1.10/24 · Eventos 1.340             │
└──────────────────────────────────────────────────────────────┘
```

- `[<]`/`[>]`: vista anterior/siguiente (40 px) fuera de `Plan`; dentro de
  `Plan` cambian de paso. Deshabilitados si hay un diálogo modal, si el paso no
  valida o durante la ejecución (se ocultan).
- `[☰]`: `DdSpeedDial` con `Sesión`, `Hosts`, `Plan`, `Eventos`.
- `[■]`: solo visible con plan en ejecución; `Detener todo` inmediato.
- Indicador global: cuando el plan corre y el usuario está en otra feature, el
  header muestra `● Bettercap activo` + `[■]` (`bettercap-global-stop`).
- Subtítulo: estado + interfaz + contador de eventos + objetivos.

### 4.3 Vista Sesión

```
│ ⚠ Solo para auditorías autorizadas en entornos de prueba.           │
│ ┌ Motor ───────────────────────────────────────────────────────────┐ │
│ │ ● Detenido                bettercap 2.32.0                       │ │
│ │ Interfaz  [eth0 ▾]  192.168.1.10/24  gw 192.168.1.1             │ │
│ │ [            Iniciar motor            ]                          │ │
│ └──────────────────────────────────────────────────────────────────┘ │
│ ┌ Estado ──────────────────────────────────────────────────────────┐ │
│ │ Hosts 12 · Eventos 1.340 · Objetivos 3 · Plan —                │ │
│ │ [ Hosts ]  [ Eventos ]  [ Planificar ]                          │ │
│ └──────────────────────────────────────────────────────────────────┘ │
│ ▸ Últimas ejecuciones (2)                                          │
└────────────────────────────────────────────────────────────────────┘
```

Estados y acciones:

| Estado | Banner | Acción principal |
|---|---|---|
| `sin instalar` | `Bettercap no está instalado` | `Instalar bettercap` (Home/Software) + `Reintentar` |
| `huérfano` | `Hay un proceso bettercap en ejecución` | `Detener proceso huérfano` |
| `detenido` | `Motor detenido` | `Iniciar motor` |
| `iniciando` | `Iniciando motor…` | `Cancelar` |
| `listo` | `Listo para descubrir y planificar` | `Descubrir` + plan |
| `ejecutando` | `Plan en ejecución` | `Ver ejecución` + `Detener todo` |
| `deteniendo` | `Deteniendo y restaurando red…` | — |
| `error` | Mensaje normalizado | `Reintentar` |
| `degraded` | `Eventos desconectados` | `Reconectar` |

### 4.4 Vista Hosts

```
│ [Actualizar] [Descubrir]                 12 hosts · 3 objetivos   │
│ ┌ ✓ 192.168.1.23  impresora   b8:27:eb:…  Raspberry Pi      [i] ┐ │
│ ┌ ✓ 192.168.1.31  —           a4:2b:8c:…  Apple, Inc.       [i] ┐ │
│ ┌ ☐ 192.168.1.44  nas         00:11:32:…  Synology           [i] ┐ │
│ [▲]                     Página 1/4                     [▼]        │
└────────────────────────────────────────────────────────────────────┘
```

- Tocar la fila = marcar/desmarcar objetivo.
- `[i]` = detalle del host (reemplaza la lista; `Volver` en el header).
- El detalle muestra: IP, IPv6, MAC, hostname, alias, vendor, first/last seen y
  hasta 8 entradas de `meta`.
- Vacío: `Sin hosts todavía` + `Inicia el motor y pulsa Descubrir`.

### 4.5 Vista Plan (wizard)

**Paso 1 — Entorno**

```
│ Modo laboratorio                     [ OFF ] (mantener 1,5 s)      │
│ Interfaz   [ eth0 ]  [ wlan0 ]                                     │
│ Duración   [−] 5 min [+]     Auto-parada obligatoria               │
│ Guardar eventos en .jsonl            [ OFF ]                       │
│ ⚠ Solo redes propias o con autorización escrita.                   │
│ [ Atrás ]                                          [ Siguiente > ] │
└────────────────────────────────────────────────────────────────────┘
```

**Paso 2 — Objetivos**: chips con IP+hostname y `×` para quitar; `Ir a Hosts`;
texto `3/16 objetivos`.

**Paso 3 — Técnicas**: 5 tarjetas con icono, nombre y subtítulo de impacto.
`ARP spoof` muestra `Interrumpe la conectividad de los objetivos`.

**Paso 4 — Parámetros**: solo las tarjetas de las técnicas elegidas; cada una
con sus toggles/steppers. `DdExpansionPanel('Opciones avanzadas')` al final con
`intervalMs`, `ttl`, `sslstrip` y `savePcap`.

**Paso 5 — Revisión**

```
│ Objetivos (3): 192.168.1.23, .31, .44                              │
│ Técnicas: ARP spoof, Sniff, DNS spoof                              │
│ Duración: 5 min · eth0 · Exportación OFF                           │
│ ⚠ ARP interrumpe la conectividad y tarda en restaurarse.            │
│ ☐ Confirmo autorización expresa del entorno de pruebas.            │
│ [ MANTENER PARA INICIAR ]  1,5 s                                   │
│ [ Atrás ]                                                          │
└────────────────────────────────────────────────────────────────────┘
```

**Paso 6 (implícito) — Ejecución**

```
│ ● Ejecutando · 02:13 / 05:00                    [Detener plan]      │
│ Módulos: arp.spoof · net.sniff · dns.spoof                          │
│ Eventos: 412 · Hosts: 3 · Sniff: 98 · Spoof: 12                     │
│ Últimos: 12:03:11 net.sniff.dns …                                  │
│ [ Ver eventos ]                       [ Detener todo ]              │
└────────────────────────────────────────────────────────────────────┘
```

### 4.6 Vista Eventos (crudo)

```
│ Eventos (crudo)   1.340 · descartados 0 · malformados 0             │
│ [Pausar] [Auto-seguir] [Filtro: Todos] [Limpiar]                    │
│ 12:01:02.113 sys.log      {"level":3,"message":"..."}               │
│ 12:01:02.330 endpoint.new {"mac":"b8:27:eb:…","ipv4":"…"}           │
│ 12:01:03.010 net.sniff.dns {"protocol":"dns",…}                      │
│ [Ver anteriores (120)]                                              │
│ [▲]                        [Ir al final]                       [▼]  │
└────────────────────────────────────────────────────────────────────┘
```

- Pausado: el buffer sigue creciendo y la barra muestra `+N nuevos`; al
  reanudar se renderiza el estado actual.
- El filtro no altera el buffer, solo la vista.

### 4.7 Claves de widgets (obligatorias para tests)

| Clave | Widget |
|---|---|
| `bettercap-panel` | raíz del módulo |
| `bettercap-view-session` | vista Sesión |
| `bettercap-view-hosts` | vista Hosts |
| `bettercap-view-events` | vista Eventos |
| `bettercap-view-plan` | vista Plan |
| `bettercap-engine-toggle` | Iniciar/Detener motor |
| `bettercap-discover` | Descubrir |
| `bettercap-lab-toggle` | Modo laboratorio |
| `bettercap-host-row-<mac>` | fila de host |
| `bettercap-host-detail-<mac>` | botón `i` |
| `bettercap-target-<mac>` | indicador de objetivo |
| `bettercap-hosts-page-down/up` | paginación |
| `bettercap-events-list` | ventana de eventos |
| `bettercap-events-pause` | Pausar/Reanudar |
| `bettercap-events-filter` | filtro |
| `bettercap-events-clear` | limpiar |
| `bettercap-event-<n>` | línea de evento |
| `bettercap-plan-next/back` | navegación del wizard |
| `bettercap-header-prev/next` | chevrones del header (vista o paso) |
| `bettercap-plan-step-<n>` | paso del wizard |
| `bettercap-technique-<id>` | tarjeta de técnica |
| `bettercap-start-hold` | `DdHoldButton` de inicio |
| `bettercap-consent` | checkbox de consentimiento |
| `bettercap-stop-plan` | Detener plan |
| `bettercap-stop-all` | Detener todo |
| `bettercap-global-stop` | Detener plan/motor desde cualquier feature |
| `bettercap-history-toggle` | Últimas ejecuciones |
| `feature-panel-page-up/down` | paginación del panel lateral (existente) |

---

## 5. Arquitectura

### 5.1 Capas

```
BettercapPanel (componente, sin lógica de I/O)
   │ BlocBuilder/BlocConsumer(buildWhen)
   ▼
BettercapCubit (estado de UI, timers, batching)
   │ constructor injection
   ▼
IBettercapEngineService / IBettercapPlanService / IBettercapHistoryService
   │
   ▼
IBettercapEngineRepository / IBettercapHistoryRepository
   │                         │
   ▼                         ▼
IBettercapApiClient      IBettercapStore (Hive)
IBettercapEventChannel   IBettercapEventExporter
IProcessRunner / ICapletStore / IPortAllocator / INetworkInterfacesSource
```

### 5.2 Diagrama de flujo

```mermaid
flowchart LR
  UI[BettercapPanel] --> CUBIT[BettercapCubit]
  CUBIT --> ES[IBettercapEngineService]
  CUBIT --> PS[IBettercapPlanService]
  CUBIT --> HS[IBettercapHistoryService]
  ES --> ER[IBettercapEngineRepository]
  PS --> ER
  PS --> PB[BettercapCommandBuilder]
  HS --> HR[IBettercapHistoryRepository]
  ER --> RR[IBettercapRunRecorder]
  RR --> HR
  ER --> API[IBettercapApiClient]
  ER --> EVT[IBettercapEventChannel]
  ER --> PROC[IProcessRunner]
  ER --> CAP[ICapletStore]
  ER --> PORT[IPortAllocator]
  ER --> IFACE[INetworkInterfacesSource]
  HR --> STORE[IBettercapStore]
  ER --> EXP[IBettercapEventExporter]
```

### 5.3 Árbol de archivos

```
lib/modules/bettercap/
  entities/
    bettercap_engine.dart
    bettercap_engine_phase.dart
    bettercap_engine_notice.dart
    bettercap_interface.dart
    bettercap_host.dart
    bettercap_event.dart
    bettercap_event_filter.dart
    bettercap_technique.dart
    bettercap_plan.dart
    bettercap_plan_draft.dart
    bettercap_execution.dart
    bettercap_run.dart
    bettercap_constants.dart
    bettercap_commands.dart          # builder puro + saneado
    bettercap_plan_validator.dart    # reglas puras
    bettercap_exception_texts.dart   # mensajes de UI
  repositories/
    bettercap_engine/
      i_bettercap_engine_repository.dart
      bettercap_engine_repository.dart
      i_bettercap_run_recorder.dart     # interfaz usada por el motor
      query/{start_engine_query,stop_engine_query,run_commands_query,read_hosts_query,read_modules_query}.dart
    bettercap_history/
      i_bettercap_history_repository.dart
      bettercap_history_repository.dart
      bettercap_run_recorder.dart       # impl de IBettercapRunRecorder
      query/{save_run_query,read_runs_query,delete_run_query}.dart
  services/
    bettercap_engine/
      i_bettercap_engine_service.dart
      bettercap_engine_service.dart
      input_output/{start_engine,stop_engine,refresh_hosts,discover_hosts,read_modules}/{..._input,..._output}.dart
    bettercap_plan/
      i_bettercap_plan_service.dart
      bettercap_plan_service.dart
      input_output/{validate_plan,start_plan,stop_plan}/{..._input,..._output}.dart
    bettercap_history/
      i_bettercap_history_service.dart
      bettercap_history_service.dart
      input_output/{list_runs,save_run}/{..._input,..._output}.dart
  components/bettercap_panel/
    bettercap_panel.dart
    bettercap_ticker.dart
    cubit/bettercap_cubit.dart
    cubit/bettercap_state.dart
    views/{session_view,hosts_view,host_detail_view,events_view,event_detail_view,plan_wizard_view,execution_view,history_view}.dart
    steps/{environment_step,targets_step,techniques_step,parameters_step,review_step}.dart
    widgets/{engine_status_banner,interface_selector,metric_strip,host_row,host_list,pagination_bar,event_line,event_toolbar,technique_card,plan_summary,module_chips,run_card,restore_banner}.dart
```

Integraciones nuevas:

```
lib/integrations/bettercap/
  i_bettercap_api_client.dart
  bettercap_api_client.dart
  i_bettercap_event_channel.dart
  bettercap_event_channel.dart
  i_bettercap_caplet_store.dart
  bettercap_caplet_store.dart
  i_port_allocator.dart
  bettercap_port_allocator.dart
  i_network_interfaces_source.dart
  bettercap_network_interfaces_source.dart
  i_bettercap_event_exporter.dart
  bettercap_event_exporter.dart
lib/integrations/app_shutdown/
  i_app_shutdown_coordinator.dart
  app_shutdown_coordinator.dart
lib/integrations/storage/
  i_bettercap_store.dart
  hive_bettercap_store.dart
```

### 5.4 Contratos de integración (firmas)

```dart
sealed class BettercapApiResult {}
final class BettercapApiOk extends BettercapApiResult {
  BettercapApiOk(this.body);
  final Object? body;
}
enum BettercapApiErrorKind { connection, timeout, unauthorized, badRequest, server, malformed }
final class BettercapApiError extends BettercapApiResult {
  BettercapApiError(this.kind, {this.status, this.message = ''});
  final BettercapApiErrorKind kind;
  final int? status;
  final String message;
}

abstract class IBettercapApiClient {
  Future<BettercapApiResult> get(String path);
  Future<BettercapApiResult> postCommand(String command);
  Future<void> close();
}

abstract class IBettercapApiClientFactory {
  IBettercapApiClient create({
    required int port,
    required String username,
    required String password,
  });
}

abstract class IBettercapEventChannel {
  Stream<String> connect(Uri uri, {Map<String, String> headers = const {}});
  Future<void> close();
}

abstract class ICapletStore {
  Future<BettercapCaplet> write(String content);
}

final class BettercapCaplet {
  const BettercapCaplet({required this.path, required this.delete});
  final String path;
  final Future<void> Function() delete;
}

abstract class IPortAllocator {
  Future<int> allocate();
}

abstract class INetworkInterfacesSource {
  Future<Result<List<BettercapInterface>>> list();
}

abstract class IAppShutdownCoordinator {
  void register(String id, Future<void> Function() callback);
  void unregister(String id);
  Future<void> run();
}

abstract class IBettercapEventExporter {
  Future<void> open(String runId);
  void add(String rawJson);
  Future<void> close();
}
```

Reglas de implementación:

- `dart:io` solo en `lib/integrations/**`; el módulo no importa `dart:io`.
- El cliente HTTP configura `connectionTimeout = 2 s`, timeout de GET 5 s,
  timeout de comando 10 s (20 s para `http.proxy on`/`https.proxy on`), límite
  de respuesta 64 KiB y `HttpClient.close(force: true)` al cerrar. Los timeouts
  son configurables por constructor para que los tests usen 50–100 ms.
- El canal WS usa `WebSocket.connect` con header `Authorization: Basic …` y
  entrega solo frames de texto; frames binarios se ignoran.
- El caplet se escribe con `flush: true`; el directorio se crea con
  `Directory.createTemp` y se fuerza `0700/0600` con `chmod` vía
  `IProcessRunner` (patrón root existente).
- El exportador abre con `FileMode.writeOnlyAppend`, `chmod 600`, y contabiliza
  bytes para el tope.

### 5.5 Contratos de servicio

Todos los servicios tienen `XxxInput` y `XxxOutput` sellado con `Success`/
`Failed(AppError)`.

```dart
final class StartBettercapEngineInput {
  const StartBettercapEngineInput({required this.interfaceName});
  final String interfaceName;
}
sealed class StartBettercapEngineOutput {}
final class StartBettercapEngineSuccess extends StartBettercapEngineOutput {
  StartBettercapEngineSuccess(this.engine);
  final BettercapEngine engine;
}
final class StartBettercapEngineFailed extends StartBettercapEngineOutput {
  StartBettercapEngineFailed(this.error);
  final AppError error;
}
```

Operaciones:

| Servicio | Operación | Entrada | Salida (Success) |
|---|---|---|---|
| Engine | `startEngine` | `StartBettercapEngineInput` | `BettercapEngine` |
| Engine | `stopEngine` | `StopBettercapEngineInput(reason)` | `BettercapStopReport` |
| Engine | `refreshHosts` | `RefreshBettercapHostsInput(force)` | `List<BettercapHost>` |
| Engine | `discoverHosts` | `DiscoverBettercapHostsInput(seconds)` | `BettercapDiscoveryReport` |
| Engine | `readModules` | `ReadBettercapModulesInput()` | `List<BettercapModuleState>` |
| Plan | `validatePlan` | `ValidateBettercapPlanInput(draft, hosts)` | `BettercapPlan` |
| Plan | `startPlan` | `StartBettercapPlanInput(plan)` | `BettercapExecution` |
| Plan | `stopPlan` | `StopBettercapPlanInput(plan, reason)` | `BettercapStopReport` |
| History | `listRuns` | `ListBettercapRunsInput(limit)` | `List<BettercapRun>` |
| History | `saveRun` | `SaveBettercapRunInput(run)` | `void` |

`BettercapEngine` (entidad de dominio, no expone handles de proceso):

```dart
final class BettercapEngine {
  final String sessionId;
  final String interfaceName;
  final String ipv4;
  final String prefix;
  final String mac;
  final String? gatewayIpv4;
  final String? gatewayMac;
  final String version;
  final DateTime startedAt;
  final Stream<BettercapEvent> events;
  final Stream<BettercapEngineNotice> notices;
  final bool passiveRecon;
}
```

`BettercapEngineNotice` es sellado: `eventsConnected`, `eventsDisconnected`,
`eventsGap`, `processExited(code)`, `degraded`, `planAutoStopped(reason)`.

### 5.6 Repositorio del motor

`IBettercapEngineRepository` (singleton) es el único punto que:

- conoce el `BettercapEngine` activo;
- ejecuta preflight, crea caplet/puerto, lanza y detiene el proceso;
- posee el cliente HTTP y el canal WS;
- mantiene `_startedModules` (técnicas realmente intentadas) para la limpieza;
- aplica el saneado final de comandos;
- registra la parada en `IAppShutdownCoordinator`;
- expone `Future<Result<T>>` a los servicios.

Métodos:

```dart
Future<Result<BettercapEngine>> start(String interfaceName);
Future<Result<BettercapStopReport>> stop(StopReason reason);
Future<Result<List<BettercapHost>>> readHosts();
Future<Result<List<BettercapModuleState>>> readModules();
Future<Result<void>> runCommand(String command);
Future<Result<void>> ensureDiscovery();          // recon+probe idempotentes
Future<Result<BettercapExecution>> startPlan(BettercapPlan plan);
Future<Result<BettercapStopReport>> stopPlan(StopReason reason);
Stream<BettercapEvent> get events;
BettercapEngine? get engine;
```

`startPlan` es el único camino de ejecución: hace `stopTechniques()`, setup
idempotente, comandos de las técnicas, rollback y arranque del reloj. Además
arranca el `Timer` de auto-parada; al vencer llama a `stopPlan(timeout)` aunque
la UI no esté escuchando. `stopPlan` apaga en orden inverso, restaura ARP y
registra la ejecución. El servicio de plan solo valida y delega; la UI nunca
construye comandos.

El repositorio guarda el plan activo, `startedAt` y los contadores de eventos.
Para ello reenvía los eventos del canal a un `StreamController.broadcast` propio
y cuenta por tag/categoría antes de entregarlos al cubit. Al terminar (plan,
motor, pérdida de proceso o cierre de app) construye un `BettercapRun` y lo
entrega una sola vez a `IBettercapRunRecorder`. Si el registro falla, la parada
de red NO se revierte: se loguea y se avisa.

```dart
abstract class IBettercapRunRecorder {
  Future<Result<void>> record(BettercapRun run);
}
```

### 5.7 Estado del cubit

```dart
enum BettercapView { session, hosts, events, plan }
enum BettercapEnginePhase { missing, orphan, stopped, starting, ready, running, stopping, failed, degraded }
enum BettercapPlanPhase { idle, configuring, starting, running, stopping, finished, failed }

final class BettercapState extends Equatable {
  final BettercapView view;
  final BettercapEnginePhase enginePhase;
  final BettercapPlanPhase planPhase;
  final BettercapEngine? engine;
  final AppError? error;
  final List<BettercapInterface> interfaces;
  final String? selectedInterface;
  final bool labMode;
  final List<BettercapHost> hosts;
  final int hostsRevision;
  final int hostsPage;
  final bool hostsLoading;
  final AppError? hostsError;
  final Set<String> targetMacs;
  final List<BettercapEvent> events;      // buffer completo (máx. 500)
  final int receivedEvents;               // total desde el arranque del motor
  final Map<String, int> tagCounts;       // máx. 32 tags, resto "otros"
  final int eventsRevision;
  final int visibleFrom;                  // ventana de 120
  final int droppedEvents;
  final int malformedEvents;
  final bool paused;
  final bool follow;
  final BettercapEventFilter filter;
  final BettercapPlanDraft draft;
  final int planStep;
  final BettercapExecution? execution;
  final List<BettercapRun> history;
  final bool exportEnabled;
  final String? restoreWarning;
  final int pendingEvents;                // pausado
  // copyWith con centinela para limpiar nullables
}
```

Reglas:

- `buildWhen` por vista y por subestado (fase, revisión de eventos, página,
  objetivos, paso).
- **Equatable sin listas grandes:** `props` NO compara `events` ni `hosts`
  elemento a elemento; incluye `eventsRevision`, `events.length`, `hostsRevision`,
  `hosts.length` y los contadores. Cada mutación de lista incrementa su
  revisión. Así el coste por emisión es O(1) y no O(500) comparaciones de
  strings en la Pi.
- El cubit NO es responsable de la auto-parada: solo muestra el tiempo y
  reacciona a `planAutoStopped`. El `Timer` de seguridad vive en el repositorio.
- El cubit NO se cierra al cambiar de feature; el shell lo cachea.
- `close()` cancela ticker, suscripciones y batching; no detiene el motor (lo
  hace el coordinador de apagado).
- Batching de eventos: 250 ms; si `paused`, acumula y actualiza
  `pendingEvents` una vez por segundo como máximo.

### 5.8 Inyección de dependencias

Registro en `lib/infrastructure/ioc_manager.dart`, en este orden:

1. Integraciones: `IAppShutdownCoordinator`, `INetworkInterfacesSource`,
   `IPortAllocator`, `ICapletStore`, `IBettercapApiClientFactory`,
   `IBettercapEventChannel`, `IBettercapEventExporter`, `IBettercapStore`.
2. Repositorios: `IBettercapHistoryRepository`, `IBettercapRunRecorder`,
   `IBettercapEngineRepository` (`registerLazySingleton`; el motor depende del
   recorder, así que se registra después).
3. Servicios: `IBettercapEngineService`, `IBettercapPlanService`,
   `IBettercapHistoryService` (`registerLazySingleton`).
4. Cubit: `registerFactory<BettercapCubit>`.

El motor DEBE registrar su parada en `IAppShutdownCoordinator` al arrancar y
desregistrarla al parar.

### 5.9 Integración con el shell

- `app_shell.dart` añade `BettercapCubit? _bettercapCubit`, `_disposeBettercapCubit()`,
  `_bettercapCubitFor()`, un caso en `_contentFor` y un header
  `_buildBettercapHeader` con `BlocBuilder`.
- `FeatureOption.bettercap` se añade al enum; se actualizan
  `feature_option_test.dart` (longitud 8, label) y los helpers de
  `app_shell_test.dart`.
- El contenido se pasa como `BettercapPanel(cubit: bettercapCubit, ownsCubit: false)`.
- El panel resuelve el cubit del IoC solo si `cubit == null`.
- El e2e `integration_test/app_test.dart` se ajusta si la paginación del panel
  cambia de composición; DEBE seguir verificando que “Ajustes” es alcanzable.

### 5.10 Secuencia de arranque

```mermaid
sequenceDiagram
  participant UI as BettercapPanel
  participant C as BettercapCubit
  participant S as EngineService
  participant R as EngineRepository
  participant P as IProcessRunner
  participant A as API REST
  participant W as WebSocket

  UI->>C: startEngine(iface)
  C->>S: startEngine(input)
  S->>R: start(iface)
  R->>R: preflight + puerto + caplet
  R->>P: run(bettercap, args)
  loop readiness (250 ms, máx 10 s)
    R->>A: GET /api/session/started-at
  end
  R->>A: GET /api/session/interface + gateway
  R->>W: connect /api/events
  R->>R: borrar caplet
  R-->>S: Success(BettercapEngine)
  S-->>C: StartBettercapEngineSuccess
  C-->>UI: fase ready
```

### 5.11 Secuencia de plan y parada

```mermaid
sequenceDiagram
  participant C as Cubit
  participant PS as PlanService
  participant HS as HistoryService
  participant R as Repository
  participant A as API

  C->>PS: startPlan(plan)
  PS->>R: startPlan(plan)
  R->>R: stopTechniques() + ensureDiscovery()
  R->>A: comandos de técnicas
  R-->>PS: Success(BettercapExecution)
  PS-->>C: StartBettercapPlanSuccess
  Note over C: ticker 1 s (display); auto-stop en el repositorio
  C->>PS: stopPlan(reason)
  PS->>R: stopPlan(reason)
  R->>A: off en orden inverso
  R->>R: construir BettercapRun (una vez)
  R-->>PS: BettercapStopReport
  PS-->>C: Success
  C->>HS: listRuns() para refrescar
```

---

## 6. Protocolo de integración con Bettercap

### 6.1 Arranque y caplet

Argumentos exactos:

```
bettercap -no-colors -no-history -iface <iface> -caplet /tmp/dd_bettercap_<pid>_<rand>/engine.caplet
```

Contenido exacto del caplet (una directiva por línea):

```
set api.rest.address 127.0.0.1
set api.rest.port <puerto-efimero>
set api.rest.username dd_<8 hex>
set api.rest.password <48 hex>
set api.rest.websocket true
set api.rest.alloworigin http://127.0.0.1
api.rest on
```

- `stdin` del proceso se mantiene abierto (nunca se escribe ni se cierra) para
  que Bettercap no termine tras cargar el caplet.
- stdout/stderr se drenan a un ring buffer de 50 líneas; el buffer se usa para
  errores y se descarta al parar.
- El caplet se borra en `finally` tras readiness o error.
- El puerto se reasigna si readiness detecta 401 o `address already in use`
  (máximo 2 intentos de arranque).

### 6.2 Endpoints usados

| Método | Ruta | Uso |
|---|---|---|
| `GET` | `/api/session/started-at` | Readiness y timestamp de sesión |
| `GET` | `/api/session/interface` | IP/MAC/CIDR de la interfaz |
| `GET` | `/api/session/gateway` | Gateway IP/MAC |
| `GET` | `/api/session/lan` | Lista completa de hosts `{hosts:[…]}` |
| `GET` | `/api/session/modules` | Estado tolerante de módulos (on-demand) |
| `POST` | `/api/session` | `{"cmd":"<comando>"}` (respuesta `{success,msg}` o 400) |
| `GET` (WS) | `/api/events` | Stream de eventos JSON |

Notas de contrato:

- Basic Auth solo aplica a `/api/session*`; el WS se conecta a loopback y se
  envía igualmente el header.
- `POST /api/session` devuelve 400 con el mensaje del módulo en texto plano;
  se mapea a `InvalidOperation` y se muestra un texto amigable.
- El WS envía primero los eventos buffereados y luego **limpia** el buffer del
  motor; tras una reconexión puede haber un hueco. Se marca `eventsGap`.
- No se usa `GET /api/session` completo (payload grande y módulos/caplets
  innecesarios para la Pi).

### 6.3 Modelo de evento

```json
{
  "tag": "endpoint.new",
  "time": "2026-10-30T12:01:02.330Z",
  "data": {
    "mac": "b8:27:eb:12:34:56",
    "ipv4": "192.168.1.23",
    "ipv6": "",
    "hostname": "impresora",
    "alias": "",
    "vendor": "Raspberry Pi Foundation",
    "first_seen": "2026-10-30T12:01:00Z",
    "last_seen": "2026-10-30T12:01:02Z",
    "meta": {}
  }
}
```

Parseo tolerante:

- `tag` y `time` obligatorios; si faltan o el JSON es inválido → evento
  malformado (contador, sin crash).
- `data` puede ser objeto, array, string, número o `null`; se conserva para la
  vista cruda.
- `endpoint.new`/`endpoint.lost`: `data` se interpreta como host; `hostname`,
  `alias`, `vendor` y `meta` pueden faltar o ser `null`.
- `time` se parsea como ISO-8601; si falla, se usa la hora local y se marca
  `timeFallback`.

### 6.4 Etiquetas de eventos y filtros

| Filtro | Prefijos |
|---|---|
| `Todos` | Todos |
| `Hosts` | `endpoint.` |
| `Tráfico` | `net.sniff.` |
| `Spoof` | `arp.spoof.`, `dns.spoof.`, `http.proxy.`, `https.proxy.` |
| `Sistema` | `sys.log`, `session.`, `mod.` |

Tags desconocidos: visibles en `Todos` y contabilizados en `otros`. No se
descartan.

### 6.5 Comandos exactos por técnica

Setup implícito (siempre, antes de las técnicas):

```
net.recon on
net.probe on
```

`arpSpoof`:

```
set arp.spoof.targets <ip1,ip2,...>
set arp.spoof.internal <false|true>
set arp.spoof.fullduplex <false|true>
set arp.spoof.forwarding true
set arp.spoof.skip_restore false
set arp.spoof.interval <500|1000|2000>
arp.spoof on
```

`netSniff`:

```
set net.sniff.verbose <false|true>
set net.sniff.local <false|true>
set net.sniff.filter <preset>
net.sniff on
```

Si `savePcap = true`, añadir antes de `net.sniff on`:

```
set net.sniff.output /var/log/dry_devil/bettercap/capture-<runId>.pcap
```

El `.pcap` lo crea Bettercap; al cerrar el plan la app aplica `chmod 600`
best-effort sobre la ruta y registra el resultado en el log. No se rota ni se
borra automáticamente (queda para el operador; documentado en deployment).

`dnsSpoof`:

```
set dns.spoof.domains <lab.test,drydevil.lab,...>
set dns.spoof.address <ip>
set dns.spoof.all <false|true>
set dns.spoof.ttl <64|1024>
dns.spoof on
```

`httpProxy`:

```
set http.proxy.port <8080|8082>
set http.proxy.redirect <false|true>
set http.proxy.sslstrip <false|true>
http.proxy on
```

`httpsProxy`:

```
set https.proxy.port <8083|8084>
set https.proxy.redirect <false|true>
set https.proxy.sslstrip <false|true>
https.proxy on
```

Saneado final (defensa en profundidad): cada comando DEBE cumplir
`^[a-z][a-z0-9.]*(?: [ -~]{0,200})?$`, sin `;`, `\n` ni `\r`; en caso contrario
se rechaza antes de enviarlo.

### 6.6 Orden de arranque y parada

Arranque: `recon`, `probe`, `arpSpoof`, `netSniff`, `dnsSpoof`, `httpProxy`,
`httpsProxy`. `net.recon on` / `net.probe on` son idempotentes: si ya están
activos se omiten y un error “already running” se considera éxito; el resto de
módulos DEBE arrancar limpio o abortar el plan.

Parada (solo módulos intentados, en orden inverso):

```
https.proxy off
http.proxy off
dns.spoof off
net.sniff off
arp.spoof off
net.probe off
net.recon off
```

`arp.spoof off` DEBE ejecutarse antes de apagar `net.probe`/`net.recon` para
restaurar ARP. Los errores de “no está corriendo” se ignoran; el resto se
acumula en `BettercapStopReport.failures` y se muestra. Si la API no responde o
fallan varios `off`, el repositorio envía SIGINT al motor (restauración nativa de
Bettercap) y reporta el incidente.

### 6.7 Compatibilidad y versiones

- Versión mínima 2.30.0 (probado 2.32.x).
- `api.rest.websocket` existe en 2.x; si el WS falla, el módulo degrada a
  polling de `/api/events?n=100` cada 2 s (fallback de emergencia) y lo indica
  en la UI. Implementar el fallback como camino explícito y testeado. El polling
  DEBE deduplicar por `(tag, time, rawJson)` con una ventana de 200 claves para
  no repetir eventos ya mostrados.
- Parseo de `modules` tolerante: `name`, `running`; ignora el resto.

---

## 7. Modelo de datos y persistencia

### 7.1 Entidades principales

```dart
final class BettercapHost {
  final String mac;
  final String ipv4;
  final String? ipv6;
  final String hostname;
  final String alias;
  final String vendor;
  final DateTime? firstSeen;
  final DateTime? lastSeen;
  final Map<String, String> meta;
}

final class BettercapEvent {
  final int seq;            // monotonía local para keys
  final String tag;
  final DateTime time;
  final String rawJson;     // hasta 4096 chars
  final bool truncated;
  final bool malformed;
}

final class BettercapPlanDraft {
  final String interfaceName;
  final int durationMinutes;      // 1..30
  final Set<BettercapTechnique> techniques;
  final BettercapArpParams arp;
  final BettercapSniffParams sniff;
  final BettercapDnsParams dns;
  final BettercapProxyParams http;
  final BettercapProxyParams https;
  final bool exportEvents;
  final bool consent;
}

final class BettercapPlan {
  final String id;
  final String interfaceName;
  final List<BettercapHost> targets;   // snapshot, 1..16
  final Set<BettercapTechnique> techniques;
  final BettercapArpParams arp;
  final BettercapSniffParams sniff;
  final BettercapDnsParams dns;
  final BettercapProxyParams http;
  final BettercapProxyParams https;
  final int durationMinutes;
  final bool exportEvents;
  final DateTime createdAt;
}

final class BettercapRun {
  final String id;
  final DateTime startedAt;
  final DateTime endedAt;
  final String interfaceName;
  final List<BettercapRunTarget> targets;
  final Set<BettercapTechnique> techniques;
  final int durationSeconds;
  final BettercapStopReason reason;
  final BettercapRunResult result;
  final Map<String, int> eventCounts;
  final String? exportPath;
  final String? errorCode;
}
```

Enums: `BettercapStopReason { manual, timeout, engineLost, appExit, failed }` y
`BettercapRunResult { stopped, failed }`.

Tipos de apoyo:

```dart
final class BettercapInterface {
  final String name;
  final String ipv4;
  final int prefixLength;
  final String mac;
  final bool isWireless;
  final bool isMonitor;
  final bool isDefault;
}

final class BettercapModuleState {
  final String name;
  final bool running;
}

final class BettercapExecution {
  final BettercapPlan plan;
  final DateTime startedAt;
  final List<BettercapModuleState> modules;
}

final class BettercapStopReport {
  final BettercapStopReason reason;
  final bool restored;
  final List<String> failures;   // módulos que fallaron al apagarse
  final String? runId;
}

final class BettercapDiscoveryReport {
  final int found;
  final bool cancelled;
}

final class BettercapRunTarget {
  final String mac;
  final String ipv4;
  final String hostname;
}
```

### 7.2 Cajas Hive

| Caja | Documento | Acceso |
|---|---|---|
| `bettercap_runs` | `run_<id>` → JSON de `BettercapRun` + `schema_version: 1` | `IBettercapStore` (solo integración) |
| `bettercap_settings` | `config` → último plan (sin `labMode`) + `schema_version: 1` | `IBettercapStore` |

```mermaid
erDiagram
  BETTERCAP_RUNS {
    string key PK "run_<id>"
    int schema_version
    string payload_json
  }
  BETTERCAP_SETTINGS {
    string key PK "config"
    int schema_version
    string payload_json
  }
  BETTERCAP_RUNS ||--o{ BETTERCAP_RUN : "serializa"
  BETTERCAP_SETTINGS ||--|| LAST_PLAN : "serializa"
```

Reglas:

- Abrir/cerrar la caja en la integración, nunca en la UI.
- Corrupción o versión desconocida → defaults + log; nunca crash.
- Purgar a 50 ejecuciones al guardar; borrar por `startedAt` ascendente.
- `bettercap_settings` NUNCA contiene `labMode`, `consent`, objetivos ni
  credenciales.

### 7.3 Exportación JSONL

`/var/log/dry_devil/bettercap/<runId>.jsonl`, una línea por evento con el JSON
crudo recibido. `runId` = `yyyyMMdd-HHmmss-<4hex>`. Tope 5 MiB; flush 1 s/50
eventos. Si falla, `ExportFailure` se registra y la UI muestra el aviso, sin
abortar el plan.

---

## 8. Errores normalizados

| ID | Origen | `AppError` | Texto UI |
|---|---|---|---|
| ERR-01 | `which`/`-version` falla | `NotFound('bettercap_unavailable')` | `Bettercap no está instalado` |
| ERR-02 | versión < 2.30 | `InvalidOperation('bettercap_version_unsupported')` | `Se requiere Bettercap 2.30 o superior` |
| ERR-03 | `id -u` != 0 | `InvalidOperation('root_required')` | `La app debe ejecutarse como root` |
| ERR-04 | sin interfaces | `NotFound('interfaces_unavailable')` | `No hay interfaces de red con IPv4` |
| ERR-05 | `pgrep` encuentra proceso | `InvalidOperation('bettercap_orphan')` | `Hay un proceso bettercap en ejecución` |
| ERR-06 | puerto no disponible | `CouldNotExecute('bettercap_api_port')` | `No se pudo reservar un puerto local` |
| ERR-07 | proceso muere al arrancar | `CouldNotExecute('bettercap_start')` | `Bettercap no pudo iniciarse` |
| ERR-08 | readiness timeout | `CouldNotExecute('bettercap_api_timeout')` | `Bettercap no respondió a tiempo` |
| ERR-09 | 401 | `CouldNotExecute('bettercap_api_auth')` | `Error de autenticación con el motor` |
| ERR-10 | 400 de comando | `InvalidOperation('bettercap_module_rejected')` | `El motor rechazó la configuración` |
| ERR-11 | timeout de comando | `CouldNotExecute('bettercap_command_timeout')` | `El comando tardó demasiado` |
| ERR-12 | socket HTTP | `CouldNotExecute('bettercap_api_connection')` | `Sin conexión con el motor` |
| ERR-13 | JSON inválido de API | `UnexpectedError(details)` | `Respuesta inesperada del motor` |
| ERR-14 | WS caído | `CouldNotExecute('bettercap_events_disconnected')` | `Eventos desconectados` |
| ERR-15 | plan inválido | `InvalidOperation(<código de §RF-13>)` | Mensaje de §RF-13 |
| ERR-16 | puerto de proxy ocupado | `CouldNotExecute('proxy_port_busy')` | `Puerto <n> ocupado; elige otro` |
| ERR-17 | Hive falla | `GenericError()` | `No se pudo guardar el historial` |
| ERR-18 | export falla | `GenericError()` | `No se pudo exportar eventos` |
| ERR-19 | motor perdido | `CouldNotExecute('bettercap_engine_lost')` | `El motor se detuvo inesperadamente` |
| ERR-20 | restauración ARP | `CouldNotExecute('bettercap_restore_failed')` | `No se pudo confirmar la restauración ARP` |
| ERR-21 | objetivo máx. | `InvalidOperation('targets_max')` | `Máximo 16 objetivos` |
| ERR-22 | objetivo obsoleto | `InvalidOperation('target_stale')` | `Un objetivo ya no está visible` |
| ERR-23 | directorio de captura | `CouldNotExecute('bettercap_capture_dir')` | `No se pudo preparar el directorio de captura` |

Reglas: los detalles crudos van a `details` y al log; la UI usa
`bettercap_exception_texts.dart`. Nunca se muestran rutas, credenciales ni
stderr completo.

---

## 9. Rendimiento y memoria

| Área | Técnica |
|---|---|
| Eventos | Ring buffer 500; ventana 120; truncado 2048/4096; contador de descartes |
| UI | Batching 250 ms; `buildWhen` por vista/subestado; sin reconstruir el árbol completo |
| Hosts | Actualización incremental por eventos; refresh manual; tope 512 |
| Historial | Solo al terminar; 50 documentos; sin payloads |
| Red | Readiness 250 ms; sin polling de hosts; comandos bajo demanda; fallback WS 2 s |
| Procesos | stdout/stderr drenados; tail 50; sin `run` bufferizado de larga duración |
| Timers | Un ticker de 1 s; cancelado en `close()`; sin listeners huérfanos |
| Imágenes | Sin assets nuevos pesados |

Presupuesto objetivo (Pi Zero 2 W): UI < 40 MB adicionales; CPU en reposo con
motor detenido ≈ 0; con motor listo y sin plan, sin timers de red.

---

## 10. Criterios de aceptación

> Convención: cada AC indica el archivo de test que lo demuestra. Los tests
> widget usan `Size(480, 320)` y `tester.takeException()` para overflow.

### Navegación y shell

**AC-01 — Entrada visible y funcional**
- Given la app arranca con el IoC registrado.
- When abro el panel lateral, navego a la página que contiene “Bettercap” y lo pulso.
- Then veo la vista `Sesión` (no `Próximamente`), el motor sigue `detenido` y no
  se lanzó ningún proceso.
- Tests: `test/modules/shell/bettercap_app_shell_test.dart`,
  `test/modules/shell/entities/feature_option_test.dart`.

**AC-02 — Navegación conserva estado**
- Given motor listo, hosts cargados y 2 objetivos.
- When voy a Inicio y vuelvo a Bettercap.
- Then siguen el motor, hosts y objetivos; no se reinicia el proceso.
- Test: `bettercap_app_shell_test.dart` con fakes.

### Motor

**AC-03 — Sin binario**
- Given `which bettercap` falla.
- When pulso `Iniciar motor`.
- Then veo `Bettercap no está instalado` y `Instalar bettercap`; no hay crash ni
  proceso lanzado.
- Test: `bettercap_engine_service_test.dart`, `bettercap_cubit_test.dart`.

**AC-04 — Arranque seguro**
- Given binario/versión/root/interfaz válidos.
- When inicio el motor.
- Then el caplet se escribe `0600`, la API escucha en `127.0.0.1:<efímero>`, el
  caplet se borra al quedar listo y en logs no aparece la contraseña.
- Tests: `bettercap_engine_repository_test.dart`,
  `bettercap_caplet_store_test.dart`, `logging_process_runner_test.dart`.

**AC-05 — Timeout de readiness**
- Given el proceso arranca pero la API nunca responde.
- When pasan 10 s.
- Then `ERR-08`, el proceso se interrumpe, el caplet se borra y el estado es
  `error`.
- Test: `bettercap_engine_repository_test.dart` con clock/ticker fake.

**AC-06 — Huérfano**
- Given `pgrep` devuelve un PID.
- When intento iniciar.
- Then veo el estado `huérfano` y la acción `Detener proceso huérfano`; al
  pulsarla se envía `pkill -INT -x bettercap` una sola vez.
- Test: `bettercap_engine_repository_test.dart`.

**AC-07 — Parada ordenada**
- Given un plan con ARP + sniff + DNS.
- When `Detener plan`.
- Then los comandos `off` se envían en orden inverso exacto y `arp.spoof off`
  ocurre antes de `net.probe off`.
- Test: `bettercap_commands_test.dart` (golden) y
  `bettercap_engine_repository_test.dart` (orden de llamadas).

### Hosts y objetivos

**AC-08 — Listado y paginación**
- Given 7 hosts.
- When abro `Hosts`.
- Then veo 3 filas, `Página 1/3`, orden por IPv4 y las flechas habilitadas.
- Test: `hosts_view_test.dart`, `bettercap_cubit_test.dart`.

**AC-09 — Actualización incremental**
- Given la lista cargada.
- When llega `endpoint.new` y luego `endpoint.lost`.
- Then el host aparece y desaparece sin refresco completo; los contadores
  cambian y el objetivo perdido se quita con aviso.
- Test: `bettercap_cubit_test.dart`, `hosts_view_test.dart`.

**AC-10 — Límite y snapshot de objetivos**
- Given 16 objetivos.
- When intento añadir el 17.
- Then `Máximo 16 objetivos` y la selección no cambia.
- And un host IPv6-only no se puede marcar como objetivo.
- And al iniciar el plan, quitar un host de la lista no altera los objetivos del
  plan en curso.
- Test: `bettercap_plan_service_test.dart`, `bettercap_cubit_test.dart`.

**AC-11 — Detalle de host**
- Given un host con `meta`.
- When pulso `i`.
- Then veo todos los campos y hasta 8 metas; `Volver` restaura la lista y la
  página anterior.
- Test: `host_detail_view_test.dart`.

### Eventos

**AC-12 — Crudo y no por defecto**
- Given la app abre Bettercap.
- When no toco nada.
- Then la vista es `Sesión`; `Eventos (crudo)` solo aparece al seleccionarla.
- Test: `bettercap_panel_test.dart`.

**AC-13 — Buffer y descartes**
- Given 600 eventos.
- When se ingestan.
- Then el buffer conserva 500, `descartados` = 100 y la ventana muestra 120.
- Test: `bettercap_cubit_test.dart`.

**AC-14 — Pausa, filtro y seguimiento**
- Given eventos entrantes.
- When pulso `Pausar` y llegan 5 eventos.
- Then la vista no cambia, aparece `+5 nuevos` y el buffer sí crece; al reanudar
  se ven los 5. El filtro `Tráfico` solo muestra `net.sniff.*`.
- Test: `events_view_test.dart`, `bettercap_cubit_test.dart`.

**AC-15 — Evento malformado**
- Given llega un frame que no es JSON.
- When se procesa.
- Then `malformados` incrementa, la app sigue viva y no se emite error de UI.
- Test: `bettercap_event_test.dart`, `bettercap_cubit_test.dart`.

### Plan y ejecución

**AC-16 — Validaciones**
- Given un plan sin objetivos / sin técnicas / sin consentimiento / con dominio
  inválido / con puertos iguales / con duración 0 o 31.
- When intento avanzar o iniciar.
- Then cada caso bloquea con el mensaje de §RF-13 y no se envía ningún comando.
- Test: `bettercap_plan_validator_test.dart`, `bettercap_plan_service_test.dart`.

**AC-17 — Comandos golden**
- Given un plan con ARP + sniff + DNS y parámetros por defecto.
- When se construye.
- Then la lista de comandos coincide exactamente con el anexo A (incluido el
  orden y el setup de recon/probe).
- Test: `bettercap_commands_test.dart`.

**AC-18 — Confirmación sostenida**
- Given el paso `Revisión` con consentimiento marcado.
- When mantengo `Mantener para iniciar` menos de 1,5 s.
- Then no se inicia nada y el botón vuelve a su estado.
- And al mantener 1,5 s se inicia exactamente una vez.
- Test: `test/core/widgets/dd_hold_button_test.dart`, `review_step_test.dart`.

**AC-19 — Sin laboratorio no hay ataque**
- Given Modo laboratorio OFF y 3 objetivos.
- When intento iniciar un plan.
- Then se bloquea con `Activa el modo laboratorio`; el descubrimiento pasivo
  sigue disponible.
- Test: `bettercap_cubit_test.dart`, `session_view_test.dart`.

**AC-20 — Rollback**
- Given el comando de `dns.spoof on` falla.
- When inicio el plan.
- Then se apagan `net.sniff`, `arp.spoof`, `net.probe`, `net.recon` y se
  restaura ARP; el estado es `failed` con `ERR-10`.
- Test: `bettercap_engine_repository_test.dart`
  (`bettercap_plan_service_test.dart` verifica que el servicio delega).

**AC-21 — Auto-parada**
- Given un plan de 1 min en ejecución.
- When el timer del repositorio vence (aunque la vista no esté montada).
- Then se ejecuta `stopPlan(timeout)`, los módulos se apagan, se guarda el
  historial con `timeout` y se muestra el banner de auto-parada.
- Test: `bettercap_engine_repository_test.dart` (timer fake) y
  `bettercap_cubit_test.dart` (notice).

**AC-22 — Emergencia**
- Given un plan en ejecución y la vista de eventos pausada.
- When pulso `Detener todo` en el header.
- Then en un solo toque se apagan módulos, se detiene el motor y se restaura ARP.
- And el mismo botón (`bettercap-global-stop`) funciona estando en Inicio u otra
  feature, sin navegar de vuelta a Bettercap.
- Test: `bettercap_app_shell_test.dart`, `execution_view_test.dart`.

**AC-23 — Fallo de restauración**
- Given `arp.spoof off` falla.
- When detengo el plan.
- Then veo `No se pudo confirmar la restauración ARP` y `Reintentar restauración`;
  el reintento reenvía solo el comando de ARP.
- Test: `bettercap_cubit_test.dart`.

**AC-24 — WebSocket caído**
- Given el motor listo y el WS se cierra.
- When fallan 3 reintentos.
- Then estado `degraded`, banner `Eventos desconectados`, el plan sigue y
  `Detener plan` funciona por HTTP.
- Test: `bettercap_engine_repository_test.dart`, `bettercap_cubit_test.dart`.

**AC-25 — Motor perdido**
- Given un plan en ejecución.
- When el proceso sale con código != 0.
- Then se guarda `failed/engineLost`, se cancelan timers y se muestra
  `El motor se detuvo inesperadamente`.
- Test: `bettercap_cubit_test.dart`, `bettercap_engine_repository_test.dart`
  (recorder recibe exactamente una ejecución).

### Persistencia

**AC-26 — Historial**
- Given 55 ejecuciones guardadas.
- When guardo la 56.ª.
- Then quedan 50, la más antigua se elimina y la UI muestra las 5 últimas.
- And una misma ejecución detenida por `stopPlan` y luego `stopEngine` se
  persiste una sola vez.
- Test: `bettercap_history_repository_test.dart`, `bettercap_run_recorder_test.dart`.

**AC-26b — Validación de gateway**
- Given una interfaz sin gateway y la técnica ARP seleccionada.
- When intento avanzar/iniciar.
- Then se bloquea con `La interfaz no tiene gateway; ARP no está disponible`.
- Test: `bettercap_plan_validator_test.dart`.

**AC-27 — Privacidad de Hive**
- Given una ejecución con objetivos y técnicas.
- When la serializo.
- Then el JSON no contiene `password`, `username`, `consent`, `Authorization` ni
  eventos.
- Test: `bettercap_run_test.dart`, `hive_bettercap_store_test.dart`.

**AC-28 — Exportación**
- Given export ON.
- When se reciben eventos y se detiene el plan.
- Then existe un `.jsonl` `0600` con una línea por evento y el tope de 5 MiB se
  respeta; si falla, el plan no se aborta.
- Test: `bettercap_event_exporter_test.dart`, `bettercap_cubit_test.dart`.

### UX y calidad

**AC-29 — Sin overflow**
- Given cada vista y cada estado (vacío, cargando, error, listo, ejecutando).
- When se renderiza a 480x320.
- Then `tester.takeException()` es null.
- Tests: un widget test por vista y estado.

**AC-30 — Táctil y design system**
- Given el módulo completo.
- When reviso el árbol de widgets.
- Then no hay `ListView`, `ScrollView`, `TextField` ni `DdTextField`; todo scroll
  usa `DdScrollArea` (o el scroll interno de la consola) y los objetivos táctiles
  cumplen §RF-21.
- Test: `bettercap_panel_test.dart` + revisión estática (`flutter analyze`).

**AC-31 — Memoria**
- Given 500 eventos de 4 KiB y 512 hosts.
- When se renderiza la vista de eventos.
- Then solo se construyen 120 líneas y el buffer no supera los topes definidos.
- Test: `bettercap_cubit_test.dart`, `events_view_test.dart`.

**AC-32 — Software requerido**
- Given `bettercap` ausente.
- When abro Home → Software requerido.
- Then aparece con su estado y `Instalar bettercap`; el comando de instalación es
  el del mecanismo existente.
- Test: `test/modules/software/software_test.dart` (actualizado).

**AC-33 — Documentación**
- Given el repo.
- When reviso README y `docs/features/bettercap/`.
- Then existen el disclaimer de §2.1, `flow.md`, `data-model.md` y el ADR, y
  `docs/deployment.md` cubre instalación, puertos, CA y recuperación de ARP.
- Verificación: revisión manual de los archivos y enlaces del repositorio.

**AC-34 — Gate**
- Given todo implementado.
- When corro `./scripts/check_full.sh`.
- Then `flutter analyze` tiene 0 issues, la suite pasa y la cobertura global es
  100 % (incluidos los archivos nuevos).

**AC-35 — e2e de arranque**
- Given la app real.
- When navego a Bettercap.
- Then veo la vista Sesión y NO se inicia ningún proceso (el e2e no toca la red).
- Test: `integration_test/bettercap_test.dart`.

---

## 11. Riesgos y mitigaciones

| Riesgo | Impacto | Mitigación |
|---|---|---|
| Cambios de contrato en Bettercap | Parseo roto | Parseo tolerante + fixtures + degradación a crudo |
| ARP no restaurado | Equipos sin red | `skip_restore=false`, orden de parada, reintento, aviso y guía manual |
| Proceso huérfano | Red alterada | `pgrep`/botón + `ExecStop`/`ExecStopPost` + SIGINT |
| Event flood en Pi Zero | UI lenta | Buffer 500, ventana 120, batching 4 Hz, contadores acotados |
| Puerto de proxy ocupado | Plan falla | Validación previa y alternativas 8082/8084 |
| WebSocket inestable | Pérdida de eventos | 3 reintentos + estado `degraded` + comando por HTTP |
| Fuga de secretos | API comprometida | Loopback, 0600, borrado, redacción, test de logs |
| Uso no autorizado | Legal | Modo laboratorio, consentimiento, hold, disclaimer, docs |
| Paquete `bettercap` no disponible | Instalación incompleta | Regla de decisión Depends→Recommends + instalación desde la app |
| Interfaz WiFi inestable para ARP | Resultados pobres | Aviso en UI y recomendación de Ethernet |
| Cobertura 100 % difícil en `dart:io` | Gate rojo | Tests loopback dedicados, sin exclusiones |

---

## Anexo A — Golden de comandos

Plan de ejemplo: interfaz `eth0`, objetivos `192.168.1.23`, `192.168.1.31`,
`192.168.1.44`, técnicas `arpSpoof`, `netSniff`, `dnsSpoof`, duración 5 min,
dominios `lab.test`, `drydevil.lab`, address = IP de interfaz
(`192.168.1.10`), filtro `not arp`, `verbose=false`, `local=false`,
`fullDuplex=false`, `internal=false`, `interval=1000`, `all=true`, `ttl=1024`.

Inicio (exacto, en orden):

```
net.recon on
net.probe on
set arp.spoof.targets 192.168.1.23,192.168.1.31,192.168.1.44
set arp.spoof.internal false
set arp.spoof.fullduplex false
set arp.spoof.forwarding true
set arp.spoof.skip_restore false
set arp.spoof.interval 1000
arp.spoof on
set net.sniff.verbose false
set net.sniff.local false
set net.sniff.filter not arp
net.sniff on
set dns.spoof.domains lab.test,drydevil.lab
set dns.spoof.address 192.168.1.10
set dns.spoof.all true
set dns.spoof.ttl 1024
dns.spoof on
```

Parada (exacto, en orden, solo módulos intentados):

```
dns.spoof off
net.sniff off
arp.spoof off
net.probe off
net.recon off
```

Con proxies añadidos, sus `set` y `on` se insertan **después** de `dns.spoof on`
(en orden `http.proxy`, `https.proxy`), y la parada antepone `https.proxy off` y
`http.proxy off` al bloque anterior, manteniendo el orden inverso.

## Anexo B — Etiquetas de evento observadas

| Familia | Ejemplos | Uso en la UI |
|---|---|---|
| Hosts | `endpoint.new`, `endpoint.lost` | Lista y objetivos |
| Sniff | `net.sniff.dns`, `net.sniff.http.request`, `net.sniff.http.response`, `net.sniff.https` | Filtro Tráfico / crudo |
| Spoof | `arp.spoof.*`, `dns.spoof.*`, `http.proxy.*`, `https.proxy.*` | Filtro Spoof / crudo |
| Sistema | `sys.log`, `session.*`, `mod.*` | Filtro Sistema / diagnóstico |
| Desconocidos | Cualquier otro | Solo `Todos`; contador `otros` |

## Anexo C — Textos exactos de UI

| Clave | Texto |
|---|---|
| Título | `Bettercap` |
| Vistas | `Sesión`, `Hosts`, `Plan`, `Eventos` |
| Título crudo | `Eventos (crudo)` |
| Botón motor | `Iniciar motor` / `Detener motor` |
| Descubrir | `Descubrir` |
| Descubriendo | `Descubriendo… 15 s` |
| Objetivos | `N/M objetivos` |
| Sin hosts | `Sin hosts todavía` |
| Página | `Página X/Y` |
| Wizard | `Entorno`, `Objetivos`, `Técnicas`, `Parámetros`, `Revisión` |
| Hold | `Mantener para iniciar` |
| Consentimiento | `Confirmo que tengo autorización expresa para auditar los objetivos seleccionados y que esta red es un entorno de pruebas controlado.` |
| Parada | `Detener plan` / `Detener todo` |
| Restauración | `No se pudo confirmar la restauración ARP` |
| Eventos | `Pausar`, `Reanudar`, `Auto-seguir`, `Limpiar`, `Ir al final`, `Ver anteriores` |
| Filtros | `Todos`, `Hosts`, `Tráfico`, `Spoof`, `Sistema` |
| Motor | `sin instalar`, `huérfano`, `detenido`, `iniciando`, `listo`, `ejecutando`, `deteniendo`, `error`, `degradado` |

## Anexo D — Glosario

- **Evento crudo**: objeto JSON tal como lo entrega `/api/events`, sin agregar.
- **Plan**: configuración validada e inmutable de una ejecución.
- **Ejecución**: instancia de un plan en curso con su reloj y módulos.
- **Motor**: proceso `bettercap` gestionado por la app.
- **Modo laboratorio**: habilitación explícita de técnicas activas.
- **Hold**: confirmación por pulsación sostenida de 1,5 s.
- **Snapshot**: copia inmutable de los objetivos al iniciar el plan.
- **Huérfano**: proceso `bettercap` no gestionado por la sesión actual.
- **Degradado**: motor vivo pero sin stream de eventos.
