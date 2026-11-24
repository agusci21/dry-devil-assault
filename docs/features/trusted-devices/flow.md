<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Feature: Dispositivos de confianza

> **Estado:** implementado. Pareo mutuo Ed25519, transporte HTTP/BT, Hive,
> ping, revocación, listado Bluetooth, **aprovisionamiento cifrado WiFi/BT**,
> **catálogo `trusted_devices.*`**, **pantalla SDUI `trusted_devices`** y
> **vinculación de un cliente companion con rol `client`** (ver
> [`client-pairing.md`](client-pairing.md)). NFC queda fuera de esta entrega.

## Alcance

- Pareo de dos instancias Dry Devil con SAS de 6 dígitos, confirmación en ambos
  equipos y persistencia del par en Hive.
- Transporte HTTP (puerto 8768) y Bluetooth (RFCOMM canal 2, puente local).
- Ping/pong firmado, revocación visible y listado/selección de dispositivos
  Bluetooth.
- **Aprovisionamiento WiFi/BT**: después del pareo, un equipo puede pedir al
  otro que le entregue credenciales WiFi o la configuración Bluetooth. El peer
  debe aprobarlo explícitamente. El pedido/entrega usa X25519 efímero +
  HKDF-SHA256 + AES-256-GCM; la PSK nunca viaja en claro.
- Lo mismo se puede operar desde la UI local (Ajustes → Dispositivos de
  confianza) y desde la pantalla SDUI; el catálogo expone las mismas acciones a
  la control API y a la TUI.

Fuera de alcance: NFC, auto-confirmación del peer y persistencia de la PSK en
Dry Devil (el perfil vive en NetworkManager).

## Cadena de capas

```mermaid
flowchart LR
  subgraph UI["presentation"]
    S["TrustedDevicesSection<br/>(UI local)"]
    SDUI["TrustedDevicesUiScreen<br/>(SDUI)"]
    CAT["Operaciones trusted_devices.*"]
    C["TrustedDevicesCubit"]
  end
  subgraph CLIENT["cliente local"]
    LC["TrustedDevicesClient"]
  end
  subgraph SERVER["daemon / app"]
    H["TrustHttpServer<br/>:8768"]
    E["TrustedDevicesEngine<br/>PairingRegistry"]
    P["TrustProvisioningService"]
    A["ApplyTrustProvisioningUseCase"]
    R["TrustedDevicesRepository<br/>Hive"]
    W["WiFi client<br/>NetworkManager"]
  end
  S --> C --> LC
  SDUI --> LC
  CAT --> LC
  LC --> H
  H --> E
  H --> P
  H --> A
  E --> R
  P --> R
  A --> R
  A --> W
```

- La UI local, la SDUI y el catálogo usan el **mismo** `TrustedDevicesClient` y
  los mismos casos de uso. La pantalla SDUI no ejecuta procesos ni criptografía.
- `TrustedDevicesEngine` y `PairingRegistry` conservan el protocolo de pareo.
- `TrustProvisioningService` mantiene los sobres salientes/entrantes en memoria;
  no persiste PSKs. `ApplyTrustProvisioningUseCase` conecta WiFi y guarda el
  endpoint BT del peer en Hive.

## Pareo

```mermaid
sequenceDiagram
  participant A as Equipo A
  participant B as Equipo B
  A->>B: pairing/request (Ed25519 + transcript)
  B->>A: pairing/accept (SAS + digest)
  Note over A,B: El operador compara el SAS en ambos equipos
  A->>A: confirmación local
  B->>B: confirmación local
  A->>B: pairing/confirm
  B->>A: pairing/confirm
  A->>A: guarda TrustedDevice
  B->>B: guarda TrustedDevice
```

- HTTP y BT usan el mismo transcript; el SAS se deriva con HKDF-SHA256.
- El iniciador puede `refresh`; el respondedor ve la solicitud en pendientes.
- La sesión expira y no hay confirmación automática.
- La UI local muestra SAS/GUID/huellas y las acciones de app bar; la SDUI
  replica la misma información y acciones.

## Aprovisionamiento cifrado WiFi/BT

### Flujo “BT para WiFi”

1. Los equipos se parean por BT (o por el transporte disponible).
2. El solicitante pide `wifi` (o `wifi` + `bt`).
3. El peer recibe un pedido firmado, lo muestra en “Pedido entrante” y el
   operador elige un perfil WiFi guardado o escribe SSID/clave.
4. El peer responde con un sobre cifrado: X25519 efímero, HKDF-SHA256 y
   AES-256-GCM con AAD de la cabecera firmada.
5. El solicitante descifra, conecta WiFi con `ConnectWifiNetworkUseCase` y
   confirma la aplicación local (`acknowledge`).
6. Si la conexión WiFi falla, el resultado descifrado se conserva para
   reintentar sin pedir todo de nuevo.

### Flujo “WiFi para BT”

1. Los equipos se parean por HTTP/WiFi.
2. El solicitante pide `bt` (o ambos).
3. El peer comparte MAC local, canal RFCOMM y estado del puente.
4. El solicitante agrega el endpoint BT del peer a su registro de confianza y
   marca el transporte BT como preferido; conserva el endpoint HTTP.

### Seguridad

- Firma Ed25519 del pedido y de la respuesta; nonce de 32 bytes con
  anti-replay; expiración de 120 s.
- Clave X25519 efímera por pedido; HKDF-SHA256 con `request_digest` como salt;
  AES-256-GCM con nonce de 12 bytes y tag de 16.
- La PSK no se registra en logs, no se incluye en `toString`, no se persiste y
  no se devuelve al cliente de la control API al aplicar (solo `applied_kinds`).
- El peer debe aprobar; el pedido no se auto-acepta.
- El header `X-Dry-Devil-Transport: bt` solo se acepta desde loopback (puente
  RFCOMM); un peer HTTP remoto no puede declararse BT.
- El cierre de un socket RFCOMM puede llegar como `RST` después de una
  respuesta HTTP completa. El cliente conserva los bytes ya leídos y deja que
  el codec valide el sobre; sin eso, una respuesta válida se descartaba y se
  reportaba `trust_bt_unreachable`.
- El puente se reintenta cuando el adaptador queda listo; antes de abrir el
  canal 2 se mata solo el puente anterior del mismo root path (nunca el de otra
  instalación) para recuperar un hot restart con `Address already in use`.
- El canal de control que transporta la PSK desde el operador remoto al daemon
  debe usar la autenticación/TLS de la control API; el secreto no se escribe en
  el journal.

## Datos

| Dato | Dónde vive | Vida |
|---|---|---|
| Identidad Ed25519 | almacén de identidad (`0600`) | persistente |
| `TrustedDevice` (GUID, huella, endpoints, fechas) | Hive `trusted_devices` | persistente |
| Sesiones de pareo | memoria del registry | TTL 10 min |
| Pedidos salientes/entrantes de provisioning | memoria del servicio | 120 s; el resultado listo se retiene hasta `acknowledge` (máx. 10 min) |
| PSK WiFi | NetworkManager; en Dry Devil solo en memoria durante la operación | efímera |

No hay caja Hive nueva para provisioning: el protocolo no persiste secretos.

## Superficies

### UI local (480x320)

- Ajustes → Dispositivos de confianza.
- Identidad/MAC/bridge, formulario HTTP/BT, lista BT, SAS y pendientes.
- Tarjeta de cada par con **ping**, **Completar** (pide WiFi+BT), **detalles** y
  **desvincular**.
- Panel “Aprovisionamiento” con pedidos entrantes; aprobar abre un diálogo que
  permite elegir un perfil guardado o escribir SSID/clave y compartir BT.

### SDUI

Pantalla `trusted_devices` en el menú remoto:

- Formulario de pareo, lista BT, SAS, confirmar/rechazar/cancelar/consultar.
- Lista de pares, ping HTTP/BT, desvincular y **Completar WiFi + BT**.
- La SDUI refresca al pulsar **Actualizar**/**Consultar y aplicar**; la UI
  local mantiene sondeo automático cada segundo.
- Pedidos entrantes: selección de un perfil guardado (la PSK se lee en el
  servidor), SSID visible, toggle WiFi/BT y aprobar/rechazar. Si no hay
  perfiles guardados, la aprobación WiFi se hace desde la UI local; la SDUI
  nunca transporta la PSK al cliente ni la refleja en la pantalla.

### Catálogo

`trusted_devices.status`, `pair.start`, `pair.refresh`, `pair.confirm`,
`pair.reject`, `pair.cancel`, `device.unpair`, `device.ping`, `bluetooth.list`,
`provision.request`, `provision.apply`, `provision.pending`,
`provision.confirm`, `provision.reject`.

## Errores relevantes

- Pareo: `pairing_*`, `trusted_device_not_found`, `trusted_endpoint_missing`,
  `trust_bt_unreachable`, `trust_http_unreachable`.
- Provisioning: `trust_provisioning_invalid`, `_expired`, `_not_found`,
  `_replay`, `_signature_invalid`, `_decrypt_failed`, `_empty`,
  `_unknown_kind`, `_no_endpoint`, `_pending`, `_rejected`.
- Aplicación: los errores de `ConnectWifiNetworkUseCase` se devuelven tal cual
  (con `AppError.code`), sin incluir la PSK; el pedido listo se conserva para
  reintentar.

## Verificación

- Contrato de provisioning: round-trip, expiración, AAD y tamper.
- Servicio: flujo completo, rechazo, firma, replay, expiración, MAC/AAD
  alterados, retención hasta `acknowledge`.
- Aplicación: WiFi+BT, red abierta, fallo WiFi y peer desconocido.
- E2E de pareo/ping/revocación por HTTP; el catálogo y la SDUI compilan con la
  misma composición que la UI local.

## Pendiente explícito

- NFC no está en el alcance de esta entrega.
- El flujo real PC↔Pi requiere probar con los adaptadores/red del operador; la
  suite cubre el protocolo, no el hardware.
