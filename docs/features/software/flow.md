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
5. El botón de refrescar vuelve a lanzar `check` sin instalar nada.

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
  Repo -->|nmap --version, hashcat --version,<br/>hcxdumptool -v, hcxpcapngtool -v, iw --version| Runner[IProcessRunner]
  Repo -->|apt-get update / install| Runner
  Repo -->|id -u| Runner
```

- El repositorio es el único que ejecuta procesos.
- `check` devuelve siempre un `SoftwareReport`; una herramienta ausente es un
  estado normal, no un `AppError`.
- `install` devuelve `software_install_failed` o
  `software_privilege_check_failed` si apt/sudo fallan.

## Estados

```mermaid
stateDiagram-v2
  [*] --> Initial
  Initial --> Loading: load
  Loading --> Loaded: check OK
  Loading --> Failed: check error
  Loaded --> Loaded: install (installing)
  Loaded --> Loaded: install OK / error
  Failed --> Loading: retry
```

## Errores

| Falla | `AppError` | UI |
|---|---|---|
| `id -u` falla | `CouldNotExecute('software_privilege_check_failed')` | `DdAlert` |
| `apt-get update` falla | se ignora; se intenta instalar | — |
| `apt-get install` falla | `CouldNotExecute('software_install_failed')` | `DdAlert` |
| Comprobación imposible | `CouldNotExecute('software_check_failed')` | `DdAlert` + reintentar |

## Límites

- La instalación requiere root y conexión a Internet; el texto de la tarjeta lo
  indica.
- `apt-get` puede tardar varios minutos en la Pi Zero; la UI muestra
  «Instalando…» y deshabilita el botón.
- No se instala nada automáticamente: siempre lo dispara el operador.
- Los paquetes de la distribución pueden no ser la última versión de
  hcxdumptool; la app lo soporta (builder v6) y muestra la versión detectada.
