# Modelo de datos: red WiFi propia

Hive es NoSQL: no hay tablas ni adapters. La configuración del hotspot es **un
único documento** (map) en una caja dedicada. El archivo
`/etc/dry-devil/hotspot.env` es una **proyección derivada** para el script de
arranque, no una segunda fuente de verdad.

## Caja Hive

| Propiedad | Valor |
|---|---|
| Nombre | `dry_devil_hotspot` |
| Clave | `config` |
| Tipo del valor | `Map<String, Object?>` |
| Adaptador | No (map plano, sin `build_runner`) |
| Historial | No; se sobrescribe el documento |
| Apertura | Perezosa, dentro de `HiveHotspotStore` (nunca en UI/cubit) |

## Documento

```json
{
  "ssid": "DryDevil-A1B2C3",
  "password": "Ab3!kL9mN0pQ2rS4tU6vW8xY1zA5cE7d",
  "hidden": true,
  "enabled": false,
  "interfaceName": "wlan0",
  "channel": 6,
  "ipAddress": "10.42.0.1",
  "prefixLength": 24
}
```

| Campo | Tipo | Defecto | Reglas |
|---|---|---|---|
| `ssid` | `String` | `""` | Texto del SSID; vacío = sin configurar. |
| `password` | `String` | `""` | Frase WPA2; el script exige al menos 8 caracteres. Se guarda **verbatim** para generar `hostapd.conf`; nunca se registra en logs. |
| `hidden` | `bool` | `true` | `ignore_broadcast_ssid=1` cuando es `true`. |
| `enabled` | `bool` | `false` | Último estado solicitado. La verdad runtime es `HotspotStatus.running`. |
| `interfaceName` | `String` | `"wlan0"` | Interfaz usada por `hostapd`/`dnsmasq`. |
| `channel` | `int` | `6` | 2,4 GHz, `1..14`; fuera de rango cae a `6`. |
| `ipAddress` | `String` | `"10.42.0.1"` | Gateway/DNS que se muestra al cliente. |
| `prefixLength` | `int` | `24` | `1..32`; fuera de rango cae a `24`. |

`HotspotConfig.fromMap` es tolerante: un documento ausente o con tipos
incorrectos no lanza; cada campo cae a su defecto. `hasCredentials` es
`ssid.isNotEmpty && password.isNotEmpty`.

## `/etc/dry-devil/hotspot.env` (derivado)

El repositorio lo escribe **antes** de `systemctl start` y le aplica `chmod 600`.
Las claves se emiten con comillas simples y se escapa `'` como `'\''`, porque el
script POSIX lo carga con `.`:

```sh
SSID='DryDevil-A1B2C3'
PASSWORD='Ab3!kL9mN0pQ2rS4tU6vW8xY1zA5cE7d'
HIDDEN='1'
CHANNEL='6'
IFACE='wlan0'
```

| Clave | Origen | Notas |
|---|---|---|
| `SSID` | `config.ssid` | Obligatoria. |
| `PASSWORD` | `config.password` | Obligatoria; mínimo 8 caracteres (lo valida el script). |
| `HIDDEN` | `config.hidden` | `1` oculto, `0` visible. |
| `CHANNEL` | `config.channel` | 2,4 GHz. |
| `IFACE` | `config.interfaceName` | Interfaz del AP. |

`ipAddress`/`prefixLength` se persisten y se usan en la UI/QR, pero **hoy no se
escriben** en el `.env`: el script usa `IP=10.42.0.1` y `PREFIX=24` por defecto.
Si se cambian esos campos en el futuro, hay que propagarlos al runtime.

## Script y unit

`/usr/local/sbin/dry-devil-hotspot` (`start|stop|status`):

- Carga `hotspot.env` (o `DRY_DEVIL_HOTSPOT_ENV`); falla si faltan SSID o
  PASSWORD, si la contraseña mide menos de 8 o si faltan `hostapd`, `dnsmasq` o
  `ip`.
- Escribe `hostapd.conf` y `dnsmasq.conf` en `/run/dry-devil/hotspot` (`0700`,
  `umask 077`): WPA2-PSK/CCMP, `hw_mode=g`, `wmm_enabled=1` y
  `ignore_broadcast_ssid=1` si `HIDDEN=1`.
- Asigna `10.42.0.1/24` a la interfaz y levanta `hostapd` + `dnsmasq`; el DHCP
  reparte `10.42.0.10..10.42.0.50` con gateway/DNS en `10.42.0.1`.
- `stop` mata ambos procesos y retira la IP. `status` devuelve 0 solo si ambos
  PID están vivos.
- **Nunca** toca `display-autostart.timer` ni el target por defecto de systemd.

`dry-devil-hotspot.service`:

| Propiedad | Valor |
|---|---|
| `Type` | `forking` |
| `RemainAfterExit` | `yes` |
| `ExecStart` | `/usr/local/sbin/dry-devil-hotspot start` |
| `ExecStop` | `/usr/local/sbin/dry-devil-hotspot stop` |
| `TimeoutStartSec` / `TimeoutStopSec` | `30` |
| `After` | `network.target` |
| Estado de instalación | **No habilitada**; la app usa solo `start`/`stop` |

## QR WiFi

El panel muestra el QR para unirse a la red. Formato estándar:

```text
WIFI:T:WPA;S:<ssid>;P:<password>;H:<true|false>;;
```

Ejemplo visible:

```text
WIFI:T:WPA;S:DryDevil-A1B2C3;P:Ab3!kL9mN0pQ2rS4tU6vW8xY1zA5cE7d;H:false;;
```

Ejemplo oculto (defecto):

```text
WIFI:T:WPA;S:DryDevil-A1B2C3;P:Ab3!kL9mN0pQ2rS4tU6vW8xY1zA5cE7d;H:true;;
```

- Se escapan `\`, `;`, `,`, `:` y `"` con una barra invertida dentro de `S` y
  `P`. Ejemplo: `Mi;Red` → `Mi\;Red`.
- `H` sigue a `hidden`; **ocultar el SSID no es una medida de seguridad**, solo
  evita que aparezca en el escaneo.
- El QR WiFi **no** contiene el token de control.

## QR de control

El QR de pareo se muestra en **Ajustes → API por WiFi** y es distinto del QR
WiFi:

```text
drydevil://pair?v=1&host=10.42.0.1&port=8766&tls=0&token=<token>
```

- Con HTTPS: `port=8767&tls=1`.
- El token se añade solo si la autenticación está activa y hay token guardado.
- El cliente puede aceptar también `http(s)://…?token=…` o
  `ws(s)://…/v1/control/ws?token=…`.
- Contrato completo: [`../control-api/protocol.md`](../control-api/protocol.md).

## Rotación

- **Regenerar credenciales** crea un SSID nuevo (`DryDevil-` + 6 caracteres) y
  una contraseña de 32 caracteres con `Random.secure`. Garantiza al menos una
  mayúscula, una minúscula, un dígito y un símbolo, y mezcla el resto.
- La contraseña evita `;`, `,`, `:`, `"`, `\` y espacios para no romper el QR ni
  `hostapd.conf`.
- Si el AP estaba activo, se detiene y se vuelve a arrancar: **los clientes se
  desconectan** y deben escanear el QR nuevo.
- No hay historial de credenciales: se sobrescribe `config`. El QR del panel se
  actualiza al terminar.
- La rotación del **token** de control es independiente (Ajustes → API por
  WiFi → Regenerar token).

## Seguridad

- Red local aislada `10.42.0.1/24`; no hay routing a Internet ni a la red del
  cliente.
- SSH queda disponible solo si `ssh.service` está activo; el panel lo detecta y
  avisa. Acceso esperado: `ssh <usuario>@10.42.0.1`.
- Contraseña de 32 caracteres, WPA2 y `hotspot.env` en `0600`.
- **Una sola radio**: AP y STA son excluyentes. Si la interfaz está asociada a
  una red, hay que liberarla antes de levantar el hotspot.
- No se toca el timer de pantalla ni el arranque gráfico. Ver
  [`../../deployment.md`](../../deployment.md).
