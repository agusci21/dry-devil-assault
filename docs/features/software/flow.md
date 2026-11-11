# Feature: Software requerido

## Objetivo

Detectar desde el **Home** las herramientas nativas que necesitan Nmap, Hashcat
y la captura de handshakes, mostrar su versión y permitir instalarlas desde la
propia app.

No es una feature de navegación: es una tarjeta dentro del Home.

## Herramientas y paquetes

| Herramienta | Ejecutable | Versión | Paquete Debian |
|---|---|---|---|
| Nmap | `nmap` | `nmap --version` | `nmap` |
| Hashcat | `hashcat` | `hashcat --version` | `hashcat` |
| hcxdumptool | `hcxdumptool` | `hcxdumptool -v` | `hcxdumptool` |
| hcxpcapngtool | `hcxpcapngtool` | `hcxpcapngtool -v` | `hcxtools` |
| iw | `iw` | `iw --version` | `iw` |

`hcxpcapngtool` pertenece al paquete `hcxtools`, pero `hcxdumptool` es un
paquete separado. La tarjeta los valida por separado y avisa si sus versiones
no coinciden.

## Software opcional

Además de las herramientas requeridas, la tarjeta muestra una sección
**Software opcional**. No es obligatoria para el arranque: se usa sólo en
funciones específicas y no bloquea el resto de la app.

Router Audit aporta estas herramientas opcionales (el detector de Router Audit
las reporta con `installed`):

| Herramienta | Descripción | Integración Dry Devil |
|---|---|---|
| Nuclei | Templates de CVEs/default-login | Integrada |
| Chromium/WebDriver | Login SPA con navegador real | Integrada |
| Hydra | Fuerza bruta HTTP | Pendiente |
| RouterSploit | Exploits de routers | Pendiente |
| ZAP | Escaneo web | Pendiente |
| OpenVAS/GVM | Gestión de vulnerabilidades | Pendiente |

- **Nmap sigue siendo requerido** (aparece en la lista principal) y no se repite
  en la sección opcional. El Motor HTTP es interno y tampoco se lista.
- Los opcionales de Router Audit **no entran en el apt automático** ni en
  `missingPackages`; sólo se muestran con su pista de instalación.
- Cada fila opcional muestra:
  - `(Requiere instalar software)` y la pista de instalación si falta,
  - `Instalado` si está presente y Dry Devil ya lo ejecuta,
  - `Instalado · integración pendiente` con «Disponible en una integración
    posterior» si está presente pero aún no está integrado.
- Las herramientas WiFi opcionales (`hcxdumptool`, `hcxpcapngtool`) se listan
  bajo el subtítulo **WiFi**, con la misma fila que las requeridas.
- **OpenVAS** es el escáner de **GVM/Greenbone**, no un paquete apt llamado
  `gvm` en Debian 13. Se instala con **Greenbone Community Edition**
  (contenedores o repositorio de Greenbone); el CLI detectado es `gvm-cli` u
  `omp`.


## Herramientas de auditoría descargables

Además de las herramientas requeridas y del software opcional de Router Audit,
la tarjeta muestra **Herramientas de auditoría**. No son obligatorias para
arrancar, pero alimentan el perfil profundo de Vulnerabilidades.

| Herramienta | Origen | Instalación |
|---|---|---|
| **Nuclei** | Release oficial de ProjectDiscovery | Binario en `/usr/local/bin`, actualización de templates |
| **Naabu** | Release oficial de ProjectDiscovery | Binario en `/usr/local/bin` + `cap_net_raw,cap_net_admin` |
| **Nikto** | Release oficial de `sullo/nikto` | `/opt/nikto` + enlace en `/usr/local/bin` |
| **Wapiti** | `wapiti3` en PyPI | `pipx` global con binarios en `/usr/local/bin` |
| **SearchSploit** | ExploitDB | `/opt/exploitdb` + enlace en `/usr/local/bin` |

Comportamiento:

- La arquitectura se resuelve en runtime con `uname -m`: `amd64`, `arm64` o
  `armv7`. Nunca se hardcodea el modelo de equipo.
- Cada herramienta faltante tiene su propio botón de descarga. Solo se
  instala esa herramienta; las demás quedan disponibles para descargar por
  separado.
- Cada descarga ejecuta las dependencias apt necesarias (`curl`, `unzip`,
  `pipx`, `git`, Perl, `libcap2-bin`, …) y después instala la herramienta
  elegida.
- Mientras una herramienta se descarga, su fila muestra «Descargando…» y los
  demás botones quedan deshabilitados para evitar instalaciones simultáneas.
- Si la app no es root usa `sudo -n`; si no hay privilegios, Internet o una
  arquitectura soportada, devuelve un `AppError` normalizado y mantiene el
  resto del reporte.
- Al terminar se vuelve a sondear el estado y se muestran versiones/rutas.
- OpenVAS, ZAP y RouterSploit no entran en la descarga automática: siguen como
  instalación manual.
- SearchSploit se instala y se detecta, pero su consumo desde el catálogo de
  exploits todavía está pendiente (ver deuda técnica de Vulnerabilidades).

## Flujo de usuario

1. Se abre **Inicio**. La tarjeta **Software requerido** aparece antes de la
   información del sistema.
2. Al montarse, el componente lanza `check`. Cada ejecutable se prueba en
   paralelo; si no existe, se marca como no instalado (no es un error de la
   app).
3. La tarjeta muestra:
   - resumen: «Todo el software está instalado» o «Faltan N herramientas»,
   - una fila por herramienta con tick/cruz y la primera línea de versión,
   - los paquetes Debian que faltan,
   - aviso si hcxdumptool y hcxpcapngtool no comparten versión mayor/menor/patch.
4. **Instalar software faltante**:
   - si la app es root ejecuta `apt-get`; si no, `sudo -n apt-get`,
   - primero `update -qq` (best-effort) y después
     `install -y --no-install-recommends` con los paquetes deduplicados y
     ordenados,
   - al terminar vuelve a ejecutar `check` y actualiza la tarjeta.
5. **Descargar una herramienta de auditoría**:
   - cada fila de Nuclei, Naabu, Nikto, Wapiti y SearchSploit tiene su propio
     botón de descarga si falta;
   - la fila activa muestra «Descargando…», los demás botones se deshabilitan y
     se avisa que puede tardar varios minutos;
   - al terminar refresca la versión y el estado de esa herramienta.
6. El botón de refrescar vuelve a lanzar `check` sin instalar nada.

La instalación desde la app usa los paquetes de la distribución (en Raspberry
Pi OS/Debian bookworm, hcxdumptool 6.x). Para 7.x compilado desde upstream hay
que usar la instalación manual de `docs/deployment.md`.

## Cadena de responsabilidades

```mermaid
flowchart TD
  Home[HomePanel] --> Software[SoftwareRequirementsPanel<br/>componente]
  Home --> System[SystemInfoPanel]
  Software -->|BlocBuilder| Cubit[SoftwareRequirementsCubit]
  Cubit -->|check / install| Service[SoftwareService]
  Service -->|Result| Repo[SoftwareRepository]
  Service -->|detectAll| Detector[IRouterToolDetector]
  Service -->|check / installAuditTools| Audit[AuditToolInstaller]
  Repo -->|nmap --version, hashcat --version,<br/>hcxdumptool -v, hcxpcapngtool -v, iw --version| Runner[IProcessRunner]
  Repo -->|apt-get update / install| Runner
  Repo -->|id -u| Runner
  Audit -->|which, uname, curl, git,<br/>apt-get, pipx, setcap| Runner
```

- `SoftwareRepository` y `AuditToolInstaller` son los únicos que ejecutan
  procesos, siempre con listas de argumentos y sin shell.
- `check` devuelve siempre un `SoftwareReport`; una herramienta ausente es un
  estado normal, no un `AppError`.
- `install` devuelve `software_install_failed` o
  `software_privilege_check_failed` si apt/sudo fallan.
- `installAuditTools` devuelve `audit_tool_dependencies_failed`,
  `audit_tool_platform_unsupported` o `audit_tool_install_failed` según el
  punto de fallo.

## Estados

```mermaid
stateDiagram-v2
  [*] --> Initial
  Initial --> Loading: load
  Loading --> Loaded: check OK
  Loading --> Failed: check error
  Loaded --> Loaded: install / installAuditTools (installing)
  Loaded --> Loaded: install OK / error
  Failed --> Loading: retry
```

## Errores

| Falla | `AppError` | UI |
|---|---|---|
| `id -u` falla | `CouldNotExecute('software_privilege_check_failed')` | `DdAlert` |
| `apt-get update` falla | se ignora; se intenta instalar | — |
| `apt-get install` falla | `CouldNotExecute('software_install_failed')` | `DdAlert` |
| Faltan dependencias de auditoría | `CouldNotExecute('audit_tool_dependencies_failed')` | `DdAlert` |
| Arquitectura no soportada | `CouldNotExecute('audit_tool_platform_unsupported')` | `DdAlert` |
| Descarga/instalación de auditoría falla | `CouldNotExecute('audit_tool_install_failed')` | `DdAlert` |
| Comprobación imposible | `CouldNotExecute('software_check_failed')` | `DdAlert` + reintentar |

## Límites

- La instalación requiere root y conexión a Internet; el texto de la tarjeta lo
  indica.
- `apt-get` puede tardar varios minutos en la Pi Zero; la UI muestra
  «Instalando…» y deshabilita el botón.
- No se instala nada automáticamente: siempre lo dispara el operador.
- Los paquetes de la distribución pueden no ser la última versión de
  hcxdumptool; la app lo soporta (builder v6) y muestra la versión detectada.
