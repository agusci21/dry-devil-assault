# Feature: red WiFi propia (hotspot)

## Qué es

Dry Devil puede levantar su **propio punto de acceso WiFi** con `hostapd` +
`dnsmasq`, sin depender del router del cliente. El operador lo controla desde
**Ajustes → Control remoto → Red WiFi propia**: SSID, contraseña, red oculta y
QR para unirse.

- Red local aislada: `10.42.0.1/24` (gateway y DNS en la Pi).
- DHCP de `10.42.0.10` a `10.42.0.50`, concesión de 12 h.
- WPA2-PSK (CCMP), banda 2,4 GHz con canal configurable.
- SSID **oculto por defecto** (`hidden: true`).
- Credenciales generadas con CSPRNG: SSID `DryDevil-XXXXXX` y contraseña de
  32 caracteres.
- Unit `dry-devil-hotspot.service`: se arranca **bajo demanda** y **no** se
  habilita en el arranque.

## Por qué

En campo no se puede asumir que la red del cliente permita alcanzar la Pi, ni
que haya un router disponible. El hotspot da un canal de control y de SSH
**estable y conocido**:

1. La operadora enciende la red desde el kiosco.
2. El celular escanea el QR y se une a `DryDevil-XXXXXX`.
3. La app móvil se conecta a `http://10.42.0.1:8766` (o HTTPS `8767`) con el
   token del QR de pareo.

Es útil también cuando la radio se usa para auditoría y no puede quedar asociada
a la red del cliente.

## Alcance autorizado

El hotspot es una red **local de laboratorio/campo autorizado**: no enruta a
Internet, no extiende la red del cliente y no ataca a terceros. Todo el tráfico
del AP se queda en la Pi y en los equipos que el operador conecte a ella.
Aplican las mismas reglas de uso autorizado del resto de la herramienta.

## Requisitos y límites

- `hostapd` y `dnsmasq-base` están en `Recommends` del `.deb` (`dnsmasq-base`
  aporta el binario sin el daemon del sistema); si faltan, el script falla con
  un mensaje claro y la UI muestra el error normalizado.
- La app debe correr como **root** (ADR 0003) para `ip addr`, `hostapd`,
  `dnsmasq` y `systemctl`.
- La interfaz (`wlan0` por defecto) debe soportar modo AP.
- **Una sola radio**: si `wlan0` está asociada como STA (red del cliente), no
  puede ser AP a la vez. El script **libera la interfaz automáticamente**
  (`nmcli device set wlan0 managed no`, flush de IPs, `10.42.0.1/24`) y la
  restaura al parar (`managed yes`, sin la IP). No hay que detener
  NetworkManager a mano.
- Si `dnsmasq.service` del sistema está activo, ocupa el puerto 53; el script lo
  detiene mientras el AP está arriba y lo vuelve a arrancar al parar. Detalle:
  [`../../deployment.md`](../../deployment.md).
- El hotspot **no toca** `display-autostart.timer` ni el target por defecto de
  systemd.
- El QR WiFi no sustituye al pareo de control: el primero une el equipo a la
  red; el segundo entrega host, puerto, TLS y token.

## Documentos

- [`flow.md`](flow.md) — cadena de capas, estados y errores.
- [`data-model.md`](data-model.md) — caja Hive, `hotspot.env`, unit y QR.
- [`../control-api/protocol.md`](../control-api/protocol.md) — protocolo de
  control que viaja sobre esta red.
