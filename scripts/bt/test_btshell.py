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
    def __init__(self, first: bytes = b"\x00"):
        self.first = first
        self.closed = False
        self.recv_sizes = []

    def recv(self, size):
        self.recv_sizes.append(size)
        return self.first

    def settimeout(self, value):
        self.timeout = value

    def close(self):
        self.closed = True


class ControlBridgeTest(unittest.TestCase):
    def _upstream(self):
        server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        server.bind(("127.0.0.1", 0))
        server.listen(1)
        self.addCleanup(server.close)
        return server, server.getsockname()[1]

    def test_relay_bidireccional_y_cierre_al_cortar(self):
        server, port = self._upstream()
        client, peer = socket.socketpair()
        self.addCleanup(peer.close)
        bridge = btshell.ControlBridge(client, port=port)
        thread = threading.Thread(target=bridge.run, daemon=True)
        thread.start()

        upstream, _ = server.accept()
        self.addCleanup(upstream.close)

        peer.sendall(b"hola-pi\n")
        self.assertIn(b"hola-pi", read_until(upstream, b"hola-pi"))
        upstream.sendall(b"hola-cliente\n")
        self.assertIn(b"hola-cliente", read_until(peer, b"hola-cliente"))

        peer.close()
        thread.join(timeout=5)
        self.assertFalse(thread.is_alive())
        self.assertEqual(upstream.recv(1), b"")

    def test_sin_upstream_retorna_sin_excepcion(self):
        probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
        probe.close()

        client, peer = socket.socketpair()
        self.addCleanup(peer.close)
        bridge = btshell.ControlBridge(client, port=port)
        bridge.run()
        self.assertEqual(client.fileno(), -1)


class SessionBridgeTest(unittest.TestCase):
    def _start(self, shell="/bin/sh", initial_input=b""):
        local, remote = socket.socketpair()
        session = btshell.Session(
            local,
            shell=shell,
            user=None,
            rows=24,
            cols=80,
            initial_input=initial_input,
        )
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

    def test_initial_input_llega_al_shell(self):
        remote, thread = self._start(initial_input=b"echo $((6*7))\n")
        data = read_until(remote, b"42")
        self.assertIn(b"42", data)
        remote.sendall(b"exit\n")
        thread.join(timeout=5)
        self.assertFalse(thread.is_alive())

    def test_reap_de_pid_inexistente_no_falla(self):
        local, remote = socket.socketpair()
        self.addCleanup(local.close)
        self.addCleanup(remote.close)
        session = btshell.Session(local, user=None)
        session._reap(999_999, os.open(os.devnull, os.O_RDONLY))


class AcceptOnce(FakeSocket):
    """Socket de escucha falso que entrega sus clientes y luego corta."""

    def __init__(self, clients=None):
        super().__init__()
        self.clients = list(clients or [])

    def accept(self):
        if self.clients:
            return self.clients.pop(0), ("AA:BB:CC:DD:EE:FF",)
        raise SystemExit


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
        client = FakeClient(b"\x00")
        fake = AcceptOnce([client])
        sessions = []

        class FakeSession:
            def __init__(self, sock, *, initial_input=b""):
                sessions.append((sock, initial_input))

            def run(self):
                raise OSError("corte de prueba")

        with mock.patch("btshell.socket.socket", return_value=fake):
            listener = btshell.RfcommListener(1, session_factory=FakeSession)
            with self.assertRaises(SystemExit):
                listener.serve_forever()

        self.assertEqual(len(sessions), 1)
        self.assertIs(sessions[0][0], client)
        self.assertEqual(sessions[0][1], b"")
        self.assertTrue(client.closed)
        self.assertTrue(fake.closed)

    def test_modo_control_usa_control_factory_sin_crear_sesion(self):
        client = FakeClient(b"\x01")
        fake = AcceptOnce([client])
        used = []

        class FakeControl:
            def __init__(self, sock):
                used.append(sock)

            def run(self):
                used.append("run")

        sessions = []

        def session_factory(sock, *, initial_input=b""):
            sessions.append(sock)

        with mock.patch("btshell.socket.socket", return_value=fake):
            listener = btshell.RfcommListener(
                1, session_factory, control_factory=FakeControl
            )
            with self.assertRaises(SystemExit):
                listener.serve_forever()

        self.assertEqual(used, [client, "run"])
        self.assertEqual(sessions, [])
        self.assertEqual(client.recv_sizes, [1])
        self.assertTrue(client.closed)

    def test_modo_control_deshabilitado_cierra_sin_sesion(self):
        client = FakeClient(b"\x01")
        fake = AcceptOnce([client])
        sessions = []

        with mock.patch("btshell.socket.socket", return_value=fake):
            listener = btshell.RfcommListener(
                1, session_factory=lambda *a, **k: sessions.append(a)
            )
            with self.assertRaises(SystemExit):
                listener.serve_forever()

        self.assertEqual(sessions, [])
        self.assertTrue(client.closed)

    def test_modo_tty_descarta_el_byte_cero(self):
        client = FakeClient(b"\x00")
        fake = AcceptOnce([client])
        seen = []

        def session_factory(sock, *, initial_input=b""):
            seen.append((sock, initial_input))

        with mock.patch("btshell.socket.socket", return_value=fake):
            listener = btshell.RfcommListener(1, session_factory)
            with self.assertRaises(SystemExit):
                listener.serve_forever()

        self.assertEqual(seen, [(client, b"")])

    def test_otro_byte_va_como_entrada_inicial(self):
        client = FakeClient(b"h")
        fake = AcceptOnce([client])
        seen = []

        def session_factory(sock, *, initial_input=b""):
            seen.append((sock, initial_input))

        with mock.patch("btshell.socket.socket", return_value=fake):
            listener = btshell.RfcommListener(1, session_factory)
            with self.assertRaises(SystemExit):
                listener.serve_forever()

        self.assertEqual(seen, [(client, b"h")])

    def test_conexion_vacia_cierra_sin_sesion(self):
        client = FakeClient(b"")
        fake = AcceptOnce([client])
        sessions = []

        with mock.patch("btshell.socket.socket", return_value=fake):
            listener = btshell.RfcommListener(
                1, session_factory=lambda *a, **k: sessions.append(a)
            )
            with self.assertRaises(SystemExit):
                listener.serve_forever()

        self.assertEqual(sessions, [])
        self.assertTrue(client.closed)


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
        self.assertEqual(args.control_port, 8765)
        self.assertFalse(args.no_control)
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
            def __init__(self, channel, session_factory, control_factory=None):
                captured.append(channel)
                self.session_factory = session_factory
                self.control_factory = control_factory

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
        self.assertEqual(kwargs["initial_input"], b"")

    def test_main_configura_el_puerto_de_control(self):
        captured = []

        class CapturingListener:
            def __init__(self, channel, session_factory, control_factory=None):
                captured.append(control_factory)

            def serve_forever(self):
                raise KeyboardInterrupt

        with mock.patch.object(btshell, "RfcommListener", CapturingListener):
            btshell.main(["--control-port=9999"])
        self.assertIsNotNone(captured[0])
        sock, peer = socket.socketpair()
        self.addCleanup(sock.close)
        self.addCleanup(peer.close)
        bridge = captured[0](sock)
        self.assertEqual(bridge.port, 9999)

    def test_main_no_control_deshabilita_el_modo(self):
        captured = []

        class CapturingListener:
            def __init__(self, channel, session_factory, control_factory=None):
                captured.append(control_factory)

            def serve_forever(self):
                raise KeyboardInterrupt

        with mock.patch.object(btshell, "RfcommListener", CapturingListener):
            btshell.main(["--no-control"])
        self.assertIsNone(captured[0])


if __name__ == "__main__":
    unittest.main()
