# Ajustes — flujo

Pantalla de **Ajustes**, organizada como un carrusel de secciones que se navega
con las flechas del appbar, para configurar sin teclado y en el LCD de 3,5":

- **General** (subtítulo `Ajustes`): el directorio del log persistente
  (selector táctil de carpetas), el nivel mínimo del log (`debug`, `info`,
  `warning`, `error`) y el puerto y on/off de la consola HTTP `/debug`.
- **Dispositivos de confianza** (header `Confianza`, subtítulo `Dispositivos de
  confianza`, icono `verified_user`): vista previa de vinculación, lista en
  memoria, detalles y revocación. No usa **Guardar** ni persiste; ver
  [trusted-devices](../trusted-devices/flow.md).
- **Bettercap** (subtítulo `Descubrimiento de hosts`, icono de radar): el
  selector de ayuda Nmap (niveles 0, 1 y 2).
- **Control remoto** (subtítulo `Terminal por Bluetooth`): switch del shell
  Bluetooth; ver [remote-control](../remote-control/flow.md).

El appbar muestra el título y subtítulo de la sección activa, las flechas `<` y
`>` para cambiar de sección y **Guardar** como icono (`settings-save`). Guardar
persiste el documento completo en Hive y, si el guardado va bien, abre un popup
modal compacto **Reinicio necesario** con **Reiniciar ahora**
(`settings-restart-now`) y **Reiniciaré luego** (`settings-restart-later`). Los
ajustes de **General** se aplican **al reiniciar**: `AppLogger` y el servidor
HTTP se construyen una vez al arrancar. El nivel de ayuda Nmap de **Bettercap**
es la excepción: se aplica al volver al módulo Bettercap, **sin reiniciar**.

| Sección | Contenido | Cuándo se aplica |
|---|---|---|
| General | nivel de log, consola `/debug`, directorio de log | Al reiniciar |
| Dispositivos de confianza | transporte, código/huella, doble confirmación, lista y revocación (vista previa) | No se aplica: no usa **Guardar** ni persiste (P23) |
| Bettercap | nivel de ayuda Nmap (`0`/`1`/`2`) | Al volver a Bettercap |

## Diagrama de capas

```mermaid
flowchart LR
  subgraph UI
    P["SettingsPanel<br/>(carrusel General/Bettercap en el appbar<br/>DdScrollArea; Bettercap plano, sin scroll)"]
  end
  subgraph Estado
    C["SettingsCubit"]
    S["SettingsState<br/>(draft, picker, flags, error)"]
  end
  subgraph Aplicación
    SV["SettingsService<br/>ISettingsService"]
    R["SettingsRepository<br/>ISettingsRepository"]
    B["DirectoryBrowser<br/>IDirectoryBrowser"]
  end
  subgraph Integración
    H[("Hive<br/>dry_devil_settings/app_settings")]
    FS["dart:io<br/>árbol de directorios"]
  end
  P --> C
  C --> S
  C --> SV
  SV --> R
  SV --> B
  R --> H
  B --> FS
```

## Arranque (Guardar + reiniciar)

```mermaid
sequenceDiagram
  participant M as main()
  participant HB as HiveBootstrap
  participant HS as HiveSettingsStore
  participant L as LoggingBootstrap
  participant AB as AppBootstrap
  participant D as DebugHttpService
  M->>HB: initForApp()
  M->>HS: read()
  HS-->>M: AppSettings (o defaults)
  M->>L: init(directory, minLevel, memorySink)
  L-->>M: IAppLogger
  M->>AB: run(settings, settingsStore)
  AB->>D: start(port) SOLO si debugHttpEnabled
```

- Si Hive no se puede leer, `main` usa `AppSettings.defaults` y registra
  `settings.load_failed` en cuanto el logger existe.
- `SettingsCubit.restart()` llama a `IAppLifecycle.close()`; systemd
  (`Restart=always`) vuelve a levantar la app con los valores guardados.

## Guardar

```mermaid
sequenceDiagram
  participant U as Operador
  participant C as SettingsCubit
  participant S as SettingsService
  participant B as DirectoryBrowser
  participant R as SettingsRepository
  participant H as Hive
  U->>C: Guardar (icono del appbar)
  C->>S: save(SaveSettingsInput(settings))
  alt logDirectory != null
    S->>B: list(path) + isWritable(path)
    B-->>S: Result
    alt no existe / no escribible
      S-->>C: SaveSettingsFailed(AppError)
    end
  end
  alt puerto fuera de 1..65535
    S-->>C: SaveSettingsFailed(InvalidOperation)
  end
  S->>R: save(SaveSettingsCommand)
  R->>H: put('app_settings', map)
  R-->>C: Success
  C-->>U: popup "Reinicio necesario"<br/>(Reiniciar ahora / Reiniciaré luego)
```

- Tras un guardado correcto se abre **una sola vez** el popup **Reinicio
  necesario** (transición `saved false → true`); no se reabre al cerrarlo con
  **Reiniciaré luego**.
- **Reiniciar ahora** cierra el popup y reinicia la app. Reiniciar solo es
  necesario para **General** (log y consola `/debug`); guardar el nivel de ayuda
  Nmap no exige reiniciar. **Reiniciaré luego** cierra el popup sin reiniciar.
- No hay aviso ni botón de reinicio inline en el cuerpo del panel.

## Secciones (carrusel en el appbar)

- El appbar tiene el menú, la flecha `<` (sección anterior), el título de la
  sección con su subtítulo, la flecha `>` (sección siguiente), el botón
  **Guardar** como icono (`settings-save`) y apagar.
- `<` y `>` ciclan por las secciones (**General**, **Dispositivos de
  confianza**, **Bettercap**, **OpenVAS** y **Control remoto**). Cambiar de
  sección es navegación, no edición: no marca el formulario como modificado.
- El contenido del panel solo muestra la sección activa; el resto del panel se
  limita a las alertas de error y, mientras se guarda, `Guardando…`. El
  resultado del guardado se comunica con el popup **Reinicio necesario**.
- El estado se conserva al cambiar de sección porque ambas editan el mismo draft
  (`SettingsState.settings`).
- **General** agrupa tres secciones plegables: nivel de log, consola de
  depuración y directorio de log.
- **Bettercap** es una sección **plana**, sin `DdExpansionPanel`: tres botones
  de nivel y, debajo de **Nivel 1** y **Nivel 2**, una descripción breve con
  requisito y coste. No hay descripción introductoria ni nota final. El
  `DdScrollArea` usa `hideControlsWhenNotScrollable: true` y la página cabe en
  480x320 sin scroll (`maxScrollExtent == 0`).

### Dispositivos de confianza

- Header `Confianza`, subtítulo `Dispositivos de confianza`, icono
  `verified_user` (`Icons.verified_user_outlined`). La sección **no** muestra
  **Guardar**.
- Vista previa: transporte HTTP/Bluetooth, código de 6 dígitos, huella de 64
  hex, confirmación local y remota simulada, lista en memoria, detalles y
  revocación con confirmación.
- **No** escribe en el draft (`SettingsState.settings`) ni en Hive: no persiste
  en esta entrega. El flujo completo vive en
  [trusted-devices](../trusted-devices/flow.md) y la paridad remota es la deuda
  P23.

### Ayuda Nmap (Bettercap)

Bettercap siempre descubre con sus propias sondas; Nmap es un complemento
opcional en segundo plano. El selector ofrece:

| Nivel | Comportamiento |
|---|---|
| `0` · Sin ayuda Nmap | No se lanza Nmap; solo descubrimiento nativo de Bettercap. En la UI queda como opción sin descripción. |
| `1` · Ping sweep + DNS inverso | Ping sweep con DNS inverso para completar hosts y nombres (`nmap -sn -R` sobre el CIDR de la interfaz). La UI muestra: `Ping sweep + DNS inverso. Requisito: nmap. Coste: bajo.` |
| `2` · NetBIOS/mDNS por host | Nivel 1 + `-sU -p137,5353` con `nbstat`/`dns-service-discovery` sobre hasta 16 IPs sin nombre. La UI muestra: `NetBIOS/mDNS por host sin nombre. Requisito: nmap. Coste: alto; máx. 16 hosts.` |

- Defecto: **nivel 1**.
- La pulsación solo actualiza el draft; el valor se persiste al pulsar
  **Guardar** (no hay guardado por cambio).
- Bettercap relee los ajustes al montarse y aplica el nivel nuevo sin reiniciar:
  cancela la asistencia en curso, retira los datos aportados por Nmap y, si el
  nivel no es `0` y el motor está listo, la relanza.
- Si `nmap` no está instalado o falla, Bettercap avisa una vez
  (`Ayuda Nmap no disponible`) y el descubrimiento nativo sigue igual.

## Selector de directorios (sin teclado)

- `GET /` no aplica: es una pantalla Flutter, no la web.
- Estado: `browsePath`, `directories`, `writable`.
- Acciones táctiles: entrar en una carpeta, **Subir**, **Seleccionar esta
  carpeta**, **Usar predeterminado**.
- Solo se listan directorios existentes (`followLinks: false`); no se crean
  carpetas ni se pide texto.
- `isWritable` crea y borra un fichero sonda; un fallo de limpieza no invalida
  la comprobación.
- Debajo del selector se muestra la ruta configurada (`settings.logDirectory`
  o `/var/log/dry_devil`). **Usar predeterminado** guarda `null`.

## Estados y errores

| Situación | Estado / salida | Efecto |
|---|---|---|
| Carga OK | `settings`, `browsePath`, `writable` | Se pinta el formulario |
| Carga falla | `SettingsState.error` | `DdAlert`; el picker intenta `/` |
| Listado falla | `error`, se conserva la posición anterior | `DdAlert` |
| Directorio no escribible | `writable: false` | "Seleccionar" deshabilitado; el servicio también lo rechaza al guardar |
| Puerto inválido | `InvalidOperation('invalid_debug_port')` | `DdAlert`; no se persiste |
| Guardado OK | `saved: true` | Popup **Reinicio necesario** (Reiniciar ahora / Reiniciaré luego) |
| Guardado falla | `error` | `DdAlert`; el draft no se pierde |

## Límites

- Backlog de la consola: 500 entradas; 4 clientes SSE.
- El nivel `fatal` no se ofrece como mínimo en la UI.
- El puerto 80 requiere root; la UI solo avisa, no eleva privilegios.
