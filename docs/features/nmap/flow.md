# Feature: Nmap (Escaneo de redes)

## Objetivo

Permitir configurar, revisar y ejecutar escaneos de `nmap` desde la pantalla
táctil de 3,5" (480x320), sin escribir flags a mano, mostrando el comando exacto
y su salida en vivo.

> **Uso autorizado únicamente.** Nmap debe usarse solo contra redes propias o
> con autorización explícita. La feature no incluye un checkbox de autorización
> por decisión de producto; la responsabilidad es del operador.

## Flujo de usuario

1. En el navbar se elige **Escaneo de redes**. El panel se cierra y se monta
   `NmapPanel`.
2. El componente comprueba privilegios (`id -u`) y construye una vista previa.
3. El usuario recorre 5 pasos con los botones `‹` / `›` integrados en el appbar
   que dice **Escaneo de redes**. El appbar muestra `Paso n/5 · <paso>` y usa
   controles compactos de 40 px en la pantalla de 480x320.
   - **Objetivo**: selector estructurado de 4 octetos + máscara (`sin /`, `/0`
     … `/32`). Mantener pulsadas las flechas acelera el cambio. Es la única
     forma de introducir el objetivo: no hay teclado ni modo texto.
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
6. **Detener** termina el proceso. Al finalizar se muestra el código de salida,
   la duración y los botones **Editar** (vuelve a Confirmar) y **Nuevo**
   (reinicia el asistente).

Cada paso es un `DdScrollArea` con barra visible y botones arriba/abajo. Los
paneles internos usan `DdExpansionPanel`. Las opciones simples quedan
desplegadas; las avanzadas se agrupan al final en un panel **Opciones
avanzadas** plegado. Los títulos y botones compactos usan variantes más
pequeñas para ganar altura útil en la LCD.

**No se usa ningún `DdTextField` en Nmap.** Sin teclado, los números se editan
con `DdNumberSpinner` (IP) o `DdNumberStepper` (`−`/`+` con repetición
acelerada). El resto de opciones son botones de selección o toggles.

El objetivo inicial es `192.168.54.123` sin máscara. La IP/CIDR se compone como
`a.b.c.d` o `a.b.c.d/n` y se pasa a nmap como un único argumento.

## Cadena de responsabilidades

```mermaid
flowchart TD
  Panel[NmapPanel<br/>componente] -->|BlocBuilder| Cubit[NmapCubit]
  Cubit -->|build| Builder[NmapCommandBuilder]
  Cubit -->|checkPrivilege / start| Service[NmapService]
  Service -->|isRoot / start| Repo[NmapRepository]
  Repo -->|run id -u / start| Runner[IProcessRunner]
  Runner -->|Process.start| OS[(nmap o sudo -n nmap)]
```

- `NmapCubit` mantiene el paso actual, la configuración, la vista previa, el
  estado de ejecución y las líneas de consola.
- `NmapCommandBuilder` es una función pura de validación y construcción. No
  ejecuta nada.
- `NmapService` traduce `Result` del repositorio a `Output` tipados.
- `NmapRepository` es el único punto que habla con `IProcessRunner`.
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
  Para depurar escaneos privilegiados en el portátil hace falta configurar sudo
  sin contraseña para `nmap` o ejecutar la app como root.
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

## Persistencia

**No se persiste nada en esta versión.** La configuración y la salida viven solo
en memoria mientras el componente está montado.

Antes de implementar historial o guardado de salidas hay que definir una
**política de retención de salidas**:

1. Consentimiento y autorización del operador.
2. Ubicación y cifrado en reposo (Hive, disco, exportación).
3. Tiempo de retención y borrado seguro.
4. Acceso por usuario/sesión y auditoría.
5. Redacción de datos sensibles (hostnames, IPs, credenciales, hashes,
   handshakes).
6. Tamaño máximo y política de rotación.
7. Exportación y compartición.

Hasta que esa política esté aprobada, no se debe añadir una caja Hive ni escribir
salidas de nmap en disco.

## Dependencia externa

`nmap` debe estar instalado en el dispositivo:

```bash
sudo apt-get install -y nmap
```

La feature falla de forma controlada si el binario no existe al ejecutar.

## Tests

- Unitarios del builder: catálogo, validaciones, sudo/no-sudo, explicaciones.
- Unitarios del servicio y repositorio con fakes de `IProcessRunner`.
- Unitarios del cubit: privilegios, navegación, streaming, stop, edición,
  reinicio y truncado.
- Widgets: pasos, paneles, preview táctil, consola, scroll y ejecución.
- Integración: arranque, navegación al wizard y vista previa del comando sin
  ejecutar un escaneo real.
