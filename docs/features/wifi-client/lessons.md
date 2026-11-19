# Lecciones: cliente WiFi — usuario, keyring y UI

Este documento es **normativo** para futuras sesiones (humanas o LLM) que
toquen `wifi_client` o cualquier feature que dependa de un servicio del
usuario de escritorio. Recoge dos cosas que costaron varias iteraciones:

1. **Ejecutar NetworkManager como el usuario de escritorio**, no como root.
2. **La UI compacta** del panel WiFi y las decisiones de interacción.

Antes de cambiar el módulo, leé esto y
[`flow.md`](flow.md) / [`data-model.md`](data-model.md).

---

## 1. NetworkManager, root y el keyring

### Síntoma

En la app corriendo como root, una red **guardada** falla al conectar:

```
nmcli device wifi connect Sol-Moha-habitacion
exit 4
Error: Connection activation failed: Se necesitan secretos,
pero no se han proporcionado.
```

Escanear y ver el estado funcionan; conectar a una red nueva con clave también.
Falla justo el cambio a una red que ya tiene perfil.

### Causa real

- El perfil declara `connection.permissions: user:faci`.
- El PSK está en el **keyring de `faci`** (`802-11-wireless-security.psk-flags=1`,
  «agente-adquirido»), no en el archivo del perfil.
- La app se lanza como **root** (wrapper de desarrollo o servicio systemd), así
  que `nmcli` no puede desbloquear el keyring de `faci`.
- `nmcli` puede ver el perfil y la red, pero no el secreto. De ahí
  `secrets_required` y, si se fuerza, `802-11-wireless-security.key-mgmt:
  Falta la propiedad`.

No es un problema de la contraseña ni de la red: es un problema de **identidad
del proceso**. NetworkManager, los perfiles y el keyring pertenecen a la sesión
del usuario.

### Lo que NO hay que hacer

Estas fueron las iteraciones descartadas; no las repitas:

1. **Correr `nmcli` como root** para conectar. Falla en redes guardadas.
2. **Exportar el PSK con `nmcli --show-secrets` y reintentar como root.** El
   export funciona, pero el reintento
   `nmcli device wifi connect <ssid> password <psk>` como root termina en
   `802-11-wireless-security.key-mgmt: Falta la propiedad` porque el perfil es
   del usuario y root no opera la activación en su contexto. Además agrega un
   manejo de secretos innecesario.
3. **`nmcli connection modify <ssid> wifi-sec.psk <psk>`** para «persistir» la
   clave. No hace falta, mezcla capas y puede dejar el perfil con una clave
   equivocada si el operador se confunde.
4. **Pedir la clave de una red que ya está guardada.** Si el perfil tiene PSK,
   la app debe reutilizarlo; pedirla es un síntoma de que se está ejecutando
   como el usuario equivocado.
5. **Resolver el usuario «a mano» con `sudo -u` hardcodeado.** Nada de
   `faci`, `pi` ni rutas fijas: detectá la cuenta.

### Solución aplicada

El repositorio (`lib/modules/wifi_client/repositories/wifi_client/wifi_client_repository.dart`)
centraliza **todos** los `nmcli` en `_runNmcli`:

- Resuelve la cuenta de escritorio una vez (`_resolveAccount`, cacheada).
- Si la app corre como root y hay cuenta, ejecuta:

  ```
  /usr/sbin/runuser -u <user> -- /usr/bin/env \
    HOME=<home> \
    XDG_RUNTIME_DIR=/run/user/<uid> \
    DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/<uid>/bus \
    /usr/bin/nmcli <argumentos>
  ```

  Los argumentos van como **lista** (sin shell). `HOME` permite encontrar el
  keyring; `XDG_RUNTIME_DIR`/`DBUS_SESSION_BUS_ADDRESS`, hablar con el agente
  de secretos de la sesión.
- Fallback si no existe `runuser`: `sudo -n -u <user> -H -- ...` (sin prompt).
- Si no hay cuenta de sesión, cae a root (equipo headless). En ese caso una red
  guardada puede devolver `wifi_secrets_required` y el popup/`password` remoto
  queda como último recurso.
- Escanear, estado, conectar, desconectar y olvidar pasan por el mismo camino.
  **No hay comandos WiFi que se salten `_runNmcli`.**

### Detección del usuario (orden)

`_resolveAccount` prueba, en este orden, y **valida todo contra `/etc/passwd`**:

| Fuente | Uso |
|---|---|
| uid actual ≠ 0 | La app ya corre como usuario: se usa esa cuenta. |
| `DRY_DEVIL_PROJECT_UID` | Lo exporta `scripts/flutter_as_root.sh`; es la fuente fiable en desarrollo. |
| `SUDO_UID` / `PKEXEC_UID` | Lanzamiento con sudo/pkexec. |
| `SUDO_USER` / `USER` (≠ root) | Nombre del usuario que invocó. |
| Dueño del perfil WiFi activo | `nmcli -f connection.permissions connection show <activo>` → `user:<name>`. |
| `loginctl` | Primera sesión gráfica activa (`Active=yes`, `Type=x11|wayland`). |
| `/run/user/<uid>/bus` | Último recurso: primer runtime con bus de sesión. |

Nunca se toma el nombre de un argumento de red/SSID ni de una variable sin
revalidar contra `/etc/passwd`.

### Seguridad

- La clave nunca se guarda en Dry Devil; sigue en NetworkManager/keyring.
- La clave viaja a `nmcli` como argv (limitación conocida de `nmcli`), pero el
  redactor de logs enmascara el argumento siguiente a `password`, `psk` y
  `wifi-sec.psk`; `stderr` y el campo `error` de las excepciones también pasan
  por `LogRedactor`.
- No se loguea `stdout` de procesos: nada de imprimir secretos.
- `nmcli` se resuelve por ruta absoluta (`/usr/bin/nmcli`, …) y los argumentos
  van como lista; no hay `sh -c`.
- La cuenta se resuelve sin hardcodear usuarios ni rutas de home.

### Verificación rápida

```bash
# Como el usuario de escritorio, no como root:
nmcli device disconnect wlo1
nmcli device wifi connect "Sol-Moha"
nmcli -t -f DEVICE,STATE,CONNECTION device status | grep wlo1
```

En el log de la app (`/var/log/dry_devil/dry_devil.log`) los `nmcli` deben
aparecer bajo `runuser` (o directos si la app ya corre como el usuario), y el
argv con clave debe mostrar `***`.

### Checklist para otras features

Si una feature usa un servicio cuyo estado vive en la sesión del usuario
(NetworkManager, keyring, PipeWire/PulseAudio, portal XDG, notificaciones,
bluetooth de sesión), **no lo ejecutes como root por defecto**. Reutilizá el
mismo patrón: detectar la cuenta de sesión y ejecutar como ella. Root queda para
lo que realmente lo necesita (raw sockets, modo monitor, systemd, iptables).

---

## 2. UI del panel WiFi

La UI se resolvió en varias iteraciones. La versión final prioriza **poca
superficie, acciones directas y cero ruido** en 480x320. El panel vive en
`lib/modules/wifi_client/components/wifi_client_panel/wifi_client_panel.dart` y
se embebe en `lib/modules/home/components/home_panel/home_panel.dart`.

### Principios

- **Panel colapsable, cerrado por defecto** (`DdExpansionPanel`). El primer
  escaneo se difiere hasta que el operador lo abre.
- **Solo redes visibles**; no hay sección separada de «perfiles guardados».
- **Acciones icon-only** en el header, a la izquierda del chevron de
  abrir/cerrar: buscar redes (`Icons.wifi_find`) y desconectar
  (`Icons.link_off`). Solo aparecen con el panel desplegado.
- **Cada fila muestra lo que importa**: nombre + potencia (`%`) + seguridad
  (`WPA2`, `abierta`, …).
- **La red conectada se distingue por color**: icono WiFi en
  `AppColors.success` (verde) cuando `network.inUse`.
- **Olvidar es el tachito**, dentro de la fila y solo en redes guardadas, sin
  texto ni botón aparte.
- Sin scroll anidado: el panel va `embedded: true` dentro del único
  `DdScrollArea` del Home.
- Solo widgets `Dd*`; la fila usa `Material` + `InkWell` como layout interactivo,
  con `Semantics` en los icon-only.

### Anatomía

```
DdExpansionPanel("Redes WiFi", subtitle: "Conectado a X" | "Sin conexión")
├── actions (solo expandido): [wifi_find] [link_off]  ← 40 px
└── child
    ├── DdAlert (error, si hay)
    ├── DdProgress ("Buscando redes…" / "Aplicando…")
    └── por red: fila compacta (~44 px)
        ├── Icon(wifi) 20 px, verde si inUse
        ├── Column: SSID / "<signal>% · <seguridad>"
        └── si saved: InkWell 36x36 con Icon(delete_outline) 18 px
```

- El header del `DdExpansionPanel` acepta `actions` opcionales (antes del
  chevron). Es retrocompatible: el resto de paneles no cambia.
- Los iconos del header miden **40 px** (el operador los pidió más chicos). Las
  filas de red son compactas (~44 px) y el tachito es la excepción más chica
  (36x36, icono 18); son decisiones explícitas para la LCD. Los botones del
  diálogo y el resto de controles se mantienen en 48 px o más.
- El `GestureDetector` que envuelve las acciones evita que tocar un botón
  deshabilitado colapse el panel; un botón habilitado gana la arena de gestos.
- El `InkWell` del tachito gana sobre el `InkWell` de la fila: olvidar no
  dispara la conexión.

### Interacción (la regla clave)

| Estado de la red | Al tocar la fila |
|---|---|
| `network.inUse` | No hace nada (ya estás conectado). |
| `network.saved` (perfil existente) | Conecta directo, **sin pedir clave**. |
| `network.isOpen` | Conecta directo, sin clave. |
| Desconocida y segura | Abre el popup de contraseña. |

La regla vive en la entidad: `WifiNetwork.needsPassphrase => !saved && !isOpen`.
La UI solo ramifica sobre esa propiedad; no decide seguridad ni credenciales.

### Popup de contraseña

- `AlertDialog(scrollable: true)` para no recortar en 320 px de alto.
- `DdTextField` enmascarado (`obscureText: true`) + botones Cancelar/Conectar de
  48 px.
- Si aparece como fallback de una red guardada (sin sesión/keyring), muestra el
  motivo: «NetworkManager no pudo usar la clave guardada.».
- La clave es estado local del diálogo; nunca pasa al estado del cubit, a los
  logs, a SDUI ni a la API. Se descarta al cerrar.
- Con el camino correcto (ejecutar como el usuario), este popup **no aparece**
  para redes guardadas. Si aparece, revisá primero la identidad del proceso
  (sección 1), no la UI.

### Lo que se descartó (y por qué)

Estas variantes se probaron y se quitaron; no las reintroduzcas:

| Descartado | Motivo |
|---|---|
| Botones grandes de texto («Buscar redes», «Conectar») en el cuerpo | Ruido y altura innecesaria en 480x320. |
| Botón de basura **fuera** de la fila, del mismo tamaño que la red | Parecía una acción principal y rompía la lectura de la lista. |
| Sección «Perfiles guardados» con nombres y botones «Olvidar» | Duplicaba información y alejaba del flujo «tocar red = conectar». |
| Campo de contraseña inline bajo la lista | Más ruido y estado extra; el popup concentra la acción. |
| Selección por SSID + botón «Conectar» aparte | Varios AP con el mismo SSID se resaltaban juntos; el toque directo es más simple. |
| Mostrar potencia/seguridad solo en el subtítulo del detalle | El operador quiere verlas en la lista, de un vistazo. |
| Auto-escaneo al construir el Home | Gasto de radio/tiempo; el escaneo va al abrir el panel. |

### Restricciones 480x320

- Sin overflow horizontal: títulos y SSID con `ellipsis`; el header calcula
  ~148 px para iconos+chevron y deja el resto al `Expanded`.
- Sin scroll anidado.
- Header del panel y filas compactas; el contenido largo scrollea con el Home.
- Colores con contraste suficiente: verde `#2ECC71` sobre `surfaceAlt` ≈ 7.4:1.

### Verificación

- `flutter analyze` limpio.
- Revisión `ui-reviewer`: 480x320, `Dd*`, textos no redundantes, acciones no
  duplicadas, touch targets.
- Prueba manual: abrir el panel, tocar una red guardada (conecta sin popup),
  una desconocida (popup), desconectar (icono), olvidar (tachito) y comprobar
  que el icono de la red activa queda verde.
