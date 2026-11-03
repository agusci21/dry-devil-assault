#!/usr/bin/env python3
"""HTTP bridge between Dry Devil and gvmd (Greenbone Community Edition).

Only standard library HTTP + python-gvm. One short GMP connection per request.
The bridge never logs or echoes GMP_PASSWORD.
"""

from __future__ import annotations

import ipaddress
import json
import os
import re
import sys
import threading
import time
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any
from urllib.parse import urlsplit

from gvm.connections import UnixSocketConnection
from gvm.protocols.gmp import GMP

VERSION = "0.1.0"
SERVICE = "dry-devil-openvas-bridge"

BRIDGE_HOST = os.environ.get("BRIDGE_HOST", "0.0.0.0")
BRIDGE_PORT = int(os.environ.get("BRIDGE_PORT", "9391"))
GMP_SOCKET = os.environ.get("GMP_SOCKET", "/run/gvmd/gvmd.sock")
GMP_USERNAME = os.environ.get("GMP_USERNAME", "dd-admin")
GMP_PASSWORD = os.environ.get("GMP_PASSWORD", "")
GMP_TIMEOUT = float(os.environ.get("GMP_TIMEOUT", "30"))

SCAN_CONFIG_ID = os.environ.get(
    "SCAN_CONFIG_ID", "daba56c8-73ec-11df-a475-002264764cea"
)
SCANNER_ID = os.environ.get(
    "SCANNER_ID", "08b69003-5fc2-4037-a479-93b440211c73"
)
PORT_LIST_ID = os.environ.get(
    "PORT_LIST_ID", "33d0cd82-57c6-11e1-8ed1-406186ea4fc5"
)

MAX_BODY = 4096
FINISHED_STATUSES = {"done", "stopped", "interrupted"}
HOSTNAME_RE = re.compile(
    r"^(?=.{1,253}$)(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)*"
    r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$"
)

_scans: dict[str, dict[str, Any]] = {}
_scans_lock = threading.Lock()


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: str) -> None:
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message


# --------------------------------------------------------------------------
# GMP helpers
# --------------------------------------------------------------------------


def _xml_transform(response: Any) -> Any:
    """Return the lxml element instead of python-gvm's default string."""
    return response.xml()


@contextmanager
def gmp_connection():
    if not GMP_PASSWORD:
        raise ApiError(503, "not_configured", "GMP_PASSWORD no configurado")
    connection = UnixSocketConnection(path=GMP_SOCKET, timeout=GMP_TIMEOUT)
    with GMP(connection, transform=_xml_transform) as gmp:
        gmp.authenticate(GMP_USERNAME, GMP_PASSWORD)
        yield gmp


def _text(element: Any) -> str | None:
    if element is None:
        return None
    text = element.text if hasattr(element, "text") else str(element)
    if text is None:
        return None
    text = text.strip()
    return text or None


def _element_id(element: Any) -> str | None:
    if element is None:
        return None
    if isinstance(element, str):
        return element.strip() or None
    value = element.get("id")
    if value:
        return value.strip() or None
    value = element.findtext("id")
    if value:
        return value.strip() or None
    return _text(element)


def _report_id_from_start(element: Any) -> str | None:
    if element is None:
        return None
    if isinstance(element, str):
        return element.strip() or None
    value = element.get("report_id") if hasattr(element, "get") else None
    if value:
        return value.strip() or None
    value = element.findtext("report_id")
    if value:
        return value.strip() or None
    return _element_id(element)


def _find_task(response: Any) -> Any:
    if response is None:
        return None
    if getattr(response, "tag", None) == "task":
        return response
    if hasattr(response, "find"):
        return response.find("task")
    return None


def _task_snapshot(gmp: Any, task_id: str) -> dict[str, Any] | None:
    task = _find_task(gmp.get_task(task_id))
    if task is None:
        return None

    status = (_text(task.find("status")) or "unknown").lower()
    try:
        progress = int(float(_text(task.find("progress")) or "0"))
    except ValueError:
        progress = 0
    progress = max(0, min(100, progress))
    if status in FINISHED_STATUSES:
        progress = 100

    report_id = None
    report_element = task.find("report")
    if report_element is not None:
        report_id = report_element.get("id") or report_element.findtext("id")
    if not report_id:
        for candidate in task.iter("report"):
            if candidate.get("id"):
                report_id = candidate.get("id")
                break

    return {
        "scanId": task_id,
        "status": status,
        "progress": progress,
        "reportId": report_id.strip() if report_id else None,
    }


def _feeds_ready(gmp: Any) -> bool:
    response = gmp.get_feeds()
    for feed in response.iter("feed"):
        kind = (_text(feed.find("type")) or "").lower()
        if kind != "nvt":
            continue
        return (
            bool(_text(feed.find("version")))
            and feed.find("currently_syncing") is None
            and feed.find("sync_not_available") is None
        )
    return False


def _active_scans(gmp: Any) -> int:
    response = gmp.get_tasks()
    count = 0
    for task in response.iter("task"):
        if (_text(task.find("status")) or "").lower() == "running":
            count += 1
    return count


def _is_not_found(error: Exception) -> bool:
    status = getattr(error, "status", None)
    if status == 404:
        return True
    return "not found" in str(error).lower() or "not exist" in str(error).lower()


def _is_auth_error(error: Exception) -> bool:
    status = getattr(error, "status", None)
    if status in (401, 403):
        return True
    message = str(error).lower()
    return "auth" in message or "permission" in message


def _gmp_failure(error: Exception) -> ApiError:
    if _is_not_found(error):
        return ApiError(404, "not_found", "el recurso no existe en gvmd")
    if _is_auth_error(error):
        return ApiError(502, "auth_failed", "gvmd rechazo las credenciales")
    return ApiError(502, "gmp_error", "gvmd devolvio un error")


# --------------------------------------------------------------------------
# Report parsing
# --------------------------------------------------------------------------


def _truncate(value: str | None, limit: int = 8000) -> str | None:
    if value is None:
        return None
    value = value.strip()
    return value[:limit]


def _parse_port(value: str | None) -> tuple[int | None, str | None]:
    if not value:
        return None, None
    parts = value.strip().split("/", 1)
    port: int | None = None
    if parts[0].isdigit():
        port = int(parts[0])
    protocol = parts[1].strip().lower() if len(parts) == 2 and parts[1] else None
    return port, protocol


def _parse_severity(value: str | None) -> float:
    try:
        severity = float(value) if value is not None else 0.0
    except ValueError:
        return 0.0
    return max(0.0, min(10.0, severity))


def _extract_findings(response: Any) -> list[dict[str, Any]]:
    findings: list[dict[str, Any]] = []
    seen: set[tuple[Any, ...]] = set()

    for result in response.iter("result"):
        nvt = result.find("nvt")
        host_element = result.find("host")
        host = _text(host_element)
        if not host and host_element is not None:
            host = _text(host_element.find("ip"))
        host = host or ""

        port, protocol = _parse_port(_text(result.find("port")))
        nvt_oid = ""
        if nvt is not None:
            nvt_oid = (nvt.get("oid") or "").strip()
        title = (
            _text(result.find("name"))
            or (_text(nvt.find("name")) if nvt is not None else None)
            or ""
        )

        cves: list[str] = []
        for ref in result.findall(".//ref"):
            if (ref.get("type") or "").lower() != "cve":
                continue
            cve = (ref.get("id") or "").strip().upper()
            if cve and cve not in cves:
                cves.append(cve)

        finding = {
            "host": host,
            "port": port,
            "protocol": protocol,
            "nvtOid": nvt_oid,
            "title": title,
            "severity": _parse_severity(_text(result.find("severity"))),
            "cves": cves,
            "details": _truncate(_text(result.find("description"))),
            "solution": _truncate(_text(result.find("solution"))),
        }
        key = (
            finding["host"],
            finding["port"],
            finding["protocol"],
            finding["nvtOid"],
            finding["title"],
        )
        if key in seen:
            continue
        seen.add(key)
        findings.append(finding)

    findings.sort(key=lambda item: (-item["severity"], item["host"]))
    return findings


# --------------------------------------------------------------------------
# Input validation
# --------------------------------------------------------------------------


def _valid_target(value: str) -> bool:
    if not value:
        return False
    try:
        ipaddress.IPv4Address(value)
        return True
    except ValueError:
        pass
    return bool(HOSTNAME_RE.fullmatch(value))


# --------------------------------------------------------------------------
# HTTP handler
# --------------------------------------------------------------------------


class BridgeHandler(BaseHTTPRequestHandler):
    server_version = f"DryDevilOpenVASBridge/{VERSION}"
    sys_version = ""
    protocol_version = "HTTP/1.0"

    # -- responses ---------------------------------------------------------

    def _send(self, status: int, payload: dict[str, Any]) -> None:
        body = json.dumps(payload, separators=(",", ":")).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def _error(self, status: int, code: str, message: str) -> None:
        self._send(status, {"error": {"code": code, "message": message}})

    def _method_not_allowed(self, allowed: str) -> None:
        self.send_response(405)
        body = json.dumps(
            {
                "error": {
                    "code": "method_not_allowed",
                    "message": f"metodo no permitido; use {allowed}",
                }
            },
            separators=(",", ":"),
        ).encode("utf-8")
        self.send_header("Allow", allowed)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _read_json(self) -> dict[str, Any]:
        raw_length = self.headers.get("Content-Length")
        if raw_length is None:
            raise ApiError(411, "length_required", "Content-Length requerido")
        try:
            length = int(raw_length)
        except ValueError:
            raise ApiError(400, "invalid_body", "Content-Length invalido")
        if length < 0:
            raise ApiError(400, "invalid_body", "Content-Length invalido")
        if length > MAX_BODY:
            raise ApiError(413, "body_too_large", "el cuerpo supera 4 KB")
        raw = self.rfile.read(length)
        try:
            data = json.loads(raw.decode("utf-8") or "{}")
        except (UnicodeDecodeError, json.JSONDecodeError):
            raise ApiError(400, "invalid_body", "JSON invalido")
        if not isinstance(data, dict):
            raise ApiError(400, "invalid_body", "se esperaba un objeto JSON")
        return data

    def _path(self) -> str:
        return urlsplit(self.path).path

    def _segments(self) -> list[str]:
        return [part for part in self._path().split("/") if part]

    # -- logs --------------------------------------------------------------

    def log_message(self, fmt: str, *args: Any) -> None:
        # Only method + path are logged by BaseHTTPRequestHandler; no bodies.
        sys.stderr.write(
            "%s - %s\n" % (self.address_string(), fmt % args)
        )

    # -- dispatch ----------------------------------------------------------

    def do_GET(self) -> None:  # noqa: N802 - stdlib API
        try:
            path = self._path()
            if path == "/live":
                self._send(200, {"status": "ok"})
                return
            if path == "/health":
                self._handle_health()
                return

            parts = self._segments()
            if len(parts) == 3 and parts[:2] == ["api", "scans"]:
                self._handle_scan_status(parts[2])
                return
            if (
                len(parts) == 4
                and parts[:2] == ["api", "scans"]
                and parts[3] == "report"
            ):
                self._handle_scan_report(parts[2])
                return
            if len(parts) == 2 and parts == ["api", "scans"]:
                self._method_not_allowed("POST")
                return
            raise ApiError(404, "not_found", "ruta desconocida")
        except ApiError as error:
            self._error(error.status, error.code, error.message)
        except Exception:  # noqa: BLE001 - never leak internal details
            self._error(500, "internal_error", "error interno del bridge")

    def do_POST(self) -> None:  # noqa: N802 - stdlib API
        try:
            parts = self._segments()
            if len(parts) == 2 and parts == ["api", "scans"]:
                self._handle_scan_create()
                return
            if (
                len(parts) == 4
                and parts[:2] == ["api", "scans"]
                and parts[3] == "cancel"
            ):
                self._handle_scan_cancel(parts[2])
                return
            raise ApiError(404, "not_found", "ruta desconocida")
        except ApiError as error:
            self._error(error.status, error.code, error.message)
        except Exception:  # noqa: BLE001
            self._error(500, "internal_error", "error interno del bridge")

    def do_DELETE(self) -> None:  # noqa: N802 - stdlib API
        try:
            parts = self._segments()
            if len(parts) == 3 and parts[:2] == ["api", "scans"]:
                self._handle_scan_delete(parts[2])
                return
            raise ApiError(404, "not_found", "ruta desconocida")
        except ApiError as error:
            self._error(error.status, error.code, error.message)
        except Exception:  # noqa: BLE001
            self._error(500, "internal_error", "error interno del bridge")

    def do_PUT(self) -> None:  # noqa: N802 - stdlib API
        self._method_not_allowed("GET, POST, DELETE")

    def do_PATCH(self) -> None:  # noqa: N802 - stdlib API
        self._method_not_allowed("GET, POST, DELETE")

    def do_OPTIONS(self) -> None:  # noqa: N802 - stdlib API
        self._method_not_allowed("GET, POST, DELETE")

    # -- handlers ----------------------------------------------------------

    def _handle_health(self) -> None:
        try:
            with gmp_connection() as gmp:
                feeds_ready = _feeds_ready(gmp)
                active = _active_scans(gmp)
        except ApiError as error:
            self._send(
                503,
                {
                    "status": "degraded",
                    "service": SERVICE,
                    "version": VERSION,
                    "gvmd": "unreachable",
                    "feedsReady": False,
                    "nvtCount": None,
                    "activeScans": 0,
                    "error": {"code": error.code, "message": error.message},
                },
            )
            return
        except Exception as error:  # noqa: BLE001
            state = "auth_failed" if _is_auth_error(error) else "unreachable"
            self._send(
                503,
                {
                    "status": "degraded",
                    "service": SERVICE,
                    "version": VERSION,
                    "gvmd": state,
                    "feedsReady": False,
                    "nvtCount": None,
                    "activeScans": 0,
                },
            )
            return

        self._send(
            200,
            {
                "status": "ok",
                "service": SERVICE,
                "version": VERSION,
                "gvmd": "ok",
                "feedsReady": feeds_ready,
                "nvtCount": None,
                "activeScans": active,
            },
        )

    def _handle_scan_create(self) -> None:
        data = self._read_json()
        target = str(data.get("target", "")).strip()
        if not _valid_target(target):
            raise ApiError(
                400,
                "invalid_target",
                "target debe ser IPv4 o un hostname simple",
            )

        try:
            with gmp_connection() as gmp:
                if not _feeds_ready(gmp):
                    raise ApiError(
                        409,
                        "feeds_not_ready",
                        "los feeds de Greenbone todavia no estan listos",
                    )

                name = f"dd-{target}-{time.time_ns()}"
                target_id = _element_id(
                    gmp.create_target(
                        name=name,
                        hosts=[target],
                        port_list_id=PORT_LIST_ID,
                    )
                )
                if not target_id:
                    raise ApiError(
                        502, "gmp_error", "gvmd no devolvio target id"
                    )

                try:
                    task_id = _element_id(
                        gmp.create_task(
                            name=name,
                            config_id=SCAN_CONFIG_ID,
                            target_id=target_id,
                            scanner_id=SCANNER_ID,
                            comment="dry-devil openvas bridge",
                        )
                    )
                    if not task_id:
                        raise ApiError(
                            502, "gmp_error", "gvmd no devolvio task id"
                        )
                except Exception:
                    try:
                        gmp.delete_target(target_id)
                    except Exception:  # noqa: BLE001 - best effort cleanup
                        pass
                    raise

                report_id = _report_id_from_start(gmp.start_task(task_id))
                with _scans_lock:
                    _scans[task_id] = {
                        "targetId": target_id,
                        "reportId": report_id,
                        "name": name,
                        "target": target,
                    }
        except ApiError:
            raise
        except Exception as error:  # noqa: BLE001
            raise _gmp_failure(error) from error

        self._send(
            202,
            {
                "scanId": task_id,
                "reportId": report_id,
                "targetId": target_id,
                "status": "running",
            },
        )

    def _handle_scan_status(self, task_id: str) -> None:
        try:
            with gmp_connection() as gmp:
                snapshot = _task_snapshot(gmp, task_id)
        except Exception as error:  # noqa: BLE001
            raise _gmp_failure(error) from error

        if snapshot is None:
            raise ApiError(404, "not_found", "scan no encontrado")
        payload = {
            "scanId": snapshot["scanId"],
            "status": snapshot["status"],
            "progress": snapshot["progress"],
        }
        if snapshot["reportId"]:
            payload["reportId"] = snapshot["reportId"]
        self._send(200, payload)

    def _handle_scan_report(self, task_id: str) -> None:
        try:
            with gmp_connection() as gmp:
                snapshot = _task_snapshot(gmp, task_id)
                if snapshot is None:
                    raise ApiError(404, "not_found", "scan no encontrado")
                report_id = snapshot["reportId"]
                if snapshot["status"] not in FINISHED_STATUSES or not report_id:
                    raise ApiError(
                        409,
                        "report_not_ready",
                        "el scan todavia no termino",
                    )
                response = gmp.get_report(
                    report_id, details=True, ignore_pagination=True
                )
        except ApiError:
            raise
        except Exception as error:  # noqa: BLE001
            raise _gmp_failure(error) from error

        self._send(
            200,
            {"finished": True, "findings": _extract_findings(response)},
        )

    def _handle_scan_cancel(self, task_id: str) -> None:
        try:
            with gmp_connection() as gmp:
                snapshot = _task_snapshot(gmp, task_id)
                if snapshot is None:
                    raise ApiError(404, "not_found", "scan no encontrado")
                current = snapshot["status"]
                if current in ("running", "requested", "queued"):
                    try:
                        gmp.stop_task(task_id)
                    except Exception as error:  # noqa: BLE001
                        if _is_not_found(error):
                            raise ApiError(
                                404, "not_found", "scan no encontrado"
                            ) from error
                        # Idempotent: task may have finished between calls.
                        refreshed = _task_snapshot(gmp, task_id)
                        if refreshed is None:
                            raise ApiError(
                                404, "not_found", "scan no encontrado"
                            ) from error
                        current = refreshed["status"]
                    else:
                        current = "stopped"
                elif current in FINISHED_STATUSES:
                    current = "stopped"
        except ApiError:
            raise
        except Exception as error:  # noqa: BLE001
            raise _gmp_failure(error) from error

        self._send(200, {"scanId": task_id, "status": current})

    def _handle_scan_delete(self, task_id: str) -> None:
        with _scans_lock:
            known = _scans.pop(task_id, None)
        target_id = known["targetId"] if known else None

        try:
            with gmp_connection() as gmp:
                if target_id is None:
                    try:
                        task = _find_task(gmp.get_task(task_id))
                        if task is not None:
                            target = task.find("target")
                            if target is not None:
                                target_id = target.get("id")
                    except Exception:  # noqa: BLE001 - best effort
                        pass
                try:
                    gmp.delete_task(task_id)
                except Exception:  # noqa: BLE001 - best effort
                    pass
                if target_id:
                    try:
                        gmp.delete_target(target_id)
                    except Exception:  # noqa: BLE001 - best effort
                        pass
        except Exception as error:  # noqa: BLE001
            raise _gmp_failure(error) from error

        self._send(200, {"deleted": True, "scanId": task_id})


def main() -> int:
    if not GMP_PASSWORD:
        sys.stderr.write(
            "bridge: GMP_PASSWORD es obligatorio; no se inicia\n"
        )
        return 2

    server = ThreadingHTTPServer((BRIDGE_HOST, BRIDGE_PORT), BridgeHandler)
    server.daemon_threads = True
    sys.stderr.write(
        f"bridge: escuchando en {BRIDGE_HOST}:{BRIDGE_PORT} "
        f"(socket {GMP_SOCKET})\n"
    )
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
