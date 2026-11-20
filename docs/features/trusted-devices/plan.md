<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Plan: Dispositivos de confianza — segunda parte

> **Estado:** la primera entrega es solo UI en memoria (ver [`flow.md`](flow.md))
> y está registrada como deuda **P23** en
> [`presentation.md`](../../domain/presentation.md#6-estado-real-de-la-paridad-remota).
> Este plan no agrupa la confianza con otras opciones ni introduce modos: el
> pareo es una acción explícita del operador.

## Objetivo

Convertir la vista previa de Ajustes en un pareo mutuo real entre dos Dry Devil,
con identidad criptográfica, peticiones firmadas, persistencia, revocación y
paridad remota. La UI existente se conserva; cambia el servicio detrás de
`ITrustExchange` y se suman los caminos de catálogo y SDUI.

## Roadmap

| Paso | Entrega | Criterio de aceptación |
|---|---|---|
| **a. Identidad y claves** | Par de claves por dispositivo (generación, carga y rotación) y `fingerprint` derivado de la clave pública. | El fingerprint es estable entre reinicios y no se puede confundir con el hex aleatorio actual. |
| **b. Pareo mutuo** | Intercambio por el transporte elegido: código de 6 dígitos para comparar en pantalla y verificación de huella en ambos equipos. | Ningún equipo acepta el par sin las dos confirmaciones; un código o huella distinta falla con error tipado. |
| **c. Sobre firmado** | Peticiones con emisor, nonce, timestamp, expiración y firma; verificación en el receptor. | Un sobre vencido, repetido o con firma inválida se rechaza; el nonce no se reutiliza. |
| **d. Transporte** | Adaptadores de `ITrustExchange` para HTTP y Bluetooth; NFC como valor de `TrustTransport` y adaptador. | El caso de uso y la UI no cambian al cambiar de transporte; NFC no exige reescribir la lógica. |
| **e. Persistencia y revocación** | Caja Hive propia de dispositivos (identidad, huella, transporte, fechas) y revocación real. | La lista sobrevive al reinicio; revocar borra el registro y rechaza sobres firmados por ese par. |
| **f. Catálogo** | Operaciones `trusted_devices.{list,pair,confirm,revoke,status}` con el mismo caso de uso. | La operación por NDJSON produce el mismo resultado que la UI local. |
| **g. SDUI** | Pantalla `trusted_devices` con lista, vinculación, detalles y revocación. | El flujo completo se opera por `ui.*` sin la UI Flutter. |
| **h. Hashes Pi→portátil** | La Pi pide al portátil procesar hashes con el mismo sobre firmado. | El portátil solo acepta pedidos de un par confirmado y el pedido no se puede replicar. |

Dependencias: (a) habilita (b); (b) habilita (c) y (e); (c) habilita (f) y (h);
(d) puede avanzar en paralelo a (b)–(c); (f) y (g) cierran P23.

## Requisitos de seguridad

- **Verificación de huella:** el operador compara la huella completa (o su
  representación corta) en ambos equipos; no hay confianza implícita por estar
  en la misma red.
- **Doble confirmación:** local y remota son acciones distintas y ninguna se
  deriva de la otra.
- **Anti-replay:** nonce de un solo uso, timestamp, expiración corta y margen de
  reloj acotado; el receptor rechaza duplicados.
- **Revocación:** invalida el par de inmediato y sus sobres dejan de verificarse.
- **Un cliente a la vez:** se mantiene la regla del protocolo; el pareo no crea
  sesiones simultáneas ni un canal paralelo.
- **Almacenamiento seguro:** claves en el keyring cuando esté disponible y, si
  no, archivo `0600`; nunca en logs, reportes ni en la caja de Ajustes.
- **El token de la control API no es identidad:** no se reutiliza como prueba de
  pareo ni como firma; la identidad es la clave del dispositivo.
- **Nada de credenciales en la UI remota:** el código de pareo se muestra, no se
  transmite como secreto reutilizable.

## Riesgos y deudas

| Riesgo | Impacto | Referencia |
|---|---|---|
| TLS autofirmado sin pinning | Un MITM podría presentarse si el pareo viaja por HTTPS sin fijar la huella del certificado. | Deuda P21 y [`sharing/protocol.md`](../sharing/protocol.md#seguridad); TLS actual en [`control-api/protocol.md`](../control-api/protocol.md). |
| Token en Hive plano | El bearer actual no protege identidades y su almacenamiento es débil para claves nuevas. | Deuda P21 en [`presentation.md`](../../domain/presentation.md#6-estado-real-de-la-paridad-remota); caja de Ajustes en [`settings/data-model.md`](../settings/data-model.md). |
| Bluetooth peer-to-peer no implementado | El pareo por BT no tiene canal automático entre dos Dry Devil; hoy el peer-to-peer usa HTTP/WS. | Deuda P21 y [`sharing/flow.md`](../sharing/flow.md). |
| Código/fingerprint generados en la capa UI | `PreviewPairingCode` usa `Random.secure`, pero la identidad real debe vivir en dominio/servicio. | [`flow.md`](flow.md); se reemplaza en el paso (a). |
| Hashcat todavía placeholder en la Pi | El paso (h) depende de un cliente portátil, no de la pantalla local de Hashcat. | Deuda P11 en [`presentation.md`](../../domain/presentation.md#6-estado-real-de-la-paridad-remota). |
