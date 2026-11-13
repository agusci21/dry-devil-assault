# Feature: Nmap (Escaneo de redes)

## Objetivo

Permitir configurar, revisar y ejecutar escaneos de `nmap` desde la pantalla
táctil de 3,5" (480x320), sin escribir flags a mano, mostrando el comando exacto
y su salida en vivo.

> **Uso autorizado únicamente.** Nmap debe usarse solo contra redes propias o
> con autorización explícita. La feature no incluye un checkbox de autorización
> por decisión de producto; la responsabilidad es del operador.
>
> **Estado (2026-11-13).** La entrada híbrida ya está implementada para el
> objetivo IP/CIDR y los campos numéricos: se usan los steppers/spinners y la
> edición directa de cada octeto al tocarlo. La cobertura total de flags
> operativos sigue pendiente. Ver `AGENTS.md` y
> `docs/features/dos/technical-debt.md` §2–§3.

## Flujo de usuario

1. En el navbar se elige **Escaneo de redes**. El panel se cierra y se monta
   `NmapPanel`.
2. El componente comprueba privilegios (`id -u`) y construye una vista previa.
3. El usuario recorre 5 pasos con los botones `‹` / `›` integrados en el appbar
   que dice **Escaneo de redes**. El appbar muestra `Paso n/5 · <paso>` y usa
   controles compactos de 40 px en la pantalla de 480x320.
   - **Objetivo**: selector estructurado de 4 octetos + máscara (`sin /`, `/0`
     … `/32`). Mantener pulsadas las flechas acelera el cambio. Tocar el valor de
     un octeto lo edita directamente, sin lápiz ni diálogo de dirección
     completa.
   - **Escaneo**: técnicas comunes y puertos visibles; técnicas exóticas,
     descubrimiento de hosts y orden secuencial en **Opciones avanzadas**.
   - **Detección**: `-sV`, `-O`, `-A` y `--open` visibles; sondas restantes,
     intensidad, intentos de SO y categorías NSE en **Opciones avanzadas**.
   - **Avanzado**: timing visible; rendimiento, MTU, envío, verbosidad, evasión
     y flags TCP en **Opciones avanzadas**.
   - **Confirmar**: comando coloreado, resumen y explicación.
4. En **Confirmar** cada palabra resaltada del comando es táctil: abre el paso
   que controla esa opción. Las filas de la explicación hacen lo mismo.
5. **Ejecutar escaneo** arranca el proceso y muestra la consola en vivo. El
   usuario puede desplazarse con dedo/rueda y con los botones de scroll.
6. Al terminar, el reporte XML de nmap se transforma en una **pantalla
   dedicada de resultados** tipo Zenmap. **Nunca hay dos appbars**: los
   resultados en vivo no pintan barra interna y el historial oculta la cabecera
   del shell mientras muestra el detalle, de modo que siempre queda una sola
   barra superior.
   - **Appbar de resultados**: conserva el título **Escaneo de redes** y
     reemplaza el subtítulo por `n/m · IP · hostname` con un punto de color para
     el estado del host. A la izquierda del texto están `‹` / `›` para recorrer
     hosts; el índice se mueve junto con la lista y el detalle.
   - **Menú de acciones (speed dial)**: consola, lista de hosts, topología y
     apagado se agrupan en un único botón de acciones en la esquina superior
     derecha. Al abrirlo, el propio botón se transforma en una `X` y las
     acciones se despliegan hacia abajo con etiquetas, sin scrim ni popup; la
     pantalla de fondo sigue visible. El indicador de guardado (nube verde) va
     como badge del botón, no como un botón extra.
   - **Lista**: hosts activos con el nombre de host como título y la IP como
     subtítulo cuando nmap la conoce; icono de SO con nombre y versión; badge de
     puertos abiertos y de vulnerabilidades. Cada tarjeta es táctil y abre el
     detalle del host. La tarjeta seleccionada se ancla automáticamente dentro
     del área visible (`Scrollable.ensureVisible`), sin quedar cortada.
   - **Topología**: mapa radial con los hosts alrededor del dispositivo. Los
     hosts con traceroute se colocan en anillos según sus saltos. La navegación
     usa una brújula de botones (oeste, norte, sur, este y abrir); el mapa
     también selecciona el host más cercano al tocarlo.
   - **Detalle**: resumen colapsable (estado, direcciones, MAC/fabricante,
     icono/nombre/versión/probabilidad de SO, uptime, distancia, latencia),
     panel desplegable de **Vulnerabilidades** con severidad y CVEs detectados
     por NSE, puertos con servicio/versión/CPE/scripts NSE, coincidencias de
     SO, scripts de host y ruta (traceroute). **Cada sección y cada puerto o
     vulnerabilidad se pliegan por separado**, para que el operador oculte la
     salida NSE que no le interesa. La navegación entre hosts es con `‹` / `›`
     del appbar; el contenido se desplaza con `DdScrollArea` y vuelve al inicio
     al cambiar de host.
   - **Auditoría profunda de vulnerabilidades**: botón primario visible en el
     detalle del host, apenas debajo del resumen. Abre el módulo de
     Vulnerabilidades con el host, sus puertos TCP, sus servicios web y los
     hallazgos NSE ya descubiertos. Precarga el perfil **Profundo** y pide
     confirmación antes de aplicar el plan; no inicia el escaneo
     automáticamente. También está disponible desde el historial de escaneos y
     como acción del speed dial de resultados (**Auditar host seleccionado**)
     para no depender de abrir el detalle.
   - **Repetir escaneo**: abre el asistente en el paso 1 con la IP del host ya
     seleccionada. Bajo el mismo panel se ofrecen comandos sugeridos (servicios
     y SO, escaneo profundo, vulnerabilidades, descubrimiento NSE y UDP) con su
     comando exacto; al tocar uno se configura el asistente y se salta a
     **Confirmar**.
   - En pantallas grandes (≥400x520 lógicos) la lista o el mapa se muestran
     junto al detalle del host seleccionado, en dos columnas, sin repetir la
     cabecera de navegación del detalle.
   - El resultado se guarda automáticamente en Hive y queda disponible en
     **Historial**. Desde el historial también se puede repetir el escaneo de
     un host o aplicar una sugerencia.
7. **Detener** termina el proceso con un botón **solo de icono** (`stop`) en la
   cabecera de la consola, sin texto redundante. Esa cabecera también muestra el
   estado, la duración y el número de líneas en la misma fila que el título de
   la consola: no se apilan dos filas. Al finalizar, **Editar** (vuelve a
   Confirmar) y **Nuevo** (reinicia el asistente) también son iconos.

Cada paso es un `DdScrollArea` con barra visible y botones arriba/abajo. Los
paneles internos usan `DdExpansionPanel`. Las opciones simples quedan
desplegadas; las avanzadas se agrupan al final en un panel **Opciones
avanzadas** plegado. Los títulos y botones compactos usan variantes más
pequeñas para ganar altura útil en la LCD.

**La UI mantiene el camino táctil y añade edición manual opcional.** Los números
se editan con `DdNumberSpinner` (IP) o `DdNumberStepper` (`−`/`+` con repetición
acelerada), y también tocando el valor para escribir un número. En el objetivo
IP/CIDR se toca cada octeto para editarlo; no hay lápiz ni diálogo de dirección
completa. El resto de opciones son botones de selección o toggles.

El objetivo inicial es la subred local del dispositivo terminada en `.0/24`
(por ejemplo `192.168.1.0/24`), calculada desde `ISystemInfoService`. Si no se
puede leer la IP local, se conserva el fallback `192.168.54.0/24`. La IP/CIDR se
compone como `a.b.c.d` o `a.b.c.d/n` y se pasa a nmap como un único argumento.

## Cadena de responsabilidades

```mermaid
flowchart TD
  Panel[NmapPanel<br/>componente] -->|BlocBuilder| Cubit[NmapCubit]
  Cubit -->|build| Builder[NmapCommandBuilder]
  Cubit -->|checkPrivilege / start| Service[NmapService]
  Service -->|isRoot / start| Repo[NmapRepository]
  Repo -->|run id -u / start| Runner[IProcessRunner]
  Repo -->|-oX scratch + read/delete| Xml[NmapXmlOutputFactory]
  Cubit -->|parse XML| Parser[NmapReportParser]
  Cubit -->|save record| History[NmapHistoryService]
  History -->|save/read| HistoryRepo[NmapHistoryRepository]
  HistoryRepo -->|write/read| Hive[(HiveBox nmap_scans)]
  Panel -->|Historial| HistoryPanel[NmapHistoryPanel]
  HistoryPanel -->|load| History
  Runner -->|Process.start| OS[(nmap o sudo -n nmap)]
```

- `NmapCubit` mantiene el paso actual, la configuración, la vista previa, el
  estado de ejecución, las líneas de consola, el tiempo transcurrido, la
  pestaña de resultados y el reporte parseado. Un `Timer.periodic` de 1 s
  actualiza `elapsed` mientras nmap trabaja (el contador ya no se queda clavado
  en 1 s). Al inicializar o reiniciar, propone la subred local `/24`; las
  acciones `rescanHost` y `applySuggestion` reutilizan el asistente para lanzar
  un seguimiento sobre un host descubierto.
- `NmapCommandBuilder` es una función pura de validación y construcción. No
  ejecuta nada.
- `NmapService` traduce `Result` del repositorio a `Output` tipados.
- `NmapRepository` es el único punto que habla con `IProcessRunner`: añade
  `-oX <scratch>` a la invocación y expone `NmapSession.reportXml`.
- `NmapXmlOutputFactory` crea el archivo temporal, lo lee con un límite de
  4 MB y lo borra siempre (incluido el caso de error o cancelación).
- `NmapReportParser` convierte el XML de nmap en `NmapScanReport`: hosts,
  direcciones, hostnames, puertos, servicios, CPE, scripts, SO, traceroute y
  estadísticas. Es tolerante con elementos desconocidos. Las vulnerabilidades
  (`CVE-*`, `VULNERABLE`, `Risk factor`) se derivan de los scripts host/puerto
  en `NmapHost.vulnerabilities`, sin persistir campos adicionales.
- `NmapResultScreen` es la pantalla dedicada reutilizada por el escaneo en vivo
  y por el historial. `NmapTopologyLayout` calcula anillos y selección
  direccional; `NmapTopologyView` pinta el mapa y la brújula.
- `NmapHistoryService`/`NmapHistoryRepository` guardan y leen
  `NmapScanRecord`; `HiveNmapHistoryStore` abre la caja `nmap_scans` en el
  límite de infraestructura.
- `IProcessRunner.start` expone `stdoutLines`, `stderrLines`, `exitCode` y
  `kill`.

## Estados

```mermaid
stateDiagram-v2
  [*] --> Configuring
  Configuring --> Running: start()
  Running --> FinishedCompleted: exit 0
  Running --> FinishedFailed: exit != 0
  Running --> FinishedCancelled: stop() / close()
  FinishedCompleted --> Configuring: edit() / newScan()
  FinishedFailed --> Configuring: edit() / newScan()
  FinishedCancelled --> Configuring: edit() / newScan()
```

- `Configuring`: asistente y vista previa.
- `Running`: proceso vivo, consola con auto-seguimiento.
- `Finished`: `completed`, `failed` o `cancelled`.

Si el usuario cambia de feature, `NmapPanel.dispose()` cierra el cubit, que
detiene el proceso. Esto evita escaneos huérfanos, pero implica que **salir de
la pantalla cancela el escaneo**.

## Privilegios y `sudo`

- En la Raspberry Pi la app corre como **root** (`User=root` en systemd), por lo
  que ejecuta `nmap` directamente.
- En desarrollo (usuario normal) la app detecta `id -u != 0` y antepone
  `sudo -n nmap`. `-n` evita que sudo intente pedir contraseña sin TTY.
- Si sudo requiere contraseña, el proceso falla y la consola muestra el error.
  Para depurar escaneos privilegiados en el portátil hay dos opciones:
  1. Ejecutar la app como root con la configuración de VS Code
     **Dry Devil · Linux 480x320 (root/sudo)**. Usa
     `scripts/flutter_as_root.sh` como `customTool`, pide credenciales con
     `pkexec` (o `sudo` + `zenity`) y devuelve la propiedad de `build/`,
     `.dart_tool/` y `linux/flutter/` al terminar.
  2. Configurar sudoers sin contraseña **solo para nmap** y lanzar la
     configuración normal; el builder usará `sudo -n nmap`:

     ```sudoers
     # /etc/sudoers.d/dry-devil-nmap
     tu_usuario ALL=(root) NOPASSWD: /usr/bin/nmap
     ```

     Valida con `sudo visudo -c` y usa `sudo -n nmap --version` para
     comprobar que no pide contraseña.
- La vista previa muestra `sudo -n` en rojo cuando corresponde.

## Validación y seguridad

- Los flags **no** se escriben libremente: el catálogo estructurado es la única
  vía para añadir opciones de nmap. Los campos de texto solo aportan valores
  (objetivos, puertos, nombres de scripts y argumentos NSE).
- Los argumentos se pasan a `Process.start` como **lista**, nunca a través de un
  shell (`sh -c`), por lo que no hay interpolación de comandos.
- Se validan objetivos, puertos, números, tiempos, nombres de scripts y claves
  de argumentos antes de construir el comando. Si algo falla, se muestra un
  `DdAlert` y se deshabilita el avance/ejecución.
- `--exclude`, `-D`, `-S`, `-e`, `--dns-servers`, `--spoof-mac` y `--proxies`
  tienen validación básica de caracteres.
- La salida se limita a `NmapCubit.maxOutputLines = 2000` líneas para no agotar
  la RAM de la Pi Zero 2 W. Si se recorta, la consola lo indica.

## Catálogo

Ver [`catalog.md`](catalog.md) para la lista completa de opciones expuestas.

## Errores

| Falla | `AppError` | UI |
|---|---|---|
| Objetivo vacío o inválido | `CouldNotExecute('nmap_target_required' / 'nmap_target_invalid')` | `DdAlert` y avance deshabilitado |
| Puertos/valores inválidos | `CouldNotExecute('nmap_*_invalid')` | `DdAlert` con el detalle |
| Privilegios no detectados | `nmap_privilege_check_failed` | Se asume sudo -n |
| nmap no se puede iniciar | `CouldNotExecute('nmap_start_failed')` | Consola con línea de error |
| nmap termina con código ≠ 0 | — | Estado `Falló (código N)` |
| No se puede guardar el historial | `CouldNotExecute('nmap_history_save_failed')` | `DdAlert` en la pantalla de resultados |
| No se puede leer el historial | `CouldNotExecute('nmap_history_load_failed')` | `DdAlert` con **Reintentar** |

## Persistencia

Cada escaneo terminado se guarda en la caja Hive **`nmap_scans`** con:

- comando visible, objetivos/red, resultado (`completed`/`failed`/`cancelled`),
  código de salida, inicio, fin, duración y fecha de guardado;
- el reporte completo (hosts, direcciones, puertos, servicios, CPE, scripts,
  SO, traceroute y estadísticas).

El modelo de cajas/documentos está en
[`data-model.md`](data-model.md). La caja se abre en
`HiveNmapHistoryStore`, nunca en la UI ni en el cubit. `HiveBootstrap.initForApp`
inicializa Hive en el directorio de soporte de la app antes del composition
root.

El XML de nmap sigue siendo **temporal**: `NmapXmlOutputFactory` crea un
directorio privado en `/tmp`, limita la lectura a 4 MB para no agotar la RAM de
la Pi Zero 2 W y borra el archivo y el directorio en cuanto termina el proceso
(también al cancelar o fallar). Lo que se conserva es el documento Hive, no el
XML crudo.

Política actual y límites:

1. Uso local del operador; no hay exportación ni compartición desde la UI.
2. Sin cifrado en reposo ni purga automática todavía; la caja puede contener
   IPs y hostnames sensibles.
3. El historial se lee completo; no se filtra por red ni por fecha.
4. La retención/rotación y el borrado seguro quedan como decisión de producto
   antes de añadir más funciones de compartición.

## Historial

`FeatureOption.history` monta `NmapHistoryPanel`. El panel carga
`NmapHistoryService.load()`, muestra red, fecha/hora, comando, hosts, puertos y
resultado, y al tocar un registro reutiliza `NmapResultScreen` (lista,
topología y detalle) con los datos guardados. El botón de refrescar vuelve a
leer la caja.

## Dependencia externa

`nmap` debe estar instalado en el dispositivo:

```bash
sudo apt-get install -y nmap
```

La feature falla de forma controlada si el binario no existe al ejecutar.

## Uso desde Bettercap (segundo plano)

El módulo Bettercap puede usar `INmapService` (más `INmapCommandBuilder` y
`NmapReportParser`) para completar su inventario de hosts. **No** es un segundo
módulo Nmap ni sustituye al asistente interactivo:

- **Nivel 1**: `-sn -R` sobre el CIDR de la interfaz (ping sweep + DNS inverso).
- **Nivel 2**: además, un único escaneo UDP `-p137,5353` con
  `nbstat,dns-service-discovery`, limitado a **16** IPs sin nombre.
- Una sola ejecución a la vez, con throttle de **60 s**, y cancelación al
  parar/salir/cerrar el motor o cambiar de interfaz.
- No escribe en `nmap_scans` ni aparece en **Historial**; sus resultados se
  fusionan en memoria con los hosts nativos (Bettercap tiene prioridad).
- Si nmap falta o falla, Bettercap muestra un aviso y sigue con su
  descubrimiento; el asistente interactivo, en cambio, seguirá requiriendo el
  binario instalado.

## Tests

- Unitarios del builder: catálogo, validaciones, sudo/no-sudo, explicaciones.
- Unitarios del servicio y repositorio con fakes de `IProcessRunner` y de la
  fábrica de XML temporal.
- Unitarios del parser de reportes: XML completo, hosts caídos, atributos
  ausentes, CDATA/comentarios/entidades y XML malformado.
- Unitarios del cubit: privilegios, navegación, streaming, stop, edición,
  reinicio, truncado, parseo del reporte, guardado en historial y temporizador
  de duración.
- Unitarios del historial: serialización del registro, repositorio (Hive store
  fake), servicio, cubit y caja Hive real sobre un directorio temporal.
- Widgets: pasos, paneles, preview táctil, consola, pantalla de resultados,
  lista/topología, detalle de host, historial, scroll y ejecución.
- Integración: arranque, navegación al wizard y vista previa del comando sin
  ejecutar un escaneo real.
