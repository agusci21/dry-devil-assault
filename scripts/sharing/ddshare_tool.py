#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Herramienta de escritorio para paquetes `.ddshare` de Dry Devil.

Lee y escribe el contenedor `DDSE` v1 documentado en
`docs/features/sharing/format.md` y `docs/features/sharing/data-model.md`.
No implementa lógica del engine: solo mueve bytes y fusiona resultados con la
misma política que el dominio (`sharing_conflict_policy.dart`).

Comandos:
  extract  Descomprime un `.ddshare` en un directorio de trabajo.
  pack     Empaqueta un directorio de trabajo en un `.ddshare`.
  results  Fusiona un potfile de hashcat en `manifest.json`/`results.json`.
  info     Muestra el resumen del manifest sin extraer nada.

El cifrado AES-256-GCM requiere el paquete `cryptography`
(`pip install cryptography`). Los paquetes sin cifrar no lo necesitan.
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
import re
import secrets
import shutil
import struct
import sys
import tempfile
import zipfile
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path

MAGIC = b"DDSE"
VERSION = 1

FLAG_ENCRYPTED = 0x01
KDF_NONE = 0
KDF_PBKDF2_SHA256 = 1
DEFAULT_ITERATIONS = 210_000
MAX_ITERATIONS = 2_000_000

HEADER_LENGTH = 47
SALT_LENGTH = 16
NONCE_BASE_LENGTH = 12
TAG_LENGTH = 16
FRAME_LENGTH_BYTES = 4
CHUNK_SIZE = 1 << 20

# Límites del formato (format.md) y una cota defensiva de expansión del ZIP.
MAX_BUNDLE_BYTES = 64 * 1024 * 1024
MAX_DOCUMENT_BYTES = 1024 * 1024
MAX_EXTRACTED_BYTES = 512 * 1024 * 1024

HEADER_STRUCT = struct.Struct(">4sBBBI16s12sQ")
ARTIFACT_PREFIX = "artifacts/"
ARTIFACT_NAME_RE = re.compile(r"^[0-9a-f]{64}(\.[a-z0-9]{1,16})?$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")

CRYPTO_MISSING_MESSAGE = (
    "paquetes cifrados: falta el paquete 'cryptography' "
    "(instalalo con: pip install cryptography)"
)


class DdshareError(Exception):
    """Error de operador; se imprime sin traza y sin secretos."""


def _fail(message: str) -> "DdshareError":
    return DdshareError(message)


# ---------------------------------------------------------------------------
# Envelope DDSE
# ---------------------------------------------------------------------------


@dataclass(frozen=True)
class Envelope:
    flags: int
    kdf: int
    iterations: int
    salt: bytes
    nonce_base: bytes
    cipher_length: int
    header: bytes

    @property
    def encrypted(self) -> bool:
        return bool(self.flags & FLAG_ENCRYPTED)


def _parse_header(header: bytes, file_size: int) -> Envelope:
    if len(header) != HEADER_LENGTH:
        raise _fail("cabecera truncada: el archivo no llega a 47 bytes")
    magic, version, flags, kdf, iterations, salt, nonce_base, cipher_length = (
        HEADER_STRUCT.unpack(header)
    )
    if magic != MAGIC:
        raise _fail("magic distinto de DDSE: el archivo no es un .ddshare")
    if version != VERSION:
        raise _fail(f"version {version} no soportada (solo v1)")
    if flags & 0xFE:
        raise _fail(f"flags reservados distintos de cero (0x{flags:02x})")
    encrypted = bool(flags & FLAG_ENCRYPTED)
    if encrypted:
        if kdf != KDF_PBKDF2_SHA256:
            raise _fail(f"kdf {kdf} no soportado para un envelope cifrado")
        if iterations < 1 or iterations > MAX_ITERATIONS:
            raise _fail(f"iterations fuera de rango: {iterations}")
    elif kdf not in (KDF_NONE, KDF_PBKDF2_SHA256):
        raise _fail(f"kdf {kdf} no soportado")
    expected = HEADER_LENGTH + cipher_length
    if file_size != expected:
        raise _fail(
            f"tamaño inconsistente: cabecera declara {expected} bytes "
            f"y el archivo mide {file_size}"
        )
    return Envelope(
        flags=flags,
        kdf=kdf,
        iterations=iterations,
        salt=salt,
        nonce_base=nonce_base,
        cipher_length=cipher_length,
        header=header,
    )


def _read_bundle(path: Path) -> tuple[Envelope, bytes]:
    try:
        size = path.stat().st_size
    except FileNotFoundError:
        raise _fail(f"no existe el paquete: {path}") from None
    if size > MAX_BUNDLE_BYTES:
        raise _fail("el paquete supera el máximo de 64 MiB")
    if size <= HEADER_LENGTH:
        raise _fail("el paquete está truncado (no hay cuerpo)")
    with path.open("rb") as handle:
        header = handle.read(HEADER_LENGTH)
        body = handle.read()
    envelope = _parse_header(header, size)
    if len(body) != envelope.cipher_length:
        raise _fail("el cuerpo no coincide con cipherLength")
    return envelope, body


def _aesgcm():
    try:
        from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    except ImportError:  # pragma: no cover - depende del entorno del operador
        raise _fail(CRYPTO_MISSING_MESSAGE) from None
    return AESGCM


def _derive_key(passphrase: str, salt: bytes, iterations: int) -> bytes:
    return hashlib.pbkdf2_hmac(
        "sha256", passphrase.encode("utf-8"), salt, iterations, dklen=32
    )


def _nonce_for(nonce_base: bytes, index: int) -> bytes:
    return nonce_base[:4] + index.to_bytes(8, "big")


def _aad_for(header: bytes, index: int) -> bytes:
    return header + index.to_bytes(4, "big")


def _unseal(envelope: Envelope, body: bytes, passphrase: str) -> bytes:
    """Devuelve el ZIP en claro del cuerpo del envelope."""
    if not envelope.encrypted:
        return body
    if not passphrase:
        raise _fail("el paquete está cifrado: falta --passphrase")
    aesgcm = _aesgcm()
    key = _derive_key(passphrase, envelope.salt, envelope.iterations)
    aead = aesgcm(key)
    clear = bytearray()
    position = 0
    index = 0
    total = len(body)
    while position < total:
        if total - position < FRAME_LENGTH_BYTES + TAG_LENGTH + 1:
            raise _fail(f"frame truncado en el índice {index}")
        (payload_length,) = struct.unpack_from(">I", body, position)
        position += FRAME_LENGTH_BYTES
        if payload_length <= TAG_LENGTH or payload_length > CHUNK_SIZE + TAG_LENGTH:
            raise _fail(f"tamaño de frame inválido en el índice {index}")
        if position + payload_length > total:
            raise _fail(f"frame truncado en el índice {index}")
        payload = body[position : position + payload_length]
        position += payload_length
        if position < total and len(payload) - TAG_LENGTH != CHUNK_SIZE:
            raise _fail(f"frame intermedio corto en el índice {index}")
        try:
            clear.extend(
                aead.decrypt(
                    _nonce_for(envelope.nonce_base, index),
                    payload,
                    _aad_for(envelope.header, index),
                )
            )
        except Exception:  # InvalidTag y cualquier fallo del backend
            raise _fail(
                "no se pudo descifrar: contraseña incorrecta o paquete manipulado"
            ) from None
        index += 1
    if index == 0:
        raise _fail("envelope cifrado sin frames")
    return bytes(clear)


def _seal(zip_bytes: bytes, passphrase: str) -> bytes:
    """Envuelve el ZIP en un envelope plano o cifrado."""
    zip_size = len(zip_bytes)
    if not passphrase:
        header = HEADER_STRUCT.pack(
            MAGIC,
            VERSION,
            0,
            KDF_NONE,
            0,
            b"\x00" * SALT_LENGTH,
            b"\x00" * NONCE_BASE_LENGTH,
            zip_size,
        )
        return header + zip_bytes

    frame_count = (zip_size + CHUNK_SIZE - 1) // CHUNK_SIZE
    cipher_length = zip_size + frame_count * (FRAME_LENGTH_BYTES + TAG_LENGTH)
    salt = secrets.token_bytes(SALT_LENGTH)
    nonce_base = secrets.token_bytes(NONCE_BASE_LENGTH)
    header = HEADER_STRUCT.pack(
        MAGIC,
        VERSION,
        FLAG_ENCRYPTED,
        KDF_PBKDF2_SHA256,
        DEFAULT_ITERATIONS,
        salt,
        nonce_base,
        cipher_length,
    )
    aead = _aesgcm()(_derive_key(passphrase, salt, DEFAULT_ITERATIONS))
    output = bytearray(header)
    index = 0
    for offset in range(0, zip_size, CHUNK_SIZE):
        chunk = zip_bytes[offset : offset + CHUNK_SIZE]
        payload = aead.encrypt(
            _nonce_for(nonce_base, index), chunk, _aad_for(header, index)
        )
        output.extend(struct.pack(">I", len(payload)))
        output.extend(payload)
        index += 1
    if index != frame_count:
        raise _fail("frame count inconsistente al cifrar")
    return bytes(output)


def _load_zip(path: Path, passphrase: str) -> tuple[Envelope, bytes]:
    envelope, body = _read_bundle(path)
    return envelope, _unseal(envelope, body, passphrase)


# ---------------------------------------------------------------------------
# ZIP seguro
# ---------------------------------------------------------------------------


def _ensure_dir(path: Path) -> None:
    """Crea el directorio y los que falten con permisos 0700."""
    missing: list[Path] = []
    current = path
    while not current.exists():
        missing.append(current)
        if current.parent == current:
            break
        current = current.parent
    for item in reversed(missing):
        item.mkdir(mode=0o700, exist_ok=True)
        os.chmod(item, 0o700)


def _member_parts(name: str) -> list[str]:
    if not name or "\x00" in name:
        raise _fail("el ZIP contiene un nombre de entrada vacío")
    if "\\" in name:
        raise _fail(f"el ZIP contiene una ruta con '\\': {name!r}")
    if name.startswith("/") or name.startswith("~"):
        raise _fail(f"el ZIP contiene una ruta absoluta: {name!r}")
    if re.match(r"^[A-Za-z]:", name):
        raise _fail(f"el ZIP contiene una ruta con unidad: {name!r}")
    parts = name.split("/")
    if any(part in ("", ".", "..") for part in parts):
        raise _fail(f"el ZIP contiene una ruta no canónica: {name!r}")
    return parts


def _declared_artifact_paths(manifest: dict) -> set[str]:
    """Rutas canónicas declaradas por el manifest (tolerante a entradas rotas).

    Las entradas inválidas se rechazan después en `_verify_manifest_artifacts`;
    acá solo sirven para decidir qué materializar.
    """
    entries = manifest.get("entries") or []
    if not isinstance(entries, list):
        return set()
    paths: set[str] = set()
    for entry in entries:
        if not isinstance(entry, dict):
            continue
        canonical = _canonical_artifact_path(entry)
        if canonical is not None:
            paths.add(canonical)
    return paths


def _extract_zip(zip_bytes: bytes, destination: Path, manifest: dict) -> int:
    """Extrae a un staging solo lo declarado y lo publica en `destination`.

    Igual que el lado Dart, materializa `manifest.json`, `results.json` y los
    artefactos de `manifest.entries`. Las entradas extra del ZIP se validan
    (zip-slip/symlink) pero no se escriben.
    """
    destination = destination.expanduser()
    allowed = _declared_artifact_paths(manifest) | {
        "manifest.json",
        "results.json",
    }
    parent = destination.parent
    parent.mkdir(parents=True, exist_ok=True)
    staging = Path(
        tempfile.mkdtemp(prefix=".ddshare-", dir=str(parent.resolve()))
    )
    staged_files: list[tuple[Path, str]] = []
    try:
        try:
            archive = zipfile.ZipFile(io.BytesIO(zip_bytes))
        except zipfile.BadZipFile:
            raise _fail("el cuerpo no es un ZIP legible") from None
        seen: set[str] = set()
        extracted: set[str] = set()
        expanded = 0
        with archive:
            for info in archive.infolist():
                name = info.filename
                if name.endswith("/"):
                    _member_parts(name[:-1])
                    continue
                parts = _member_parts(name)
                if name in seen:
                    raise _fail(f"entrada duplicada en el ZIP: {name!r}")
                seen.add(name)
                file_type = (info.external_attr >> 16) & 0o170000
                if file_type == 0o120000:
                    raise _fail(f"el ZIP contiene un enlace simbólico: {name!r}")
                if name not in allowed:
                    # Entrada extra: se ignora, como el extractor del engine.
                    continue
                expanded += info.file_size
                if expanded > MAX_EXTRACTED_BYTES:
                    raise _fail("el ZIP expandido supera la cota de 512 MiB")
                target = staging.joinpath(*parts)
                _ensure_dir(target.parent)
                with archive.open(info) as source:
                    descriptor = os.open(
                        target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600
                    )
                    with os.fdopen(descriptor, "wb") as sink:
                        shutil.copyfileobj(source, sink, CHUNK_SIZE)
                os.chmod(target, 0o600)
                extracted.add(name)
                staged_files.append((target, name))

            _verify_manifest_artifacts(manifest, staging, extracted)

        if not staged_files and not manifest.get("entries"):
            raise _fail("el paquete no contiene archivos")

        finals: list[tuple[Path, Path]] = []
        for staged, name in staged_files:
            final = destination.joinpath(*name.split("/"))
            if final.exists():
                raise _fail(f"ya existe un archivo en el destino: {name}")
            finals.append((staged, final))

        destination.mkdir(mode=0o700, exist_ok=True)
        os.chmod(destination, 0o700)
        for staged, final in finals:
            _ensure_dir(final.parent)
            os.replace(staged, final)
        return len(finals)
    finally:
        shutil.rmtree(staging, ignore_errors=True)


def _canonical_artifact_path(entry: dict) -> str | None:
    sha256 = str(entry.get("sha256", "")).strip().lower()
    if not SHA256_RE.match(sha256):
        return None
    ext = _safe_ext(str(entry.get("ext", "")))
    expected = ARTIFACT_PREFIX + sha256 + (f".{ext}" if ext else "")
    declared = str(entry.get("path", "")).strip()
    return expected if declared == expected else None


def _verify_manifest_artifacts(
    manifest: dict, staging: Path, names: set[str]
) -> None:
    entries = manifest.get("entries") or []
    if not isinstance(entries, list):
        raise _fail("manifest.entries no es una lista")
    ids: set[str] = set()
    for entry in entries:
        if not isinstance(entry, dict):
            raise _fail("manifest.entries contiene una entrada inválida")
        entry_id = str(entry.get("id", "")).strip()
        if not entry_id or entry_id in ids:
            raise _fail("manifest.entries tiene ids vacíos o duplicados")
        ids.add(entry_id)
        canonical = _canonical_artifact_path(entry)
        if canonical is None:
            raise _fail(
                "manifest.entries declara una ruta no canónica "
                "(se espera artifacts/<sha256>.<ext>)"
            )
        if canonical not in names:
            raise _fail(f"falta el artefacto declarado: {canonical}")
        path = staging.joinpath(*canonical.split("/"))
        digest, size = _digest(path)
        declared_sha = str(entry.get("sha256", "")).strip().lower()
        if digest != declared_sha:
            raise _fail(f"sha256 distinto del manifest: {canonical}")
        try:
            declared_size = int(entry.get("size", -1))
        except (TypeError, ValueError):
            raise _fail(f"tamaño inválido en el manifest: {canonical}") from None
        if size != declared_size:
            raise _fail(f"tamaño distinto del manifest: {canonical}")


def _digest(path: Path) -> tuple[str, int]:
    sha = hashlib.sha256()
    size = 0
    with path.open("rb") as handle:
        while True:
            chunk = handle.read(CHUNK_SIZE)
            if not chunk:
                break
            sha.update(chunk)
            size += len(chunk)
    return sha.hexdigest(), size


def _safe_ext(raw: str) -> str:
    cleaned = re.sub(r"[^a-z0-9]", "", raw.strip().lower())
    return cleaned[:16]


# ---------------------------------------------------------------------------
# JSON y permisos
# ---------------------------------------------------------------------------


def _load_json(path: Path, label: str) -> dict:
    try:
        data = path.read_bytes()
    except FileNotFoundError:
        raise _fail(f"falta {label}: {path}") from None
    if len(data) > MAX_DOCUMENT_BYTES:
        raise _fail(f"{label} supera 1 MiB")
    try:
        parsed = json.loads(data.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        raise _fail(f"{label} no es JSON válido") from None
    if not isinstance(parsed, dict):
        raise _fail(f"{label} no es un objeto JSON")
    version = parsed.get("schemaVersion", 1)
    if version != 1:
        raise _fail(f"{label} usa schemaVersion {version}; solo se soporta 1")
    return parsed


def _write_private(path: Path, payload: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_name(f".{path.name}.part-{secrets.token_hex(4)}")
    descriptor = os.open(temp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(descriptor, "wb") as sink:
            sink.write(payload)
            sink.flush()
            os.fsync(sink.fileno())
        os.chmod(temp, 0o600)
        os.replace(temp, path)
    except BaseException:
        try:
            temp.unlink()
        except OSError:
            pass
        raise


def _write_json(path: Path, data: dict) -> None:
    payload = json.dumps(
        data, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    if len(payload) > MAX_DOCUMENT_BYTES:
        raise _fail(f"{path.name} supera 1 MiB")
    _write_private(path, payload)


def _iso_utc(moment: datetime) -> str:
    moment = moment.astimezone(timezone.utc)
    return moment.strftime("%Y-%m-%dT%H:%M:%S.") + (
        f"{moment.microsecond // 1000:03d}Z"
    )


def _now_iso() -> str:
    return _iso_utc(datetime.now(timezone.utc))


def _parse_date(raw: object) -> datetime:
    if isinstance(raw, (int, float)):
        return datetime.fromtimestamp(float(raw) / 1000.0, tz=timezone.utc)
    if isinstance(raw, str) and raw.strip():
        text = raw.strip()
        if text.endswith("Z"):
            text = text[:-1] + "+00:00"
        try:
            parsed = datetime.fromisoformat(text)
        except ValueError:
            return datetime.fromtimestamp(0, tz=timezone.utc)
        if parsed.tzinfo is None:
            return parsed.replace(tzinfo=timezone.utc)
        return parsed.astimezone(timezone.utc)
    return datetime.fromtimestamp(0, tz=timezone.utc)


def _hash_key(raw_line: str) -> str:
    normalized = raw_line.strip().lower()
    return hashlib.sha256(normalized.encode("utf-8")).hexdigest()


# ---------------------------------------------------------------------------
# Comandos
# ---------------------------------------------------------------------------


def _print_manifest_summary(manifest: dict, *, origin: bool) -> None:
    bundle_id = str(manifest.get("bundleId", "")).strip() or "(sin bundleId)"
    print(f"bundleId: {bundle_id}")
    if origin:
        raw = manifest.get("origin")
        if isinstance(raw, dict):
            device = str(raw.get("deviceId", "")).strip() or "(sin deviceId)"
            label = str(raw.get("deviceLabel", "")).strip()
            hostname = str(raw.get("hostname", "")).strip()
            suffix = []
            if label:
                suffix.append(label)
            if hostname:
                suffix.append(hostname)
            detail = f" ({', '.join(suffix)})" if suffix else ""
            print(f"origen: {device}{detail}")
    created = manifest.get("createdAt")
    if created:
        print(f"createdAt: {created}")
    captures = manifest.get("captures") or []
    jobs = manifest.get("jobs") or []
    entries = manifest.get("entries") or []
    results = manifest.get("results") or []
    print(f"capturas: {len(captures) if isinstance(captures, list) else 0}")
    print(f"jobs: {len(jobs) if isinstance(jobs, list) else 0}")
    print(f"resultados: {len(results) if isinstance(results, list) else 0}")
    print(f"entradas: {len(entries) if isinstance(entries, list) else 0}")


def command_extract(args: argparse.Namespace) -> int:
    source = Path(args.bundle).expanduser()
    envelope, zip_bytes = _load_zip(source, (args.passphrase or "").strip())
    manifest = _manifest_from_zip(zip_bytes)
    extracted = _extract_zip(zip_bytes, Path(args.output), manifest)
    print(f"paquete: {source}")
    print(f"cifrado: {'sí' if envelope.encrypted else 'no'}")
    _print_manifest_summary(manifest, origin=True)
    print(f"archivos extraídos: {extracted}")
    print(f"destino: {Path(args.output).expanduser()}")
    return 0


def _manifest_from_zip(zip_bytes: bytes) -> dict:
    try:
        archive = zipfile.ZipFile(io.BytesIO(zip_bytes))
    except zipfile.BadZipFile:
        raise _fail("el cuerpo no es un ZIP legible") from None
    with archive:
        try:
            info = archive.getinfo("manifest.json")
        except KeyError:
            raise _fail("el ZIP no contiene manifest.json") from None
        if info.file_size > MAX_DOCUMENT_BYTES:
            raise _fail("manifest.json supera 1 MiB")
        try:
            parsed = json.loads(archive.read(info).decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            raise _fail("manifest.json no es JSON válido") from None
    if not isinstance(parsed, dict):
        raise _fail("manifest.json no es un objeto JSON")
    version = parsed.get("schemaVersion", 1)
    if version != 1:
        raise _fail(f"manifest.json usa schemaVersion {version}; solo se soporta 1")
    return parsed


def command_info(args: argparse.Namespace) -> int:
    source = Path(args.bundle).expanduser()
    envelope, zip_bytes = _load_zip(source, (args.passphrase or "").strip())
    manifest = _manifest_from_zip(zip_bytes)
    print(f"paquete: {source}")
    print(f"cifrado: {'sí' if envelope.encrypted else 'no'}")
    print(f"tamaño: {source.stat().st_size} bytes")
    _print_manifest_summary(manifest, origin=True)
    authorization = manifest.get("authorization")
    if isinstance(authorization, dict):
        scope = str(authorization.get("scopeNote", "")).strip()
        if scope:
            print(f"alcance: {scope}")
    return 0


def _zip_workdir(work: Path) -> bytes:
    manifest_path = work / "manifest.json"
    results_path = work / "results.json"
    manifest = _load_json(manifest_path, "manifest.json")
    results = _load_json(results_path, "results.json")
    if "bundleId" not in manifest:
        raise _fail("manifest.json no tiene bundleId")

    manifest_results = manifest.get("results")
    json_results = results.get("results")
    if not isinstance(manifest_results, list) and manifest_results is not None:
        raise _fail("manifest.results no es una lista")
    if not isinstance(json_results, list) and json_results is not None:
        raise _fail("results.json no tiene una lista results")
    if manifest_results and json_results:
        left = json.dumps(manifest_results, sort_keys=True, ensure_ascii=False)
        right = json.dumps(json_results, sort_keys=True, ensure_ascii=False)
        if left != right:
            print(
                "aviso: results.json no coincide con manifest.results; "
                "se empaqueta el manifest (fuente autoritativa) y se "
                "reescribe results.json",
                file=sys.stderr,
            )
    final_results = manifest_results or json_results or []
    manifest["results"] = final_results

    buffer = io.BytesIO()
    with zipfile.ZipFile(
        buffer, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=1
    ) as archive:
        _write_zip_member(
            archive,
            "manifest.json",
            json.dumps(
                manifest, ensure_ascii=False, separators=(",", ":")
            ).encode("utf-8"),
        )
        _write_zip_member(
            archive,
            "results.json",
            json.dumps(
                {
                    "schemaVersion": 1,
                    "results": manifest.get("results") or [],
                },
                ensure_ascii=False,
                separators=(",", ":"),
            ).encode("utf-8"),
        )
        artifacts_dir = work / "artifacts"
        if artifacts_dir.is_dir():
            for item in sorted(artifacts_dir.iterdir()):
                if not item.is_file():
                    continue
                if not ARTIFACT_NAME_RE.match(item.name):
                    raise _fail(
                        "nombre de artefacto no canónico en artifacts/: "
                        f"{item.name} (se espera <sha256>.<ext>)"
                    )
                _write_zip_member(
                    archive,
                    f"{ARTIFACT_PREFIX}{item.name}",
                    item.read_bytes(),
                )
    payload = buffer.getvalue()
    if len(payload) == 0:
        raise _fail("el ZIP quedó vacío")
    return payload


def _write_zip_member(archive: zipfile.ZipFile, name: str, payload: bytes) -> None:
    info = zipfile.ZipInfo(name, date_time=datetime.now().timetuple()[:6])
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = 0o600 << 16
    archive.writestr(info, payload, compress_type=zipfile.ZIP_DEFLATED, compresslevel=1)


def command_pack(args: argparse.Namespace) -> int:
    work = Path(args.workdir).expanduser()
    if not work.is_dir():
        raise _fail(f"no existe el directorio: {work}")
    destination = Path(args.output).expanduser()
    passphrase = (args.passphrase or "").strip()

    zip_bytes = _zip_workdir(work)
    frame_count = (
        (len(zip_bytes) + CHUNK_SIZE - 1) // CHUNK_SIZE if passphrase else 0
    )
    predicted = (
        HEADER_LENGTH
        + len(zip_bytes)
        + frame_count * (FRAME_LENGTH_BYTES + TAG_LENGTH)
    )
    if predicted > MAX_BUNDLE_BYTES:
        raise _fail("el paquete superaría el máximo de 64 MiB")

    envelope_bytes = _seal(zip_bytes, passphrase)
    if len(envelope_bytes) > MAX_BUNDLE_BYTES:
        raise _fail("el paquete supera el máximo de 64 MiB")
    _write_private(destination, envelope_bytes)

    manifest = _load_json(work / "manifest.json", "manifest.json")
    print(f"paquete: {destination}")
    print(f"cifrado: {'sí' if passphrase else 'no'}")
    print(f"tamaño: {len(envelope_bytes)} bytes")
    _print_manifest_summary(manifest, origin=True)
    print(f"artefactos: {len(manifest.get('entries') or [])}")
    return 0


def _read_potfile(path: Path) -> list[tuple[str, str]]:
    try:
        raw = path.read_text(encoding="utf-8", errors="replace")
    except FileNotFoundError:
        raise _fail(f"no existe el potfile: {path}") from None
    entries: list[tuple[str, str]] = []
    for line in raw.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if ":" not in line:
            continue
        raw_hash, password = line.split(":", 1)
        raw_hash = raw_hash.strip()
        if not raw_hash:
            continue
        entries.append((raw_hash, password))
    return entries


def _normalized_lines(path: Path) -> set[str] | None:
    try:
        size = path.stat().st_size
    except OSError:
        return None
    if size > MAX_EXTRACTED_BYTES:
        return None
    lines: set[str] = set()
    try:
        with path.open("r", encoding="utf-8", errors="replace") as handle:
            for line in handle:
                stripped = line.strip().lstrip("\ufeff")
                if stripped:
                    lines.add(stripped.lower())
    except OSError:
        return None
    return lines


def _source_job_for(
    manifest: dict, base: Path, normalized_hash: str, cache: dict[Path, set[str] | None]
) -> str | None:
    jobs = manifest.get("jobs")
    entries = manifest.get("entries")
    if not isinstance(jobs, list) or not isinstance(entries, list):
        return None
    by_id = {
        str(entry.get("id", "")): entry
        for entry in entries
        if isinstance(entry, dict)
    }
    for job in jobs:
        if not isinstance(job, dict):
            continue
        entry = by_id.get(str(job.get("hashEntryId", "")))
        if entry is None:
            continue
        relative = str(entry.get("path", "")).strip()
        if not relative:
            continue
        candidate = (base / relative).resolve()
        try:
            candidate.relative_to(base.resolve())
        except ValueError:
            continue
        if candidate not in cache:
            cache[candidate] = _normalized_lines(candidate)
        lines = cache[candidate]
        if lines and normalized_hash in lines:
            job_id = str(job.get("sourceJobId", "")).strip()
            return job_id or None
    return None


def _result_map(item: dict) -> dict:
    """Normaliza un resultado a los campos del contrato v1."""
    result = {
        "hashKey": str(item.get("hashKey", "")).strip(),
        "rawHash": str(item.get("rawHash", "")),
        "password": str(item.get("password", "")),
        "crackedAt": str(item.get("crackedAt", "")),
        "sourceDeviceId": str(item.get("sourceDeviceId", "")),
    }
    job = item.get("sourceJobId")
    if isinstance(job, str) and job.strip():
        result["sourceJobId"] = job.strip()
    return result


def command_results(args: argparse.Namespace) -> int:
    work = Path(args.workdir).expanduser()
    manifest_path = work / "manifest.json"
    results_path = work / "results.json"
    manifest = _load_json(manifest_path, "manifest.json")
    parsed_results = _load_json(results_path, "results.json")

    manifest_results = manifest.get("results")
    json_results = parsed_results.get("results")
    existing: list[dict] = []
    if isinstance(manifest_results, list) and manifest_results:
        existing = [item for item in manifest_results if isinstance(item, dict)]
        if isinstance(json_results, list) and json_results:
            left = json.dumps(existing, sort_keys=True, ensure_ascii=False)
            right = json.dumps(json_results, sort_keys=True, ensure_ascii=False)
            if left != right:
                print(
                    "aviso: results.json no coincide con manifest.results; "
                    "se usa el manifest (fuente autoritativa)",
                    file=sys.stderr,
                )
    elif isinstance(json_results, list):
        existing = [item for item in json_results if isinstance(item, dict)]

    by_key: dict[str, dict] = {}
    for item in existing:
        normalized_item = _result_map(item)
        key = normalized_item["hashKey"]
        if key:
            by_key[key] = normalized_item

    potfile = _read_potfile(Path(args.potfile).expanduser())
    if not potfile:
        raise _fail("el potfile no tiene entradas utilizables")

    cracked_at = _now_iso()
    source_device = args.source_device.strip() or "desktop"
    cache: dict[Path, set[str] | None] = {}
    added = updated = conflicts = skipped = 0

    for raw_hash, password in potfile:
        key = _hash_key(raw_hash)
        normalized = raw_hash.strip().lower()
        incoming = {
            "hashKey": key,
            "rawHash": raw_hash.strip(),
            "password": password,
            "crackedAt": cracked_at,
            "sourceDeviceId": source_device,
        }
        job_id = _source_job_for(manifest, work, normalized, cache)
        if job_id:
            incoming["sourceJobId"] = job_id

        current = by_key.get(key)
        if current is None:
            by_key[key] = incoming
            added += 1
            continue

        existing_has_password = str(current.get("password", "")).strip() != ""
        incoming_has_password = password.strip() != ""
        if not incoming_has_password and existing_has_password:
            skipped += 1
            continue

        incoming_at = _parse_date(incoming["crackedAt"])
        current_at = _parse_date(current.get("crackedAt"))
        if incoming_at > current_at:
            by_key[key] = incoming
            updated += 1
        elif incoming_at < current_at:
            skipped += 1
        else:
            conflicts += 1

    ordered = list(by_key.values())
    manifest["results"] = ordered
    _write_json(manifest_path, manifest)
    _write_json(results_path, {"schemaVersion": 1, "results": ordered})

    print(f"entradas del potfile: {len(potfile)}")
    print(f"added: {added}")
    print(f"updated: {updated}")
    print(f"conflicts: {conflicts}")
    print(f"skipped: {skipped}")
    print(f"resultados totales: {len(ordered)}")
    return 0


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="ddshare_tool.py",
        description=(
            "Herramienta de escritorio para paquetes .ddshare de Dry Devil "
            "(extraer, empaquetar, fusionar resultados de hashcat)."
        ),
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    extract = subparsers.add_parser(
        "extract", help="Extrae un .ddshare en un directorio de trabajo"
    )
    extract.add_argument("bundle", help="ruta del archivo .ddshare")
    extract.add_argument(
        "-o", "--output", required=True, help="directorio de destino"
    )
    extract.add_argument("--passphrase", help="contraseña del paquete cifrado")
    extract.set_defaults(handler=command_extract)

    pack = subparsers.add_parser(
        "pack", help="Empaqueta un directorio de trabajo en un .ddshare"
    )
    pack.add_argument("workdir", help="directorio con manifest/results/artifacts")
    pack.add_argument("-o", "--output", required=True, help="ruta del .ddshare")
    pack.add_argument(
        "--passphrase", help="contraseña para cifrar el paquete (opcional)"
    )
    pack.set_defaults(handler=command_pack)

    results = subparsers.add_parser(
        "results", help="Fusiona un potfile de hashcat en manifest/results"
    )
    results.add_argument("workdir", help="directorio extraído del paquete")
    results.add_argument(
        "--potfile", required=True, help="salida de hashcat --show"
    )
    results.add_argument(
        "--source-device",
        default="desktop",
        help="deviceId que se anota en cada hallazgo (por defecto: desktop)",
    )
    results.set_defaults(handler=command_results)

    info = subparsers.add_parser(
        "info", help="Muestra el resumen del manifest de un .ddshare"
    )
    info.add_argument("bundle", help="ruta del archivo .ddshare")
    info.add_argument("--passphrase", help="contraseña del paquete cifrado")
    info.set_defaults(handler=command_info)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return int(args.handler(args))
    except DdshareError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    except OSError as error:
        print(f"error: {error.strerror or error}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("error: cancelado", file=sys.stderr)
        return 130


if __name__ == "__main__":
    sys.exit(main())
