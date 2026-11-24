# Control API de Dry Devil (v1)

Interfaz única para ejecutar operaciones de Dry Devil desde otro dispositivo.
El mismo protocolo NDJSON viaja por Bluetooth, por TCP local y por HTTP/WebSocket;
solo cambia el transporte.

> Uso autorizado únicamente: equipos propios o con permiso explícito.

## Transportes

| Medio | Cómo llega | Estado |
|---|---|---|
| Bluetooth (SPP, canal 1) | el cliente manda el byte de modo `0x01` y luego NDJSON | v1 + handshake de dispositivo |
| TCP local | `127.0.0.1:8765`, NDJSON directo (`dry-devil-control.service`) | v1 + handshake de dispositivo |
| HTTP/WS (WiFi) | `0.0.0.0:8766` (HTTP) o `0.0.0.0:8767` (HTTPS), token opcional | v1, opt-in + handshake de dispositivo |

El servidor HTTP/WS se activa desde **Ajustes → API por WiFi**; está apagado por
defecto. Levanta **un solo listener**: si **HTTPS** está activo usa `8767`, si no
usa `8766`. No escucha ambos puertos a la vez.

En la **Raspberry Pi** el dueño del listener es `dry-devil-control.service`
(root, mismo Hive que el kiosco). La app **no bindea**: al guardar Ajustes hace
`systemctl restart dry-devil-control` y sondea el puerto para confirmar que el
daemon tomó la configuración; así se evita `EADDRINUSE`. Si la unit no existe,
el restart falla o el puerto no responde, la app cae a bindear in-process (caso
normal en desktop/x86). El servicio headless de `127.0.0.1:8765` y el listener
HTTP/WS viven en el mismo daemon en la Pi y pueden convivir.

### Byte de modo (Bluetooth)

El daemon de la Pi (`scripts/bt/btshell.py`) lee el primer byte de la conexión:

| Primer byte | Modo |
|---|---|
| `0x01` | control: puentea el socket a `127.0.0.1:8765` |
| `0x00` | TTY: descarta el byte y arranca la shell |
| cualquier otro | TTY: arranca la shell y reenvía ese byte como primera tecla |

Los clientes TTY existentes (Serial Bluetooth Terminal, etc.) no mandan byte y
siguen funcionando igual.

El daemon espera hasta **6 s** (`MODE_TIMEOUT`) el primer byte: en un enlace
RFCOMM recién pareado el `0x01` puede tardar y un timeout corto abriría la shell
TTY. El cliente de control debe esperar el catálogo al menos **15 s**.

## Endpoints HTTP

| Método | Ruta | Auth | Respuesta |
|---|---|---|---|
| `GET` | `/v1/health` | no | JSON de estado (no abre sesión de control) |
| `GET` | `/v1/control/ws` | sí | upgrade a WebSocket; un frame de texto = una línea NDJSON |
| `POST` | `/v1/control` | sí | `application/x-ndjson` en streaming; el body es NDJSON |

Cualquier otra ruta o método responde `404` con
`{"v":1,"type":"error","code":"not_found","message":"not_found"}`.

### `GET /v1/health`

No requiere token y no consume al cliente de control:

```json
{"status":"ok","service":"dry-devil-control","version":1,"tls":false}
```

`tls` refleja si el listener actual usa HTTPS.

### `GET /v1/control/ws`

Tras el upgrade, **cada frame de texto es una línea NDJSON** exactamente igual a
la que viaja por TCP. El servidor responde con frames de texto (sin salto de
línea final obligatorio; el emisor añade uno). Los frames binarios se ignoran.

```bash
websocat -H 'Authorization: Bearer <token>' \
  'ws://10.42.0.1:8766/v1/control/ws?token=<token>'
```

```text
{"v":1,"id":"1","type":"hello","client":"dry-devil-mobile/1.0"}
{"v":1,"id":"2","type":"catalog"}
{"v":1,"id":"3","type":"ping"}
```

El WebSocket es el transporte recomendado para operaciones largas: la respuesta
llega en vivo y se puede cerrar el socket para cancelar la operación activa.

### `POST /v1/control`

El body es NDJSON (una o más líneas). La respuesta se devuelve con
`Content-Type: application/x-ndjson` y `bufferOutput=false`, así que cada línea
de respuesta se envía en cuanto se produce.

El servidor consume **todo** el body antes de esperar a las operaciones, porque
la capa HTTP no entrega la respuesta mientras quede body pendiente. Para
progreso interactivo o cancelaciones oportunas, usá el WebSocket.

```bash
curl -N -sS http://10.42.0.1:8766/v1/control \
  -H 'Authorization: Bearer <token>' \
  -H 'Content-Type: application/x-ndjson' \
  --data-binary $'{"v":1,"id":"1","type":"hello"}\n{"v":1,"id":"2","type":"catalog"}\n'
```

Con TLS y certificado autofirmado, añadí `--cacert` o `-k` solo en una red de
confianza:

```bash
curl -N -sS --cacert /etc/dry-devil/tls/cert.pem https://10.42.0.1:8767/v1/control \
  -H 'Authorization: Bearer <token>' \
  -H 'Content-Type: application/x-ndjson' \
  --data-binary $'{"v":1,"id":"1","type":"ping"}\n'
```

## Autenticación

Hay **dos capas**:

1. **Dispositivo de confianza (obligatoria en NDJSON).** Toda sesión de control
   debe completar el handshake Ed25519 descripto abajo. Sin él, el servidor
   responde `control_untrusted` y cierra la sesión tras tres fallos. Aplica a
   TCP `8765`, WebSocket/POST y al puente Bluetooth.
2. **Token compartido (HTTP/WS opcional).** Si **Exigir token** está activo, el
   token sigue protegiendo las rutas que no son de control (por ejemplo
   `artifacts`). En `/v1/control` y `/v1/control/ws`, un dispositivo ya
   vinculado puede autenticarse con el handshake firmado sin token; el token
   que venga en cabecera o query se sigue aceptando.

- Cabecera preferida: `Authorization: Bearer <token>`.
- Alternativa para navegador/WebSocket: `?token=<token>` en la query.
- Solo `GET /v1/health` queda fuera de autenticación.
- Token ausente o incorrecto en una ruta que lo exige: `401` con
  `{"v":1,"type":"error","code":"unauthorized","message":"unauthorized"}`.
- El token lo genera la app con CSPRNG (32 bytes → 43 caracteres base64url) y se
  puede **regenerar** desde Ajustes. El QR de pareo lo incluye.
- **Exigir token** se puede desactivar en Ajustes. El handshake de dispositivo
  se aplica igual: desactivar el token no abre el control a equipos no
  vinculados.
- El token en query puede quedar en logs, historial o proxies. Preferí la
  cabecera cuando el cliente lo permita.

### Autenticación por dispositivo

El primer `hello` sin `auth` recibe un desafío:

```json
{"v":1,"id":"1","type":"auth.challenge","nonce":"<base64 32 B>","expires_in":120}
```

El cliente responde un `hello` con `auth`:

```json
{"v":1,"id":"2","type":"hello","client":"dry-devil-client/2.0",
 "auth":{"schema_version":1,"device_id":"ddc-0123456789ab",
         "client":"dry-devil-client/2.0","nonce":"<base64 32 B>",
         "signature":"<base64 64 B>"}}
```

La firma Ed25519 cubre, con separador `0x0A` entre dominio y JSON canónico
(claves ordenadas, sin espacios):

```text
DD-CONTROL-AUTH-v1\n
{"challenge":"<nonce del servidor>","client":"dry-devil-client/2.0",
 "device_id":"ddc-0123456789ab","nonce":"<nonce del cliente>",
 "schema_version":1}
```

El servidor busca el `device_id` en `trusted_devices`, valida la firma con su
`public_key` y responde:

```json
{"v":1,"id":"2","type":"hello","protocol":"dry-devil-control","version":1,
 "device":"faci-pi-zero","modules":["nmap","system"],"trusted":true,
 "role":"client",
 "auth":{"schema_version":1,"device_id":"<servidor>",
         "challenge":"<nonce del servidor>","client_nonce":"<nonce del cliente>",
         "signature":"<base64 64 B>"}}
```

El ACK se firma con `DD-CONTROL-AUTH-ACK-v1` sobre
`{schema_version, device_id, challenge, client_nonce}`. El cliente debe
verificarlo con la clave pública que guardó al parear; si no coincide, no debe
enviar operaciones. Cualquier mensaje distinto de `hello` antes del handshake recibe
`control_untrusted`. La conexión que no completa el handshake se cierra a los
**30 s** para no retener el único slot de control; el challenge emitido vale
**120 s** para reintentos dentro de esa ventana.

Un equipo con `role: client` no ve ni ejecuta `trusted_devices`: el módulo se
omite del `hello`/`catalog`, `execute` y `ui.open`/`ui.navigate` responden
`control_forbidden`, y la pantalla SDUI se descarta aunque el servidor intente
empujarla.

El pareo que crea el registro se describe en
[`../trusted-devices/client-pairing.md`](../trusted-devices/client-pairing.md).

## TLS

- HTTPS se sirve con un certificado **autofirmado** en
  `/etc/dry-devil/tls/cert.pem` y `/etc/dry-devil/tls/key.pem`.
- Si faltan, se generan la primera vez con `openssl` (RSA 2048, 825 días,
  `CN=dry-devil`, SAN `DNS:dry-devil`, `IP:10.42.0.1`, `IP:127.0.0.1`).
- El cliente debe aceptar explícitamente el certificado o fijar su huella. La
  Pi no publica una CA: no lo uses en redes no confiables ni contra hosts que no
  sean la Pi.

## Un cliente de control a la vez (HTTP/WS)

El servidor HTTP/WS admite **un solo cliente de control simultáneo**, contando
POST y WebSocket. Si ya hay una sesión activa, la segunda petición recibe
`409 Conflict` con una línea NDJSON:

```json
{"v":1,"type":"error","code":"busy","message":"busy"}
```

Los mensajes y códigos de error son los mismos que por Bluetooth o TCP. El
cierre de la sesión (socket o respuesta POST) cancela la operación activa.

## Pareo por QR

La app muestra un QR con esta URI:

```text
drydevil://pair?v=1&host=<ip>&port=<puerto>&tls=<0|1>&token=<token>
```

Ejemplo HTTP:

```text
drydevil://pair?v=1&host=10.42.0.1&port=8766&tls=0&token=AbC123...
```

Ejemplo HTTPS:

```text
drydevil://pair?v=1&host=10.42.0.1&port=8767&tls=1&token=AbC123...
```

- `host` es la **IP real** del equipo, resuelta con `ILocalAddressSource`:
  prefiere `10.42.0.1` (hotspot/USB) y, si no existe, la primera IPv4 no
  link-local. No se usa `127.0.0.1` en el QR.
- `port` es el puerto real del listener (`8766` o `8767`).
- `tls=1` obliga a `https`/`wss`; el cliente debe aceptar el certificado
  autofirmado.
- `token` se omite si la autenticación está desactivada.

El cliente móvil también acepta `http(s)://host:port?token=…` y
`ws(s)://host:port/v1/control/ws?token=…`.

## Framing

NDJSON en UTF-8: **una línea = un objeto JSON**. Línea máxima 64 KiB.
El campo `v` es la versión del protocolo (hoy `1`).

## Mensajes

### `hello`

Cliente → Pi, al conectar:

```json
{"v":1,"id":"1","type":"hello","client":"dry-devil-bt/1.0"}
```

Si el servidor tiene gate de confianza (siempre en producción), responde
`auth.challenge` y el cliente debe reintentar el `hello` con `auth` (ver
[Autenticación por dispositivo](#autenticación-por-dispositivo)). El `hello`
final incluye `trusted`, `role` y el ACK firmado:

```json
{"v":1,"id":"2","type":"hello","protocol":"dry-devil-control","version":1,
 "device":"faci-pi-zero","modules":["nmap","system"],"trusted":true,
 "role":"client","auth":{"schema_version":1,"device_id":"...","challenge":"...",
 "client_nonce":"...","signature":"..."}}
```

### `catalog`

```json
{"v":1,"id":"2","type":"catalog"}
```

```json
{"v":1,"id":"2","type":"catalog","modules":[
  {"id":"nmap","label":"Nmap","actions":[
    {"id":"scan","label":"Escaneo de red","arguments":[
      {"name":"target","label":"Objetivo (IP o CIDR)","type":"string",
       "required":true,"default":"192.168.1.0/24"},
      {"name":"osDetection","label":"Detección de SO","type":"bool","default":false},
      {"name":"extra","label":"Argumentos extra","type":"string","default":""}
    ]}
  ]},
  {"id":"system","label":"Sistema","actions":[
    {"id":"ping","label":"Prueba de enlace","arguments":[
      {"name":"count","label":"Paquetes","type":"int","default":3,"min":1,"max":10}
    ]}
  ]},
  {"id":"field","label":"Servicios del equipo","actions":[
    {"id":"data_port","label":"Puerto de datos USB","arguments":[
      {"name":"mode","label":"Modo","type":"enum","required":true,
       "choices":["gadget","host"]}
    ]}
  ]}
]}
```

Tipos de argumento: `string`, `int`, `bool`, `enum` (con `choices`) y `mac`.
`mac` es un `string` con formato `aa:bb:cc:dd:ee:ff` (seis pares hex separados
por `:`); el servidor lo valida con esa misma expresión y rechaza la MAC todo
ceros (`00:00:00:00:00:00`) porque no es un BSSID/cliente utilizable. No acepta
`aa-bb-cc-dd-ee-ff` ni el formato sin separadores. Hoy lo usan `bssid` y
`client` de `dos.start`; `client` vacío significa "todos los clientes" y un
`bssid` obligatorio vacío es inválido. Un cliente que no conozca `mac` puede
tratarlo como `string`: la validación real ocurre en la Pi y un valor inválido
devuelve `error invalid_operation` con el código `dos_invalid_bssid` o
`dos_invalid_client`.

### `dos.capabilities`

`execute` con `{"module":"dos","action":"capabilities"}` responde en `result` con
un snapshot aditivo. Campos estables:

| Campo | Tipo | Uso |
|---|---|---|
| `isRoot` | bool | La app corre como root. |
| `tools` | objeto | `{binario: {installed, version?}}`. |
| `interfaces` | string[] | Interfaces de red generales. |
| `monitorInterfaces` | string[] | Interfaces ya en modo monitor. |
| `wirelessInterfaces` | objeto[] | `{name, type, phy?, channel?, frequencyMhz?}`; `type` es `managed`, `monitor` u `other`. |
| `monitorableInterfaces` | string[] | Interfaces `managed` que el gestor puede pasar a monitor. |
| `wirelessInterfaceOptions` | string[] | Opciones válidas para `interface` en técnicas inalámbricas (monitorables primero, luego las que ya están en monitor). |
| `iwAvailable` | bool | `iw` pudo ejecutarse durante el probe. |
| `wirelessUnavailableReason` | string o null | Motivo accionable cuando no hay interfaz inalámbrica; `null` si se puede iniciar. |
| `activeSessionId` | string o null | Sesión DoS activa. |
| `techniques` | objeto[] | Catálogo con `params`, `available` y `reason`. |

El cliente debe distinguir las interfaces `managed` de las `monitor` con
`wirelessInterfaces[].type` (o `monitorableInterfaces`) y mostrar
`wirelessUnavailableReason` cuando `wirelessInterfaceOptions` esté vacío.

### `execute`

```json
{"v":1,"id":"3","type":"execute","module":"nmap","action":"scan",
 "arguments":{"target":"192.168.54.0/24","osDetection":true},
 "impactUi":false}
```

Respuesta inmediata:

```json
{"v":1,"id":"3","type":"accepted"}
```

Salida en vivo (cero o más):

```json
{"v":1,"id":"3","type":"output","stream":"stdout","data":"Starting Nmap...\n"}
{"v":1,"id":"3","type":"progress","percent":40,"message":"Descubriendo hosts"}
```

Fin:

```json
{"v":1,"id":"3","type":"result","status":"ok","exitCode":0,
 "data":{"hosts":3,"reportId":"..."}}
```

o

```json
{"v":1,"id":"3","type":"error","code":"invalid_operation",
 "message":"target inválido"}
```

Códigos de error: `invalid_message`, `invalid_operation`, `invalid_argument`,
`not_found`, `busy`, `could_not_execute`, `unauthorized`, `unexpected`.

### `cancel`

```json
{"v":1,"id":"4","type":"cancel","target":"3"}
```

```json
{"v":1,"id":"4","type":"cancelled","target":"3"}
```

### `ping`

```json
{"v":1,"id":"5","type":"ping"}
{"v":1,"id":"5","type":"pong"}
```

## UI remota (Remote UI v1)

La control API también puede transportar pantallas declarativas para
`dry_devil_client`. Es **aditivo**: el catálogo de acciones sigue funcionando
igual y un cliente viejo lo ignora.

- `hello` agrega `capabilities: ["ui"]` y `ui.screens`.
- El cliente pide una pantalla con `ui.open`, manda interacciones con
  `ui.event` y libera el control con `ui.close`.
- La Pi responde `ui.screen` (árbol completo) o `ui.patch` (cambio incremental).
- Hay **un solo dueño de UI** a la vez; el segundo cliente recibe `busy`.
- El estado de la pantalla sobrevive a la desconexión (5 min o hasta que
  termine la operación en curso). No se refleja en el kiosco.

```text
C: {"v":1,"id":"2","type":"ui.open","screen":"nmap"}
S: {"v":1,"id":"2","type":"ui.screen","screen":{"id":"nmap","revision":1,"root":{...}}}
C: {"v":1,"id":"3","type":"ui.event","screen":"nmap","revision":1,"node":"next","event":"press"}
S: {"v":1,"id":"3","type":"ui.screen","screen":{"id":"nmap","revision":2,"root":{...}}}
S: {"v":1,"id":"3","type":"ui.patch","screen":"nmap","revision":3,"ops":[...]}
```

El contrato de nodos, acciones y parches está en
[`../remote-ui/schema.md`](../remote-ui/schema.md). La implementación actual
cubre **Nmap**; Home/System y el resto de módulos quedan pendientes.

## Flujo WebSocket completo

```mermaid
sequenceDiagram
  participant C as Cliente
  participant H as ControlHttpServer
  participant S as ControlSession
  participant R as OperationRegistry
  C->>H: GET /v1/control/ws?token=…<br/>Authorization: Bearer …
  alt token inválido
    H-->>C: 401 unauthorized
  else cliente ya activo
    H-->>C: 409 busy
  else autorizado y libre
    H->>H: upgrade a WebSocket
    C->>S: {"type":"hello"}
    S-->>C: hello (protocol, version, modules)
    C->>S: {"type":"catalog"}
    S-->>C: catalog
    C->>S: {"type":"execute",…}
    S->>R: find(module, action)
    S-->>C: accepted
    R-->>S: output / progress (varias líneas)
    S-->>C: result o error
    C->>S: cerrar socket
    S->>S: cancelar operación activa
  end
```

## `impactUi`

- `false` (default): la operación corre **headless**. Se ejecuta, se guarda en
  la base de datos/historial, y la UI del kiosk no cambia.
- `true`: además de ejecutarse, publica los eventos en un bus que la UI puede
  consumir. Hoy el bus existe y registra la operación; la adopción visual
  completa en la pantalla correspondiente (navegar y mostrar el progreso) sigue
  pendiente.

En ambos casos el historial registra `origin: "remote"` y el resultado.

## Concurrencia

- Una operación por sesión a la vez. Si llega otra con un `id` distinto,
  responde `{"type":"error","code":"busy"}`.
- Un escaneo Nmap a la vez en toda la app (el servicio de run rechaza con
  `busy` si ya hay uno en curso).
- Un cliente Bluetooth a la vez: `btshell` atiende una sesión RFCOMM por vez (la
  segunda espera en backlog) y el adaptador de la Pi sostiene un enlace ACL.
  Celular y portátil no pueden estar conectados simultáneamente.
- **Un cliente HTTP/WS a la vez** (POST o WebSocket); el segundo recibe
  `409 busy`. El cierre de la sesión cancela la operación activa.

## Seguridad

- El servicio headless escucha solo en `127.0.0.1:8765`; el acceso remoto por
  Bluetooth requiere emparejamiento **y** el handshake de dispositivo. El
  puente `btshell.py` no distingue el origen: quien llega al puerto local debe
  firmar el `hello`.
- El listener HTTP/WS es **opt-in** y se bindea en `0.0.0.0`. En la Pi lo sirve
  `dry-devil-control.service`; la app solo lo configura/reinicia. El gate de
  dispositivo se aplica aunque el token esté desactivado, así que un equipo no
  vinculado no puede ejecutar el catálogo.
- El token se genera con CSPRNG, se puede regenerar y se puede desactivar. No se
  escribe en logs. El handshake no usa el token: usa la identidad Ed25519 del
  dispositivo vinculado.
- HTTPS usa certificado autofirmado: aporta cifrado, no autenticación de la Pi
  ante un atacante con MITM. En campo, usá el hotspot propio o una red
  autorizada.
- El pareo es **bajo demanda** (`dry-devil-pairing`): `discoverable` + agente
  root solo durante la ventana; no hay agente permanente auto-aceptando.
- El servidor no expone shell: solo operaciones del catálogo.
- El hotspot y la red de control se describen en
  [`../wifi-hotspot/overview.md`](../wifi-hotspot/overview.md).

## Catálogo v1

El catálogo v1 es un **subconjunto**. La meta de campo es **alcance total**:
toda función de la app debe estar registrada y aparecer en el catálogo. Ver
[`../../deployment.md`](../../deployment.md).

| Módulo | Acción | Args |
|---|---|---|
| `nmap` | `scan` | `target`, `osDetection`, `extra` |
| `system` | `ping` | `count` |
| `field` | `data_port` | `mode` (`gadget` o `host`, enum) |
| `wifi` | `scan` | `interface` (opcional) |
| `wifi` | `status` | `interface` (opcional) |
| `wifi` | `connect` | `ssid` (requerido), `password` (opcional), `interface` (opcional) |
| `wifi` | `disconnect` | `interface` (opcional) |
| `wifi` | `forget` | `connection` (requerido) |

`field.data_port` cambia el uso del único puerto USB de datos de la Pi. Responde
con `{"mode":"gadget|host","reboot_required":true}`; el cambio de modo **requiere
reiniciar** el equipo para tomar efecto. En equipos que no exponen un único
puerto de datos la acción falla (`could_not_execute`/`invalid_operation`) y el
cliente debe mostrar el error.

Cada acción nueva se registra en el `OperationRegistry` de la app y aparece
automáticamente en el catálogo.
