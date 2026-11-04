# Control API de Dry Devil (v1)

Interfaz única para ejecutar operaciones de Dry Devil desde otro dispositivo.
El mismo protocolo viaja por Bluetooth o por TCP; solo cambia el transporte.

> Uso autorizado únicamente: equipos propios o con permiso explícito.

## Transportes

| Medio | Cómo llega | Estado |
|---|---|---|
| Bluetooth (SPP, canal 1) | el cliente manda el byte de modo `0x01` y luego NDJSON | v1 |
| TCP local | `127.0.0.1:8765`, NDJSON directo (`dry-devil-control.service`) | v1 |
| Wi-Fi / Ethernet | el mismo servidor en `0.0.0.0` con token | v2 |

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

## Framing

NDJSON en UTF-8: **una línea = un objeto JSON**. Línea máxima 64 KiB.
El campo `v` es la versión del protocolo (hoy `1`).

## Mensajes

### `hello`

Cliente → Pi, al conectar:

```json
{"v":1,"id":"1","type":"hello","client":"dry-devil-bt/1.0"}
```

Pi → cliente:

```json
{"v":1,"id":"1","type":"hello","protocol":"dry-devil-control","version":1,
 "device":"faci-pi-zero","modules":["nmap","system"]}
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
  ]}
]}
```

Tipos de argumento: `string`, `int`, `bool`, `enum` (con `choices`).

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

Códigos de error: `invalid_operation`, `invalid_argument`, `not_found`,
`busy`, `could_not_execute`, `unexpected`.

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

## `impactUi`

- `false` (default): la operación corre **headless**. Se ejecuta, se guarda en
  la base de datos/historial, y la UI del kiosk no cambia.
- `true`: además de ejecutarse, publica los eventos en un bus que la UI puede
  consumir. En v1 el bus existe y registra la operación; la adopción visual
  completa en la pantalla correspondiente (navegar y mostrar el progreso) es
  v2.

En ambos casos el historial registra `origin: "remote"` y el resultado.

## Concurrencia

- Una operación por conexión a la vez. Si llega otra con un `id` distinto,
  responde `{"type":"error","code":"busy"}`.
- Un escaneo Nmap a la vez en toda la app (el servicio de run rechaza con
  `busy` si ya hay uno en curso).
- Un cliente Bluetooth a la vez: `btshell` atiende una sesión RFCOMM por vez (la
  segunda espera en backlog) y el adaptador de la Pi sostiene un enlace ACL.
  Celular y portátil no pueden estar conectados simultáneamente.

## Seguridad

- v1 escucha solo en `127.0.0.1`; el único acceso remoto es por Bluetooth, que
  requiere emparejamiento.
- El pareo es **bajo demanda** (`dry-devil-pairing`): `discoverable` + agente
  root solo durante la ventana; no hay agente permanente auto-aceptando.
- v2 (Wi-Fi/Ethernet): token por archivo (`/etc/dry-devil/control.token`) y
  bind explícito en `0.0.0.0`; sin token no se atiende.
- El servidor no expone shell: solo operaciones del catálogo.

## Catálogo v1

El catálogo v1 es un **subconjunto**. La meta de campo es **alcance total**:
toda función de la app debe estar registrada y aparecer en el catálogo. Ver
[`../field-ready/overview.md`](../field-ready/overview.md).

| Módulo | Acción | Args |
|---|---|---|
| `nmap` | `scan` | `target`, `osDetection`, `extra` |
| `system` | `ping` | `count` |

Cada acción nueva se registra en el `OperationRegistry` de la app y aparece
automáticamente en el catálogo.
