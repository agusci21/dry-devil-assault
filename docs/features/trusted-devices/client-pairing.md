<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Feature: vinculación de un Dry Devil Client

> **Estado:** implementado. El cliente se vincula por WiFi al puerto de
> confianza (`8768`), recibe rol `client` en el servidor y solo entonces puede
> abrir SDUI/headless u operaciones. Todo canal de control exige un handshake
> Ed25519 firmado.

## Alcance

- Restringir las conexiones de control (TCP `8765`, HTTP/WS `8766`/`8767` y el
  puente Bluetooth de `btshell.py`) a dispositivos **ya vinculados**.
- Vincular el cliente companion (`dry_devil_client`) con el mismo protocolo
  Ed25519+SAS que usan dos Dry Devil, declarando `initiator_role: "client"`.
- Persistir el rol en el servidor (`TrustedDevice.role`) y aplicar restricciones
  de catálogo/SDUI a las sesiones `client`.
- Mantener la asimetría: el cliente pide, el servidor ejecuta y manda. El
  cliente no expone un servidor de confianza (`initiator_endpoints: []`) y no
  recibe órdenes del servidor fuera de las respuestas NDJSON.

Fuera de alcance de esta entrega:

- Pareo por Bluetooth desde el cliente. El puente de confianza usa RFCOMM canal
  `2` y el plugin Android del cliente abre el SPP UUID del canal `1`. Se deuda
  como **P25**.
- Gate criptográfico del canal TTY de `btshell.py` (byte `0x00`). La UI del
  cliente exige vínculo antes de ofrecer Terminal, pero el servicio de shell no
  verifica identidad; también queda en **P25**.

## Flujo

```mermaid
sequenceDiagram
  participant C as Dry Devil Client
  participant S as Servidor (trust :8768)
  participant U as Operador del servidor
  participant K as Control API (:8765/:8766)

  C->>S: POST /trust/pairing/request (Ed25519, rol client, endpoints [])
  S->>U: solicitud pendiente + SAS
  U->>S: confirma el SAS localmente
  C->>S: POST /trust/pairing/confirm (mismo reintento hasta local_confirm)
  S-->>C: accept + confirm firmados
  C->>C: guarda TrustedServer (device_id, public_key, host, BT MAC)
  Note over S: TrustedDevice.role = client
  C->>K: hello (sin auth)
  K-->>C: auth.challenge (nonce 32 B, TTL 120 s)
  C->>K: hello + auth (Ed25519 sobre challenge/device/client/nonce)
  K-->>C: hello + auth ACK firmado + role
  C->>C: verifica la firma del servidor con la public_key pareada
  C->>K: catalog / execute / ui.*
```

## Handshake de control

El detalle de wire está en
[`../control-api/protocol.md`](../control-api/protocol.md#autenticación-por-dispositivo).
Resumen:

- El servidor responde al primer `hello` sin `auth` con `auth.challenge`.
- El cliente firma `DD-CONTROL-AUTH-v1` sobre
  `{schema_version, challenge, device_id, client, nonce}` con su semilla
  Ed25519 y manda un `hello` con `auth`.
- El servidor busca el `TrustedDevice` por `device_id`, verifica la firma y
  responde un `hello` con `auth` firmado con `DD-CONTROL-AUTH-ACK-v1`.
- El cliente verifica ese ACK con la clave pública que guardó al parear. Sin
  esa verificación no muestra el `hello` ni envía operaciones.
- Tres fallos de autenticación cierran la sesión. El challenge expira a los
  120 s y se regenera. La conexión completa tiene una ventana de **30 s** para
  terminar el handshake; si no, se cierra y libera el slot de control HTTP/WS.

## Descubrimiento mDNS

El `TrustedDevicesBundle` publica `_drydevil._tcp` con `avahi-publish-service`
cuando el servidor de confianza arranca y lo retira al parar. El anuncio lleva
el puerto real del trust server y el TXT `version=1`; no expone `device_id`,
MAC ni IP. Si el binario o `avahi-daemon` no están, solo se loguea
`mdns_publish_unavailable` y el servidor sigue sirviendo por HTTP/BT.

El cliente descubre con `bonsoir` y muestra los anuncios en
**Vinculaciones → Descubiertos**; **Vincular** precarga host y puerto. El alta
manual y el QR siguen disponibles para redes con multicast bloqueado. El
paquete `.deb` recomienda `avahi-utils` (no lo exige) para no romper
instalaciones mínimas; sin él no hay anuncio.

## Rol `client`

- El servidor persiste `role: client` en Hive (`trusted_devices`).
- El `hello` y el `catalog` omiten el módulo `trusted_devices`.
- `execute` sobre `trusted_devices` responde `control_forbidden`.
- `ui.open`/`ui.navigate` a `trusted_devices` responde `control_forbidden`.
- Los `ui.screen`/`ui.patch` de esa pantalla se descartan y el `nav` lateral se
  filtra antes de llegar al cliente.
- Un peer Dry Devil antiguo (sin `initiator_role`) se guarda como `peer` y
  conserva el catálogo completo.
- Un registro legacy sin `public_key` (mapas viejos de Hive) no puede completar
  el handshake; hay que volver a parear. Los registros legacy con clave pero
  sin `role` quedan como `peer`.

## Datos

| Dato | Dónde vive | Vida |
|---|---|---|
| Identidad Ed25519 del cliente | `SharedPreferences` (`drydevil.client.identity.v1`) | persistente |
| `TrustedServer` del cliente | `SharedPreferences` (`drydevil.trusted_servers.v1`) | persistente |
| `TrustedDevice.role` | Hive `trusted_devices` en el servidor | persistente |
| Challenge de control | memoria de `ControlSession` | 120 s |
| Solicitud de pareo | memoria de `PairingRegistry` | 10 min |

El cliente guarda la semilla Ed25519 en el almacenamiento privado de la app.
En Android eso es `SharedPreferences`, no el keystore; endurecerlo con
`flutter_secure_storage` queda como deuda de seguridad del cliente.

## Superficies

- **Cliente:** dos pantallas fijas, **Control** y **Vinculaciones**. Control
  pide primero el medio (WiFi/Bluetooth) y después la herramienta (Interfaz
  gráfica/TTY).
  Vinculaciones lista los servidores recordados con presencia
  (`GET /trust/health`), transporte, los descubiertos por mDNS y el alta
  manual/QR. La lista permite ver detalles y quitar el servidor **de este
  cliente** (no revoca en el servidor). Cancelar una solicitud en el cliente no
  la rechaza en el servidor: queda pendiente hasta que el operador la rechace o
  expire (10 min).
- **Terminal del cliente:** TTY por WiFi usa **SSH al puerto 22** (usuario y
  contraseña por sesión, huella del host TOFU); TTY por Bluetooth usa el shell
  RFCOMM `btshell`. El servidor solo necesita `sshd` para el caso SSH.
- **Servidor:** la solicitud aparece en Ajustes → Dispositivos de confianza y en
  la pantalla SDUI `trusted_devices`, con la etiqueta `Cliente` cuando el rol
  es `client`. En SDUI la solicitud se descubre al abrir la pantalla o al tocar
  **Actualizar**; no hay push de eventos de confianza en esta entrega (deuda
  menor, no de seguridad).

## Archivos

Servidor:

- `lib/modules/trusted_devices/entities/trusted_device.dart` — rol.
- `lib/modules/trusted_devices/services/pairing_protocol/` — `initiator_role`.
- `lib/modules/trusted_devices/integrations/mdns/` — `IMdnsPublisher` y
  `AvahiMdnsPublisher` (`_drydevil._tcp`).
- `lib/infrastructure/trusted_devices_composition.dart` — arranque/parada del
  publicador mDNS.
- `packaging/DEBIAN/control` — `Recommends: avahi-utils`.
- `lib/modules/control_api/services/control_trust/` — gate Ed25519.
- `lib/modules/control_api/services/control_session/control_session.dart` —
  challenge, ACK y restricciones.
- `lib/modules/control_api/services/control_http/control_http_server.dart` y
  `control_server/control_server.dart` — inyección del gate.

Cliente:

- `lib/control/client_identity.dart`, `trusted_server.dart`,
  `pairing_protocol.dart`, `pairing_client.dart`, `control_auth.dart`.
- `lib/control/server_directory.dart` — lista, presencia y descubiertos.
- `lib/control/server_presence.dart` — probe de `/trust/health`.
- `lib/control/discovery_service.dart` — mDNS `_drydevil._tcp` con `bonsoir`.
- `lib/screens/app_shell.dart`, `control_page.dart`, `links_page.dart`,
  `server_actions.dart`, `terminal_page.dart`.
- `lib/control/ndjson_client.dart` — handshake y cola pre-auth.
- `lib/screens/pair_server_page.dart` — vinculación y prefill por mDNS/QR.

## Verificación

- El request, accept, SAS y confirm del cliente se probaron contra los codecs
  reales del servidor (mismos bytes firmados).
- El handshake `NdjsonClient` se probó con un servidor simulado que firma el
  ACK y con un ACK inválido (se rechaza).
- El servidor se probó con una sesión `client`: challenge, hello firmado,
  catálogo sin `trusted_devices`, `execute`/`ui.open` con
  `control_forbidden` y mensajes pre-auth con `control_untrusted`.
- `flutter analyze` limpio en ambos repos; las suites existentes pasan.
- El anuncio mDNS se verifica con `avahi-browse -rt _drydevil._tcp` en la misma
  LAN; el cliente lo lista en **Vinculaciones → Descubiertos**.
- Presencia: `/trust/health` responde `200` en el puerto de confianza y la
  lista muestra Disponible/No disponible.
