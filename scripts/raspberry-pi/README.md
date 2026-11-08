<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Herramientas para Raspberry Pi

Scripts de **desarrollo y administración** para las Raspberry Pi del proyecto.
No forman parte del build de la app Flutter ni del `.deb` de Dry Devil.

| Ruta | Descripción |
|---|---|
| [`setup_dry_devil.sh`](setup_dry_devil.sh) | Instala la app. En una Raspberry Pi además deja disponibles la pantalla SPI, el arranque gráfico y el gadget USB; las opciones se activan después desde la UI. En un portátil solo instala la app. |
| [`zero-2w/nexmon/`](zero-2w/nexmon/README.md) | WiFi interna de la Pi Zero 2 W en modo monitor con Nexmon: instalación, autotest, captura, verificación y rollback. |

## Instalación de Dry Devil

Desde la raíz del repo:

```bash
# Raspberry Pi (detecta el modelo automáticamente)
sudo ./scripts/raspberry-pi/setup_dry_devil.sh

# Portátil: solo la app, sin tocar el sistema
sudo ./scripts/raspberry-pi/setup_dry_devil.sh dist/dry_devil_*_amd64.deb
```

`--dry-run` muestra el plan sin aplicar nada. `--app-only`, `--no-lcd`,
`--no-usb-gadget` y `--no-tools` ajustan el alcance. Idempotente: se puede
volver a correr sin duplicar líneas en `config.txt`/`cmdline.txt`.

Detalle completo en [`docs/provisioning.md`](../../docs/provisioning.md).

## Pi Zero 2 W + Nexmon

Guía completa, hallazgos de hardware (variante `43436s`), dependencias pinned y
troubleshooting:

[`zero-2w/nexmon/README.md`](zero-2w/nexmon/README.md)

Inicio rápido (desde la raíz del repo):

```bash
cd scripts/raspberry-pi/zero-2w/nexmon
sudo ./test.sh
```

> ⚠️ Solo para auditorías **autorizadas**. El toolkit instala un driver/firmware
> de terceros y reinicia la Pi; si el WiFi no vuelve, el rollback automático de
> 10 minutos restaura el estado original.
