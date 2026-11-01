# ADR 0005 — Integración de Bettercap por REST/WS en loopback

- **Estado**: aceptada.
- **Fecha**: 2026-10-30.
- **Contexto**: módulo Bettercap del MVP LAN (descubrimiento, ARP spoof,
  sniffing, DNS spoof y proxies HTTP/HTTPS).
- **Relacionados**: [`flow.md`](../features/bettercap/flow.md),
  [`data-model.md`](../features/bettercap/data-model.md),
  [ADR 0003](0003-privilege-model-root.md) (root) y
  [ADR 0004](0004-persistence-hive.md) (Hive).

## Contexto

Dry Devil necesita controlar Bettercap desde una UI táctil de 480x320, sin
teclado y con memoria muy limitada (Pi Zero 2 W, 512 MB). Bettercap es un
binario externo escrito en Go que expone dos interfaces:

1. una consola interactiva (stdin/stdout con ANSI y prompts);
2. una **API REST + WebSocket** que la propia UI oficial de Bettercap usa.

El módulo debe poder arrancar, parar, descubrir hosts, lanzar un plan, recibir
eventos y restaurar ARP sin depender de que la vista siga montada. También debe
evitar secretos persistentes y no ampliar la superficie de ataque de la Pi.

## Decisión

Se integra Bettercap como **proceso hijo** y se habla con él exclusivamente por
**REST + WebSocket en loopback**, usando un **caplet temporal** para la
configuración inicial. No se usa SDK, no se añaden dependencias Dart nuevas y
`dart:io` queda confinado a `lib/integrations/**`.

Detalles normativos:

- **Proceso**: `bettercap -no-colors -no-history -iface <iface> -caplet <ruta>`.
  `stdin` se mantiene abierto y stdout/stderr se drenan a un ring buffer de 50
  líneas para evitar el bloqueo del pipe. No se parsea la consola interactiva.
- **Caplet**: se escribe en un directorio temporal `0700` con archivo `0600`.
  Contiene `api.rest.address 127.0.0.1`, un puerto efímero y credenciales
  aleatorias (`Random.secure()`). Se borra en `finally` al quedar listo o al
  fallar, y no se loguea su contenido.
- **Loopback**: la API nunca se expone en `0.0.0.0`. El cliente HTTP y el
  WebSocket usan `127.0.0.1` y Basic Auth efímero.
- **Readiness**: `GET /api/session/started-at` cada 250 ms con timeout de 10 s.
  Si no responde, se interrumpe el proceso, se cierra el cliente y se borra el
  caplet.
- **Eventos**: WebSocket `/api/events?n=100`, con reintentos 1/2/4 s y fallback
  explícito a polling cada 2 s (deduplicado por `(tag, time, rawJson)` con
  ventana de 200). Un WS caído no detiene el plan: los comandos de parada siguen
  por HTTP.
- **Ejecución**: `BettercapPlanRunner` es el único camino que construye y envía
  comandos. Aplica `set targets` (variable de caplet), setup idempotente
  (`net.recon`, `net.probe`), rollback en orden inverso y
  `arp.spoof.skip_restore false`. `arp.spoof` y `arp.ban` son excluyentes.
- **Auto-parada**: un `Timer` del repositorio/runner, no de la UI, ejecuta
  `stopPlan(timeout)` aunque la vista no esté montada.
- **Parada**: `interrupt()` (SIGINT) para que Bettercap restaure ARP. La app no
  usa `kill -9` directamente. Al cerrar, `IAppShutdownCoordinator` ejecuta la
  parada y systemd refuerza con `ExecStop`/`ExecStopPost` (`pkill -INT`).
- **Persistencia**: el historial va a Hive (`bettercap_runs`) y el último plan
  saneado a `bettercap_settings`. La ejecución se registra una sola vez desde el
  repositorio, no desde el cubit.

## Alternativas descartadas

| Alternativa | Por qué se descarta |
|---|---|
| **Shell interactivo** (escribir en stdin y parsear stdout) | Salida ANSI/prompt frágil, sin estructura, difícil de testear y propensa a bloqueos de pipe. Viola la regla de no usar texto libre. |
| **Caplets propios o scripts `*-script.js`** | Superficie de ejecución arbitraria y difícil de auditar. El MVP solo permite comandos enumerados. |
| **API externa / servicio remoto** | Expone la herramienta fuera de la Pi, añade red y autenticación persistente, y no aporta al caso kiosk local. |
| **SDK de Bettercap o dependencia Dart nueva** | Innecesario: REST/WS y `dart:io` cubren el caso. Evita peso y mantenimiento en la Pi. |
| **Demonio helper con capabilities** | Complejidad extra; la app ya corre como root por ADR 0003 y `IProcessRunner` aísla el cambio futuro. |

## Consecuencias

**Positivas**

- Salida estructurada y testeable; sin parsear ANSI.
- Credenciales efímeras, API inaccesible desde la LAN y caplet borrado.
- El plan y el historial sobreviven a la navegación entre features y a que la
  vista no esté montada.
- Sin dependencias nuevas; el binario se instala aparte (`Recommends` en el
  `.deb`, instalación desde **Software requerido**).
- Camino de degradación explícito si el WebSocket falla.

**Negativas / riesgos**

- Dependemos del contrato de la API de Bettercap. Mitigación: parseo tolerante,
  fixtures versionados y degradación a eventos en crudo.
- El proceso hijo y los sockets requieren tests de integración dedicados
  (loopback) para mantener la cobertura.
- Si el proceso muere de forma abrupta, la restauración ARP puede no completarse;
  se avisa al operador y se documenta la recuperación manual.
- El caplet contiene credenciales mientras existe: por eso vive en `0700/0600`
  y se borra en cuanto el motor queda listo.

## Alcance excluido

Quedan fuera de esta decisión y de la entrega: WiFi (`wifi.recon`,
`wifi.deauth`, rogue AP), BLE/HID/CAN, caplets o scripts propios, inyección JS,
comandos de texto libre, ejecución programada/desatendida y exponer la API fuera
de loopback. Ver §1.2 de [`SPEC_BETTERCAP.md`](../../SPEC_BETTERCAP.md).
