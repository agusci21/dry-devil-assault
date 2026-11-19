# Dry Devil

Asistente de auditoría de seguridad **UI-first** para Linux de escasos recursos
(x86_64 y arm64). Reimagina un entorno de escritorio de auditoría optimizado
para pantallas de 3,5" sin mouse ni teclado, y también corre como ventana en un
portátil o PC. Pensado para pentesting y auditorías **autorizadas**: orquesta
herramientas (Nmap, handshakes, hashcat, bettercap, …) detrás de una UI táctil
con scroll por controles y botones grandes.

> ⚠️ **Uso autorizado únicamente.** Auditar redes ajenas sin permiso es ilegal.
> Dry Devil debe usarse solo en redes propias o en auditorías con autorización
> escrita del propietario. Las técnicas de Bettercap (ARP spoofing, sniffing,
> DNS spoofing y proxies) pueden interrumpir la conectividad; están pensadas
> para un entorno autorizado y controlado.

## Estado

Base de arquitectura lista para que un LLM genere las features. Hoy implementa:

- **Home**: información del sistema (SO, kernel, CPU, uptime, carga, memoria,
  temperatura, IP) leída de `/proc` y `/sys`, más la tarjeta **Software
  requerido**: comprueba Nmap, Hashcat e `iw`, y detecta opcionalmente
  `hcxdumptool`/`hcxpcapngtool` (solo HCX y conversión a `.22000`), muestra sus
  versiones y permite instalar desde la propia app los paquetes requeridos que
  falten con `apt-get` (root + Internet).
- **Nmap** (Escaneo de redes): asistente de 5 pasos con navegación en el appbar
  y UI táctil con teclado opcional: objetivo IP/CIDR con octetos editables +
  máscara, técnicas y puertos simples, opciones avanzadas plegadas, detección,
  NSE, timing y evasión; números con steppers que aceleran al mantener y también
  se editan tocando el valor, comando coloreado y táctil, explicación y consola
  en vivo con scroll y botones.
  Ver [`docs/features/nmap/flow.md`](docs/features/nmap/flow.md) y el
  [`catálogo`](docs/features/nmap/catalog.md).
- **DoS** (Denegación de servicio autorizada): ejecución real **L4** con
  `hping3`/`nping` (SYN, UDP, ICMP y TCP connect), opciones avanzadas (`flood`,
  `--rand-source`, `-p ++1`, banderas TCP, TTL, fragmentación…), historial en
  Hive y paridad SDUI/control API. En DoS L4, **`Iniciar` y `Detener` viven en
  el app bar** del shell: no hay botón primario en el cuerpo ni en el footer; el
  cuerpo solo muestra estado, resumen, consola e historial. Ver
  [`docs/features/dos/README.md`](docs/features/dos/README.md).
- **Vulnerabilidades** (Detección y explotación): plan configurable por pasos
  con **Naabu**, sondeo **HTTP/HTTPS**, **Nuclei**, **Nikto**, **Wapiti**,
  **Nmap NSE/vulners** y **OpenVAS** al final. Cada paso tiene su estado,
  consola y resultado; los hallazgos se agrupan por host y las **páginas web
  locales** (Apache, Tomcat, nginx, etc.) se reportan aparte. La explotación
  sigue siendo Metasploit/Nmap NSE. SQLMap y los ataques de inyección quedan
  para un módulo separado. Ver
  [`docs/features/vulnerabilities/flow.md`](docs/features/vulnerabilities/flow.md).
- **Captura de handshakes**: asistente táctil de 4 pasos (adaptador, red
  objetivo, opciones, confirmar) con **tres backends seleccionables** en el
  paso Adaptador: **HCX 6.x**, **HCX 7.x** y **airmon-ng + airodump-ng**. Solo
  se muestran los instalados y la elección no se persiste. Descubrimiento con
  `rcascan` (HCX) o bucle `nmcli` (airmon); selección múltiple o captura global
  («Todas las redes»), sin panel duplicado de redes nuevas; captura pasiva por
  defecto o activa opcional, consola de eventos legibles, diales de métricas,
  liberación/reconexión de la interfaz (modo monitor ⇄ gestionado), conversión
  a `.22000` si hay `hcxpcapngtool` o conservación del `.cap` si falta,
  filtrado por BSSID único y guardado en Hive. Ver
  [`docs/features/handshake/flow.md`](docs/features/handshake/flow.md).
- **Historial**: selector **Escaneos / Handshakes** para consultar cada
  servicio implementado.
- **Hashcat**: pantalla placeholder a la que se navega automáticamente tras una
  captura con hashes; muestra la captura y la ruta del `.22000` para la futura
  ejecución de `hashcat -m 22000`.
- **Bettercap**: motor real como proceso hijo con API REST/WebSocket en
  loopback; pantalla de **detección de hosts** con descubrimiento y selección de
  objetivos (sin selección = todos los IPv4) y una pantalla de **selección de
  ataques** (ARP spoof/ban, sniffing, DNS spoof y proxies) con inicio y parada.
  El asistente de plan anterior queda deprecado. Incluye buffer acotado de
  eventos, historial local y exportación JSONL opcional. Requiere `bettercap`
  >= 2.30 y root. Ver
  [`docs/features/bettercap/flow.md`](docs/features/bettercap/flow.md).
- **Shell**: panel superpuesto desplegable con las features potenciales
  (Escaneo de redes · Vulnerabilidades · Captura de handshakes · Ajustes).
- **Logs de auditoría**: archivo JSON Lines rotado en
  `/var/log/dry_devil/dry_devil.log` (y journald) con comandos, códigos de
  salida, stderr y errores normalizados. Pensado para diagnosticar fallos por
  SSH. Ver [`docs/logging.md`](docs/logging.md).
- **Ajustes**: nivel y directorio del log (selector táctil de carpetas), y
  puerto/on-off de la consola web `/debug`. Se guardan en Hive y se aplican al
  reiniciar. La consola está desactivada por defecto y no tiene autenticación:
  solo para LAN de confianza. Ver
  [`docs/features/settings/flow.md`](docs/features/settings/flow.md).
- **Design system** genérico (`Dd*`) y patrón completo
  **componente ⇄ cubit ⇄ caso de uso ⇄ servicio ⇄ repositorio ⇄ integración**.

## Arquitectura

```
Componente (StatefulWidget) ⇄ Cubit ⇄ Caso de uso (intención) ⇄ Servicio (input→output) ⇄ Repositorio (query→result) ⇄ Integración
```

- **DI**: `get_it` vía `IInjector`/`Injector` + `IoCManager`.
- **Estado**: `flutter_bloc` (Cubit), estados `sealed` con `Equatable`.
- **Errores normalizados**: `AppError` + `Result<T>`.
- **Persistencia**: Hive (NoSQL).

Ver [`docs/architecture.md`](docs/architecture.md), [`AGENTS.md`](AGENTS.md) y
los skills en [`.opencode/skills/`](.opencode/skills/).

## Sin interfaz gráfica

Dry Devil puede operarse como daemon/TUI de consola sin UI gráfica: Flutter es
una superficie opcional y el engine (dominio + `dry_devil_control`) apunta a
conservar todas las capacidades por la control API NDJSON. **Estado real:** el
catálogo cubre `nmap`, `dos`, `field` y `system`; el resto es deuda de paridad
con ID (`P1`–`P20`) en
[`docs/domain/presentation.md`](docs/domain/presentation.md) §6, y el
procedimiento de verificación está en
[`docs/domain/use-cases.md`](docs/domain/use-cases.md) §10. Apagar la UI no
habilita capacidades nuevas por sí solo.

## Targets

| Hardware | SO | Arquitectura |
|---|---|---|
| Raspberry Pi Zero 2 W + LCD 3.5" (MPI3501) | Raspberry Pi OS **64-bit** | `arm64` |
| Raspberry Pi 5 | Raspberry Pi OS 64-bit | `arm64` |
| x86_64 (Linux) | cualquier distro | `amd64` |

> La Pi Zero 2 W requiere SO 64-bit porque Flutter Linux desktop no soporta
> ARM 32-bit.

## Requisitos de desarrollo

- Flutter SDK (channel stable).
- `clang`, `cmake`, `ninja`, `gtk3-dev` (deps de Flutter Linux).
- `nmap` para probar la feature de escaneo de redes.
- `hcxtools` (`hcxpcapngtool`, opcional para convertir a `.22000`) y
  `hcxdumptool` 6.x/7.x para los backends HCX; en Debian son paquetes
  separados. Se recomienda 7.x compilado desde upstream; la app también soporta
  el 6.x de Raspberry Pi OS bookworm. Para el backend airmon, `aircrack-ng`
  (aporta `airmon-ng` y `airodump-ng`); sin `hcxpcapngtool` conserva el `.cap`.
  `iw` para listar interfaces y `coreutils` (`stdbuf`) para el buffering por
  línea.

En la Pi la app corre como root y ejecuta `nmap` directamente. En el portátil,
si no se ejecuta como root, la feature usa `sudo -n nmap`; para escaneos que
requieren privilegios hace falta sudo sin contraseña para `nmap`.

## Compilar y ejecutar

```bash
flutter pub get
flutter analyze
flutter test --coverage && ./scripts/check_coverage.sh   # 100% requerido
flutter run -d linux
```

### Depurar con el tamaño del LCD (480x320)

El runner Linux detecta el tamaño del monitor al arrancar: si es de 480x320 o
menor, abre la app en pantalla completa, sin decoraciones ni botones de
cerrar/minimizar/maximizar. En un monitor normal abre una ventana de escritorio.

Para emular el LCD en el portátil, el runner acepta
`DRY_DEVIL_WINDOW_WIDTH` y `DRY_DEVIL_WINDOW_HEIGHT`. Cuando ambas están
definidas, la app arranca en una ventana normal de ese tamaño lógico (sin header
bar ni fullscreen), aunque el monitor real sea más grande.

En VS Code abre `.vscode/launch.json` y elige
**Dry Devil · Linux 480x320 (Raspberry Pi LCD)** (F5). La configuración
**Dry Devil · Linux pantalla completa** arranca sin esas variables y usa la
detección automática del monitor.

También se puede lanzar desde terminal:

```bash
DRY_DEVIL_WINDOW_WIDTH=480 DRY_DEVIL_WINDOW_HEIGHT=320 flutter run -d linux
```

### Depurar en la Raspberry Pi por SSH

La app se puede lanzar y depurar **en la Pi** desde VS Code en el portátil:
sincroniza el proyecto, abre un terminal enlazado con el `flutter run` remoto y
adjunta el depurador (breakpoints + hot reload) a través de un túnel SSH.

Preparación una vez:

```bash
./scripts/raspi_debug.sh setup-key      # clave SSH (evita pedir contraseña)
./scripts/raspi_debug.sh doctor         # comprueba Flutter, pantalla, deps…
./scripts/raspi_debug.sh setup-flutter  # si falta el SDK en la Pi
```

Después, en **Run and Debug** (F5) elige **Raspberry Pi · depurar (SSH)** (o la
variante root). La tarea `raspi: terminal` abre una shell en la Pi y
`raspi: logs en vivo` sigue el log de la sesión. Guía completa:
[`docs/debugging-raspi.md`](docs/debugging-raspi.md).

### WiFi interna en modo monitor (Pi Zero 2 W)

Toolkit de **desarrollo**, fuera del build de la app, para habilitar modo monitor
en la WiFi interna de una Pi Zero 2 W (variante **43436s**) con Raspberry Pi OS
64-bit Debian 13 y kernel 6.18.50. Instala `brcmfmac-nexmon` por DKMS y un
firmware aislado, prueba la captura de forma autónoma y deja un rollback
automático.

```bash
cd scripts/raspberry-pi/zero-2w/nexmon && sudo ./test.sh
```

SSH se corta al reiniciar: esperá 2–4 minutos y leé
`~/nexmon-autotest.result`. Guía completa, opciones, verificación y rollback en
[`scripts/raspberry-pi/zero-2w/nexmon/README.md`](scripts/raspberry-pi/zero-2w/nexmon/README.md).

> ⚠️ Solo para auditorías **autorizadas**. Si el WiFi no vuelve, el rollback
> automático (10 minutos) restaura driver y firmware; el manual es
> `sudo /usr/local/sbin/dd-nexmon-rollback --force`.

## Tests

- **Unit** y **widget** en `test/` (fakes, sin red ni procesos reales).
- **e2e** en `integration_test/` (arranque real y flujos completos):

```bash
flutter test integration_test -d linux
```

Chequeo rápido durante el desarrollo (analyze + tests dirigidos):

```bash
./scripts/check_fast.sh test/modules/<feature>
```

Gate final (analyze + suite completa + cobertura 100 %):

```bash
./scripts/check_full.sh
```

Cobertura objetivo: **100 %** (gate duro en CI).

## Desarrollo con agentes

El repo usa un pipeline de subagentes para reducir contexto y tiempo:
`explore → planner → implementer (por paso) → verifier → test-fixer`. Una
feature por sesión; los tests se corren al final. El detalle está en
[`docs/agent-workflow.md`](docs/agent-workflow.md) y [`AGENTS.md`](AGENTS.md).

## Empaquetado (.deb)

```bash
./scripts/buildx.sh            # amd64 + arm64 (Docker)
ls dist/*.deb

# Sin Docker, para la arquitectura de este equipo:
./scripts/build-deb-package.sh --platforms=linux/amd64 --native
```

El `.deb` instala en `/opt/dry_devil/` con la app de escritorio y los servicios
opcionales (control, terminal Bluetooth, pantalla). Instalar no activa el
arranque automático ni la UI: cada opción se habilita desde la UI.
Para recompilar, desinstalar la versión anterior, instalar la nueva y ver los
logs en un solo paso:

```bash
./scripts/redeploy_raspi.sh
```

El script pregunta `¿Compilar la app de nuevo antes de desplegar? [Y/n]`. Si
respondés `n`, reutiliza el `.deb` más reciente de `dist/`; con `REBUILD=0` o
`REBUILD=1` se salta la pregunta (útil en CI).

Ver [`docs/deployment.md`](docs/deployment.md).
Para reconstruir el dispositivo desde una imagen limpia (copia de seguridad):
[`docs/provisioning.md`](docs/provisioning.md).

## Licencia

[GNU AGPL-3.0](LICENSE). Todo el proyecto está bajo esta licencia.
