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

### Copiar e instalar desde el portátil

```bash
./scripts/copy_and_install_in_raspi.sh                      # faci@faci-pi-zero.local
./scripts/copy_and_install_in_raspi.sh faci@192.168.1.50    # otro host
RASPI_HOST=faci@faci-pi-zero ./scripts/copy_and_install_in_raspi.sh
```

El script coge el `.deb` **arm64** más reciente de `dist/linux_arm64/`, lo copia
a `/tmp` en la Pi y lo instala con `apt-get install` (resuelve
`libgtk-3-0`/`liblzma5`). Antes comprueba que la Pi sea `arm64`; si el nombre no
resuelve por mDNS, usa el sufijo `.local`.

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
sudo apt-get install -y nmap hcxtools hcxdumptool aircrack-ng iw
```

La captura de handshakes usa además `stdbuf` (paquete `coreutils`, ya presente
en Raspberry Pi OS) para recibir la salida de hcxdumptool línea a línea. Se
recomienda compilar hcxdumptool/hcxpcapngtool 7.x desde upstream; la app detecta
la versión en runtime y también soporta el 6.x de los repositorios.

La tarjeta **Software requerido** del Home detecta Nmap, Hashcat,
hcxdumptool, hcxpcapngtool e `iw`, muestra sus versiones y ofrece
**Instalar software faltante**. La instalación ejecuta `apt-get update` y
`apt-get install -y --no-install-recommends` con los paquetes que falten;
requiere root y conexión a Internet. Si la app no corre como root intenta
`sudo -n`. Para hcxdumptool 7.x compilado desde upstream, usa la instalación
manual de esta sección.

Si usas NetworkManager, instala `nmcli` (paquete `network-manager`). La app
detiene NetworkManager y wpa_supplicant mientras usa el adaptador
(`systemctl stop`), los vuelve a arrancar desde **Reconectar WiFi** y usa
`nmcli` para liberar/reconectar la interfaz. Si `nmcli` o `systemctl` no están,
esas operaciones son best-effort y no bloquean la captura. **Mientras dure una
búsqueda o captura la red del dispositivo puede quedar desconectada**; es
intencionado para que hcxdumptool tenga acceso exclusivo.

### hcxdumptool 7.x (opcional, recomendado)

Compila e instala las dos herramientas emparejadas (las versiones deben
coincidir):

```bash
git clone https://github.com/ZerBea/hcxdumptool.git
cd hcxdumptool && make && sudo make install

git clone https://github.com/ZerBea/hcxtools.git
cd hcxtools && make && sudo make install
```

El módulo ejecuta `hcxdumptool -v` al arrancar; si detecta 7.x usa
`--rcascan=active`, `--rds` y `--rds=4`, y si detecta 6.x usa `--do_rcascan` y
`--enable_status`. No hay que elegir nada en la UI.

La app las invoca a través de `IProcessRunner` (`integrations/process/`), así
que la UI no acopla su presencia; cada feature debe documentar sus dependencias
binarias en `docs/features/<feature>/flow.md`.

En el dispositivo la app corre como root, así que `nmap` se ejecuta directamente.
En un portátil de desarrollo con usuario normal, la feature Nmap antepone
`sudo -n`; si sudo requiere contraseña, el escaneo falla con un mensaje en la
consola. Ver `docs/features/nmap/flow.md`.
