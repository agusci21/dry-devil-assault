<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Feature: Dispositivos de confianza

> **Estado:** vista previa de UI dentro de Ajustes. **No hay pareo real,
> criptografía, transporte ni persistencia.** La paridad remota queda como deuda
> **P23** en
> [`presentation.md`](../../domain/presentation.md#6-estado-real-de-la-paridad-remota)
> y el roadmap en [`plan.md`](plan.md).

## Alcance de esta entrega

**Dentro:**

- Sección **Confianza** / **Dispositivos de confianza** en el carrusel de
  [Ajustes](../settings/flow.md) (`Icons.verified_user_outlined`), sin botón
  **Guardar**. Las acciones **Vincular**/**Cancelar** viven en el app bar como
  iconos con `Semantics`; no hay footer de botones en el cuerpo.
- Vista previa de vinculación: transporte HTTP/Bluetooth, código de 6 dígitos
  y huella de 64 hex, con doble confirmación.
- Lista en memoria de dispositivos aceptados, diálogo de detalles y revocación
  con confirmación.
- Cadena `TrustedDevicesSection → TrustedDevicesCubit →
  IPairTrustedDeviceUseCase → ITrustExchange → PreviewTrustExchangeService`.

**Es vista previa, no funcional:**

- El código y la huella los genera `PreviewPairingCode` con `Random.secure`; no
  derivan de claves ni identifican a nadie.
- La confirmación remota es un switch local: no hay otro equipo ni respuesta
  remota.
- `PreviewTrustExchangeService` solo valida formato y devuelve un
  `TrustedDevice` efímero; no intercambia nada.
- La lista y la revocación viven en el cubit: se pierden al cerrar la app y no
  hay operación de dominio para revocar.
- La UI no pide nombre: el dispositivo efímero usa `Dispositivo de confianza`.
- La UI muestra `AppError.message`; hoy es el código técnico, no un texto
  amable.

**Diferido a la segunda parte:** identidad y claves por dispositivo, pareo
mutuo, sobre firmado (nonce/expiración), transporte real HTTP/BT/NFC,
persistencia Hive, operaciones `trusted_devices.*`, pantalla SDUI y
transferencia de hashes Pi→portátil. Detalle en [`plan.md`](plan.md).

## Cadena de capas

```mermaid
flowchart LR
  subgraph UI["presentation (Flutter)"]
    S["TrustedDevicesSection"]
    P["PairingPanel"]
    D["DeviceDetailsDialog<br/>RevokeDeviceDialog"]
  end
  subgraph Estado
    C["TrustedDevicesCubit"]
    ST["TrustedDevicesState"]
  end
  subgraph Dominio
    U["IPairTrustedDeviceUseCase<br/>PairTrustedDeviceUseCase"]
  end
  subgraph Servicio
    I["ITrustExchange"]
    V["PreviewTrustExchangeService<br/>(memoria, sin cripto/I/O)"]
  end
  S --> P
  S --> D
  S -->|BlocBuilder| C
  P -->|callbacks| C
  C --> ST
  C --> U
  U --> I
  I -.-> V
```

- El panel de Ajustes conserva el cubit mientras la app vive: cambiar de
  sección no borra los dispositivos (`load()` solo limpia error y aviso).
- El transporte es un parámetro de dominio (`TrustTransport {http, bluetooth}`).
  NFC solo agregará un valor al enum y un adaptador de `ITrustExchange`; ni el
  cubit ni la pantalla cambian de lógica.

## Estados de la UI

| Estado | Disparador | Qué se muestra |
|---|---|---|
| Sin dispositivos | lista vacía y `pairingActive == false` | panel **Sin dispositivos**; el app bar muestra el icono **Vincular dispositivo** |
| Vinculación | icono **Vincular dispositivo** del app bar | `PairingPanel` con HTTP/Bluetooth, código agrupado `123 456` y huella abreviada; el app bar muestra **Confirmar vinculación** y **Cancelar vinculación** como iconos |
| Confirmación local | switch «Confirmé el código en este equipo» | `localConfirmed`; sin efecto remoto |
| Confirmación remota simulada | switch «El otro equipo confirmó el código» | `remoteConfirmed`; sin subtítulo en la UI |
| Vinculando | **Confirmar** con ambas confirmaciones | `DdProgress('Vinculando…')`; **Confirmar** y **Cancelar** del app bar deshabilitados |
| Vinculado | `PairTrustedDeviceSuccess` | tarjeta en la lista y aviso «Dispositivo vinculado.» |
| Detalles | tocar una tarjeta | `DeviceDetailsDialog` con ID, transporte, huella completa y fechas |
| Revocado | confirmar en `RevokeDeviceDialog` | sale de la lista y aviso «Dispositivo revocado.» |
| Error | `PairTrustedDeviceFailed` | `DdAlert` con `AppError.message`; el panel de vinculación sigue abierto |

- **Confirmar** solo se habilita con `pairingActive && localConfirmed &&
  remoteConfirmed && !busy`.
- Cancelar cierra la vista previa y limpia código, huella y confirmaciones; no
  toca la lista ya vinculada.
- No hay Guardar: la sección no escribe en `AppSettings` ni en Hive.
- **App bar:** Ajustes conserva el mismo `TrustedDevicesCubit` que la sección,
  así los iconos de vincular/confirmar/cancelar reflejan el estado en vivo. El
  contenido no usa `DdScrollArea` propio: el scroll y sus controles de 40 px los
  aporta Ajustes, y no se anidan dos áreas desplazables.

## Ramas de error actuales

| Código | Causa | Origen |
|---|---|---|
| `trust_confirmation_required` | falta la confirmación local o la remota | `PreviewTrustExchangeService` |
| `trust_invalid_code` | el código no tiene 6 dígitos | `PreviewTrustExchangeService` |
| `trust_invalid_fingerprint` | la huella no es hex de 64 caracteres | `PreviewTrustExchangeService` |
| `trust_exchange_failed` | fallo inesperado al construir el dispositivo | `PreviewTrustExchangeService` (`UnexpectedError`) |

El último se muestra hoy como `unexpected_error: trust_exchange_failed` porque
`UnexpectedError.message` incluye el detalle. El mapeo a un texto para el
operador queda para la segunda parte.

## Diseño para la segunda parte

1. **Identidad y claves por dispositivo.** Cada Dry Devil genera un par de
   claves persistente; el `fingerprint` real es la huella de la clave pública y
   reemplaza al hex aleatorio.
2. **Pareo mutuo real.** Intercambio por el transporte elegido con confirmación
   del código en ambos equipos y verificación de huella; las dos confirmaciones
   dejan de ser switches.
3. **Sobre firmado de peticiones.** Cada pedido lleva emisor, nonce, timestamp
   y expiración, firmado con la clave del par; el receptor verifica firma,
   vigencia y nonce no visto (anti-replay).
4. **Transporte agnóstico.** `ITrustExchange` recibe `TrustTransport`; HTTP,
   Bluetooth y NFC son adaptadores del mismo contrato. NFC no cambia casos de
   uso ni UI.
5. **Persistencia y revocación real.** Caja Hive propia de dispositivos de
   confianza (identidad, huella, transporte, fechas) y revocación que borra el
   registro y rechaza sus firmas.
6. **Catálogo y SDUI.** Operaciones `trusted_devices.*` para listar, iniciar
   pareo, confirmar, revocar y consultar estado, con pantalla SDUI equivalente.
7. **Hashes Pi→portátil.** La Pi pide al portátil el procesamiento de hashes con
   el mismo sobre firmado; el portátil solo acepta pedidos de un par
   previamente confirmado.
