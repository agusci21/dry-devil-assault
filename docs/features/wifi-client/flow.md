# Feature: cliente WiFi — flujo

Cliente WiFi de Dry Devil: la app se conecta a una red existente como
estación. No es el hotspot propio (`docs/features/wifi-hotspot/`), que levanta
un AP; ambos conviven pero son módulos distintos.

> **Leé primero** [`lessons.md`](lessons.md): explica por qué el WiFi corre como
> el usuario de escritorio (no root) y las decisiones de UI que no deben
> deshacerse.

## Flujo de usuario

1. En **Inicio**, el WiFi es un panel colapsable **Redes WiFi**, cerrado por
   defecto. Al abrirlo se dispara el primer escaneo; el subtítulo muestra la
   conexión activa.
2. Arriba, dos acciones icon-only en la misma fila: buscar redes y desconectar
   (esta última deshabilitada si no hay conexión).
3. Cada red visible muestra nombre, potencia (`%`) y seguridad
   (`WPA2`, `WPA3`, `abierta`, …).
4. Tocar una red **guardada** o **abierta** conecta directamente, sin teclear.
5. Tocar una red protegida **sin perfil** abre un popup que pide la contraseña;
   la clave solo viaja como argv a `nmcli`; Dry Devil no la guarda (el perfil
   de NetworkManager puede conservarla).
6. El único control de olvido es el tachito de cada red guardada; borra el
   perfil que NetworkManager conserva (`nmcli connection delete`). Dry Devil no
   guarda perfiles propios.
7. La lista se refresca con el botón de buscar redes; no hay sección aparte de
   perfiles ni campos inline.

## Cadena de capas

```mermaid
flowchart LR
  U["Selector de red WiFi<br/>(Inicio)"] -->|BlocBuilder| C["WifiClientCubit"]
  C -->|"scan / status / connect /<br/>disconnect / forget"| UC["Casos de uso<br/>domain/usecases"]
  UC --> S["IWifiClientService"]
  S -->|"IXxxQuery -> Result T"| R["IWifiClientRepository"]
  R --> RW["WifiClientRepository"]
  RW -->|"scan / device status /<br/>connect / disconnect / delete"| P["IProcessRunner<br/>nmcli"]
  P --> NM["NetworkManager"]
  NM -->|"perfiles del sistema"| SYS["/etc/NetworkManager/<br/>system-connections"]
  CA["IControlOperation"] --> UC
```

- `WifiClientCubit` solo guarda la lista de `WifiNetwork`, el `WifiStatus` y los
  flags de carga/ocupado/error; no arma argv ni parsea salida.
- Los casos de uso son la intención del operador (`ScanWifiNetworks`,
  `ReadWifiStatus`, `ConnectWifiNetwork`, `DisconnectWifi`, `ForgetWifi`) y
  validan precondiciones (SSID no vacío, red abierta sin clave, etc.).
- `WifiClientService` es la operación técnica atómica sobre el repositorio.
- `WifiClientRepository` es el único que ejecuta `nmcli` y mapea su salida a
  `WifiNetwork`/`WifiStatus`. No hay caja Hive.

## Comandos `nmcli`

| Operación | argv |
|---|---|
| scan | `nmcli -t -f IN-USE,SSID,BSSID,SIGNAL,SECURITY,CHAN device wifi list [ifname <iface>] --rescan yes` |
| status (equipos) | `nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status` |
| status (perfiles) | `nmcli -t -f NAME,TYPE connection show` |
| connect | `nmcli device wifi connect <ssid> [password <pass>] [ifname <iface>]` |
| disconnect | `nmcli device disconnect <iface>` |
| forget | `nmcli connection delete <connectionName>` |

Nunca se concatena un string de shell: los argumentos van como lista para que
un SSID con espacios o `;` no se interprete.

## Parseo del formato `-t`

`nmcli -t` separa campos con `:` sin escapar y escapa `:`/`\` como `\:`/`\\`.
El repositorio usa un splitter privado que desescapa en la misma pasada, así un
SSID como `Casa:5G` o un BSSID `AA\:BB\:CC\:DD\:EE\:FF` quedan en un solo campo.

- Fila de scan: `IN-USE`, `SSID`, `BSSID`, `SIGNAL`, `SECURITY`, `CHAN`.
- `IN-USE == '*'` → `inUse=true`.
- `SECURITY == '--'` o vacío → `security=''` → `isOpen=true`.
- `CHAN` no numérico → `channel=null`.
- Se ignoran líneas vacías o con SSID vacío.
- Se deduplica por `SSID+BSSID` y se conserva la señal más alta.
- `saved` compara el SSID contra los perfiles `802-11-wireless` de
  `connection show`.

## Estados

```mermaid
stateDiagram-v2
  [*] --> Initial
  Initial --> Loading: load()
  Loading --> Loaded: WifiStatus + List<WifiNetwork>
  Loading --> Failed: AppError
  Loaded --> Busy: connect / disconnect / forget / rescan
  Busy --> Loaded: éxito (refresca status y lista)
  Busy --> Loaded: fallo (se conserva el estado y se expone el error)
  Failed --> Loading: reintentar
  Loaded --> Loading: volver a abrir Inicio
```

## Errores

El repositorio nunca lanza por fallos esperados: todo se mapea a `AppError` y
se devuelve como `Failure`.

| Falla | Representación |
|---|---|
| `nmcli` no está instalado (`ProcessException`) | `CouldNotExecute('wifi_nmcli_unavailable')` |
| `nmcli device wifi list` sale ≠ 0 | `CouldNotExecute('wifi_scan_failed', details: stderr)` |
| `device status` o `connection show` sale ≠ 0 | `CouldNotExecute('wifi_status_failed', details: stderr)` |
| `device wifi connect` sale ≠ 0 (clave incorrecta, red caída) | `CouldNotExecute('wifi_connect_failed', details: stderr)` |
| `device disconnect` sale ≠ 0 | `CouldNotExecute('wifi_disconnect_failed', details: stderr)` |
| disconnect sin interfaz resoluble | `InvalidOperation('wifi_disconnect_failed')` |
| `connection delete` sale ≠ 0 | `CouldNotExecute('wifi_forget_failed', details: stderr)` |

`details` es el stderr de `nmcli` (con la clave redactada si apareciera) o el
código de salida; las excepciones inesperadas solo exponen su tipo. Nunca el
argv: la contraseña no aparece en logs ni en la UI.

## Relación con la control API

Los mismos casos de uso se exponen por `IControlOperation` en la control API
NDJSON/HTTP/WS/BT, con las acciones `wifi.scan`, `wifi.status`, `wifi.connect`,
`wifi.disconnect` y `wifi.forget`. La pantalla SDUI `wifi` y el panel embebido
en Inicio consumen esos mismos casos de uso; ninguno habla con el repositorio ni
con `nmcli`.

## Superficies

| Superficie | Entrada | Casos de uso |
|---|---|---|
| Inicio (Flutter) | `WifiClientPanel` → `WifiClientCubit` | los 5 |
| SDUI | `WifiUiScreen` (`id: wifi`) | los 5 |
| Control API | `wifi.{scan,status,connect,disconnect,forget}` | los 5 |

La clave viaja de la UI al caso de uso y de ahí a `nmcli` como argv; Dry Devil
no la guarda, no se devuelve al cliente SDUI (`field` con `value: ''`), no
aparece en el output de `wifi.connect` ni en `details` de error. NetworkManager
es la única fuente de verdad de los perfiles guardados; `wifi.forget` solo borra
el perfil del sistema y el secreto sigue en el keyring del usuario.

### App como root y ejecución como el usuario de escritorio

La app corre como root, pero las operaciones del cliente WiFi se ejecutan como
el **usuario de escritorio**. Es lo correcto: los perfiles suelen declarar
`connection.permissions: user:<name>` y su PSK vive en el keyring de ese
usuario, que root no puede leer.

El repositorio resuelve la cuenta una vez y corre cada `nmcli` (scan, status,
connect, disconnect, forget) dentro de su sesión:

- si la app ya corre como usuario normal, usa esa cuenta;
- `DRY_DEVIL_PROJECT_UID` (wrapper de desarrollo), `SUDO_UID` o `PKEXEC_UID`;
- el dueño del perfil WiFi activo (`connection.permissions`);
- la sesión gráfica activa de `loginctl`;
- el primer `/run/user/<uid>` con bus de sesión.

La ejecución usa `runuser -u <user> -- env HOME=… XDG_RUNTIME_DIR=…
DBUS_SESSION_BUS_ADDRESS=… nmcli …`, con `sudo -n -u` como fallback, y cae a
root solo si no hay sesión de usuario. Así una red guardada conecta sin pedir
la clave, desconectar y olvidar funcionan con los permisos del dueño, y el
keyring queda disponible. La clave no se guarda en Dry Devil ni se modifica el
perfil: sigue viviendo donde NetworkManager y el usuario la tenían. Si no hay
sesión (equipo headless), la conexión a una red guardada puede devolver
`wifi_secrets_required`; ahí el popup/`password` remoto sigue disponible como
último recurso.

### Entrada de la clave en el LCD

El popup de contraseña usa `DdTextField`, igual que el resto de campos de texto
de la app. En un equipo sin teclado físico la escritura depende de un teclado en
pantalla provisto por el SO; el design system todavía no incluye un
`DdTouchKeyboard` propio. Es una deuda transversal a todos los campos de texto
(sharing, vulnerabilidades), no específica de WiFi: una red guardada o abierta
se une sin teclear nada, y `wifi.connect` por SDUI/control API acepta la clave
desde un cliente remoto con teclado.
