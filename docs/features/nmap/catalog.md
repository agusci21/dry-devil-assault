# Catálogo Nmap

Todos los flags se seleccionan desde la UI. No hay campo para escribir flags
arbitrarios ni campos de texto: la pantalla es táctil y no hay teclado. Los
valores numéricos se cambian con botones `−`/`+` o flechas arriba/abajo; una
pulsación corta avanza un paso y mantener pulsado acelera.

Cada paso muestra primero las opciones simples. Las opciones avanzadas viven en
un panel **Opciones avanzadas** plegado al final del paso.

## 1. Objetivo

| Campo | Ejemplo | Notas |
|---|---|---|
| Objetivo IP/CIDR | `192.168.1.0/24` (subred local), `192.168.54.0/24` (fallback) | Selector de 4 octetos + máscara. Flechas: pulsación corta = 1; mantener acelera. Máscara `sin /` = host único |

> En la UI táctil actual **no** hay modo texto ni exclusión de objetivos: no se
> puede introducir un hostname, un rango con guion ni varios objetivos. El
> builder sigue soportándolos, pero no están expuestos sin teclado.

## 2. Técnica de escaneo

| Opción | Flag |
|---|---|
| Predeterminado | — |
| TCP SYN | `-sS` |
| TCP connect | `-sT` |
| TCP FIN | `-sF` |
| TCP NULL | `-sN` |
| TCP Xmas | `-sX` |
| TCP ACK | `-sA` |
| TCP Window | `-sW` |
| TCP Maimon | `-sM` |
| UDP | `-sU` |
| TCP SYN + UDP | `-sS -sU` |
| TCP connect + UDP | `-sT -sU` |
| SCTP INIT | `-sY` |
| SCTP COOKIE-ECHO | `-sZ` |
| Protocolos IP | `-sO` |
| Descubrimiento ping | `-sn` |
| Listar objetivos | `-sL` |
| Idle | `-sI <zombie>` |

En la UI, las técnicas comunes (predeterminado, TCP SYN, TCP connect, UDP,
TCP SYN + UDP y ping sweep) están en el panel simple. El resto, incluidas FIN,
NULL, Xmas, ACK, Window, Maimon, SCTP, protocolos IP y listar objetivos, están
en **Opciones avanzadas**. Idle no se ofrece porque requiere un host zombie que
habría que escribir.

> Las técnicas TCP son excluyentes entre sí: nmap rechaza combinaciones como
> `-sS -sN` o `-sS -sT`. Por eso se elige una sola técnica TCP y se ofrecen
> combinaciones explícitas TCP + UDP (`-sS -sU`, `-sT -sU`).

## 3. Puertos

| Opción | Flag |
|---|---|
| Por defecto | — |
| Rápido | `-F` |
| Todos | `-p-` |
| Top N | `--top-ports N` |
| Secuencial | `-r` (avanzado) |
| Flags TCP | `--scanflags SYNACK…` (avanzado) |

Top N usa un stepper numérico (1–65535). En la UI táctil no se ofrecen puertos
personalizados, exclusión de puertos ni puerto de origen porque requerirían
texto.

## 4. Descubrimiento de hosts

| Opción | Flag |
|---|---|
| Sin ping | `-Pn` |
| ARP ping | `-PR` |
| Desactivar ARP ping | `--disable-arp-ping` |
| Sin DNS | `-n` |
| Resolver siempre | `-R` |
| DNS del sistema | `--system-dns` |
| ICMP echo | `-PE` |
| TCP SYN ping | `-PS[puertos]` |
| TCP ACK ping | `-PA[puertos]` |
| UDP ping | `-PU[puertos]` |
| SCTP ping | `-PY[puertos]` |
| ICMP timestamp | `-PP` |
| ICMP netmask | `-PM` |
| Servidores DNS | `--dns-servers` |

En la UI, los toggles de descubrimiento están en **Opciones avanzadas**. No hay
campos para puertos de descubrimiento ni servidores DNS: se usan los valores por
defecto del builder (`discoveryPorts = 80`, sin DNS explícito).

## 5. Detección

| Opción | Flag |
|---|---|
| Versiones | `-sV` |
| Todas las versiones | `--version-all` |
| Detección ligera | `--version-light` |
| Intensidad | `--version-intensity 0..9` (stepper) |
| Sistema operativo | `-O` |
| Limitar SO | `--osscan-limit` |
| Adivinar SO | `--osscan-guess` |
| Intentos de SO | `--max-os-tries` (stepper opcional) |
| Agresivo | `-A` |
| Traceroute | `--traceroute` |
| Motivos | `--reason` |
| Solo abiertos | `--open` |

`-A` implica `-sV`, `-O`, scripts `default` y `--traceroute`; el builder evita
duplicar esos flags cuando se selecciona el modo agresivo.

La UI simple ofrece `-sV`, `-O`, `-A` y `--open`. Las sondas restantes, la
intensidad, los intentos de SO y las categorías NSE están en **Opciones
avanzadas**. No hay scripts NSE personalizados ni `--script-args` en la UI.

## 6. Scripts NSE

Categorías: `auth`, `broadcast`, `brute`, `default`, `discovery`, `dos`,
`exploit`, `external`, `fuzzer`, `intrusive`, `malware`, `safe`, `version`,
`vuln`.

| Opción | Flag |
|---|---|
| Categorías | `--script=...` |

Ejemplo: categoría `vuln` → `--script=vuln`.

La UI solo expone las categorías mediante botones de selección múltiple. Los
scripts específicos, argumentos y timeout no están disponibles sin teclado; el
builder conserva soporte para ellos.

## 7. Timing y rendimiento

| Opción | Flag |
|---|---|
| Plantilla | `-T0` … `-T5` |
| Min rate | `--min-rate` |
| Max rate | `--max-rate` (stepper, avanzado) |
| Min/Max parallelism | `--min-parallelism`, `--max-parallelism` |
| Min/Max hostgroup | `--min-hostgroup`, `--max-hostgroup` |
| Host timeout | `--host-timeout` |
| Scan delay | `--scan-delay` |
| Max retries | `--max-retries` (stepper, avanzado) |
| Max/Initial RTT | `--max-rtt-timeout`, `--initial-rtt-timeout` |
| Stats every | `--stats-every` |

La UI solo expone la plantilla de timing, max rate, max retries y MTU. El resto
de campos de rendimiento sigue soportado por el builder pero no se muestra sin
teclado. En los steppers opcionales, bajar del mínimo vuelve al estado `Auto`.

## 8. Evasión y paquetes

| Opción | Flag |
|---|---|
| Fragmentar | `-f` |
| MTU | `--mtu` (stepper de 8 en 8, avanzado) |
| Aleatorizar hosts | `--randomize-hosts` |
| Bad checksum | `--badsum` |
| Modo de envío | `--send-eth` / `--send-ip` |
| Traza de paquetes | `--packet-trace` |
| IPv6 | `-6` |
| Ignorar límites RST/ICMP | `--defeat-*-ratelimit` |
| Verbosidad | `-v` / `-vv` |

La UI avanzada expone timing, max rate, max retries, MTU, modo de envío,
verbosidad, flags avanzados y `--scanflags`. Decoys, spoof MAC, IP de origen,
interfaz, data length, TTL y proxies no están expuestos porque requerirían
entrada de texto.

## Limitaciones de la UI táctil

- Sin teclado no se ofrecen: hostnames, rangos con guion, objetivos múltiples,
  exclusión de objetivos/puertos, puertos personalizados, scripts NSE
  específicos, argumentos de script, decoys, spoof MAC, IP de origen, interfaz,
  data length, TTL, proxies ni servidores DNS.
- `Idle scan (-sI)` requiere un host zombie y tampoco se ofrece.
- El builder conserva soporte para esos valores para uso futuro o llamadas
  internas; la UI no los expone.

## Fuera de alcance actual

- Flags libres o líneas de comando completas.
- `-oN`, `-oG`, `-oA`: solo se usa un `-oX` temporal para mapear el reporte.
- `--resume`, `--interactive`, `--iflist`, `--script-help` y otras utilidades
  interactivas.
- Guardado de resultados (pendiente de política de retención).
