#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Tests del daemon de terminal por Bluetooth.

No necesitan adaptador Bluetooth: el puente se prueba con `socketpair()` y un
pseudo-terminal real, y el listener con un socket falso.

    python3 -m unittest scripts/bt/test_btshell.py -v
"""
from __future__ import annotations

import os
import socket
import sys
import threading
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import btshell  # noqa: E402


def read_until(sock: socket.socket, needle: bytes, timeout: float = 5.0) -> bytes:
    sock.settimeout(0.2)
    deadline = btshell.time.monotonic() + timeout
    data = b""
    while needle not in data and btshell.time.monotonic() < deadline:
        try:
            chunk = sock.recv(4096)
        except socket.timeout:
            continue
        if not chunk:
            break
        data += chunk
    return data


class FakeSocket:
    def __init__(self, *args, **kwargs):
        self.options = []
        self.bound = None
        self.closed = False

    def setsockopt(self, *args):
        self.options.append(args)

    def bind(self, address):
        self.bound = address

    def listen(self, backlog):
        self.backlog = backlog

    def close(self):
        self.closed = True


class FakeClient:
    def __init__(self):
        self.closed = False

    def close(self):
        self.closed = True


class SessionBridgeTest(unittest.TestCase):
    def _start(self, shell="/bin/sh"):
        local, remote = socket.socketpair()
        session = btshell.Session(local, shell=shell, user=None, rows=24, cols=80)
        thread = threading.Thread(target=session.run, daemon=True)
        thread.start()
        self.addCleanup(local.close)
        self.addCleanup(remote.close)
        return remote, thread

    def test_echo_a_traves_del_pty(self):
        remote, thread = self._start()
        remote.sendall(b"echo hola-btshell\n")
        data = read_until(remote, b"hola-btshell")
        self.assertIn(b"hola-btshell", data)
        remote.sendall(b"exit\n")
        thread.join(timeout=5)
        self.assertFalse(thread.is_alive())

    def test_desconexion_del_cliente_corta_la_sesion(self):
        remote, thread = self._start()
        remote.sendall(b"echo listo\n")
        self.assertIn(b"listo", read_until(remote, b"listo"))
        remote.close()
        thread.join(timeout=5)
        self.assertFalse(thread.is_alive())

    def test_shell_inexistente_no_cuelga_el_padre(self):
        remote, thread = self._start(shell="/no/existe")
        thread.join(timeout=5)
        self.assertFalse(thread.is_alive())
        self.assertIn(b"no se pudo iniciar la shell", read_until(remote, b"shell"))

    def test_reap_de_pid_inexistente_no_falla(self):
        local, remote = socket.socketpair()
        self.addCleanup(local.close)
        self.addCleanup(remote.close)
        session = btshell.Session(local, user=None)
        session._reap(999_999, os.open(os.devnull, os.O_RDONLY))


class ListenerTest(unittest.TestCase):
    def test_bind_arma_el_socket(self):
        fake = FakeSocket()
        with mock.patch("btshell.socket.socket", return_value=fake):
            listener = btshell.RfcommListener(1, session_factory=lambda s: None)
            sock = listener.bind()
        self.assertIs(sock, fake)
        self.assertEqual(fake.bound, (btshell.BDADDR_ANY, 1))
        self.assertEqual(fake.backlog, 1)
        self.assertTrue(fake.options)

    def test_bind_cierra_si_falla(self):
        fake = FakeSocket()
        fake.bind = mock.Mock(side_effect=OSError("ocupado"))
        with mock.patch("btshell.socket.socket", return_value=fake):
            listener = btshell.RfcommListener(1, session_factory=lambda s: None)
            with self.assertRaises(OSError):
                listener.bind()
        self.assertTrue(fake.closed)

    def test_serve_forever_atiende_y_cierra(self):
        class Stopper(FakeSocket):
            def accept(self):
                if clients:
                    return clients.pop(0), ("AA:BB:CC:DD:EE:FF",)
                raise SystemExit

        clients = [FakeClient()]
        fake = Stopper()
        sessions = []

        class FakeSession:
            def __init__(self, sock):
                sessions.append(sock)

            def run(self):
                raise OSError("corte de prueba")

        with mock.patch("btshell.socket.socket", return_value=fake):
            listener = btshell.RfcommListener(1, session_factory=FakeSession)
            with self.assertRaises(SystemExit):
                listener.serve_forever()

        self.assertEqual(len(sessions), 1)
        self.assertTrue(sessions[0].closed)
        self.assertTrue(fake.closed)


class HelpersTest(unittest.TestCase):
    def test_peer_con_tupla_y_string(self):
        self.assertEqual(btshell._peer(("AA:BB", 1)), "AA:BB")
        self.assertEqual(btshell._peer("AA:BB"), "AA:BB")
        self.assertEqual(btshell._peer(()), "?")

    def test_current_user_no_falla(self):
        self.assertTrue(btshell._current_user())

    def test_defaults_del_parser(self):
        args = btshell.build_parser().parse_args([])
        self.assertEqual(args.channel, 1)
        self.assertEqual(args.shell, "/bin/bash")
        self.assertEqual(args.rows, 30)
        self.assertEqual(args.cols, 120)
        self.assertIsNone(args.user)

    def test_main_sale_limpio_con_keyboard_interrupt(self):
        with mock.patch.object(btshell, "RfcommListener") as listener:
            listener.return_value.serve_forever.side_effect = KeyboardInterrupt
            self.assertEqual(btshell.main(["--user=faci"]), 0)

    def test_main_reporta_error_de_bind(self):
        with mock.patch.object(btshell, "RfcommListener") as listener:
            listener.return_value.serve_forever.side_effect = OSError("sin adaptador")
            self.assertEqual(btshell.main(["--channel=3"]), 1)

    def test_main_pasa_la_configuracion_a_la_sesion(self):
        captured = []

        class CapturingListener:
            def __init__(self, channel, session_factory):
                captured.append(channel)
                self.session_factory = session_factory

            def serve_forever(self):
                self.session_factory(FakeClient())

        with mock.patch.object(btshell, "RfcommListener", CapturingListener):
            with mock.patch.object(btshell, "Session") as session:
                btshell.main(["--channel=4", "--user=faci", "--rows=40", "--cols=100"])
        self.assertEqual(captured, [4])
        session.assert_called_once()
        kwargs = session.call_args.kwargs
        self.assertEqual(kwargs["user"], "faci")
        self.assertEqual(kwargs["rows"], 40)
        self.assertEqual(kwargs["cols"], 100)


if __name__ == "__main__":
    unittest.main()
