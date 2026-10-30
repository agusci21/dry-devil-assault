# Feature: Hashcat — perfiles de esfuerzo

## Objetivo

Traducir una decisión de producto (**Ligero / Equilibrado / Intenso /
Máximo**) a flags reproducibles de hashcat, sin exponer al operador la
aritmética de `-w`, `-O` y reglas. El perfil se guarda en el job para que un
restore reanudado use exactamente la misma configuración.

Todos los perfiles:

- usan `-m 22000` automático para `.hc22000`/`.22000` (override solo en
  Avanzado);
- usan `-a 0` (wordlist) con reglas;
- refrescan el estado con `--status --status-timer 2`
  (`HashcatEffortProfile.statusTimerSeconds`);
- **no** fijan `-n` ni `-u`;
- dejan la selección de dispositivo (`-D`/`-d`) a la elección manual del paso
  **Dispositivo**.

## ¿Qué hace `-w`?

`-w` (`--workload-profile`, valores 1–4) **no cambia el ataque ni las
contraseñas que se prueban**: cambia cuánta CPU/GPU puede consumir hashcat y,
por lo tanto, la velocidad y el calor. `1` es la carga más baja (equipo más
responsivo y frío); `4` es la máxima (más velocidad, más consumo y riesgo de
que el equipo se ponga lento o caliente). `-O` activa el kernel optimizado de
hashcat: más velocidad, pero con límites de longitud de contraseña. Las reglas
(`-r`) sí cambian los candidatos generados.

El operador elige la combinación en el **paso Perfil**; no se expone la
aritmética de flags en la pantalla, solo el nombre del perfil y su resumen.

## Tabla de perfiles

| Perfil | `id` | `-w` | `-O` | Reglas (`-r`) | Uso |
|---|---|---|---|---|---|
| Ligero | `light` | 1 | sí | `dd_basic.rule` | Menor consumo y temperatura; cobertura básica. |
| Equilibrado | `balanced` | 2 | sí | `dd_basic.rule` | Consumo moderado; cobertura básica (recomendado). |
| Intenso | `intense` | 3 | no | `dd_basic.rule`, `dd_years.rule` | Más candidatos y años; requiere más tiempo. |
| Máximo | `maximum` | 4 | no | `dd_combo.rule` | Capitalización + año + símbolo; cobertura máxima y plena carga. |

### Correspondencia con las entidades

```text
light     → workloadProfile: 1, optimizedKernel: true,  ruleIds: [basic]
balanced  → workloadProfile: 2, optimizedKernel: true,  ruleIds: [basic]
intense   → workloadProfile: 3, optimizedKernel: false, ruleIds: [basic, years]
maximum   → workloadProfile: 4, optimizedKernel: false, ruleIds: [combo]
```

`HashcatEffortProfile.fromId` acepta mayúsculas y espacios sobrantes. Un id
vacío o desconocido cae en `balanced`; un job antiguo sin `effortProfile`
también se reanuda como Equilibrado.

## Comandos exactos

Los placeholders `<jobDir>`, `<hash>`, `<dict>`, `<device>` y `<rule>` los
resuelve el repositorio con las rutas del job y el dispositivo elegido. El
flag `-D` solo se añade si el tipo de dispositivo tiene backend fiable;
`--force` y `--hwmon-temp-abort` solo si el operador los activa.

### Ligero

```text
hashcat -m 22000 -a 0 -w 1 -O -d <device> [-D <backend>] [--force] \
  --session <job> --restore-file-path <jobDir>/restore \
  --potfile-path <jobDir>/hashcat.potfile \
  --outfile <jobDir>/found.txt --outfile-format=2 \
  -r dd_basic.rule --status --status-timer=2 \
  [--hwmon-temp-abort=<C>] \
  <hash> <dict>
```

### Equilibrado

```text
hashcat -m 22000 -a 0 -w 2 -O -d <device> [-D <backend>] [--force] \
  --session <job> --restore-file-path <jobDir>/restore \
  --potfile-path <jobDir>/hashcat.potfile \
  --outfile <jobDir>/found.txt --outfile-format=2 \
  -r dd_basic.rule --status --status-timer=2 \
  [--hwmon-temp-abort=<C>] \
  <hash> <dict>
```

### Intenso

```text
hashcat -m 22000 -a 0 -w 3 -d <device> [-D <backend>] [--force] \
  --session <job> --restore-file-path <jobDir>/restore \
  --potfile-path <jobDir>/hashcat.potfile \
  --outfile <jobDir>/found.txt --outfile-format=2 \
  -r dd_basic.rule -r dd_years.rule --status --status-timer=2 \
  [--hwmon-temp-abort=<C>] \
  <hash> <dict>
```

### Máximo

```text
hashcat -m 22000 -a 0 -w 4 -d <device> [-D <backend>] [--force] \
  --session <job> --restore-file-path <jobDir>/restore \
  --potfile-path <jobDir>/hashcat.potfile \
  --outfile <jobDir>/found.txt --outfile-format=2 \
  -r dd_combo.rule --status --status-timer=2 \
  [--hwmon-temp-abort=<C>] \
  <hash> <dict>
```

## Justificación en Raspberry Pi Zero 2 W

La Pi Zero 2 W tiene una CPU ARM de cuatro núcleos, 512 MB de RAM y **sin
GPU**. El modo 22000 (WPA) es comparativamente caro por candidato, así que el
cuello de botella es CPU y temperatura, no el número de palabras del
diccionario.

### `-w` (workload profile)

- `-w 1` reduce el trabajo por lanzamiento y el pico de memoria. Es el perfil
  seguro para una primera prueba o para la Pi con poca ventilación.
- `-w 2` es el equilibrio por defecto de hashcat; usa más memoria que `-w 1`
  pero mantiene el sistema interactivo.
- `-w 3` aumenta el trabajo en vuelo y la presión sobre los 512 MB. Puede
  provocar swaps y calentamiento sostenido; por eso el perfil Intenso avisa y
  deja la auto-pausa disponible.
- `-w 4` es el máximo. En la Pi Zero 2 W puede dejar la UI poco responsiva y
  disparar la temperatura; se reserva para sesiones vigiladas.

Ningún perfil usa `-w 5` (reservado a GPU/entornos con mucha memoria).

### `-O` (kernel optimizado)

- `-O` reduce el uso de memoria y acelera el kernel, pero **limita la longitud
  de la contraseña** (hashcat documenta 31 caracteres) y descarta candidatos
  fuera de ese límite.
- **Ligero** y **Equilibrado** lo activan porque la mayoría de las claves WPA
  reales caben en ese límite y el objetivo es velocidad/previsibilidad.
- **Intenso** y **Máximo** lo desactivan para no truncar candidatos largos
  (WPA admite hasta 63 caracteres) y aceptan la pérdida de velocidad a cambio
  de cobertura.

### Sin `-n` / `-u`

`-n` (threads por bloque) y `-u` (loops por kernel) dependen del backend y del
dispositivo. Con selección manual de dispositivo, un valor fijo puede ser
inválido o contraproducente, y obliga a conocer el backend antes de elegir.
El repositorio deja esos flags fuera y deja que hashcat use sus valores
seguros para el dispositivo elegido.

## Reglas asociadas

| `ruleId` | Archivo | Contenido |
|---|---|---|
| `basic` | `dd_basic.rule` | Sufijos/prefijos (`$1`, `$!`, `$123`, `$2024`, `^!`), `c`, `l`, `u`, `sa@`, `se3`. |
| `years` | `dd_years.rule` | Años 1990–2030, una regla por línea. |
| `ssidSuffix` | `dd_ssid_suffix.rule` | Variantes típicas del SSID (`!`, `!!`, `-`, `_`, `123`, `2024!`, `-2024`). |
| `leet` | `dd_leet.rule` | `sa@`, `se3`, `si1`, `so0`, `ss$`, `sa4`. |
| `combo` | `dd_combo.rule` | Capitalización + año + símbolo (`c $2024 $!`, `u $123`, `c $1990`, `c $2024!`). |

Los archivos usan operandos de hashcat separados por espacios (`$1 $2 $3`
añade `123`), porque cada operando `$X` consume un solo carácter. El catálogo
y la selección por defecto viven en `HashcatRuleCatalog`.

## Temperatura y auto-pausa

- Poll de temperatura cada **2 s** (el mismo periodo que el estado).
- Aviso visible a partir de **75 °C**; pausa al umbral configurado, **80 °C**
  por defecto.
- La auto-pausa está **desactivada por defecto**. Si se activa y la muestra
  alcanza el umbral, el repositorio envía `SIGSTOP`, persiste `paused` y la UI
  ofrece **Reanudar** (`SIGCONT`). El aviso no detiene el job por sí solo.
- La pausa manual y la automática usan el mismo camino; no se mata el proceso.
- La lectura térmica usa `thermal_zone0` vía `ISystemInfoService`. Si la
  auto-pausa está activa, la orden incluye además
  `--hwmon-temp-abort=<umbral>`; la decisión de pausar la toma la app con
  `HashcatThermalPolicy`, no la salida de hashcat.
- El perfil no cambia el umbral ni el poll: son opciones del paso Avanzado.

## Recomendación de uso

1. Empezar con **Equilibrado** y el diccionario del sistema.
2. Si no hay resultado y la captura es de una red con SSID predecible, probar
   **SSID del objetivo** con **Ligero**.
3. Subir a **Intenso** solo con ventilación y vigilando la temperatura.
4. Reservar **Máximo** para sesiones cortas y autorizadas; su combinación de
   reglas genera muchos más candidatos y puede tardar horas o días en la Pi.
