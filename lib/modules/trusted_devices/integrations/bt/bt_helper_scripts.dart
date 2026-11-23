// SPDX-License-Identifier: AGPL-3.0-or-later

/// Scripts Python (solo stdlib) que mueven el protocolo de confianza por
/// RFCOMM sin depender del empaquetado del `.deb`.
///
/// [bridge] escucha en un canal RFCOMM y reenvía los bytes crudos al
/// `TrustHttpServer` local; [client] conecta al par y transporta una petición
/// HTTP/1.1 cruda. El canal 1 queda reservado para `btshell`.
abstract final class BtHelperScripts {
  /// Canal RFCOMM del canal de confianza. El canal 1 es de `btshell`.
  static const int channel = 2;

  /// Puerto local del `TrustHttpServer`.
  static const int defaultPort = 8768;

  /// Puente RFCOMM servidor → `127.0.0.1:<port>`.
  static const String bridge = r'''#!/usr/bin/env python3
"""Dry Devil - puente RFCOMM hacia el servidor HTTP de confianza.

Escucha en un canal RFCOMM y reenvia los bytes crudos a 127.0.0.1:<port>.
El TrustHttpServer no cambia: solo ve una conexion TCP local por cada
conexion Bluetooth.
"""

import argparse
import select
import signal
import socket
import sys
import threading
import time

CHUNK = 65536
BDADDR_ANY = "00:00:00:00:00:00"
DEFAULT_CHANNEL = 2
DEFAULT_PORT = 8768
DEFAULT_TIMEOUT = 300.0


def log(message):
    print("bt-trust-bridge: " + message, file=sys.stderr, flush=True)


class Bridge:
    def __init__(self, channel, port, timeout):
        self.channel = channel
        self.port = port
        self.timeout = timeout
        self.stopping = False
        self.listener = None
        self.threads = []

    def create_listener(self):
        listener = socket.socket(
            socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM
        )
        try:
            listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        except OSError:
            pass
        try:
            listener.bind((BDADDR_ANY, self.channel))
            listener.listen(4)
        except OSError:
            listener.close()
            raise
        # Timeout corto: accept vuelve al loop para ver la bandera de parada.
        listener.settimeout(1.0)
        return listener

    def serve_forever(self):
        self.listener = self.create_listener()
        log(
            "escuchando en RFCOMM canal "
            + str(self.channel)
            + "; puente a 127.0.0.1:"
            + str(self.port)
        )
        try:
            while not self.stopping:
                try:
                    client, address = self.listener.accept()
                except socket.timeout:
                    continue
                except InterruptedError:
                    continue
                except OSError as exc:
                    if self.stopping:
                        break
                    log("error en accept: " + repr(exc))
                    break
                log("conexion desde " + str(address))
                thread = threading.Thread(
                    target=self.handle_client, args=(client,), daemon=True
                )
                thread.start()
                self.threads.append(thread)
        finally:
            self.close_listener()
        for thread in self.threads:
            thread.join(timeout=1.0)

    def close_listener(self):
        listener = self.listener
        self.listener = None
        if listener is not None:
            try:
                listener.close()
            except OSError:
                pass

    def handle_client(self, client):
        server = None
        try:
            client.settimeout(self.timeout)
            server = socket.create_connection(
                ("127.0.0.1", self.port), timeout=self.timeout
            )
            self.relay(client, server)
        except OSError as exc:
            log("conexion terminada: " + repr(exc))
        finally:
            # Half-close y una pausa corta: cerrar el RFCOMM inmediatamente
            # despues de la ultima respuesta puede descartar el bloque final
            # y el cliente lo ve como ConnectionResetError.
            for sock in (client, server):
                if sock is not None:
                    try:
                        sock.shutdown(socket.SHUT_WR)
                    except OSError:
                        pass
            time.sleep(0.2)
            for sock in (client, server):
                if sock is not None:
                    try:
                        sock.close()
                    except OSError:
                        pass

    def relay(self, client, server):
        peers = {client: server, server: client}
        while not self.stopping:
            try:
                readable, _, _ = select.select(list(peers), [], [], 1.0)
            except (OSError, ValueError):
                return
            if not readable:
                continue
            for source in readable:
                target = peers[source]
                try:
                    data = source.recv(CHUNK)
                except OSError:
                    return
                if not data:
                    try:
                        target.shutdown(socket.SHUT_WR)
                    except OSError:
                        pass
                    return
                try:
                    target.sendall(data)
                except OSError:
                    return

    def stop(self, *_args):
        self.stopping = True
        self.close_listener()


def build_parser():
    parser = argparse.ArgumentParser(
        description=(
            "Puente RFCOMM al servidor HTTP de confianza de Dry Devil. "
            "Ver docs/features/trusted-devices/flow.md."
        )
    )
    parser.add_argument(
        "--channel", type=int, default=DEFAULT_CHANNEL, help="canal RFCOMM (2)"
    )
    parser.add_argument(
        "--port", type=int, default=DEFAULT_PORT, help="puerto local (8768)"
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=DEFAULT_TIMEOUT,
        help="timeout de relay y de conexion local en segundos",
    )
    return parser


def main():
    args = build_parser().parse_args()
    bridge = Bridge(args.channel, args.port, args.timeout)
    for sig in (signal.SIGINT, signal.SIGTERM):
        signal.signal(sig, bridge.stop)
    try:
        bridge.serve_forever()
    except OSError as exc:
        log("no se pudo escuchar en RFCOMM: " + repr(exc))
        return 1
    except KeyboardInterrupt:
        bridge.stop()
    return 0


if __name__ == "__main__":
    sys.exit(main())
''';

  /// Cliente RFCOMM → MAC del par, canal 2, HTTP/1.1 crudo por stdin/stdout.
  static const String client = r'''#!/usr/bin/env python3
"""Dry Devil - cliente RFCOMM que habla HTTP/1.1 crudo con un par.

Lee la peticion completa de stdin, la envia al canal RFCOMM del par y escribe
la respuesta cruda en stdout. No interpreta el protocolo: el cliente Dart arma
la peticion y parsea la respuesta.
"""

import argparse
import socket
import sys

CHUNK = 65536
DEFAULT_CHANNEL = 2
DEFAULT_TIMEOUT = 15.0


def log(message):
    print("bt-trust-client: " + message, file=sys.stderr, flush=True)


def build_parser():
    parser = argparse.ArgumentParser(
        description=(
            "Cliente RFCOMM del canal de confianza de Dry Devil. "
            "La peticion HTTP se lee de stdin y la respuesta se escribe en stdout."
        )
    )
    parser.add_argument("--mac", required=True, help="MAC del par")
    parser.add_argument(
        "--channel", type=int, default=DEFAULT_CHANNEL, help="canal RFCOMM (2)"
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=DEFAULT_TIMEOUT,
        help="timeout de conexion y lectura en segundos",
    )
    return parser


def main():
    args = build_parser().parse_args()

    request = sys.stdin.buffer.read()
    if not request:
        log("peticion vacia en stdin")
        return 2

    sock = None
    try:
        sock = socket.socket(
            socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM
        )
        sock.settimeout(args.timeout)
        sock.connect((args.mac, args.channel))
    except (OSError, AttributeError) as exc:
        log(
            "no se pudo conectar a "
            + args.mac
            + " canal "
            + str(args.channel)
            + ": "
            + repr(exc)
        )
        if sock is not None:
            sock.close()
        return 1

    chunks = []
    try:
        sock.sendall(request)
        while True:
            try:
                data = sock.recv(CHUNK)
            except socket.timeout:
                log("timeout esperando respuesta")
                return 1
            except OSError as exc:
                # RFCOMM puede cerrar con RST justo despues de entregar la
                # respuesta completa. Si ya llegaron bytes, se conservan y el
                # decodificador HTTP valida el sobre; sin bytes es un fallo.
                if chunks:
                    break
                log("error leyendo respuesta: " + repr(exc))
                return 1
            if not data:
                break
            chunks.append(data)
    finally:
        try:
            sock.close()
        except OSError:
            pass

    response = b"".join(chunks)
    if not response:
        log("respuesta vacia del par")
        return 1
    sys.stdout.buffer.write(response)
    sys.stdout.buffer.flush()
    return 0


if __name__ == "__main__":
    sys.exit(main())
''';
}
