---
name: debug
description: "Investigación de bugs basada en evidencia: preguntar, reproducir, aislar la capa, escribir un test que falle, corregir y verificar. Obligatorio antes de tocar código."
license: AGPL-3.0
---

# Debug basado en evidencia

## Cuándo cargar

Ante un bug, una regresión, un comportamiento intermitente o un “no funciona X”.
Cargalo **antes** de editar código, aunque el síntoma parezca obvio.

## Regla de oro

**No se corrige nada hasta tener una detección fehaciente.** Un síntoma no es
una causa. Una captura que funciona con una red y falla con otra no autoriza a
culpar al comando de captura: puede ser el backend, el parser, el estado del
cubit, la interfaz monitor, el adaptador o el sistema de archivos.

Prohibido en la fase de detección:

- asumir el backend (el usuario puede usar **airmon-ng**, no HCX);
- leer archivos completos o formatear todo el repo;
- hacer cambios “por si acaso” o mezclar varias hipótesis en un solo parche;
- construir `.deb` o correr la suite completa;
- decir “ya lo arreglé” sin un test que haya fallado antes y pase después.

## Fase 0 — Encuadre y preguntas

Primero reconstruí el caso. Si el operador no dio un dato, pedilo **una sola vez**
en una lista corta y accionable. Preguntas mínimas:

### Backend y herramientas

- ¿airmon-ng, HCX 6.x, HCX 6.3.x o HCX 7.x? ¿Qué backend estaba seleccionado en
  la UI?
- Salida de:
  - `airmon-ng --version` o `hcxdumptool -v`
  - `airodump-ng --help | head`
  - `hcxpcapngtool -v`
  - `iw --version`
- ¿El backend se eligió automáticamente o lo cambió el operador?

### Reproducción exacta

- Pasos desde que abre la app hasta que falla.
- ¿Red única, varias redes o **Todas las redes**?
- ¿Modo pasivo o activo?
- ¿Banda automática, solo 2.4 o solo 5?
- ¿“Detener al primer handshake” activado?
- ¿Duración máxima?
- ¿Falló siempre, algunas veces o solo con el adaptador interno?
- ¿Qué se esperaba y qué se vio exactamente?

### Comando único de auditoría

No pidas una lista de scripts sueltos. Para bugs de captura, ejecutá primero:

```bash
./scripts/audit_handshake.sh
# Si hace falta leer /root y /var/log:
RASPI_SUDO=1 ./scripts/audit_handshake.sh
```

Genera `audit-handshake-<UTC>.md` en la raíz. Incluye versión instalada, logs,
interfaces/driver, procesos, archivos `.cap/.pcapng/.hc22000`, tipos de hash,
conversión del último capture, hashcat/potfile y `dmesg`. Es no invasivo: no
cambia monitor mode ni captura. Analizá primero `## Hallazgos automáticos` y
`## Archivos de captura`; si faltan secciones root, repetí con `RASPI_SUDO=1`.

### Evidencia del dispositivo

- Modelo de Pi, SO y versión del kernel.
- Adaptador: interno (`brcmfmac`, `wlan0`) o USB; driver; salida de:
  - `iw dev`
  - `iw list` (solo la sección de monitor/frecuencias)
  - `ip link`
- ¿La interfaz estaba en monitor? ¿Qué nombre (`wlan0mon`)?
- Log de la app: `/var/log/dry_devil/dry_devil.log` o
  `journalctl -u dry_devil -n 200 --no-pager`.
- Eventos del kernel: `dmesg | tail -80` y `journalctl -k -n 80`.
- Archivos: `ls -l <application-support>/dry_devil/handshakes/captures/`.
- Si hay un `.pcapng`/`.cap`, tamaño y mtime; ¿crecía durante la captura?
- Código de salida del proceso y último evento mostrado en la UI.

### Comando real

El log `handshake.capture_started` debe incluir el comando exacto. Si no está,
agregar ese dato es parte de la detección, no de la corrección.

## Fase 1 — Detección fehaciente

Objetivo: separar **UI / cubit / servicio / repositorio / integración / hardware**
y producir una causa con evidencia.

1. **Reproducir el camino real**, no uno supuesto. Confirmar:
   - backend elegido;
   - comando exacto;
   - interfaz usada;
   - si el proceso llegó a arrancar;
   - si el archivo de captura se creó y creció;
   - si el parser recibió líneas;
   - si el proceso terminó solo o fue detenido;
   - si la conversión encontró hashes.
2. **Construir una línea de tiempo**:
   `start → monitor → captura → eventos → salida → conversión → resultado`.
   La primera discontinuidad es el bug, no la última.
3. **Aislar por capas**:
   - ¿El comando se construyó mal? → test del builder.
   - ¿El proceso no arrancó o murió? → repositorio + salida real.
   - ¿El proceso capturó pero no se mostró/paró? → parser/cubit.
   - ¿Se capturó pero el archivo no quedó? → repositorio/filesystem.
   - ¿El adaptador no entra en monitor o no cambia de canal? → integración/hardware.
4. **Hipótesis explícitas** con evidencia y confianza:
   - `H1` — descripción; evidencia; confianza alta/media/baja; cómo refutarla.
   - No más de 3 hipótesis activas.
5. **Chequeos específicos de airmon-ng**:
   - `airmon-ng start` creó realmente un monitor; nombre en la salida.
   - ¿Quedó un `wlan0mon` viejo? `iw dev` + `airmon-ng status`.
   - `airodump-ng` recibe `--bssid`/`--channel` correctos o `--band` en global.
   - `--write` apunta a `captures/<id>` y aparece `<id>-01.cap`.
   - `--write-interval 1` está presente.
   - `aireplay-ng` se lanza solo si hay objetivo y modo activo.
   - El orden de parada no destruye el `.cap` antes de convertirlo:
     `airodump-ng` → `aireplay-ng` → `airmon-ng stop` → `iw dev del` → conversión.
   - El parser busca `WPA handshake:` en stdout de `airodump-ng`.
   - La selección “Todas las redes” no envía `--bssid` ni `--channel`.
   - ¿El handshake es PMKID (`WPA*01`) o EAPOL (`WPA*02`)? Airodump no
     imprime PMKID como `WPA handshake:`; el auto-stop no puede depender de eso.
   - ¿Airodump usa `\r` para refrescar el header? `LineSplitter` corta por `\n`;
     probar el stdout real con `cat -v` y comprobar si llega alguna línea.
   - La conversión `.cap` no borra el archivo antes de leerlo.
   - Comparar la versión instalada (`dpkg-query -W dry-devil`) con el código:
     una ruta `handshakes/tmp/` indica una build anterior a `handshakes/captures/`.
6. **Chequeos específicos de HCX** (si aplica):
   - versión y dialecto (`6`, `6.3`, `7`);
   - `-F`/`-f`/`-c`, `-t`, `--errormax`;
   - `--exitoneapol` solo si la versión lo soporta;
   - parser de la tabla 6.3 vs líneas `M123` de 7.

### Salida de la fase 1

```text
## DETECCIÓN
- Backend real:
- Comando real:
- Línea de tiempo:
- Primera discontinuidad:
- Evidencia (path:line / log / comando):
- Hipótesis (máx. 3):
- Capa responsable:
- Confianza:
- Qué falta para confirmar:
```

No avanzar a la fase 2 sin esta salida.

## Fase 2 — Informar y planificar

Antes de editar, informar al operador:

- qué se observó;
- cuál es la causa confirmada o la hipótesis principal;
- qué capas se tocarían;
- qué test va a demostrar el bug;
- riesgos y alternativas;
- si el cambio es grande (varias capas, contratos, UI + remoto, migración),
  **pedir aprobación y esperar**.

Formato:

```text
## PLAN
- Causa:
- Cambio mínimo:
- Test que debe fallar antes:
- Pasos (1–5):
- Riesgo:
- ¿Requiere aprobación?:
```

## Fase 3 — Test primero

El test debe reproducir el error **antes** de corregirlo:

1. Elegir la capa más interna que pueda fallar por la causa detectada.
2. Escribir el test con un fake o fixture que represente el caso real.
3. Ejecutarlo solo y confirmar que falla por la razón esperada.
4. Recién entonces corregir.
5. Ejecutar el mismo test y los tests vecinos.

Tests útiles para bugs como el de handshakes:

- **builder**: argumentos exactos de airmon (`--bssid`, `--channel`, `--band`,
  `--write`, `--write-interval`) para red única, multi-red y global.
- **repositorio**: orden `airmon-ng start` → `airodump-ng` → `aireplay-ng` →
  stop → conversión; que no se borre el `.cap` antes de convertir.
- **parser**: línea `WPA handshake:` y tabla HCX 6.3.
- **cubit**: auto-stop con M1+M2, cancelación, estado `finishing`, archivo
  conservado, ruta visible.
- **widget**: botón “Terminar captura” visible y operativo.
- **filesystem**: `.pcapng`/`.cap` existe desde el inicio y sobrevive a cancelar.

No escribir tests de relleno ni correr la suite completa en cada iteración.

## Fase 4 — Subagentes y progreso

El hilo principal orquesta; no implementa ni lee archivos completos.

1. `explore`: relevar el camino real y devolver `path:line`, comandos y tests
   existentes. Máximo 2 rondas.
2. `planner`: convertir la detección en 1–5 pasos con criterio de “done” y test.
3. `implementer`: un paso por vez, un solo escritor.
4. `test-fixer`: solo si un test falla tras el cambio mínimo.
5. `verifier`: al final, analyze + tests dirigidos (o gate si el operador lo
   pide).

Después de **cada fase** enviar un progreso corto:

```text
## PROGRESO
- Fase:
- Hecho:
- Evidencia:
- Siguiente:
- Bloqueo:
```

No lanzar implementadores en paralelo sobre el mismo árbol. No pedir al usuario
que repita datos ya obtenidos.

## Fase 5 — Verificación

- El test que fallaba ahora pasa.
- Los tests de la capa afectada pasan.
- `flutter analyze` limpio.
- Si aplica, build de Linux y prueba real en el dispositivo.
- Evidencia real del comando/log, no solo el test.
- `git diff --stat`: sin archivos ajenos ni formateo masivo.
- Reportar qué **no** se pudo verificar.

```text
## VERIFICACIÓN
- Test de reproducción: antes FAIL → ahora PASS
- Tests vecinos:
- Analyze:
- Build:
- Evidencia en dispositivo:
- Archivos:
- Pendiente/bloqueo:
```

## Presupuesto de contexto

- Usar `grep`/`glob` y `read` por rangos; nunca archivos de 900 líneas.
- Delegar la exploración a `explore`.
- No repetir logs ni resúmenes completos.
- No ejecutar `dart format lib test`: formatear solo los archivos tocados.
- No construir el `.deb` hasta que la detección y el test estén cerrados.
- Si el contexto supera ~150k, compactar con `./scripts/oc_compact.sh`.

## Anti-patrones que ya causaron retrabajo

- Diagnosticar HCX cuando el operador usaba airmon-ng.
- Cambiar el comando de captura sin comprobar el backend real.
- Arreglar el auto-stop sin distinguir M1+M2 de M1+M2+M3.
- Decir “el archivo se crea al final” sin revisar quién lo abre y quién lo borra.
- Formatear todo el repositorio y ensuciar el diff.
- Construir paquetes antes de tener un test que demuestre el fallo.
- No informar progreso hasta el final.

## Criterio de cierre

Un bug está cerrado solo si:

1. hay una causa confirmada con evidencia;
2. existe un test que fallaba por esa causa;
3. el test pasa después del cambio mínimo;
4. analyze está limpio;
5. se verificó en la capa real o se documentó el bloqueo;
6. el operador recibió el reporte y los riesgos.
