import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart' as arc;

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/input_output/artifact_models.dart';
import 'package:dry_devil/modules/sharing/services/peer/i_peer_client_service.dart';
import 'package:dry_devil/modules/sharing/services/peer/input_output/peer_models.dart';

const String _unreachable = 'sharing_peer_unreachable';
const String _unauthorized = 'sharing_peer_unauthorized';
const String _busy = 'sharing_peer_busy';
const String _tooLarge = 'sharing_bundle_too_large';
const String _corrupt = 'sharing_bundle_corrupt';
const String _badResponse = 'sharing_peer_bad_response';
const String _tokenRequired = 'sharing_peer_token_required';
const String _invalidEndpoint = 'sharing_peer_invalid_endpoint';
const String _invalidArgument = 'sharing_peer_invalid_argument';
const String _permissionsFailed = 'sharing_permissions_failed';
const String _bundleExists = 'sharing_bundle_exists';
const String _bluetoothUnavailable = 'sharing_bluetooth_client_unavailable';

const Duration _connectTimeout = Duration(seconds: 5);
const Duration _inactivityTimeout = Duration(seconds: 30);

/// Tope de un body JSON (inventario/health/descriptor), no del paquete.
const int _maxJsonBytes = 4 * 1024 * 1024;

final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

/// `IPeerClientService` sobre [HttpClient].
///
/// Crea un [HttpClient] por operación para que la aceptación del certificado
/// autofirmado quede acotada al peer y al puerto de esa llamada. El pinning por
/// huella (en lugar de aceptar cualquier certificado de ese host) es deuda
/// documentada.
final class PeerClientService implements IPeerClientService {
  PeerClientService({HttpClient Function()? clientFactory})
    : _clientFactory = clientFactory ?? HttpClient.new;

  final HttpClient Function() _clientFactory;

  @override
  Future<Result<PeerInfo>> ping(SharingPeer peer) {
    return _withClient(peer, (client, endpoint) async {
      final request = await client
          .getUrl(endpoint.uri(const ['v1', 'health']))
          .timeout(_connectTimeout);
      endpoint.authorize(request);
      final response = await request.close().timeout(_inactivityTimeout);
      if (response.statusCode != HttpStatus.ok) {
        await _drain(response);
        return Failure<PeerInfo>(_statusError(response.statusCode));
      }

      final body = await _readBody(response);
      if (body is Failure<List<int>>) {
        return Failure<PeerInfo>(body.error);
      }
      final map = _decodeMap((body as Success<List<int>>).value);
      if (map == null) return const Failure(CouldNotExecute(_badResponse));

      return Success(
        PeerInfo(
          deviceLabel:
              sharingString(map['deviceLabel']) ??
              sharingString(map['device']) ??
              '',
          hostname: sharingString(map['hostname']) ?? '',
          version: sharingString(map['version']) ?? '1',
          protocolVersion: sharingInt(map['protocolVersion']) ?? 1,
          modules: _stringList(map['modules']),
        ),
      );
    });
  }

  @override
  Future<Result<List<RemoteArtifact>>> listArtifacts(SharingPeer peer) {
    return _withClient(peer, (client, endpoint) async {
      final request = await client
          .getUrl(endpoint.uri(const ['v1', 'artifacts']))
          .timeout(_connectTimeout);
      endpoint.authorize(request);
      final response = await request.close().timeout(_inactivityTimeout);
      if (response.statusCode != HttpStatus.ok) {
        await _drain(response);
        return Failure<List<RemoteArtifact>>(_statusError(response.statusCode));
      }

      final body = await _readBody(response);
      if (body is Failure<List<int>>) {
        return Failure<List<RemoteArtifact>>(body.error);
      }
      final map = _decodeMap((body as Success<List<int>>).value);
      if (map == null) return const Failure(CouldNotExecute(_badResponse));

      final items = <RemoteArtifact>[];
      for (final raw in sharingList(map['artifacts'])) {
        final item = sharingMap(raw);
        if (item == null) continue;
        final id = sharingString(item['id']);
        final name = sharingString(item['name']);
        final size = sharingInt(item['size']);
        final sha256 = sharingString(item['sha256'])?.toLowerCase();
        if (id == null ||
            name == null ||
            size == null ||
            size < 0 ||
            sha256 == null ||
            !_sha256Pattern.hasMatch(sha256)) {
          continue;
        }
        items.add(
          RemoteArtifact(
            id: id,
            name: name,
            size: size,
            sha256: sha256,
            createdAt: sharingDateOrEpoch(item['createdAt']),
          ),
        );
      }
      return Success(items);
    });
  }

  @override
  Future<Result<ArtifactDescriptor>> download(
    SharingPeer peer,
    String artifactId, {
    required String destPath,
  }) {
    final id = artifactId.trim();
    final destination = destPath.trim();
    if (id.isEmpty || destination.isEmpty) {
      return Future.value(
        const Failure<ArtifactDescriptor>(InvalidOperation(_invalidArgument)),
      );
    }

    return _withClient(peer, (client, endpoint) async {
      // El descriptor no expone la ruta final y el llamador importa
      // `destPath`: renombrar a una ruta única lo haría leer el paquete
      // anterior. Se rechaza explícitamente en lugar de pisarlo.
      final existing = File(destination);
      if (await existing.exists()) {
        return const Failure(InvalidOperation(_bundleExists));
      }

      final head = await _head(client, endpoint, id);
      if (head is Failure<_RemoteHead>) {
        return Failure<ArtifactDescriptor>(head.error);
      }
      final meta = (head as Success<_RemoteHead>).value;
      if (meta.size <= 0) {
        return const Failure(CouldNotExecute(_corrupt));
      }
      if (meta.size > artifactMaxBytes) {
        return const Failure(InvalidOperation(_tooLarge));
      }

      final request = await client
          .getUrl(endpoint.uri(['v1', 'artifacts', id]))
          .timeout(_connectTimeout);
      endpoint.authorize(request);
      final response = await request.close().timeout(_inactivityTimeout);
      if (response.statusCode != HttpStatus.ok) {
        await _drain(response);
        return Failure<ArtifactDescriptor>(_statusError(response.statusCode));
      }

      final partPath = '$destination.part';
      final part = File(partPath);
      await part.parent.create(recursive: true);

      final hash = arc.Sha256();
      var written = 0;
      var tooLarge = false;
      IOSink? sink;
      try {
        sink = part.openWrite(mode: FileMode.writeOnly);
        await for (final chunk in response.timeout(_inactivityTimeout)) {
          written += chunk.length;
          if (written > meta.size || written > artifactMaxBytes) {
            tooLarge = true;
            break;
          }
          final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
          hash.update(bytes, 0, bytes.length);
          sink.add(bytes);
        }
        await sink.flush();
        await sink.close();
        sink = null;
      } catch (_) {
        await sink?.close();
        sink = null;
        await _deleteQuietly(partPath);
        return const Failure(CouldNotExecute(_corrupt));
      }

      if (tooLarge) {
        await _deleteQuietly(partPath);
        return const Failure(InvalidOperation(_tooLarge));
      }

      final actualSha = _hex(hash.digest());
      if (written != meta.size || actualSha != meta.sha256) {
        await _deleteQuietly(partPath);
        return const Failure(CouldNotExecute(_corrupt));
      }

      if (!await _chmod0600(partPath)) {
        await _deleteQuietly(partPath);
        return const Failure(CouldNotExecute(_permissionsFailed));
      }
      final target = File(destination);
      if (await target.exists()) {
        await _deleteQuietly(partPath);
        return const Failure(InvalidOperation(_bundleExists));
      }
      await part.rename(destination);

      return Success(
        ArtifactDescriptor(
          id: id,
          name: meta.name,
          size: meta.size,
          sha256: meta.sha256,
          createdAt: meta.createdAt,
          direction: SharingBundleDirection.import,
        ),
      );
    });
  }

  @override
  Future<Result<ArtifactDescriptor>> upload(
    SharingPeer peer,
    String filePath, {
    String? name,
  }) {
    final file = File(filePath);
    return _withClient(peer, (client, endpoint) async {
      if (!await file.exists()) {
        return const Failure(NotFound('artifact_not_found'));
      }
      final size = await file.length();
      if (size > artifactMaxBytes) {
        return const Failure(InvalidOperation(_tooLarge));
      }

      final sha256 = await _digestFile(file);
      final uploadName = _uploadName(name, filePath);
      final request = await client
          .postUrl(
            endpoint.uri(
              const ['v1', 'artifacts'],
              query: {'name': uploadName},
            ),
          )
          .timeout(_connectTimeout);
      endpoint.authorize(request);
      request.headers.set('X-Dd-Sha256', sha256);
      request.headers.contentType = ContentType.binary;
      request.contentLength = size;
      await request
          .addStream(file.openRead().timeout(_inactivityTimeout))
          .timeout(_inactivityTimeout);

      final response = await request.close().timeout(_inactivityTimeout);
      if (response.statusCode != HttpStatus.ok &&
          response.statusCode != HttpStatus.created) {
        await _drain(response);
        return Failure<ArtifactDescriptor>(_statusError(response.statusCode));
      }

      final body = await _readBody(response);
      if (body is Failure<List<int>>) {
        return Failure<ArtifactDescriptor>(body.error);
      }
      final map = _decodeMap((body as Success<List<int>>).value);
      if (map == null) return const Failure(CouldNotExecute(_badResponse));
      final descriptor = _descriptorFromMap(sharingMap(map['artifact']) ?? map);
      if (descriptor == null) {
        return const Failure(CouldNotExecute(_badResponse));
      }
      return Success(descriptor);
    });
  }

  Future<Result<_RemoteHead>> _head(
    HttpClient client,
    _PeerEndpoint endpoint,
    String id,
  ) async {
    final request = await client
        .openUrl('HEAD', endpoint.uri(['v1', 'artifacts', id]))
        .timeout(_connectTimeout);
    endpoint.authorize(request);
    final response = await request.close().timeout(_inactivityTimeout);
    if (response.statusCode != HttpStatus.ok) {
      await _drain(response);
      return Failure<_RemoteHead>(_statusError(response.statusCode));
    }

    final size = response.contentLength;
    final sha256 = response.headers.value('X-Dd-Sha256')?.trim().toLowerCase();
    final name = _nameFromDisposition(
      response.headers.value('content-disposition'),
    );
    final createdAt =
        _parseDate(response.headers.value('X-Dd-CreatedAt')) ??
        DateTime.now().toUtc();
    await _drain(response);

    if (size < 0 || sha256 == null || !_sha256Pattern.hasMatch(sha256)) {
      return const Failure(CouldNotExecute(_badResponse));
    }
    return Success(
      _RemoteHead(
        size: size,
        sha256: sha256,
        name: name ?? id,
        createdAt: createdAt,
      ),
    );
  }

  Future<Result<T>> _withClient<T>(
    SharingPeer peer,
    Future<Result<T>> Function(HttpClient client, _PeerEndpoint endpoint) run,
  ) async {
    if (peer.transport == SharingTransport.bluetooth) {
      // El protocolo `artifact.*` viaja por el puente SPP/NDJSON, pero este
      // cliente de pares implementa HTTP. Evitamos intentar HTTP contra una
      // dirección Bluetooth y devolvemos un error explícito (deuda P21).
      return Failure<T>(const InvalidOperation(_bluetoothUnavailable));
    }
    final token = peer.token?.trim();
    if (token == null || token.isEmpty) {
      return Failure<T>(const InvalidOperation(_tokenRequired));
    }
    final address = peer.address?.trim();
    final port = peer.port;
    if (address == null || address.isEmpty || port == null) {
      return Failure<T>(const InvalidOperation(_invalidEndpoint));
    }
    if (port < 1 || port > 65535) {
      return Failure<T>(const InvalidOperation(_invalidEndpoint));
    }

    final endpoint = _PeerEndpoint(
      address: address,
      port: port,
      tls: peer.tls,
      token: token,
    );
    final client = _clientFactory();
    client.connectionTimeout = _connectTimeout;
    if (peer.tls) {
      // Acepta el certificado autofirmado solo en este cliente dedicado y solo
      // para el host/puerto del peer. Pinning por huella: deuda documentada.
      client.badCertificateCallback = (cert, host, requestPort) =>
          host == endpoint.address && requestPort == endpoint.port;
    }

    try {
      return await run(client, endpoint);
    } on TimeoutException {
      return Failure<T>(const CouldNotExecute(_unreachable));
    } on HandshakeException {
      return Failure<T>(const CouldNotExecute(_unreachable));
    } on SocketException {
      return Failure<T>(const CouldNotExecute(_unreachable));
    } on HttpException {
      return Failure<T>(const CouldNotExecute(_unreachable));
    } on FormatException {
      return Failure<T>(const CouldNotExecute(_badResponse));
    } catch (_) {
      return Failure<T>(const CouldNotExecute(_unreachable));
    } finally {
      client.close(force: true);
    }
  }

  Future<Result<List<int>>> _readBody(Stream<List<int>> stream) async {
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk in stream.timeout(_inactivityTimeout)) {
        if (builder.length + chunk.length > _maxJsonBytes) {
          return const Failure<List<int>>(CouldNotExecute(_badResponse));
        }
        builder.add(chunk);
      }
    } on TimeoutException {
      return const Failure<List<int>>(CouldNotExecute(_unreachable));
    } on IOException {
      return const Failure<List<int>>(CouldNotExecute(_unreachable));
    }
    return Success(builder.takeBytes());
  }

  Future<void> _drain(Stream<List<int>> stream) async {
    try {
      await stream.timeout(_inactivityTimeout).drain<void>();
    } catch (_) {
      // El error HTTP ya se decidió; drenar es best-effort.
    }
  }

  AppError _statusError(int status) {
    return switch (status) {
      400 => const InvalidOperation(_invalidArgument),
      401 || 403 => const CouldNotExecute(_unauthorized),
      404 => const NotFound('artifact_not_found'),
      409 => const InvalidOperation(_busy),
      413 => const InvalidOperation(_tooLarge),
      _ => const CouldNotExecute(_unreachable),
    };
  }

  Future<String> _digestFile(File file) async {
    final hash = arc.Sha256();
    await for (final chunk in file.openRead().timeout(_inactivityTimeout)) {
      final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
      hash.update(bytes, 0, bytes.length);
    }
    return _hex(hash.digest());
  }

  static Map<String, dynamic>? _decodeMap(List<int> bytes) {
    try {
      return sharingMap(jsonDecode(utf8.decode(bytes)));
    } catch (_) {
      return null;
    }
  }

  static ArtifactDescriptor? _descriptorFromMap(Map<String, dynamic> map) {
    final id = sharingString(map['id']);
    final name = sharingString(map['name']);
    final size = sharingInt(map['size']);
    final sha256 = sharingString(map['sha256'])?.toLowerCase();
    if (id == null ||
        name == null ||
        size == null ||
        size < 0 ||
        sha256 == null ||
        !_sha256Pattern.hasMatch(sha256)) {
      return null;
    }
    return ArtifactDescriptor(
      id: id,
      name: name,
      size: size,
      sha256: sha256,
      createdAt: sharingDateOrEpoch(map['createdAt']),
      direction: _direction(map['direction']),
    );
  }

  static SharingBundleDirection _direction(Object? raw) {
    final name = sharingName(raw);
    for (final value in SharingBundleDirection.values) {
      if (sharingName(value.name) == name) return value;
    }
    return SharingBundleDirection.import;
  }

  static List<String>? _stringList(Object? raw) {
    if (raw is! List) return null;
    return [
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
  }

  static String _uploadName(String? name, String filePath) {
    final raw = name?.trim();
    final base = (raw == null || raw.isEmpty ? filePath : raw)
        .split(RegExp(r'[/\\]'))
        .last
        .trim();
    return base.isEmpty ? 'bundle.ddshare' : base;
  }

  static String? _nameFromDisposition(String? header) {
    if (header == null) return null;
    final match = RegExp(
      r'filename="?([^";]+)"?',
      caseSensitive: false,
    ).firstMatch(header);
    final value = match?.group(1)?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  static DateTime? _parseDate(String? raw) {
    final value = raw?.trim();
    return value == null || value.isEmpty ? null : DateTime.tryParse(value);
  }

  static String _hex(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  /// Aplica `0600` y confirma el modo efectivo.
  ///
  /// Devuelve `false` sin lanzar: el flujo de descarga traduce el fallo a un
  /// `AppError` antes de publicar el archivo.
  static Future<bool> _chmod0600(String path) async {
    try {
      final result = await Process.run('chmod', <String>['600', path]);
      if (result.exitCode != 0) return false;
      final stat = await File(path).stat();
      return stat.mode & 0x1FF == 0x180;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _deleteQuietly(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Limpieza best-effort; el resultado del servicio ya está decidido.
    }
  }
}

final class _PeerEndpoint {
  const _PeerEndpoint({
    required this.address,
    required this.port,
    required this.tls,
    required this.token,
  });

  final String address;
  final int port;
  final bool tls;
  final String token;

  Uri uri(List<String> segments, {Map<String, String>? query}) {
    return Uri(
      scheme: tls ? 'https' : 'http',
      host: address,
      port: port,
      pathSegments: segments,
      queryParameters: query,
    );
  }

  void authorize(HttpClientRequest request) {
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
  }
}

final class _RemoteHead {
  const _RemoteHead({
    required this.size,
    required this.sha256,
    required this.name,
    required this.createdAt,
  });

  final int size;
  final String sha256;
  final String name;
  final DateTime createdAt;
}
