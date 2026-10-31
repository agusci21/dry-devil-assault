# Ajustes — modelo de datos (Hive)

Hive es NoSQL: no hay tablas ni adapters generados. Los ajustes se guardan como
**un único documento** (map) dentro de una caja dedicada.

## Caja

| Propiedad | Valor |
|---|---|
| Nombre | `dry_devil_settings` |
| Clave | `app_settings` |
| Tipo del valor | `Map<String, Object?>` |
| Rotación / historial | No; se sobrescribe el documento |
| Adaptador | No (map plano, sin `build_runner`) |

## Documento

```json
{
  "schemaVersion": 1,
  "logDirectory": "/var/log/dry_devil",
  "logLevel": "info",
  "debugHttpEnabled": false,
  "debugHttpPort": 80,
  "bettercapNmapAssistLevel": 1
}
```

| Campo | Tipo | Defecto | Reglas |
|---|---|---|---|
| `schemaVersion` | `int` | `1` | Solo informativo; `fromMap` tolera futuros. |
| `logDirectory` | `String?` | `null` | Se omite si es `null`; vacío/espacios → `null` (predeterminado). Debe ser un directorio existente y escribible al guardar. |
| `logLevel` | `String` | `"info"` | `debug`/`info`/`warning`/`error`/`fatal`; `warn` → `warning`; desconocido → `info` (`AppLogLevel.fromName`). |
| `debugHttpEnabled` | `bool` | `false` | Solo `true` literal activa el servidor. |
| `debugHttpPort` | `int` | `80` | Entero en `1..65535`; otro valor → `80` al leer. El servicio revalida al guardar. |
| `bettercapNmapAssistLevel` | `int` | `1` | Nivel de ayuda Nmap que puede usar Bettercap: `0` = sin ayuda, `1` = ping sweep + DNS inverso, `2` = nivel 1 + NetBIOS/mDNS por host sin nombre. Ausente, no entero o fuera de `0..2` → `1` (`NmapAssistLevel.fromValue`). |

### `bettercapNmapAssistLevel`

- Se guarda como **int**, no como enum: añadir un nivel futuro no rompe
  documentos antiguos ni exige migración.
- Se serializa siempre (`AppSettings.toMap`) y se lee con tolerancia
  (`AppSettings.fromMap`); el valor inválido **no** invalida el resto del
  documento.
- **No** cambia `schemaVersion` (sigue en `1`): el campo es opcional y su
  ausencia equivale al defecto.
- El nivel solo afecta al descubrimiento de Bettercap; no interviene en el
  módulo Nmap interactivo ni en el historial `nmap_scans`.
- El cambio se persiste al pulsar **Guardar** (icono del appbar) y se aplica al
  volver al módulo Bettercap, sin reiniciar la app. El resto de ajustes de
  General siguen necesitando reinicio.

## Reglas de tolerancia

- `fromMap` nunca lanza: si el valor no es un map, devuelve defaults.
- Claves no-String se ignoran; tipos incorrectos caen a su default.
- Un `schemaVersion` distinto no invalida el documento: se leen los campos
  conocidos.
- El puerto se valida dos veces: al parsear (default seguro) y en
  `SettingsService.save` (`InvalidOperation` visible en la UI).

## Ciclo de vida

```mermaid
flowchart LR
  A["Primer arranque<br/>(sin documento)"] --> B["AppSettings.defaults"]
  B --> C["UI → Guardar"]
  C --> D["Hive.put(app_settings)"]
  D --> E["Reinicio"]
  E --> F["main lee el documento"]
  F --> G["LoggingBootstrap + AppBootstrap"]
  G --> H["UI muestra los valores"]
```

- La lectura ocurre en `main()` **antes** de crear el logger.
- Si la lectura falla, se usan defaults y se registra `settings.load_failed`.
- **Usar predeterminado** escribe el documento sin `logDirectory` (o con
  `null`); no borra la caja.
