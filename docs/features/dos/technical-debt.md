<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# DoS — deuda técnica

> **Estado al 2026-11-16.** Las deudas 1–4 están implementadas para L4, L7,
> recursos e inalámbrico v1; la SDUI/control API existe y la recuperación del
> lease (incluido `ownerPid`) corre en la app kiosco y en el daemon. Lo que queda
> pendiente (amplificación avanzada, opciones avanzadas de inalámbrico y
> verificación en hardware) se lista en la sección 6. La autorización de uso vive
> en el `README` raíz; la app no la vuelve a pedir con un switch.

## 1. Origen aleatorio por paquete (`--rand-source`)

**Estado: implementado (2026-11-13).**

**Qué es.** `hping3 --rand-source` usa una IP de origen distinta en cada
paquete. No es lo mismo que `spoofSource` de amplificación: allí la víctima es
fija; acá el origen cambia paquete a paquete.

**Implementación**

- `randSource` (bool, opción avanzada, default `false`) en las tres técnicas L4
  que usan `hping3`: `syn_flood`, `udp_flood` e `icmp_flood`.
- `TransportFloodArgvBuilder` agrega `--rand-source` al argv cuando el flag está
  activo, conservando `-S`/`--udp`/`--icmp`, `-p` y `--flood`/`-i u<micros>`.
- UI: toggle en **Opciones avanzadas**, apagado por defecto y sin memoria entre
  sesiones.
- Control API/SDUI: `dos.start` acepta `randSource`; el resumen de la
  confirmación y el historial lo reflejan.
- Historial: `DosRunRecord.options` guarda `randSource` como booleano; no se
  persisten payloads.
- No aplica a `tcp_connect_flood`: `nping --tcp-connect` completa el handshake y
  necesita una IP de origen real. Tampoco reemplaza `spoofSource` de
  amplificación.

**Riesgos (documentados en la UI y la ayuda)**

- Puede generar tormentas ARP y respuestas hacia IPs que no son del atacante;
  en una LAN compartida el daño colateral es alto.
- No garantiza más impacto: algunos routers descartan origen inválido por uRPF.
- Puede afectar a otros dispositivos del segmento, no solo al objetivo.
- Puede romper la administración del router o la conectividad del equipo
  auditor.
- No debe usarse fuera de una red propia, de un cliente autorizado o de una
  réplica de laboratorio.

**Criterios de aceptación (cumplidos)**

- Sin el flag, el argv conserva el orden y los tokens previos.
- Con el flag, solo las tres técnicas `hping3` incluyen `--rand-source`.
- `tcp_connect_flood` no expone el parámetro.
- La UI lo muestra como opción avanzada, apagada por defecto y con advertencia.
- SDUI/control API aceptan el campo y lo validan como booleano.
- El historial guarda el flag sin payloads.

## 2. Cobertura de todas las opciones operativas del binario

**Estado: implementado para L4, L7, recursos e inalámbrico v1; cobertura
avanzada de inalámbrico y amplificación pendiente (2026-11-16).**

**Regla.** Toda opción operativa que afecte la prueba y que acepte la versión
soportada del binario debe poder seleccionarse desde Dry Devil; no puede quedar
solo para la CLI.

**Implementado en L4, L7, recursos e inalámbrico v1**

| Técnica | Flags expuestos |
|---|---|
| `syn_flood` (`hping3`) | `--flood`, `--rand-source`, `-p <puerto>` / `-p ++1`, `-S/-A/-F/-R/-P/-U/-X/-Y` (`tcpFlag`), `-d <dataSize>`, `--ttl`, `-s <sourcePort>`, `-w <window>`, `-f`, `--tos` |
| `udp_flood` (`hping3`) | `--udp`, los mismos flags anteriores salvo `tcpFlag`/`window` |
| `icmp_flood` (`hping3`) | `--icmp`, `--flood`, `--rand-source`, `-d`, `--ttl`, `-f`, `--tos` |
| `tcp_connect_flood` (`nping`) | `--tcp-connect -p`, `--rate`, `--count`, `--source-ip`, `--source-port`, `--ttl`, `--data-length` |
| `http_flood` (`siege`) | `-c <concurrency>`, `-t <duration>S`, `-b <url>`; URL `http(s)://<target>:<port><path>` |
| `slowloris`/`slow_read`/`slow_post` (`slowhttptest`) | `-H`/`-X`/`-B`, `-c <concurrency>`, `-r <rate>`, `-i <interval>`, `-l <duration>`, `-u <url>` |
| `dhcp_starvation` (`yersinia`) | `dhcp -attack 1 -interface <iface>` |
| `arp_flood` (`arping`) | `-U -q -c <count> -i <interval> -I <iface> <host>` |
| `mac_flood` (`macof`) | `-i <iface> -n <count>` |
| `tcp_exhaustion` (`nping`) | `--tcp-connect -p <port> --rate <rate> -c <count> <host>` |
| `deauth_flood` (`aireplay-ng`) | `--deauth 0 -a <bssid>`, `-c <client>` opcional, `<iface_monitor>` |
| `auth_flood` (`mdk4`) | `<iface_monitor> a`, `-a <bssid>` opcional |
| `beacon_flood` (`mdk4`) | `<iface_monitor> b` |

**Conflictos resueltos explícitamente**

- `flood=true` usa `--flood` e **ignora la tasa** (`rate` no se emite).
- `portSweep=true` emite `-p ++1` e **ignora el puerto fijo**.
- `tcpFlag` **reemplaza** al `-S` por defecto y admite `syn, ack, fin, rst,
  push, urg, xmas, ymas`.
- `randSource` solo existe en `hping3`, no en `nping`.
- Los valores en `0` (TTL, `dataSize`, `sourcePort`, `window`, `tos`,
  `dataLength`) significan «valor del sistema» y no emiten flag.
- En recursos, `duration` no se emite a ningún binario: el supervisor corta la
  sesión al vencer.

**Común a todos los caminos**

- Las opciones avanzadas viven en **Opciones avanzadas**, con ayuda y defaults
  conservadores.
- Validación tipada por opción y el mismo `AppError` (`dos_invalid_<campo>`) en
  UI, SDUI y control API.
- Resumen de los flags activos en la confirmación.
- Historial: los flags operativos quedan en `DosRunRecord.options`.

**Fuera de alcance de esta fase.** Amplificación todavía no tiene backend; sus
flags se cubrirán cuando se implemente (sección 6). En inalámbrico v1 la
cobertura es intencionalmente mínima (`interface`, `bssid`, `client`,
`duration`): no hay canal, hopping ni pps configurables, y `mdk4 d` no está
expuesto. La cobertura de recursos ya está implementada (`interface`, `count`,
`interval`, `port` y `rate`). La cobertura de la ayuda completa de
`hping3`/`nping` más allá de lo listado también queda pendiente de revisión
contra la versión instalada.

## 3. Entrada híbrida en campos de valor

**Estado: implementado (2026-11-13).**

**Regla.** Todo campo de valor —IP, puerto, tasa, duración, concurrencia,
intervalo, etc.— debe poder ajustarse con steppers/spinners y también editarse a
mano. El teclado es opcional; el camino 100 % táctil sigue existiendo.

**Implementación**

- `DdEditableValue` envuelve el control y ofrece edición inline; el editor se
  monta solo al tocar el valor y valida al confirmar/perder foco.
- `DdNumberStepper` y `DdNumberSpinner` conservan `−`/`+` con repetición
  acelerada y aceptan escritura manual opcional.
- El selector de IP (`DosIpPicker`) y el de MAC (`DosMacPicker`) editan cada
  octeto/byte directamente al tocar su valor; no hay botón de lápiz ni diálogo
  de dirección completa.
- La edición manual usa **la misma validación** (formato y rango) que los
  steppers; un valor inválido se rechaza con el mismo `AppError`.
- En 480x320 el editor inline ocupa el lugar del valor, valida al confirmar o
  perder foco y no tapa la acción crítica.
- Aplicada en DoS, Nmap, Hashcat, Handshake, Vulnerabilidades, Settings y los
  selectores de IP/MAC completos.
- SDUI/control API reciben los mismos valores ya normalizados; no hay un camino
  de texto libre distinto.

**Criterios de aceptación**

- Cada campo de valor se completa solo con touch y también por teclado.
- Un valor inválido se rechaza igual desde el stepper y desde la edición manual.
- El flujo en 480x320 sin teclado no desborda; la prueba con teclado en pantalla
  (OSK) queda como verificación manual pendiente en el LCD.
- No se exigen tests para cerrar esta deuda; se valida manualmente en el
  portátil y en el LCD.

## 4. SDUI y control API

**Estado: implementado (2026-11-16).**

- Operaciones: `dos.capabilities`, `dos.start`, `dos.stop`, `dos.history`.
- Pantalla remota `dos` registrada en `UiScreenRegistry` y visible en el menú
  remoto.
- `dos.start` exige `confirmed=true`; no existe `highRiskAcknowledged`. La
  autorización se declara en el `README` raíz y la acción `Iniciar` en el app
  bar es la confirmación.
- `dos.start` acepta `technique` obligatorio y `target` obligatorio según la
  técnica (inalámbrico no lo usa), más `port`, `rate` (etiqueta «pps o conn/s»),
  `duration`, `path`, `concurrency`, `interval`, `tls`, `dataSize`, `ttl`,
  `sourcePort`, `window`, `tos`, `dataLength`, `flood`, `randSource`,
  `portSweep`, `fragment`, `tcpFlag`, `sourceIp`, `interface` y, para
  inalámbrico, `bssid`/`client` con tipo wire `mac` (`aa:bb:cc:dd:ee:ff`; la MAC
  todo ceros se rechaza; `client` vacío = todos).
- `dos.capabilities` incluye `wirelessInterfaces`, `monitorableInterfaces`,
  `wirelessInterfaceOptions`, `iwAvailable` y `wirelessUnavailableReason`.
- La pantalla SDUI envía el campo MAC como `kind:'text'` con metadata
  `format:'mac'` para clientes que no soportan un editor MAC nativo; el servidor
  valida el valor en `change`.
- `dos.history` devuelve los registros con `options` (solo primitivos, sin
  payloads).

## 5. Deudas vigentes de L7

**Estado: pendientes (2026-11-13).** No bloquean la ejecución L4/L7; son
limitaciones conocidas con workaround manual.

### 5.1 Objetivo IPv4 en la UI local

La UI local acepta solo IPv4 como objetivo. No admite hostname ni vhost, así
que un sitio que requiere `Host:` distinto de la IP no se puede apuntar desde el
panel (SDUI y control API sí aceptan un host). El workaround es operar por la
control API o resolver el nombre fuera de la app y usar la IP con la ruta
correcta.

### 5.2 TLS no autoconmuta el puerto

Activar `tls` solo cambia el esquema a `https`; no cambia el puerto 80 por 443.
El operador debe elegir `443` a mano. La confirmación muestra puerto y esquema
para hacer visible la combinación, pero no hay autoconmutación ni validación de
coherencia.

## 6. Comportamiento actual y pendientes

**Recuperación del lease (resuelto).** `MonitorModeLease` persiste `ownerPid`
(tolerando JSON viejos sin el campo). `recoverStaleLease` restaura solo leases
huérfanos: si `ownerPid` es `null` o `/proc/<pid>` ya no existe, restaura; si
pertenece a otro proceso vivo, conserva el lease y registra
`monitor_mode_lease_foreign_owner`. La recuperación corre en el bootstrap de la
app kiosco (`lib/infrastructure/app_bootstrap.dart`, `unawaited`, sin bloquear el
arranque), en el arranque del daemon headless
(`lib/infrastructure/remote_ui_composition.dart`) y en `DosService.start` antes
de habilitar un monitor.

Inalámbrico v1 está implementado. Quedan:

- **Amplificación avanzada:** backend real de `dns_amplification`,
  `ntp_amplification` y `memcached_amplification`; hoy está declarada y
  deshabilitada con `Backend pendiente para esta familia.`.
- **Opciones avanzadas de inalámbrico:** no hay canal, channel hopping ni pps
  configurables, y `mdk4 d` (deauth con mdk4) no está expuesto. La cobertura se
  limita a `interface`, `bssid`, `client` y `duration`.
- **Verificación en hardware pendiente:** la conmutación/restauración de monitor
  está probada con fakes y en el portátil; falta validarla en el adaptador WiFi
  real de la Pi Zero 2 W y en un AP de laboratorio.
- **Provisioning:** `mdk4` y `aircrack-ng` ya están en `Depends` y en
  `setup_dry_devil.sh`; `iw` sigue en `Recommends`. Recursos y L4/L7 ya estaban
  cubiertos.
