<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Herramientas para Raspberry Pi

Scripts de **desarrollo y administración** para las Raspberry Pi del proyecto.
No forman parte del build de la app Flutter ni del `.deb` de Dry Devil.

| Ruta | Descripción |
|---|---|
| [`zero-2w/nexmon/`](zero-2w/nexmon/README.md) | WiFi interna de la Pi Zero 2 W en modo monitor con Nexmon: instalación, autotest, captura, verificación y rollback. |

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
