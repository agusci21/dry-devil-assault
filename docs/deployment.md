# Despliegue

## Requisitos del dispositivo

- Raspberry Pi Zero 2 W (o Pi 5) con **Raspberry Pi OS 64-bit**.
- LCD SPI 3.5" (MPI3501) configurado con el driver SPI correspondiente.
- La app corre **como root** (ver `docs/adr/0003-privilege-model-root.md`).

## Compilar el .deb

```bash
./scripts/buildx.sh                    # amd64 + arm64
# o solo arm64:
PLATFORMS=linux/arm64 ./scripts/buildx.sh
```

Salida: `dist/linux_arm64/dry_devil_0.1.0_arm64.deb`.

> El build arm64 usa emulación QEMU (lento). Alternativa: compilar nativamente en
> la Pi con `flutter build linux --release` y empaquetar con `dpkg-deb`.

## Instalar

```bash
sudo dpkg -i dry_devil_0.1.0_arm64.deb
```

Esto instala en `/opt/dry_devil/`, registra el servicio systemd y un `.desktop`.

## Arrancar en modo kiosk

La app se lanza en pantalla completa. Dos opciones:

1. **Desde un entorno gráfico** (lightdm/X): ejecutar
   `/opt/dry_devil/dry_devil` o usar el `.desktop`.
2. **Vía systemd** (headless con X): editar `dry_devil.service` para apuntar al
   `DISPLAY` correcto y arrancar:

   ```bash
   sudo systemctl enable --now dry_devil
   ```

   En la Pi Zero 2 W, lo más simple suele ser auto-login en X y lanzar la app
   con `xinit`/`.xinitrc` apuntando a `/opt/dry_devil/dry_devil`.

## Herramientas nativas requeridas (root)

Las features de auditoría ejecutarán herramientas nativas. Instalar en el
dispositivo:

```bash
sudo apt-get install -y nmap hcxtools aircrack-ng
```

La app las invoca a través de `IProcessRunner` (`integrations/process/`), así
que la UI no acopla su presencia; cada feature debe documentar sus dependencias
binarias en `docs/features/<feature>/flow.md`.
