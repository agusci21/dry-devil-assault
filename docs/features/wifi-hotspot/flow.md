# Feature: red WiFi propia — flujo

## Flujo de usuario

1. La operadora elige **Red WiFi propia** en el shell del kiosco.
2. `HotspotPanel` llama a `load()` y muestra el estado del AP, el SSID, la
   contraseña enmascarada, el host `10.42.0.1`, el comando SSH y el QR WiFi.
3. **Activar red**: escribe `/etc/dry-devil/hotspot.env` (0600) y ejecuta
   `systemctl start dry-devil-hotspot.service`. El AP se levanta **bajo
   demanda**; nunca se habilita en el arranque.
4. **Ocultar SSID**: guarda `hidden` en Hive. Se aplica en el próximo arranque
   del AP; no reinicia un hotspot ya activo.
5. **Regenerar credenciales**: pide confirmación, genera SSID/contraseña nuevos
   y, si el AP estaba activo, lo detiene y lo vuelve a arrancar. Los clientes
   conectados se desconectan.
6. **Mostrar contraseña** y **Ampliar QR** son estado local del panel: no
   escriben nada.
7. Si SSH no está activo, el panel avisa; habilitarlo es una acción del sistema,
   no del hotspot.

## Cadena de capas

```mermaid
flowchart LR
  P["HotspotPanel<br/>(kiosco)"] -->|BlocBuilder| CU["HotspotCubit"]
  CU -->|"readStatus / setEnabled /<br/>setHidden / regenerate"| SI["IHotspotService"]
  SI --> S["HotspotService"]
  S -->|"nuevas credenciales"| G["IHotspotCredentialsGenerator<br/>Random.secure"]
  S -->|"IXxxRepository"| RI["IHotspotRepository"]
  RI --> R["HotspotRepository"]
  R -->|"read / write config"| ST["IHotspotStore<br/>HiveHotspotStore"]
  R -->|"write 0600"| RF["IHotspotRuntimeFile<br/>/etc/dry-devil/hotspot.env"]
  R -->|"start / stop / is-active"| PR["IProcessRunner<br/>systemctl"]
  PR --> U["dry-devil-hotspot.service"]
  U --> SC["/usr/local/sbin/dry-devil-hotspot"]
  SC --> AP["hostapd + dnsmasq<br/>10.42.0.1/24"]
```

- `HotspotCubit` solo guarda los flags `isLoading`/`isBusy`, el último
  `HotspotStatus` y el `AppError` normalizado.
- `HotspotService` posee la regla "regenerar solo reinicia si estaba activo" y
  la generación de credenciales; no habla con Hive ni con procesos.
- `HotspotRepository` es el único que abre la caja Hive, escribe el `.env` y
  ejecuta `systemctl`. `is-active` se normaliza: exit `0` = activo, exit `3` =
  inactivo, cualquier otro = `CouldNotExecute('hotspot_status_failed')`.
- La unit se controla **solo** con `start`/`stop`; el repositorio nunca llama a
  `enable`. `WantedBy=multi-user.target` no la arranca si no se habilita.

## Arranque bajo demanda

```mermaid
sequenceDiagram
  participant O as Operadora
  participant P as HotspotPanel
  participant C as HotspotCubit
  participant S as HotspotService
  participant R as HotspotRepository
  participant F as IHotspotRuntimeFile
  participant X as systemctl
  participant U as dry-devil-hotspot.service

  O->>P: abre Red WiFi propia
  P->>C: load()
  C->>S: readStatus()
  S->>R: readStatus()
  R->>R: readConfig() (Hive)
  R->>X: is-active --quiet dry-devil-hotspot.service
  alt exit 0
    X-->>R: activo
  else exit 3
    X-->>R: inactivo
  else otro código
    X-->>R: error de systemctl
    R-->>C: Failure(hotspot_status_failed)
    C-->>P: DdAlert + reintentar
  end
  R->>X: is-active --quiet ssh
  R-->>C: HotspotStatus(running, config, hasSsh)
  C-->>P: Loaded

  O->>P: Activar red
  P->>C: toggleEnabled(true)
  C->>S: setEnabled(true)
  S->>R: setEnabled(true)
  R->>F: escribe SSID/PASSWORD/HIDDEN/CHANNEL/IFACE
  F-->>R: chmod 600 OK
  R->>X: systemctl start dry-devil-hotspot.service
  X->>U: start
  U->>U: hostapd + dnsmasq
  alt arranque OK
    X-->>R: exit 0
    R->>R: persiste enabled=true
    R-->>S: readStatus()
    S-->>C: SetHotspotEnabledSuccess
    C-->>P: estado Activa
  else hostapd/dnsmasq/script falla
    X-->>R: exit != 0 + stderr
    R-->>S: Failure(hotspot_toggle_failed)
    S-->>C: SetHotspotEnabledFailed
    C-->>P: DdAlert + reintentar
  end
```

Si el `.env` no se puede escribir o `chmod 600` falla, el repositorio **no**
arranca la unit y devuelve `hotspot_config_failed`.

## Regenerar credenciales

```mermaid
flowchart TD
  A["Regenerar (confirmado)"] --> B["readStatus()"]
  B -->|Failure| E["error normalizado"]
  B -->|Success| C["generateSsid() + generatePassword()"]
  C --> D["saveConfig() en Hive"]
  D -->|Failure| E
  D -->|Success| F{"¿AP activo?"}
  F -->|no| G["RegenerateCredentialsSuccess"]
  F -->|sí| H["setEnabled(false)"]
  H -->|Failure| E
  H -->|OK| I["setEnabled(true) escribe .env nuevo y arranca"]
  I -->|Failure| E
  I -->|OK| G
```

## Estados

```mermaid
stateDiagram-v2
  [*] --> Initial
  Initial --> Loading: load()
  Loading --> Loaded: HotspotStatus
  Loading --> Failed: AppError
  Loaded --> Busy: toggleEnabled / toggleHidden / regenerate
  Busy --> Loaded: éxito (saved=true)
  Busy --> Loaded: fallo (error)
  Failed --> Loading: reintentar
  Loaded --> Loading: volver a abrir el panel
```

`isRunning` se deriva de `status.running`, no de `config.enabled`: la fuente de
verdad es `systemctl is-active`.

## Errores

| Falla | Representación | UI |
|---|---|---|
| Leer/escribir la caja Hive | `CouldNotExecute('hotspot_config_failed')` | `DdAlert` + reintentar |
| `systemctl is-active` falla (no exit 0/3) | `CouldNotExecute('hotspot_status_failed')` | `DdAlert` + reintentar |
| `systemctl start/stop` falla o falta root | `CouldNotExecute('hotspot_toggle_failed', details: stderr)` | `DdAlert` + reintentar |
| Escribir `hotspot.env` o `chmod 600` | `CouldNotExecute('hotspot_config_failed')` | `DdAlert` + reintentar |
| Faltan `hostapd`/`dnsmasq` o la interfaz no soporta AP | el script sale ≠ 0; el repositorio devuelve `hotspot_toggle_failed` con el stderr | `DdAlert` + reintentar |
| Regenerar con el AP activo y falla el reinicio | `hotspot_toggle_failed` | credenciales guardadas pero AP detenido; reintentar |
| Excepción inesperada en el cubit | `UnexpectedError('$error')` | `DdAlert` |
| SSH inactivo | no es error: `hasSsh=false` | aviso informativo, no bloquea el AP |

El panel nunca lanza excepciones hacia la UI: todo pasa por `AppError`.

## Relación con la control API

- El hotspot solo entrega la red. El cliente sigue necesitando el **QR de
  pareo** (`drydevil://pair?...`) con host, puerto, TLS y token.
- La API por WiFi es opt-in y se configura en **Ajustes → API por WiFi**; el
  panel del hotspot no la enciende.
- Protocolo y ejemplos: [`../control-api/protocol.md`](../control-api/protocol.md).
- Persistencia y QR: [`data-model.md`](data-model.md).
