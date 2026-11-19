# Modelo de datos: cliente WiFi

## Sin persistencia propia

Dry Devil **no abre ninguna caja Hive** para esta feature y no escribe archivos
de configuración. No hay `data-model` con colecciones ni documentos porque no
existe dato propio que guardar.

- El **perfil de la red** (SSID, seguridad, clave, IP, prioridad) lo conserva
  **NetworkManager** en `/etc/NetworkManager/system-connections/`. Dry Devil
  solo lo lista (`nmcli connection show`) y lo borra
  (`nmcli connection delete`).
- La **contraseña no se guarda en Dry Devil**: se pasa como argv a
  `nmcli device wifi connect <ssid> password <pass>`. NetworkManager conserva
  el perfil y su secreto (keyring del usuario dueño o almacén del sistema);
  Dry Devil no lo modifica. No se escribe en Hive, ni en logs (el redactor
  enmascara `password` y `wifi-sec.psk`), ni en los `details` de un error.
- La **red activa** y la **lista de redes visibles** son lecturas efímeras de
  `nmcli`; se recalculan en cada `load()`.
- Conectar u olvidar una red no crea estado en Dry Devil: el efecto vive en
  NetworkManager y se observa releyendo `readWifiStatus()`.

## Entidades en memoria (efímeras)

```mermaid
classDiagram
  class WifiNetwork {
    +String ssid
    +String bssid
    +int signal
    +String security
    +int? channel
    +bool inUse
    +bool saved
    +bool isOpen
  }
  class WifiStatus {
    +String? interfaceName
    +String? ssid
    +bool connected
    +String? ipAddress
    +List~String~ savedConnections
  }
  WifiStatus --> WifiNetwork : savedConnections ⊇ ssid
```

Ninguna de las dos se serializa ni se guarda: son `Equatable` inmutables que
viven solo en el estado de presentación (cubit) y en la respuesta de la control
API mientras dura la petición.

### `WifiNetwork`

| Campo | Tipo | Origen | Reglas |
|---|---|---|---|
| `ssid` | `String` | `SSID` del scan | Vacío = red oculta; esas filas se descartan. |
| `bssid` | `String` | `BSSID` del scan | Un AP por fila; el SSID puede repetirse en varios BSSID. |
| `signal` | `int` | `SIGNAL` | Porcentaje `0..100`; se satura al rango. |
| `security` | `String` | `SECURITY` | `WPA2`, `WPA2 WPA3`, …; `''` (o `--`) = abierta. |
| `channel` | `int?` | `CHAN` | `null` si `nmcli` no lo informa. |
| `inUse` | `bool` | `IN-USE` | `true` cuando la fila trae `*`. |
| `saved` | `bool` | `connection show` | `true` si ya existe un perfil con ese SSID. |

`isOpen` es `security.isEmpty`. La deduplicación por `SSID+BSSID` conserva la
señal más alta.

### `WifiStatus`

| Campo | Tipo | Origen | Reglas |
|---|---|---|---|
| `interfaceName` | `String?` | `device status` | Interfaz WiFi conectada, o la pedida en el query. |
| `ssid` | `String?` | `CONNECTION` | `null` cuando el estado es `disconnected` o `--`. |
| `connected` | `bool` | `STATE` | `true` solo con `STATE == connected`. |
| `ipAddress` | `String?` | — | Reservado: el status por `nmcli` no la resuelve y queda `null`. |
| `savedConnections` | `List<String>` | `connection show` | Perfiles de tipo `802-11-wireless`, en el orden de `nmcli`. |

`savedConnections` es una **copia** del nombre de los perfiles del sistema; no
contiene claves y no se puede usar para reconectar sin volver a pedir la
contraseña.

## Alternativa descartada

Guardar perfiles y contraseñas en Hive se descartó: duplicaría la fuente de
verdad de NetworkManager, mantendría secretos en reposo en la app y rompería la
regla de que la clave solo vive en el argv de `nmcli`.
