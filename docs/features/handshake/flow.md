# Feature: Captura de handshakes (hcxtools)

## Objetivo

Capturar handshakes WPA/WPA2 (EAPOL y PMKID) con `hcxdumptool` desde la pantalla
táctil de 3,5" (480x320), convertirlos a `.22000` con `hcxpcapngtool` y guardar
los metadatos en Hive. Es una feature de **auditoría autorizada**: solo debe
usarse en redes propias o con permiso explícito.

El módulo está pensado para la **Pi Zero 2 W (512 MB)** y para un adaptador USB
con monitor mode + inyección de tramas. La WiFi interna Broadcom de la Pi no
suele servir con el driver oficial; la UI permite elegir cualquier interfaz y
avisa si no declara monitor mode.

## Versiones soportadas

La CLI de hcxdumptool cambia entre generaciones. El servicio ejecuta
`hcxdumptool -v` y `hcxpcapngtool -v` al arrancar y elige el dialecto:

| Versión | Descubrimiento | Estado en vivo | Modo pasivo |
|---|---|---|---|
| 7.x (prioritaria) | `--rcascan=active --rds=3 --rdt -F` | `--rds=4` | `--m2max=0 --associationmax=0 --disable_disassociation --proberesponsetx=0` |
| 6.x (Raspberry Pi OS bookworm) | `--do_rcascan -s 4` | `--enable_status=65` | `--disable_deauthentication --disable_ap_attacks --disable_client_attacks` |

Los procesos se lanzan como `stdbuf -oL -eL hcxdumptool …` para que la salida
llegue línea a línea al parser. Sin `stdbuf`, la consola se queda congelada
hasta que el proceso termina.

## Flujo de usuario

1. En el panel lateral se elige **Captura de handshakes**. Se monta
   `HandshakePanel` y se cierra el panel.
2. **Adaptador**: el componente comprueba herramientas, versión y root, y lista
   las interfaces con `iw dev` + `iw list` (marca las que soportan monitor
   mode). El operador elige una y pulsa **Buscar redes**.
3. **Red objetivo**: `rcascan` busca APs durante 20 s (se puede detener antes).
   Antes de arrancar, el repositorio desconecta la interfaz de NetworkManager y
   **detiene NetworkManager y wpa_supplicant** (`nmcli …` + `systemctl stop`,
   best-effort) para que no la reclamen durante la búsqueda/captura. La lista
   se actualiza en vivo mientras se detectan redes. Las que no aparecían en
   búsquedas anteriores se marcan como **NUEVA** y se agrupan en una card
   «Redes nuevas» (a la derecha en pantallas anchas, debajo en la LCD). El
   operador elige una red; la captura queda fijada a su frecuencia.
4. **Opciones**:
   - **Modo pasivo** (por defecto): no asocia, no desautentica y no responde a
     clientes. Se puede desactivar para usar el modo activo.
   - **Detener al primer handshake** (desactivado por defecto): si se activa,
     al parsear un handshake completo o un PMKID el cubit detiene el proceso y
     convierte; el resultado se marca como «Handshake detectado», no como
     cancelado.
   - **Duración máxima**: 0 = sin límite; 1–120 min. El cubit la aplica con su
     propio temporizador, independiente de la versión de hcxdumptool.
5. **Confirmar**: muestra el comando exacto y el resumen. **Iniciar captura**
   arranca el proceso.
6. **Consola en vivo**: **no hay una segunda appbar**. La única cabecera es la
   del shell, que muestra `Capturando · <red> · <tiempo>`; el tiempo se
   actualiza cada segundo. El contenido empieza directamente por los cuatro
   diales (APs, clientes, EAPOL, PMKID) y la lista de eventos legibles. **Detener
   captura** está en el speed-dial, junto a Reconectar WiFi, Historial y Apagar.
7. Al terminar (proceso, stop o límite):
   - `hcxpcapngtool -o <id>.hc22000 <id>.pcapng` convierte el volcado.
   - Los hashes se filtran por el BSSID objetivo (si lo hay) y se reescribe el
     `.22000` para que no contenga redes ajenas.
   - El pcapng temporal se **borra**; el `.22000` se conserva.
   - Se guarda un documento en la caja Hive `handshake_captures`.
   - Si hubo hashes, la app navega automáticamente a la pantalla **Hashcat**
     (placeholder de la siguiente fase) con la captura, la ruta del `.22000` y
     las redes. Si no hubo hashes, se queda en el resumen para reintentar.
8. El **Historial** global tiene un selector **Escaneos / Handshakes**; el
   speed-dial de la captura abre directamente el historial de handshakes.
9. **Modo del adaptador**: el disparador del speed-dial muestra un icono WiFi
   (`wifi` = gestionado, `portable_wifi_off` = monitor, `wifi_find` =
   desconocido). La acción **Monitor activo · volver a gestionado / WiFi
   gestionado · reconectar** está en el dial. Detecta el modo con
   `iw dev <iface> info`, si está en monitor ejecuta `iw dev <iface> set type
   managed`, sube la interfaz, arranca NetworkManager y pide reconectar. No se
   ofrece mientras hay una búsqueda o captura en curso.

## Cadena de responsabilidades

```mermaid
flowchart TD
  Panel[HandshakePanel<br/>componente] -->|BlocBuilder| Cubit[HandshakeCubit]
  Cubit -->|resolve versión| Builder[HcxCommandBuilderV6/V7]
  Cubit -->|checkEnvironment / listInterfaces| Service[HandshakeService]
  Cubit -->|scanAccessPoints / startCapture / finishCapture| Service
  Cubit -->|parse líneas| Parser[HandshakeParser]
  Cubit -->|save record| History[HandshakeHistoryService]
  Service -->|detectTools / start / finish| Repo[HandshakeRepository]
  Repo -->|run iw / stdbuf + hcxdumptool| Runner[IProcessRunner]
  Repo -->|hcxpcapngtool| Runner
  Repo -->|pcapng + .22000| Files[HcxCaptureFiles]
  History -->|save/load| HistoryRepo[HandshakeHistoryRepository]
  HistoryRepo -->|HiveBox handshake_captures| Hive[(Hive)]
  Panel -->|Historial| HistoryPanel[HistoryPanel<br/>selector]
```

- El **builder** es puro y tiene una implementación por generación.
- El **parser** es puro: convierte rcascan, eventos v6/v7, versiones, interfaces
  y líneas `WPA*01/02` en entidades. También filtra hashes por BSSID.
- El **repositorio** es el único que toca procesos y archivos.
- El **cubit** mantiene el asistente, los eventos (máx. 200), los contadores,
  el temporizador y la persistencia; nunca ejecuta `dart:io`.

## Estados

```mermaid
stateDiagram-v2
  [*] --> Configuring
  Configuring --> Scanning: startScan
  Scanning --> Configuring: _finishScan
  Configuring --> Capturing: start
  Capturing --> Finishing: stop / límite / handshake
  Capturing --> Finishing: exit del proceso
  Finishing --> Finished: finishCapture + save
  Finished --> Configuring: edit / newCapture
```

- Durante `Scanning` el paso sigue siendo `target`; la navegación se bloquea.
- `Finishing` muestra «Procesando hashes…» mientras corre `hcxpcapngtool`.
- `Finished` abre el resumen; el speed-dial permite volver a los eventos,
  abrir el historial, editar o crear una captura nueva.

## Errores

| Falla | `AppError` | UI |
|---|---|---|
| Falta `hcxdumptool` | `CouldNotExecute('hcxdumptool_not_found')` | `DdAlert` + reintentar entorno |
| Falta `hcxpcapngtool` | `CouldNotExecute('hcxpcapngtool_not_found')` | `DdAlert` + reintentar entorno |
| Versión no reconocida | `CouldNotExecute('hcx_version_unrecognized')` | `DdAlert` |
| Sin `iw` / interfaces | `CouldNotExecute('wireless_interfaces_failed')` | `DdAlert` + actualizar adaptadores |
| Fallo al lanzar rcascan | `CouldNotExecute('hcx_scan_start_failed')` | `DdAlert` en el paso 2 |
| Fallo al lanzar captura | `CouldNotExecute('hcx_capture_start_failed')` | evento de error + Editar/Nuevo |
| Fallo de conversión | `CouldNotExecute('hcx_conversion_failed')` | `DdAlert`; la sesión se guarda con error |
| Fallo al guardar Hive | `CouldNotExecute('handshake_history_save_failed')` | `DdAlert` + badge sin nube |
| No se puede leer el modo | `CouldNotExecute('interface_mode_unknown')` | `DdAlert` en el asistente |
| No se puede volver a managed | `CouldNotExecute('interface_restore_failed')` | `DdAlert` en el asistente |
| Sin root | `privilegeWarning` de estado | `DdAlert`; el botón de inicio queda deshabilitado |

## Rendimiento y límites

- Máximo 200 eventos en memoria y 100 APs en la lista; el resto se descarta.
- El pcapng vive en un directorio temporal de la app y se borra al convertir.
- Solo se conserva el `.22000` (texto pequeño) y el documento Hive.
- La conversión lee el `.22000` completo; es un archivo de texto acotado por la
  duración de la captura.
- No hay purga automática del historial todavía; el operador puede borrar la
  caja o los `.22000` manualmente.

## Dependencias binarias

- `hcxtools` (conversión: `hcxpcapngtool`, `hcxhashtool`, etc.) y
  `hcxdumptool` (captura; en Debian son paquetes separados). Se recomienda 7.x
  compilado desde upstream; 6.x funciona con el builder v6.
- `iw` para listar interfaces y capacidades.
- `nmcli` (NetworkManager, best-effort) para liberar la interfaz antes de
  rcascan/captura y reconectarla después. Si no existe, la app no falla.
- `systemctl` (systemd) para detener NetworkManager/wpa_supplicant mientras el
  módulo usa el adaptador y volver a arrancarlo al reconectar. También
  best-effort.
- `coreutils` (`stdbuf`) para el buffering por línea.
- `id` (coreutils) para comprobar root.
