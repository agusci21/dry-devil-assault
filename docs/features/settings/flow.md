# Ajustes — flujo

Pantalla de **Ajustes** para configurar, sin teclado y en el LCD de 3,5":

- el directorio del log persistente, con un selector táctil de carpetas;
- el nivel mínimo del log (`debug`, `info`, `warning`, `error`);
- el puerto y el on/off de la consola HTTP `/debug`.

Los cambios se guardan en Hive y se aplican **al reiniciar**. No hay
reconfiguración en caliente: `AppLogger` y el servidor HTTP se construyen una
vez al arrancar.

## Diagrama de capas

```mermaid
flowchart LR
  subgraph UI
    P["SettingsPanel<br/>(DdScrollArea + DdExpansionPanel)"]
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
  U->>C: Guardar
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
  C-->>U: "Ajustes guardados" + Reiniciar ahora
```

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
| Guardado OK | `saved: true` | Aviso + "Reiniciar ahora" |
| Guardado falla | `error` | `DdAlert`; el draft no se pierde |

## Límites

- Backlog de la consola: 500 entradas; 4 clientes SSE.
- El nivel `fatal` no se ofrece como mínimo en la UI.
- El puerto 80 requiere root; la UI solo avisa, no eleva privilegios.
