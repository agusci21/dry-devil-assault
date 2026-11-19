# Feature: Captura de handshakes (3 backends)

## Objetivo

Capturar handshakes WPA/WPA2 (EAPOL y PMKID) desde la pantalla táctil de 3,5"
(480x320) con uno de **tres backends seleccionables**, convertirlos a `.22000`
con `hcxpcapngtool` cuando esté instalado y guardar los metadatos en Hive. Si
falta `hcxpcapngtool`, airmon conserva el `.cap` para convertirlo después.

- **HCX 6.x**: `hcxdumptool` 6 + `hcxpcapngtool`.
- **HCX 7.x**: `hcxdumptool` 7+ + `hcxpcapngtool`.
- **airmon**: `airmon-ng` + `airodump-ng` (+ `hcxpcapngtool` opcional para
  convertir).

El backend se elige en el paso **Adaptador**, solo se ofrecen los instalados y
**no se persiste**: cada sesión arranca con el primero disponible. Si no hay
ningún backend, el entorno falla con `no_capture_backend` y la app muestra el
aviso para instalar herramientas. Es una feature de **auditoría autorizada**:
solo debe usarse en redes propias o con permiso explícito.

El módulo está pensado para la **Pi Zero 2 W (512 MB)** y para un adaptador USB
con monitor mode + inyección de tramas. La WiFi interna Broadcom de la Pi no
suele servir con el driver oficial; la UI permite elegir cualquier interfaz y
avisa si no declara monitor mode.

## Backends soportados

La detección se hace al arrancar el módulo:

- `hcxpcapngtool -v` es **opcional**. Si está, se convierte a `.22000`; si
  falta, airmon conserva el `.cap` y avisa en el resultado.
- **HCX** requiere `hcxdumptool -v`, `hcxpcapngtool -v` y una versión
  reconocida (6.x, 6.3.x o 7.x). Sin converter no se ofrece HCX.
- **airmon** requiere `which airmon-ng` y `which airodump-ng`; no exige
  `hcxdumptool`. `nmcli` se usa para el descubrimiento continuo.

| Backend | Descubrimiento | Captura | Conversión |
|---|---|---|---|
| HCX 6.x (< 6.3, dialecto legado) | `hcxdumptool -i <iface> --do_rcascan -s 4` | `hcxdumptool -i <iface> -o <tmp>.pcapng --enable_status=65` | `hcxpcapngtool -o <id>.hc22000 <tmp>.pcapng` |
| HCX 6.3.x | `hcxdumptool -i <iface> --rcascan=active --rds=3 -F` | `hcxdumptool -i <iface> -w <capture>.pcapng --rds=4 --errormax=100 [-t 10] [--exitoneapol=15 en 6.3.2+]` | `hcxpcapngtool -o <id>.hc22000 <capture>.pcapng` |
| HCX 7.x (prioritaria) | `hcxdumptool -i <iface> --rcascan=active --rds=3 --rdt -F` | `hcxdumptool -i <iface> -w <capture>.pcapng --rds=4 --rdt --errormax=100 [-t 10] [--exitoneapol=15]` | `hcxpcapngtool -o <id>.hc22000 <capture>.pcapng` |
| airmon | `nmcli -t -f BSSID,SSID,CHAN,SIGNAL,SECURITY device wifi list ifname <iface> --rescan yes` en bucle (modo gestionado) | `airmon-ng check kill` + `airmon-ng start <iface>` + `airodump-ng` | `hcxpcapngtool -o <id>.hc22000 <tmp>-01.cap` si está; si no, se conserva el `.cap` |

Detalles de captura:

- HCX 6.3.x se detecta por la versión menor (`6.3+`) y usa el CLI nuevo
  (`--rcascan`, `-w`) aunque siga reportando major 6. Usar los flags legados
  (`--do_rcascan`, `-o`) en 6.3.x hace que el escaneo y la captura salgan con
  código 1.
- HCX 6.x legado añade `--disable_deauthentication --disable_ap_attacks
  --disable_client_attacks` en modo pasivo; HCX 6.3.x usa
  `--attemptapmax=0 --attemptclientmax=0`; HCX 7.x usa
  `--m2max=0 --associationmax=0 --disable_disassociation --proberesponsetx=0`.
- airmon fija objetivos con un `--bssid` por cada red seleccionada y un único
  `--channel` con los canales únicos separados por coma. Sin redes
  seleccionadas no envía `--bssid`/`--channel`: captura global con `--band`
  (`abg`, `bg` o `a`). Escribe con `--write <prefix> --output-format pcap
  --write-interval 1`. La interfaz es la `…mon` creada por `airmon-ng start`.
  `airodump-ng` es pasivo y no tiene `--deauth`; en modo activo un **worker de
  deauth persistente** corre en paralelo y envía una ráfaga
  `aireplay-ng --deauth 10 -a <bssid> <mon>` por objetivo, secuencial. Si una
  ráfaga falla se registra y se reintenta con backoff, sin detener la captura
  (ver «Inyección, monitor y restauración»).
- Los procesos hcx y airmon se lanzan como `stdbuf -oL -eL …` para que la salida
  llegue línea a línea al parser. Sin `stdbuf`, la consola se queda congelada
  hasta que el proceso termina. Todos los procesos externos arrancan con
  `workingDirectory: /`; si el cwd heredado de la app fue borrado, scripts como
  `airmon-ng` fallan con `getcwd() failed: No such file or directory`.
- La captura global (sin objetivo) usa `-F` para recorrer las frecuencias que
  soporta el adaptador, con `-t 10` y `--errormax=100`. Antes usaba
  `--errormax=10`: en un adaptador que no cambia de canal con fluidez
  (brcmfmac de la Pi) los errores de conmutación agotaban el contador y
  `hcxdumptool` terminaba antes de ver un handshake. La captura de una red fija
  el canal con `-f` y por eso no sufría ese problema.
- **Detener al primer handshake** añade `--exitoneapol=15` sólo con **un**
  objetivo (1 = PMKID, 2 = M1M2M3, 4 = M1M2, 8 = M1M2ROGUE) en HCX 7.x y, tras
  detectar la opción en `hcxdumptool -h`, en 6.3.2+.
  Así el proceso termina por sí mismo aunque el parser no llegue a leer la
  línea en vivo. M1+M2 ya contiene los dos nonces y el MIC, por lo que es un
  handshake utilizable y no hay que esperar M3.
- Al detener una captura se envía **SIGINT** para que `hcxdumptool`/`airodump-ng`
  cierren el volcado; si el proceso sigue vivo 5 s después, se escala a
  SIGKILL. Cerrar el panel espera (con timeout) a que termine la conversión
  para no perder un handshake ya capturado.

## Flujo de usuario

1. En el panel lateral se elige **Captura de handshakes**. Se monta
   `HandshakePanel` y se cierra el panel.
2. **Adaptador**: el componente comprueba herramientas, backends disponibles y
   root, y lista las interfaces con `iw dev` + `iw list` (marca las que soportan
   monitor mode). El panel **Herramientas** muestra el resumen de herramientas,
   sus versiones y un `HandshakeOptionTile` por backend instalado; al tocar uno
   se fija para la sesión (detiene la búsqueda y limpia APs y objetivo). El
   operador elige interfaz y backend, y pulsa **Buscar redes**.
3. **Red objetivo**:
   - Con **HCX**, `rcascan` busca APs durante 30 s (se puede detener antes).
     Antes de arrancar, el repositorio desconecta la interfaz de NetworkManager
     y **detiene NetworkManager y wpa_supplicant** (`nmcli …` + `systemctl
     stop`, best-effort) para que no la reclamen durante la búsqueda/captura.
   - Con **airmon**, la búsqueda es un bucle continuo de `nmcli … device wifi
     list ifname <iface> --rescan yes` cada 4 s en modo gestionado: no cambia a
     monitor, no detiene NetworkManager y sigue recibiendo APs hasta que el
     operador detiene o vence la duración de búsqueda.
   La lista se actualiza con los APs detectados. Las que no aparecían en
   búsquedas anteriores se marcan con el badge **NUEVA** dentro de la misma
   lista; ya no hay un panel duplicado «Redes nuevas». El operador puede marcar
   **varias redes** o dejar «Todas las redes» para una captura global. La
   selección vacía no fija BSSID/canal. Cada red con historial muestra hasta
   tres fechas compactas (`dd/MM HH:mm`): última captura con hash (verde),
   fecha de la captura crackeada (azul) y último intento sin éxito (amarillo).
   La fecha azul es la de la **captura** cuyo `.22000` fue crackeado, no la del
   job de hashcat. Si no hay historial no se reserva espacio.
4. **Opciones**:
   - **Modo pasivo** (por defecto): no asocia, no desautentica y no responde a
     clientes. Se puede desactivar para usar el modo activo: HCX lo hace con
     sus propias opciones y airmon lanza un worker que envía ráfagas
     `aireplay-ng --deauth 10` junto a `airodump-ng`. Si la deauth falla, el
     worker reintenta con backoff y la captura sigue con aviso (ver «Estados»).
   - **Detener al primer handshake** (desactivado por defecto): sólo aplica a
     redes seleccionadas. Con **Todas las redes** no hay objetivo al que
     atribuir el hash y la captura nunca se detiene sola; con varias redes
     seleccionadas se detiene recién cuando **todas** tienen EAPOL/PMKID. El
     stop puede venir del parser o de la sonda de hashes del `.cap` (airmon).
     El resultado se marca como «Handshake detectado», no como cancelado. La
     sonda corre cada 3 s con `hcxpcapngtool` sobre el `.cap` en crecimiento, es
     best-effort y no reemplaza la conversión final.
   - **Duración máxima**: 0 = sin límite; 1–120 min. El cubit la aplica con su
     propio temporizador, independiente del backend.
5. **Confirmar**: muestra el backend elegido, el comando exacto y el resumen.
   Debajo de cada red objetivo repite las tres fechas del paso 2 con leyenda y
   tiempo relativo (`Última captura exitosa: 2026-11-19 10:00:00 · hace 2 h`);
   solo las que existen. **Iniciar captura** vive en el slot del chevron derecho
   del app bar (icono de reproducir, sólo habilitado cuando el entorno está
   listo).
6. **Consola en vivo**: **no hay una segunda appbar**. La única cabecera es la
   del shell, que muestra `Capturando · <red> · <tiempo>`; el tiempo se
   actualiza cada segundo. **Terminar captura** es un botón rojo directo en esa
   cabecera (sólo mientras captura). Las **Estadísticas de captura** (APs,
   clientes, EAPOL, PMKID y la red auditada) son una acción del speed-dial de la
   captura, sin botón intermedio: abre el panel directo. El cuerpo queda para la
   ruta del volcado y la lista de eventos legibles. El speed-dial sigue
   reuniendo Reconectar WiFi, Historial y Apagar.
7. Al terminar (proceso, stop o límite):
   - **HCX**: `hcxpcapngtool -o <id>.hc22000 <id>.pcapng` convierte el volcado.
     El `.pcapng` se elimina solo si la conversión produjo hashes y la captura
     terminó normalmente. Si se cancela, falla el proceso o no hay hashes, el
     volcado se conserva en `handshakes/captures/` y se muestra su ruta en el
     resultado; es la copia recuperable tras un corte de energía.
   - **airmon**: se detiene la interfaz monitor (`airmon-ng stop`, con
     `iw dev <mon> del` como respaldo), se restaura NetworkManager,
     `wpa_supplicant` y `avahi-daemon`. La reconexión usa el perfil guardado
     antes de liberar la interfaz (`GENERAL.CONNECTION`) con `nmcli connection
     up id <perfil>`, verificando `GENERAL.STATE` y con fallback a `nmcli
     device connect`. Si `hcxpcapngtool` está instalado y la
     captura terminó normalmente con hashes, el `.cap` (`<prefix>-01.cap`) se
     convierte a `.22000` y se borra; si se cancela/falla o no hay conversor, el
     `.cap` se conserva y el resultado muestra su ruta. Los auxiliares de
     `airodump-ng` (`*.csv`, `*.kismet.netxml`) quedan ignorados en
     `captures/`.
   - Los hashes se filtran por el BSSID objetivo (si lo hay) y se reescribe el
     `.22000` para que no contenga redes ajenas.
   - Si no hubo hashes, se borra el `.22000`; si los hubo, se conserva.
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
  Cubit -->|selectBackend| Resolver[CaptureCommandBuilderResolver]
  Resolver -->|hcx6| B6[HcxCommandBuilderV6]
  Resolver -->|hcx7| B7[HcxCommandBuilderV7]
  Resolver -->|airmon| BA[AirMonCommandBuilder]
  Cubit -->|checkEnvironment / listInterfaces| Service[HandshakeService]
  Cubit -->|scanAccessPoints / startCapture / finishCapture| Service
  Cubit -->|parseCaptureLine / parseAirmonCaptureLine / parseNmcliScanLine| Parser[HandshakeParser]
  Cubit -->|save record| History[HandshakeHistoryService]
  Service -->|detectEnvironment / start / finish| Repo[HandshakeRepository]
  Repo -->|rama hcx: stdbuf + hcxdumptool| Runner[IProcessRunner]
  Repo -->|rama airmon: nmcli loop + airmon-ng + airodump-ng| Runner
  Repo -->|hcxpcapngtool| Runner
  Repo -->|parseIwScan / parseNmcliScanLine| Parser
  Repo -->|pcapng/.cap en captures/ + .hc22000| Files[HcxCaptureFiles]
  History -->|save/load| HistoryRepo[HandshakeHistoryRepository]
  HistoryRepo -->|HiveBox handshake_captures| Hive[(Hive)]
  Panel -->|Historial| HistoryPanel[HistoryPanel<br/>selector]
```

- El **resolver** traduce el `HandshakeBackend` elegido a su builder; devuelve
  `null` si no hay backend. Los builders son puros: `buildScan` y
  `buildCapture`, con argumentos distintos por backend.
- El **parser** es puro: convierte rcascan, eventos v6/v7, `parseIwScan`
  (bloques `BSS`/`freq`/`signal`/`SSID`/`RSN`), líneas `nmcli -t`
  (`BSSID:SSID:CHAN:SIGNAL:SECURITY`), líneas de `airodump-ng`
  (`WPA handshake:`), versiones, interfaces y líneas `WPA*01/02` en entidades.
  También filtra hashes por BSSID cuando hay un único objetivo.
- El **repositorio** es el único que toca procesos y archivos, con ramas
  explícitas: hcx en `startScan`/`startCapture` (más `_convertCapture`) y
  airmon (`_startAirmonScan`, `_startAirmonCapture`, `_finishAirmonCapture`).
  La detección devuelve `HandshakeToolInfo` con `availableBackends`.
- El **cubit** mantiene el asistente, el backend de sesión, los eventos (máx.
  200), los contadores, el temporizador y la persistencia; nunca ejecuta
  `dart:io`.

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

- Durante `Scanning` el paso sigue siendo `target`; avanzar o cambiar de paso detiene la búsqueda y conserva los APs ya vistos.
- `Finishing` muestra «Procesando hashes…» mientras corre `hcxpcapngtool`; si
  no está, pasa directamente a guardar el `.cap`.
- `Finished` abre el resumen; el speed-dial permite volver a los eventos,
  abrir el historial, editar o crear una captura nueva.
- Cambiar de backend en **Adaptador** detiene cualquier búsqueda y limpia APs,
  objetivo y errores de escaneo.

### Inyección de deauth (`HandshakeInjectionStatus`)

`injectionStatus` es un `HandshakeInjectionStatusNotifier` (Dart puro, sin
Flutter) que publica el repositorio y consumen la UI local y la SDUI sin conocer
el backend. Lleva `phase`, `message`, `attempt` y `nextRetry`; `maxAttempts` no
se usa porque el worker no tiene límite de intentos.

| Fase | Significado |
|---|---|
| `unknown` | Valor por defecto del enum; la captura pasiva o global sin objetivos no publica estado. |
| `active` | Estado inicial al lanzar el worker y estado tras un ciclo con al menos una ráfaga OK; espera 10 s antes del próximo ciclo. |
| `retrying` | Ninguna ráfaga del ciclo tuvo éxito; backoff exponencial en curso (base 2 s, tope 20 s). |

- En producción el worker solo publica `active` y `retrying`. `testing`,
  `passive` y `unavailable` siguen en el enum por compatibilidad, pero no se
  emiten durante una captura airmon.
- `retrying` es warning: la UI local y la SDUI muestran la alerta con el motivo
  y el próximo reintento; `active` no muestra aviso.
- Un fallo de deauth **nunca** detiene `airodump-ng`, el timer ni la captura. El
  worker se detiene solo si el operador detiene la captura o si termina
  `airodump-ng`. El estado es efímero y se limpia al terminar la sesión.

## Errores

| Falla | `AppError` | UI |
|---|---|---|
| Falta `hcxpcapngtool` | — (airmon conserva el `.cap`; HCX no se ofrece) | Resultado con ruta `.cap` y aviso |
| Ningún backend instalado | `CouldNotExecute('no_capture_backend')` | `DdAlert` + reintentar entorno |
| `hcxdumptool` ausente o versión no reconocida | Sin error si hay airmon (el tile HCX no se muestra); si no, `no_capture_backend` | — |
| Sin `iw` / interfaces | `CouldNotExecute('wireless_interfaces_failed')` | `DdAlert` + actualizar adaptadores |
| Fallo al lanzar rcascan | `CouldNotExecute('hcx_scan_start_failed')` | `DdAlert` en el paso 2 |
| Fallo al lanzar captura hcx | `CouldNotExecute('hcx_capture_start_failed')` | evento de error + Editar/Nuevo |
| Fallo de conversión hcx | `CouldNotExecute('hcx_conversion_failed')` | `DdAlert`; la sesión se guarda con error |
| Fallo del bucle `nmcli` (airmon) | `CouldNotExecute('airmon_scan_failed')` | `DdAlert` en el paso 2 |
| NetworkManager no disponible (airmon) | `CouldNotExecute('airmon_network_unavailable')` | `DdAlert` con la acción de iniciar NetworkManager |
| Fallo de `airmon-ng start` (airmon) | `CouldNotExecute('airmon_capture_start_failed')` | evento de error + Editar/Nuevo |
| Monitor no queda en modo monitor | `CouldNotExecute('airmon_monitor_not_ready')` | `DdAlert` + restauración de WiFi |
| Fallo de conversión airmon | `CouldNotExecute('airmon_conversion_failed')` | `DdAlert`; la sesión se guarda con error |
| Fallo al preparar la salida | `CouldNotExecute('hcx_output_prepare_failed')` | `DdAlert` |
| Fallo al comprobar el entorno | `CouldNotExecute('hcx_environment_failed')` | `DdAlert` + reintentar entorno |
| Fallo al guardar Hive | `CouldNotExecute('handshake_history_save_failed')` | `DdAlert` + badge sin nube |
| No se puede leer el modo | `CouldNotExecute('interface_mode_unknown')` | `DdAlert` en el asistente |
| No se puede volver a managed | `CouldNotExecute('interface_restore_failed')` | `DdAlert` en el asistente |
| Sin root | `privilegeWarning` de estado | `DdAlert`; el botón de inicio queda deshabilitado |

## Rendimiento y límites

- Máximo 200 eventos en memoria y 100 APs en la lista; el resto se descarta.
- El volcado vive en `handshakes/captures/`: `<id>.pcapng` para HCX y
  `<id>-01.cap` para airmon. Se crea al arrancar la captura y el proceso lo
  escribe paquete a paquete. Se borra solo tras una conversión con hashes de una
  captura completada; en cancelación, fallo o ausencia de hashes se conserva y
  se muestra su ruta.
  `airodump-ng` deja además auxiliares (`*.csv`, `*.kismet.netxml`) que la app
  ignora y no forman parte del modelo.
- Se conserva el `.22000` (texto pequeño) cuando hay conversión, o el `.cap` de
  airmon cuando falta el conversor, más el documento Hive.
- La conversión lee el `.22000` completo; es un archivo de texto acotado por la
  duración de la captura.
- En airmon, una sonda best-effort ejecuta `hcxpcapngtool` sobre el `.cap` en
  crecimiento cada 3 s, escribe un `.hc22000.live` temporal y lo borra al
  detener. Sirve para notificar EAPOL/PMKID en vivo y, si hay objetivos
  seleccionados, disparar el auto-stop; la conversión final sigue siendo la
  fuente de verdad.
- No hay purga automática del historial todavía; el operador puede borrar la
  caja o los `.22000` manualmente.

## Diagnóstico de captura global

Si una red fija captura pero «Todas las redes» no:

- Ejecutar `./scripts/audit_handshake.sh` (o `RASPI_SUDO=1` para leer `/root`) y
  revisar el Markdown generado en la raíz; reemplaza la lista de comandos
  manuales.
- Revisar `/var/log/dry_devil/dry_devil.log` o `journalctl -u dry_devil`; la
  línea `handshake.capture_started` incluye el comando exacto y los errores de
  `hcxdumptool` aparecen como eventos.
- En airmon, «Todas las redes» + activo **no lanza `aireplay-ng`** porque no hay
  un BSSID objetivo: el modo activo global es pasivo en la práctica. Para
  forzar un handshake hay que seleccionar redes concretas.
- Si aparecen `failed to set frequency` o `interface is not on expected
  channel`, el adaptador no está cambiando de canal en monitor mode. Probar
  **Solo 2.4 GHz** o el backend **airmon**, que usa `airodump-ng` para el
  channel hopping.
- En modo pasivo no se fuerza ninguna reconexión: la captura global solo verá
  handshakes naturales. Para forzarlos, usar modo activo o seleccionar una red.
  Si el worker de deauth falla, se reintenta con backoff y la captura sigue; no
  hay fallback pasivo automático ni se detiene la captura.
- El adaptador interno Broadcom 43430 de la Pi Zero 2 W tiene soporte limitado
  de monitor mode e inyección; para captura global sostenida se recomienda un
  adaptador USB con monitor mode e inyección.

## Inyección, monitor y restauración

Con el backend airmon y modo activo:

- **Worker de deauth.** Con la captura en marcha, un worker persistente envía
  una ráfaga `aireplay-ng --deauth 10 -a <bssid> <mon>` por objetivo,
  secuencial, mientras `airodump-ng` sigue escuchando. No hay un test previo
  con `aireplay-ng --test`.
- **Cuándo falla una ráfaga.** No arranca, exit code distinto de 0, timeout de
  8 s (`deauthMaxDuration`), 0 ACKs o stderr con «injection is not working»,
  «not on channel» o «no such device». Una ráfaga colgada se mata a los 8 s y se
  reintenta.
- **Ciclo y backoff.** Si alguna ráfaga del ciclo tuvo éxito publica `active`,
  resetea fallos y espera 10 s (`deauthRetryInterval`); si venía fallando
  registra `handshake.deauth_recovered`. Si ninguna tuvo éxito publica
  `retrying` y espera backoff exponencial (base 2 s, tope 20 s) sin límite de
  intentos: no pasa a pasivo por sí solo.
- **Nunca corta la captura.** Un fallo de deauth solo se registra;
  `airodump-ng`, el timer y la duración de la captura siguen. El worker termina
  solo cuando el operador detiene la captura o cuando termina `airodump-ng`.
- **Monitor verificado con `iw`.** Antes de capturar se consulta
  `iw dev <mon> info` y se exige `type monitor`; el `-524` de `brcmfmac` es
  solo un warning y no alcanza para declarar listo el monitor
  (`handshake.monitor_verify_failed`). Si no es monitor, se intenta recuperar
  con `airmon-ng stop` + recarga del driver + `airmon-ng start`; si sigue mal
  se falla limpio con `airmon_monitor_not_ready` y se restaura WiFi
  (`handshake.monitor_recovered` si la recuperación funciona).
- **Canal revalidado.** Justo antes de entrar en monitor se revalida el canal
  de cada BSSID con un scan `nmcli` fresco; si falla se conserva el canal
  anterior y se registra `handshake.channel_refresh_failed` (éxito:
  `handshake.channel_refreshed`).
- **Restauración de red.** Se guarda `GENERAL.CONNECTION` del perfil antes de
  liberar la interfaz (`handshake.connection_saved`) y al terminar se restaura
  con `nmcli connection up id <perfil>`, comprobando `GENERAL.STATE`, con
  fallback a `nmcli device connect` (`handshake.network_restore` /
  `network_restore_ok` / `network_restore_failed`).

Eventos del worker: `handshake.deauth_attempt` (target, `command`/`args`,
`failureCount`), `deauth_burst` (ráfaga OK), `deauth_failed` (target, exit,
`timedOut`, salida), `deauth_retry_scheduled` (`failures`, `retryInMs`),
`deauth_recovered`, `deauth_worker_failed`, `deauth_stream_error` e
`injection_status_failed`. `capture_started` incluye `command`/`args`.

## Dependencias binarias

- `hcxtools` (`hcxpcapngtool`): **opcional**; si está, realiza la conversión a
  `.22000`. Sin él airmon conserva el `.cap`; HCX no se ofrece.
- `hcxdumptool` 6.x o 7.x (paquete separado de hcxtools): necesario solo para
  los backends HCX. Se recomienda 7.x compilado desde upstream; 6.x funciona
  con el builder v6. Si falta y airmon está instalado, la app sigue operativa.
- `aircrack-ng` (aporta `airmon-ng` y `airodump-ng`): necesario para el backend
  airmon. La app los localiza con `which`.
- `iw` para listar interfaces y capacidades, verificar `type monitor` de la
  interfaz y eliminarla al terminar.
- `nmcli` (NetworkManager) para el descubrimiento continuo de airmon con
  `device wifi list ifname … --rescan yes`, para liberar la interfaz antes de
  rcascan/captura hcx y de la captura airmon, y para reconectarla después con el
  perfil guardado (`GENERAL.CONNECTION`). Si no existe, la app no falla.
- `systemctl` (systemd) para detener NetworkManager/wpa_supplicant mientras el
  módulo usa el adaptador y volver a arrancar NetworkManager, wpa_supplicant y
  **`avahi-daemon`** al restaurar (mDNS). También best-effort.
- `coreutils` (`stdbuf`) para el buffering por línea.
- `id` (coreutils) para comprobar root.
