#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Dry Devil — terminal interactiva por Bluetooth (RFCOMM + pty).

Servidor propio, sin sshd, sin red IP y sin `rfcomm watch`/`agetty`.  Acepta
una conexión RFCOMM y la puentea contra el extremo maestro de un
pseudo-terminal cuyo hijo ejecuta una shell interactiva:

    app móvil ──RFCOMM──► socket ──select──► pty master ──► bash

El shell cree que habla con una TTY real, así que funcionan `tail -f`, los
colores/ANSI, las secuencias de escape, el control de trabajos y Ctrl-C.

Uso:
    sudo ./btshell.py --user=faci --channel=1
    ./btshell.py --help

Canal 2 (control de Dry Devil) todavía no implementado; ver
docs/bt-terminal.md.
"""
from __future__ import annotations

import argparse
import errno
import fcntl
import os
import pty
import pwd
import select
import signal
import socket
import struct
import sys
import termios
import time

BDADDR_ANY = "00:00:00:00:00:00"
DEFAULT_SHELL = "/bin/bash"
DEFAULT_ROWS = 30
DEFAULT_COLS = 120
CHUNK = 65536
SHELL_PATH = "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"


def log(message: str) -> None:
    """Log a stdout con marca de tiempo (systemd lo captura en el journal)."""
    print(f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] {message}", flush=True)


def write_all(fd: int, data: bytes) -> None:
    """Escribe todos los bytes en un fd que puede aceptar escrituras parciales."""
    view = memoryview(data)
    while view:
        written = os.write(fd, view)
        view = view[written:]


class Session:
    """Une un socket RFCOMM conectado con una shell sobre un pseudo-terminal.

    El socket es la única dependencia de transporte, de modo que los tests
    pueden pasarle un `socket.socketpair()` en lugar de Bluetooth.
    """

    def __init__(
        self,
        sock: socket.socket,
        *,
        shell: str = DEFAULT_SHELL,
        user: str | None = None,
        rows: int = DEFAULT_ROWS,
        cols: int = DEFAULT_COLS,
    ) -> None:
        self.sock = sock
        self.shell = shell
        self.user = user
        self.rows = rows
        self.cols = cols

    def run(self) -> None:
        """Bifurca la shell y bombea bytes en ambos sentidos hasta que termina."""
        pid, master_fd = pty.fork()
        if pid == 0:  # hijo: nunca retorna
            self._exec_shell()
        try:
            self._set_winsize(master_fd)
            log(f"shell pid={pid} usuario={self.user or _current_user()}")
            self._bridge(master_fd)
        finally:
            self._reap(pid, master_fd)
            log("sesión terminada")

    # -- hijo ---------------------------------------------------------------

    def _exec_shell(self) -> None:
        try:
            env = {
                "PATH": SHELL_PATH,
                "TERM": os.environ.get("DRY_DEVIL_TERM", "xterm-256color"),
                "LANG": os.environ.get("LANG", "C.UTF-8"),
                "SHELL": self.shell,
            }
            if self.user and os.geteuid() == 0:
                account = pwd.getpwnam(self.user)
                try:
                    # La pty la abrió root: cedérsela al usuario antes de bajar
                    # privilegios para que el shell pueda gestionar la TTY.
                    os.chown(os.ttyname(0), account.pw_uid, account.pw_gid)
                except OSError:
                    pass
                os.setgroups([])
                os.setgid(account.pw_gid)
                os.setuid(account.pw_uid)
                os.chdir(account.pw_dir)
                env.update(
                    HOME=account.pw_dir,
                    USER=account.pw_name,
                    LOGNAME=account.pw_name,
                )
            else:
                env.update(
                    HOME=os.environ.get("HOME", "/root"),
                    USER=_current_user(),
                    LOGNAME=_current_user(),
                )
            os.execve(self.shell, [self.shell, "-l"], env)
        except BaseException as exc:  # noqa: BLE001 - el hijo debe morir siempre
            try:
                os.write(2, f"btshell: no se pudo iniciar la shell: {exc}\r\n".encode())
            except OSError:
                pass
            os._exit(127)

    # -- padre --------------------------------------------------------------

    def _set_winsize(self, master_fd: int) -> None:
        try:
            fcntl.ioctl(
                master_fd,
                termios.TIOCSWINSZ,
                struct.pack("HHHH", self.rows, self.cols, 0, 0),
            )
        except OSError:
            pass

    def _bridge(self, master_fd: int) -> None:
        """Multiplexa el socket y la pty con select hasta que un lado cierra."""
        while True:
            try:
                ready, _, _ = select.select([self.sock, master_fd], [], [])
            except InterruptedError:
                continue

            if self.sock in ready:
                try:
                    data = self.sock.recv(CHUNK)
                except OSError:
                    return
                if not data:
                    return
                try:
                    write_all(master_fd, data)
                except OSError as exc:
                    if exc.errno == errno.EIO:
                        return
                    raise

            if master_fd in ready:
                try:
                    data = os.read(master_fd, CHUNK)
                except OSError as exc:
                    if exc.errno == errno.EIO:
                        return
                    raise
                if not data:
                    return
                try:
                    self.sock.sendall(data)
                except OSError:
                    return

    def _reap(self, pid: int, master_fd: int) -> None:
        """Cierra la pty y termina el proceso hijo (SIGHUP → TERM → KILL)."""
        try:
            os.close(master_fd)
        except OSError:
            pass
        for sig, grace in (
            (signal.SIGHUP, 1.0),
            (signal.SIGTERM, 1.0),
            (signal.SIGKILL, 2.0),
        ):
            if self._wait(pid, 0.0):
                return
            try:
                os.killpg(pid, sig)
            except ProcessLookupError:
                return
            if self._wait(pid, grace):
                return
        try:
            os.waitpid(pid, 0)
        except ChildProcessError:
            pass

    @staticmethod
    def _wait(pid: int, timeout: float) -> bool:
        deadline = time.monotonic() + timeout
        while True:
            try:
                reaped, _ = os.waitpid(pid, os.WNOHANG)
            except ChildProcessError:
                return True
            if reaped == pid:
                return True
            if time.monotonic() >= deadline:
                return False
            time.sleep(0.05)


class RfcommListener:
    """Escucha en un canal RFCOMM y abre una `Session` por conexión."""

    def __init__(self, channel: int, session_factory) -> None:
        self.channel = channel
        self.session_factory = session_factory

    def bind(self) -> socket.socket:
        listener = socket.socket(
            socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM
        )
        try:
            listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        except OSError:
            pass
        try:
            listener.bind((BDADDR_ANY, self.channel))
            listener.listen(1)
        except OSError:
            listener.close()
            raise
        return listener

    def serve_forever(self) -> None:
        listener = self.bind()
        log(f"escuchando en RFCOMM canal {self.channel}")
        try:
            while True:
                try:
                    client, address = listener.accept()
                except InterruptedError:
                    continue
                log(f"conexión desde {_peer(address)}")
                try:
                    self.session_factory(client).run()
                except Exception as exc:  # noqa: BLE001 - una sesión no tumba el server
                    log(f"error en la sesión: {exc!r}")
                finally:
                    client.close()
        finally:
            listener.close()


def _peer(address) -> str:
    if isinstance(address, tuple):
        return str(address[0]) if address else "?"
    return str(address)


def _current_user() -> str:
    try:
        return pwd.getpwuid(os.geteuid()).pw_name
    except KeyError:
        return "root"


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Terminal interactiva por Bluetooth (RFCOMM + pty). "
            "Ver docs/bt-terminal.md."
        )
    )
    parser.add_argument("--channel", type=int, default=1, help="canal RFCOMM (1)")
    parser.add_argument("--shell", default=DEFAULT_SHELL, help="shell a ejecutar")
    parser.add_argument(
        "--user",
        default=os.environ.get("BTSHELL_USER") or None,
        help="usuario con el que corre la shell (por defecto, el del daemon)",
    )
    parser.add_argument("--rows", type=int, default=DEFAULT_ROWS, help="filas de la TTY")
    parser.add_argument("--cols", type=int, default=DEFAULT_COLS, help="columnas")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)

    def session_factory(sock: socket.socket) -> Session:
        return Session(
            sock,
            shell=args.shell,
            user=args.user,
            rows=args.rows,
            cols=args.cols,
        )

    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    server = RfcommListener(args.channel, session_factory)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    except OSError as exc:
        log(f"no se pudo escuchar en el canal {args.channel}: {exc}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
