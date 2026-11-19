<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Deuda técnica: compilación cruzada

> **Estado al 2026-11-17.** Este documento describe el estado verificado y el
> destino. **El pipeline no se cambió**: `Dockerfile` sigue compilando dentro de
> la imagen Flutter emulada. Nada de lo escrito acá está implementado salvo lo
> marcado como medido.

Base: Dart `^3.13.4`, Flutter 3.47.5 (`Dockerfile`, `ARG FLUTTER_VERSION=3.47.5`).

## 1. Estado actual verificado

Compilación cruzada del daemon de control desde x86_64 hacia arm64, medida en
este equipo con Dart 3.13.4:

```bash
dart compile exe --target-os=linux --target-arch=arm64 \
  tool/control/main.dart -o out
```

| Dato | Valor medido |
|---|---|
| Tiempo | 19,6 s |
| Artefacto | ELF `aarch64`, *stripped*, 9,1 MB |
| Dependencia de libc | solo `GLIBC_2.17` y `GLIBC_2.18` |
| Caché | 9,8 MB en `~/.dart/dartdev/sdk_cache/3.13.4/` (`gen_snapshot_linux_x64_linux_arm64`, `dartaotruntime_linux_arm64`) |
| Ejecución local | no es posible sin sysroot arm64 (`qemu-aarch64-static -L <rootfs>`) |

Soporte oficial del SDK: cross-compile desde Dart 3.8 para `arm64`/`x64` y
desde Dart 3.9 para `arm`/`riscv64`; el único target soportado es `linux`.

El segundo binario headless, `dry_devil_provision` (`tool/provision/main.dart`),
usa la misma vía.

## 2. Qué se puede compilar cruzado

| Objetivo | ¿Cross-compile? | Motivo |
|---|---|---|
| Daemon (`dry_devil_control`, `dry_devil_provision`) | **Sí** | `dart compile exe --target-arch=arm64` es soporte oficial del SDK. |
| Bundle Flutter (app GTK) | **No** | `packages/flutter_tools/lib/src/commands/build_linux.dart` (3.47.5, ~línea 93) hace `throwToolExit('Cross-build from Linux x64 host to Linux arm64 target is not currently supported.')` con TODO a flutter/flutter#74929. El flag `--target-sysroot` existe pero es inalcanzable para arm64 por ese guard. El engine sí cross-compila; falta el cableado en `flutter_tools`. |
| `dart build cli` (con build hooks/native assets) | **No** | No soporta cross-compile: dart-lang/sdk#62327, abierta. |
| Enlace estático de C vía FFI | **No** | No soportado: dart-lang/sdk#47718. |

Consecuencia directa: mientras #74929 siga con el guard activo, el bundle
Flutter arm64 se sigue produciendo con QEMU/buildx; el daemon no lo necesita.

## 3. Deudas

### D1 — Flutter sin cross-compile

- **Impacto**: el `.deb` arm64 exige construir el bundle dentro de una imagen
  Flutter arm64 emulada; el build es lento y consume CPU del host.
- **Mitigación**: mantener el daemon fuera de ese camino (D4) y aceptar QEMU
  solo para el bundle; documentar el tiempo esperado del build.
- **Criterio de salida**: `flutter build linux --target-arch=arm64` funciona en
  x86_64 sin QEMU (issue cerrado y guard eliminado en la versión usada) o se
  adopta un runner arm64 nativo para el bundle.

### D2 — Build hooks y native assets prohibidos en el daemon

- **Impacto**: cualquier dependencia del daemon que use build hooks o native
  assets obliga a `dart build cli`, que no cross-compila; se rompe el camino
  x86_64 → arm64.
- **Mitigación**: revisar `pubspec.yaml`/dependencias antes de agregar paquetes
  al engine; si un paquete los usa, reemplazarlo o aislarlo en la app Flutter.
- **Criterio de salida**: dart-lang/sdk#62327 cerrado con cross-compile de
  `dart build cli`, o decisión explícita de limitar el daemon a paquetes sin
  hooks (esta última es la regla vigente).

### D3 — Sin smoke test arm64 en CI

- **Impacto**: un binario aarch64 que compila puede fallar en la Pi por una
  dependencia de libc o por una ruta de runtime. Hoy no hay verificación
  automática.
- **Mitigación**: smoke test manual (`--help`/`ping`) en la Pi antes de
  publicar; dejar el comando documentado.
- **Criterio de salida**: runner arm64 en CI o sysroot arm64 con
  `qemu-aarch64-static` que ejecute el binario y valide `hello`/`ping` en cada
  release.

### D4 — El `Dockerfile` compila los daemons en la imagen Flutter emulada

- **Impacto**: `Dockerfile` líneas 87 y 91 compilan los dos daemons dentro de la
  imagen Flutter arm64 emulada, cuando no necesitan Flutter. Se paga QEMU por
  algo que se compila cruzado en 19,6 s.
- **Mitigación**: mover la compilación de daemons a un stage x86_64 con el SDK
  Dart y copiar el ELF al stage de empaquetado.
- **Criterio de salida**: el stage Flutter solo produce el bundle; los daemons
  salen de un stage `linux/amd64` con `dart compile exe --target-arch=arm64`.
  El `.deb` sigue armándose en `debian:bookworm-slim` amd64 con `dpkg-deb`: el
  paquete no necesita ser arm64, solo el ELF que contiene.

### D5 — Caché `~/.dart` atada a la versión del SDK

- **Impacto**: la caché de cross-compile
  (`~/.dart/dartdev/sdk_cache/<versión>/`) se invalida al cambiar de SDK;
  builds reproducibles dependen de pinear la versión y de cachear por versión.
- **Mitigación**: pinear Dart en el build y montar/cachear
  `~/.dart/dartdev/sdk_cache/<versión>/` con la versión en la clave.
- **Criterio de salida**: build reproducible con caché versionada y sin
  recompilar `gen_snapshot`/`dartaotruntime` en cada corrida.

### D6 — Catálogo de control API incompleto

- **Impacto**: «solo daemon» no es operable: el catálogo expone únicamente
  `nmap`, `dos`, `field` y `system`. Sin paridad remota, la compilación cruzada
  del daemon no entrega valor operativo completo.
- **Mitigación**: migrar feature por feature a casos de uso y registrar la
  `IControlOperation` correspondiente (ver
  [`../domain/use-cases.md`](../domain/use-cases.md) §5 y
  [`../domain/presentation.md`](../domain/presentation.md) §6).
- **Criterio de salida**: cada módulo de `lib/modules/` con lógica tiene al
  menos una acción en el catálogo y una pantalla SDUI o una operación
  equivalente.

## 4. Riesgos aceptados y cuándo revisar

| Riesgo aceptado | Por qué se acepta | Cuándo revisar |
|---|---|---|
| El bundle Flutter arm64 sigue dependiendo de QEMU | No hay cross-compile; el build funciona y es reproducible | Cada release de Flutter estable (guard de #74929 y `--target-sysroot`) |
| El daemon puede quedar limitado por #62327 | Hoy ningún paquete del engine usa build hooks | Al agregar una dependencia al engine y en cada release de Dart |
| Sin smoke test arm64 automático | Falta runner o sysroot en CI | Al montar CI arm64 o al adoptar qemu en el pipeline |
| El `.deb` se arma en amd64 | `dpkg-deb` no requiere la arquitectura del payload | Si se migra a `dpkg-buildpackage` o a un repo multi-arch |
| La caché `~/.dart` crece por versión | Evita recompilar toolchains | Cada actualización de Dart en `Dockerfile` |
| Dos composition roots (`ioc_manager.dart`, `remote_ui_composition.dart`) | Permiten app con Flutter y daemon sin Flutter | Si se unifican en un único registro sin Flutter |

## 5. Fuera de alcance

No se modifica `Dockerfile`, `scripts/`, `packaging/` ni el pipeline de build en
este cambio. Tampoco se agrega CI arm64, ni se cambia la versión del SDK, ni se
migra el empaquetado. Este documento registra la deuda y el destino.
