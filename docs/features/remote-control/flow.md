# Feature: control remoto (terminal por Bluetooth)

## Objetivo

Exponer en **Ajustes** un interruptor táctil que habilita o deshabilita el
daemon de terminal por Bluetooth (`dry-devil-btshell.service`), sin teclado y
sin salir de la app. La app **no implementa** la terminal: solo gestiona la
unit de systemd. El daemon sigue siendo Python (`scripts/bt/btshell.py`); el
transporte y el protocolo se documentan en
[`docs/bt-terminal.md`](../../bt-terminal.md).

## Flujo de usuario

1. El operador entra en **Ajustes → Control remoto** (subtítulo `Terminal por
   Bluetooth`) con las flechas del appbar.
2. Al montar la sección, el componente lanza `load()` y muestra `Leyendo
   estado…` hasta la primera lectura.
3. La sección pinta el indicador (`Activa` / `Inactiva`) y el switch **Shell
   por Bluetooth**.
4. Al tocar el switch, el cubit ejecuta `systemctl enable --now` o `disable
   --now` y **relee** el estado real antes de confirmar.
5. Si la unit no está instalada, el switch queda deshabilitado y se muestra un
   aviso; no se intenta habilitar nada.

## Cadena de capas

```mermaid
flowchart LR
  UI["RemoteControlSection<br/>sección Control remoto de Ajustes"] -->|"BlocBuilder<br/>load() / toggle(v)"| C["RemoteControlCubit"]
  C --> ST["RemoteControlState<br/>(status, isLoading, isBusy,<br/>error, message)"]
  C -->|IBtShellService| S["BtShellService"]
  S -->|IBtShellRepository| R["BtShellRepository"]
  R -->|"IProcessRunner.run('systemctl', …)"| P["IProcessRunner"]
  P --> SC["systemctl"]
  SC --> U["dry-devil-btshell.service"]
```

- El componente recibe el cubit por constructor o lo resuelve con
  `IoCManager.get<RemoteControlCubit>()`; si lo creó él, lo cierra en
  `dispose`.
- `BtShellService` no tiene reglas propias: traduce `Result<BtShellStatus>` a
  `ReadBtShellStatusOutput` y `Result<void>` a `SetBtShellEnabledOutput`.
- `BtShellRepository` es el único que conoce `systemctl` y parsea su salida;
  los detalles crudos (`stderr`, `exit_code`) se guardan en el `AppError`.

## Contratos

### Servicio

| Método | Input | Output |
|---|---|---|
| `IBtShellService.readStatus` | `ReadBtShellStatusInput()` | `ReadBtShellStatusSuccess(BtShellStatus)` / `ReadBtShellStatusFailed(AppError)` |
| `IBtShellService.setEnabled` | `SetBtShellEnabledInput(bool enabled)` | `SetBtShellEnabledSuccess()` / `SetBtShellEnabledFailed(AppError)` |

### Repositorio

| Método | Query | Result |
|---|---|---|
| `IBtShellRepository.readStatus` | `ReadBtShellStatusQuery()` | `Success<BtShellStatus>` / `Failure<BtShellStatus>` |
| `IBtShellRepository.setEnabled` | `SetBtShellEnabledQuery(bool enabled)` | `Success<void>` / `Failure<void>` |

### Entidad `BtShellStatus`

| Campo | Origen en systemd | Significado |
|---|---|---|
| `unitName` (`dry-devil-btshell.service`) | constante | unit gestionada por el paquete |
| `isInstalled` | `LoadState != not-found` | el fichero de unit existe |
| `isEnabled` | `UnitFileState=enabled` | arranca al boot |
| `isActive` | `ActiveState=active` | está corriendo ahora |
| `isRunning` (getter) | `isActive` | acepta conexiones Bluetooth |

## Semántica del switch

| Acción | Comando | Efecto |
|---|---|---|
| Activar | `systemctl enable --now dry-devil-btshell.service` | habilita al boot y arranca ahora |
| Desactivar | `systemctl disable --now dry-devil-btshell.service` | deshabilita al boot y para ahora |
| Leer estado | `systemctl show -p LoadState -p ActiveState -p UnitFileState dry-devil-btshell.service` | `LoadState`, `ActiveState`, `UnitFileState` |

- `systemctl show` sale con código 0 aunque la unit no exista: la ausencia se
  detecta por `LoadState=not-found`, que **no es un error**. El repositorio
  devuelve `Success(BtShellStatus(isInstalled: false, …))`, la UI deshabilita
  el switch y muestra `El servicio dry-devil-btshell.service no está instalado
  en esta Raspberry.`
- Tras un `enable/disable` correcto el cubit **relee** el estado: el valor del
  switch siempre refleja `ActiveState`, nunca la intención del operador.
- `toggle()` se ignora si `isBusy` o si la unit no está instalada; el switch
  también queda deshabilitado en esos casos.
- El comando exige root: la app corre como servicio de systemd con esos
  privilegios y no eleva nada por sí misma.

```mermaid
sequenceDiagram
  participant U as Operador
  participant C as RemoteControlCubit
  participant S as BtShellService
  participant R as BtShellRepository
  participant P as IProcessRunner
  participant SC as systemctl

  U->>C: toggle(true)
  C->>S: setEnabled(SetBtShellEnabledInput(true))
  S->>R: setEnabled(SetBtShellEnabledQuery(true))
  R->>P: run('systemctl', ['enable','--now',unit])
  P->>SC: enable --now dry-devil-btshell.service
  alt comando OK
    SC-->>P: exit 0
    P-->>R: CommandResult(success)
    R-->>S: Success<void>
    S-->>C: SetBtShellEnabledSuccess
    C->>S: readStatus(ReadBtShellStatusInput())
    S->>R: readStatus(ReadBtShellStatusQuery())
    R->>P: run('systemctl', ['show', …])
    P->>SC: show -p LoadState -p ActiveState -p UnitFileState
    SC-->>P: LoadState=loaded, ActiveState=active, UnitFileState=enabled
    P-->>R: stdout
    R-->>S: Success<BtShellStatus>
    S-->>C: ReadBtShellStatusSuccess(status)
    C-->>U: switch en Activa / isBusy=false
  else comando falla
    SC-->>P: exit != 0 + stderr
    P-->>R: CommandResult(failure)
    R-->>S: Failure(CouldNotExecute('bt_shell_toggle_failed'))
    S-->>C: SetBtShellEnabledFailed(error)
    C-->>U: DdAlert + switch conserva el estado anterior
  end
```

## Estados

El cubit emite un único `RemoteControlState` inmutable con `copyWith`; los
estados lógicos son:

```mermaid
stateDiagram-v2
  [*] --> Initial
  Initial --> Loading: load()
  Loading --> Loaded: ReadBtShellStatusSuccess
  Loading --> Failed: ReadBtShellStatusFailed / excepción
  Loaded --> Loading: load() (reintento)
  Failed --> Loading: reintento
  Loaded --> Busy: toggle(v) con isAvailable
  Busy --> Loaded: setEnabled OK + relectura OK
  Busy --> Failed: setEnabled o relectura falla
```

| Estado lógico | Flags | UI |
|---|---|---|
| Initial | `status == null`, `isLoading == false` | indicador `Inactiva`, switch apagado |
| Loading | `isLoading == true`, `status == null` | `DdProgress('Leyendo estado…')` |
| Loaded | `status != null`, `isBusy == false` | indicador y switch según `isOn` |
| Busy | `isBusy == true` | indicador `Cambiando…` (ámbar), switch deshabilitado |
| Failed | `error != null` | `DdAlert` con reintento (`load`) |

## Errores

| Falla | `AppError` | UI |
|---|---|---|
| `systemctl show` falla (exit ≠ 0 o excepción) | `CouldNotExecute('bt_shell_status_failed', details: stderr / exit_code)` | `DdAlert` + reintentar |
| `systemctl enable/disable` falla | `CouldNotExecute('bt_shell_toggle_failed', details: stderr / exit_code)` | `DdAlert` + reintentar; el switch conserva el estado leído |
| Excepción no prevista en el cubit | `UnexpectedError('$error')` | `DdAlert` + reintentar |
| Unit ausente (`LoadState=not-found`) | **no es error**: `Success` con `isInstalled=false` | aviso de no instalado; switch deshabilitado |
| Toggle con `isBusy` o unit ausente | — | ignorado por el cubit y deshabilitado en la UI |

## Aviso de acceso remoto

Apagar el switch **corta la terminal por Bluetooth**. Si el operador está
conectado a la Pi por esa terminal, pierde el acceso remoto en ese momento y no
hay una vía alternativa desde la app (no hay `sshd` ni otro canal de respaldo).
La sección lo advierte en el subtítulo del switch: `Apagarlo corta el acceso
remoto.`

## No persistencia

Sin caja Hive ni `data-model.md`: **systemd es la fuente de verdad**. El
estado se lee en cada `load()` y después de cada cambio; guardar un flag en la
app permitiría que la UI mintiera respecto de `ActiveState`/`UnitFileState`.

## Referencias

- [`docs/bt-terminal.md`](../../bt-terminal.md) — daemon Python, RFCOMM y
  operación de la unit.
- [`docs/features/settings/flow.md`](../settings/flow.md) — carrusel de
  secciones de Ajustes.
- [`docs/features/README.md`](../README.md) — plantilla de `flow.md`.
