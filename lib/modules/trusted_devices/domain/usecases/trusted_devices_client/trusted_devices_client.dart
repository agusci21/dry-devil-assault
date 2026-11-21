// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/bt_peer.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_data.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_views.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_receipts.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_transport_info.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_admin_token/trust_admin_token_store.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';

/// Cliente de la API local `/trust/*` del daemon de confianza.
///
/// Compone rutas contra [baseUri], obtiene el token admin de
/// [TrustAdminTokenStore] y valida cada respuesta antes de exponerla. No
/// contiene reglas de negocio, no habla con Flutter/Hive ni ejecuta procesos:
/// es el adaptador que comparten la UI, SDUI y cualquier otro transporte.
final class TrustedDevicesClient {
  TrustedDevicesClient({
    required TrustHttpApi api,
    TrustHttpApi? longRunningApi,
    required TrustAdminTokenStore adminTokens,
    required Uri baseUri,
    IAppLogger logger = const NoopAppLogger(),
  }) : _api = api,
       _longApi = longRunningApi ?? api,
       _adminTokens = adminTokens,
       _baseUri = baseUri,
       _logger = logger;

  /// Código estable para cualquier respuesta con forma inválida.
  static const String invalidResponseCode = 'trust_response_invalid';

  static const String _invalidEvent = 'trust_client_invalid_response';
  static const String _corruptItemEvent = 'trust_client_corrupt_item';

  final TrustHttpApi _api;

  /// API con timeout amplio para operaciones que pueden encadenar transporte
  /// directo, fallback y Bluetooth.
  final TrustHttpApi _longApi;

  final TrustAdminTokenStore _adminTokens;
  final Uri _baseUri;
  final IAppLogger _logger;

  /// `GET /trust/health`, sin token. `true` solo si el cuerpo dice `ok: true`.
  Future<Result<bool>> health() async {
    final response = await _api.getJson(_uri('/trust/health'));
    return switch (response) {
      Failure<Map<String, dynamic>>(:final error) => Failure<bool>(error),
      Success<Map<String, dynamic>>(:final value) =>
        value['ok'] == true
            ? const Success<bool>(true)
            : _invalid<bool>('health'),
    };
  }

  /// `GET /trust/transport`: puerto HTTP y estado del transporte Bluetooth.
  Future<Result<TrustTransportInfo>> transportInfo() => _withBearer(
    (bearer) async => _single(
      await _api.getJson(_uri('/trust/transport'), bearer: bearer),
      TrustTransportInfo.fromMap,
      'transport',
    ),
  );

  /// `GET /trust/identity`.
  Future<Result<PublicIdentity>> identity() => _withBearer(
    (bearer) async => _single(
      await _api.getJson(_uri('/trust/identity'), bearer: bearer),
      PublicIdentity.fromMap,
      'identity',
    ),
  );

  /// `GET /trust/devices`. Los elementos corruptos se descartan.
  Future<Result<List<TrustedDevice>>> listDevices() => _withBearer(
    (bearer) async => _list(
      await _api.getJson(_uri('/trust/devices'), bearer: bearer),
      'devices',
      TrustedDevice.fromMap,
    ),
  );

  /// `GET /trust/bluetooth/devices`: pares Bluetooth que ya conoce BlueZ.
  Future<Result<List<BtPeer>>> listBluetoothPeers() => _withBearer(
    (bearer) async => _list(
      await _api.getJson(_uri('/trust/bluetooth/devices'), bearer: bearer),
      'devices',
      BtPeer.fromMap,
    ),
  );

  /// `POST /trust/bluetooth/scan`: escaneo corto y listado actualizado.
  Future<Result<List<BtPeer>>> scanBluetoothPeers() => _withBearer(
    (bearer) async => _list(
      await _longApi.postJson(
        _uri('/trust/bluetooth/scan'),
        const <String, dynamic>{},
        bearer: bearer,
      ),
      'devices',
      BtPeer.fromMap,
    ),
  );

  /// `POST /trust/provisioning/start`: pide WiFi/BT al dispositivo.
  Future<Result<ProvisioningRequestView>> requestProvisioning({
    required String deviceId,
    required List<ProvisioningKind> kinds,
    PairingTransport? transport,
  }) => _withBearer(
    (bearer) async => _single(
      await _longApi.postJson(
        _uri('/trust/provisioning/start'),
        <String, dynamic>{
          'device_id': deviceId,
          'kinds': <String>[for (final kind in kinds) kind.wireName],
          if (transport != null) 'transport': transport.wireName,
        },
        bearer: bearer,
      ),
      ProvisioningRequestView.fromMap,
      'provisioning',
    ),
  );

  /// `POST /trust/provisioning/poll`: consulta y descifra el resultado.
  Future<Result<ProvisioningStatusView>> provisioningStatus(
    String provisioningId,
  ) => _withBearer(
    (bearer) async => _single(
      await _longApi.postJson(
        _uri('/trust/provisioning/poll'),
        <String, dynamic>{'provisioning_id': provisioningId},
        bearer: bearer,
      ),
      ProvisioningStatusView.fromMap,
      'provisioning',
    ),
  );

  /// `POST /trust/provisioning/apply`: descifra y aplica WiFi/BT localmente.
  ///
  /// La respuesta no contiene la PSK; el servidor la usa en memoria y la
  /// descarta. Si WiFi falla, el servidor conserva el estado listo para que
  /// este método se pueda reintentar.
  Future<Result<ProvisioningApplyView>> applyProvisioning({
    required String provisioningId,
    required String deviceId,
  }) => _withBearer(
    (bearer) async => _single(
      await _longApi.postJson(
        _uri('/trust/provisioning/apply'),
        <String, dynamic>{
          'provisioning_id': provisioningId,
          'device_id': deviceId,
        },
        bearer: bearer,
      ),
      ProvisioningApplyView.fromMap,
      'provisioning',
    ),
  );

  /// `GET /trust/provisioning/pending`: pedidos entrantes por aprobar.
  Future<Result<List<ProvisioningPendingView>>> pendingProvisionings() =>
      _withBearer(
        (bearer) async => _list(
          await _api.getJson(
            _uri('/trust/provisioning/pending'),
            bearer: bearer,
          ),
          'pending',
          ProvisioningPendingView.fromMap,
        ),
      );

  /// `POST /trust/provisioning/confirm`: aprueba y cifra los datos.
  Future<Result<ProvisioningResponseView>> confirmProvisioning({
    required String provisioningId,
    required TrustProvisioningData data,
  }) => _withBearer(
    (bearer) async => _single(
      await _longApi.postJson(
        _uri('/trust/provisioning/confirm'),
        <String, dynamic>{
          'provisioning_id': provisioningId,
          'data': data.toMap(),
        },
        bearer: bearer,
      ),
      ProvisioningResponseView.fromMap,
      'provisioning',
    ),
  );

  /// `POST /trust/provisioning/reject`: rechaza el pedido sin datos.
  Future<Result<ProvisioningResponseView>> rejectProvisioning(
    String provisioningId,
  ) => _withBearer(
    (bearer) async => _single(
      await _longApi.postJson(
        _uri('/trust/provisioning/reject'),
        <String, dynamic>{'provisioning_id': provisioningId},
        bearer: bearer,
      ),
      ProvisioningResponseView.fromMap,
      'provisioning',
    ),
  );

  /// `GET /trust/pairing/pending`. Las sesiones corruptas se descartan.
  Future<Result<List<PairingSessionView>>> pending() => _withBearer(
    (bearer) async => _list(
      await _api.getJson(_uri('/trust/pairing/pending'), bearer: bearer),
      'sessions',
      PairingSessionView.fromMap,
    ),
  );

  /// `POST /trust/pairing/start`.
  Future<Result<PairingSessionView>> start({
    required PairingTransport transport,
    required String host,
    int? port,
  }) => _withBearer(
    (bearer) async => _session(
      await _longApi.postJson(_uri('/trust/pairing/start'), <String, dynamic>{
        'transport': transport.wireName,
        'host': host,
        'port': ?port,
      }, bearer: bearer),
    ),
  );

  /// `GET /trust/pairing/status?pairing_id=...`.
  Future<Result<PairingSessionView>> status(String pairingId) => _withBearer(
    (bearer) async => _session(
      await _api.getJson(
        _uri('/trust/pairing/status', query: {'pairing_id': pairingId}),
        bearer: bearer,
      ),
    ),
  );

  /// `POST /trust/pairing/refresh`.
  Future<Result<PairingSessionView>> refresh(String pairingId) => _withBearer(
    (bearer) async => _session(
      await _api.postJson(_uri('/trust/pairing/refresh'), <String, dynamic>{
        'pairing_id': pairingId,
      }, bearer: bearer),
    ),
  );

  /// `POST /trust/pairing/local-confirm`.
  Future<Result<PairingSessionView>> confirm(String pairingId, {String? sas}) =>
      _withBearer((bearer) async {
        final trimmed = sas?.trim();
        return _session(
          await _longApi.postJson(
            _uri('/trust/pairing/local-confirm'),
            <String, dynamic>{
              'pairing_id': pairingId,
              if (trimmed != null && trimmed.isNotEmpty) 'sas': trimmed,
            },
            bearer: bearer,
          ),
        );
      });

  /// `POST /trust/pairing/local-reject`.
  Future<Result<PairingSessionView>> reject(String pairingId) => _withBearer(
    (bearer) async => _session(
      await _api.postJson(
        _uri('/trust/pairing/local-reject'),
        <String, dynamic>{'pairing_id': pairingId},
        bearer: bearer,
      ),
    ),
  );

  /// `POST /trust/pairing/local-cancel`.
  Future<Result<PairingSessionView>> cancel(String pairingId) => _withBearer(
    (bearer) async => _session(
      await _api.postJson(
        _uri('/trust/pairing/local-cancel'),
        <String, dynamic>{'pairing_id': pairingId},
        bearer: bearer,
      ),
    ),
  );

  /// `DELETE /trust/devices/<device_id>`.
  Future<Result<TrustUnpairReceipt>> unpair(String deviceId) => _withBearer((
    bearer,
  ) async {
    final response = await _longApi.deleteJson(
      _uri('/trust/devices/${Uri.encodeComponent(deviceId)}'),
      bearer: bearer,
    );
    switch (response) {
      case Failure<Map<String, dynamic>>(:final error):
        return Failure<TrustUnpairReceipt>(error);
      case Success<Map<String, dynamic>>(:final value):
        final notified = value['peer_notified'];
        if (notified is! bool) return _invalid<TrustUnpairReceipt>('unpair');
        return Success<TrustUnpairReceipt>(
          TrustUnpairReceipt(peerNotified: notified),
        );
    }
  });

  /// `POST /trust/ping/start`.
  Future<Result<TrustPingReceipt>> ping(
    String deviceId, {
    PairingTransport? transport,
  }) => _withBearer((bearer) async {
    final response = await _longApi.postJson(
      _uri('/trust/ping/start'),
      <String, dynamic>{
        'device_id': deviceId,
        if (transport != null) 'transport': transport.wireName,
      },
      bearer: bearer,
    );
    switch (response) {
      case Failure<Map<String, dynamic>>(:final error):
        return Failure<TrustPingReceipt>(error);
      case Success<Map<String, dynamic>>(:final value):
        final rawPingId = value['ping_id'];
        if (rawPingId is! String || rawPingId.trim().isEmpty) {
          return _invalid<TrustPingReceipt>('ping');
        }
        final rawLatency = value['latency_ms'];
        if (rawLatency is! num || rawLatency < 0) {
          return _invalid<TrustPingReceipt>('ping');
        }
        final deviceMap = _asStringMap(value['device']);
        if (deviceMap == null) return _invalid<TrustPingReceipt>('ping');
        final device = TrustedDevice.fromMap(deviceMap);
        if (device == null) return _invalid<TrustPingReceipt>('ping');
        return Success<TrustPingReceipt>(
          TrustPingReceipt(
            pingId: rawPingId.trim(),
            latency: Duration(milliseconds: rawLatency.round()),
            device: device,
          ),
        );
    }
  });

  /// `GET /trust/events?since=...`. Los eventos corruptos se descartan.
  Future<Result<List<TrustEvent>>> events({int? since}) => _withBearer(
    (bearer) async => _list(
      await _api.getJson(
        _uri(
          '/trust/events',
          query: since == null ? null : {'since': '$since'},
        ),
        bearer: bearer,
      ),
      'events',
      TrustEvent.fromMap,
    ),
  );

  Uri _uri(String path, {Map<String, String>? query}) =>
      query == null || query.isEmpty
      ? _baseUri.replace(path: path)
      : _baseUri.replace(path: path, queryParameters: query);

  /// Token admin vigente; propaga el fallo del store tal cual.
  Future<Result<String>> _bearer() => _adminTokens.ensure();

  /// Ejecuta [action] con el token admin, propagando el fallo del store.
  Future<Result<T>> _withBearer<T>(
    Future<Result<T>> Function(String bearer) action,
  ) async {
    final token = await _bearer();
    switch (token) {
      case Failure<String>(:final error):
        return Failure<T>(error);
      case Success<String>(:final value):
        return action(value);
    }
  }

  /// Mapea un cuerpo `{...}` a una única entidad.
  Result<T> _single<T>(
    Result<Map<String, dynamic>> response,
    T? Function(Map<String, dynamic> map) parse,
    String what,
  ) {
    switch (response) {
      case Failure<Map<String, dynamic>>(:final error):
        return Failure<T>(error);
      case Success<Map<String, dynamic>>(:final value):
        final parsed = parse(value);
        return parsed == null ? _invalid<T>(what) : Success<T>(parsed);
    }
  }

  /// Mapea `{<key>: [map...]}` a una lista, descartando elementos corruptos.
  Result<List<T>> _list<T>(
    Result<Map<String, dynamic>> response,
    String key,
    T? Function(Map<String, dynamic> map) parse,
  ) {
    switch (response) {
      case Failure<Map<String, dynamic>>(:final error):
        return Failure<List<T>>(error);
      case Success<Map<String, dynamic>>(:final value):
        final raw = value[key];
        if (raw is! List) return _invalid<List<T>>(key);
        final items = <T>[];
        for (var index = 0; index < raw.length; index++) {
          final map = _asStringMap(raw[index]);
          final parsed = map == null ? null : parse(map);
          if (parsed == null) {
            _logger.warning(
              _corruptItemEvent,
              'Elemento corrupto descartado de la respuesta de confianza.',
              data: <String, Object?>{'list': key, 'index': index},
            );
            continue;
          }
          items.add(parsed);
        }
        return Success<List<T>>(items);
    }
  }

  /// Mapea `{session: map}` a una vista validada.
  Result<PairingSessionView> _session(Result<Map<String, dynamic>> response) {
    switch (response) {
      case Failure<Map<String, dynamic>>(:final error):
        return Failure<PairingSessionView>(error);
      case Success<Map<String, dynamic>>(:final value):
        final map = _asStringMap(value['session']);
        final view = map == null ? null : PairingSessionView.fromMap(map);
        return view == null
            ? _invalid<PairingSessionView>('session')
            : Success<PairingSessionView>(view);
    }
  }

  Failure<T> _invalid<T>(String what) {
    _logger.warning(
      _invalidEvent,
      'Respuesta inválida del API local de confianza.',
      data: <String, Object?>{'shape': what},
    );
    return Failure<T>(const InvalidOperation(invalidResponseCode));
  }

  /// Normaliza un mapa JSON-ish a `Map<String, dynamic>`; `null` si no lo es.
  static Map<String, dynamic>? _asStringMap(Object? raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is! Map) return null;
    final map = <String, dynamic>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      if (key is! String) return null;
      map[key] = entry.value;
    }
    return map;
  }
}
