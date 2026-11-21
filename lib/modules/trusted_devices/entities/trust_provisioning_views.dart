// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_data.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';

/// Pedido de aprovisionamiento que el solicitante acaba de enviar.
///
/// Es una vista de presentación: no incluye la clave efímera, el nonce ni la
/// firma, y su [toString] no expone material criptográfico.
final class ProvisioningRequestView extends Equatable {
  ProvisioningRequestView({
    required this.provisioningId,
    required this.deviceId,
    required this.deviceName,
    required List<ProvisioningKind> kinds,
    required this.expiresAt,
    required this.transport,
  }) : kinds = List<ProvisioningKind>.unmodifiable(kinds);

  final String provisioningId;
  final String deviceId;
  final String deviceName;
  final List<ProvisioningKind> kinds;
  final DateTime expiresAt;
  final PairingTransport transport;

  /// Serializa la vista sin material criptográfico.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'provisioning_id': provisioningId,
    'device_id': deviceId,
    'device_name': deviceName,
    'kinds': <String>[for (final kind in kinds) kind.wireName],
    'expires_at': expiresAt.toUtc().toIso8601String(),
    'transport': transport.wireName,
  };

  /// Parsea y valida una vista. Devuelve `null` si la forma es inválida.
  static ProvisioningRequestView? fromMap(Map<String, dynamic> map) {
    final provisioningId = _readProvisioningString(map['provisioning_id']);
    final deviceId = _readProvisioningString(map['device_id']);
    final deviceName = map['device_name'];
    if (provisioningId == null || deviceId == null || deviceName is! String) {
      return null;
    }
    final kinds = _readProvisioningKinds(map['kinds']);
    final expiresAt = _readProvisioningDate(map['expires_at']);
    final transport = _readProvisioningTransport(map['transport']);
    if (kinds == null ||
        kinds.isEmpty ||
        expiresAt == null ||
        transport == null) {
      return null;
    }
    return ProvisioningRequestView(
      provisioningId: provisioningId,
      deviceId: deviceId,
      deviceName: deviceName,
      kinds: kinds,
      expiresAt: expiresAt,
      transport: transport,
    );
  }

  @override
  List<Object?> get props => [
    provisioningId,
    deviceId,
    deviceName,
    kinds,
    expiresAt,
    transport,
  ];

  @override
  String toString() =>
      'ProvisioningRequestView(id: $provisioningId, device: $deviceId, '
      'kinds: ${kinds.map((kind) => kind.wireName).join(',')}, '
      'transport: ${transport.wireName})';
}

/// Pedido entrante a la espera de que el operador apruebe o rechace.
final class ProvisioningPendingView extends Equatable {
  ProvisioningPendingView({
    required this.provisioningId,
    required this.deviceId,
    required this.deviceName,
    required List<ProvisioningKind> kinds,
    required this.receivedAt,
    required this.expiresAt,
    required this.transport,
  }) : kinds = List<ProvisioningKind>.unmodifiable(kinds);

  final String provisioningId;
  final String deviceId;
  final String deviceName;
  final List<ProvisioningKind> kinds;
  final DateTime receivedAt;
  final DateTime expiresAt;
  final PairingTransport transport;

  /// Serializa la vista sin material criptográfico.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'provisioning_id': provisioningId,
    'device_id': deviceId,
    'device_name': deviceName,
    'kinds': <String>[for (final kind in kinds) kind.wireName],
    'received_at': receivedAt.toUtc().toIso8601String(),
    'expires_at': expiresAt.toUtc().toIso8601String(),
    'transport': transport.wireName,
  };

  /// Parsea y valida una vista. Devuelve `null` si la forma es inválida.
  static ProvisioningPendingView? fromMap(Map<String, dynamic> map) {
    final provisioningId = _readProvisioningString(map['provisioning_id']);
    final deviceId = _readProvisioningString(map['device_id']);
    final deviceName = map['device_name'];
    if (provisioningId == null || deviceId == null || deviceName is! String) {
      return null;
    }
    final kinds = _readProvisioningKinds(map['kinds']);
    final receivedAt = _readProvisioningDate(map['received_at']);
    final expiresAt = _readProvisioningDate(map['expires_at']);
    final transport = _readProvisioningTransport(map['transport']);
    if (kinds == null ||
        kinds.isEmpty ||
        receivedAt == null ||
        expiresAt == null ||
        transport == null) {
      return null;
    }
    return ProvisioningPendingView(
      provisioningId: provisioningId,
      deviceId: deviceId,
      deviceName: deviceName,
      kinds: kinds,
      receivedAt: receivedAt,
      expiresAt: expiresAt,
      transport: transport,
    );
  }

  @override
  List<Object?> get props => [
    provisioningId,
    deviceId,
    deviceName,
    kinds,
    receivedAt,
    expiresAt,
    transport,
  ];

  @override
  String toString() =>
      'ProvisioningPendingView(id: $provisioningId, device: $deviceId, '
      'kinds: ${kinds.map((kind) => kind.wireName).join(',')}, '
      'transport: ${transport.wireName})';
}

/// Estado del aprovisionamiento visto por el solicitante.
enum ProvisioningState { pending, ready, rejected, expired }

/// Resultado de consultar el estado de un pedido saliente.
///
/// [data] solo está presente en [ProvisioningState.ready]; su [toString] no
/// incluye la red ni el PSK.
final class ProvisioningStatusView extends Equatable {
  ProvisioningStatusView({
    required this.state,
    required this.expiresAt,
    this.data,
    List<ProvisioningKind> providedKinds = const <ProvisioningKind>[],
    List<ProvisioningKind> missingKinds = const <ProvisioningKind>[],
  }) : providedKinds = List<ProvisioningKind>.unmodifiable(providedKinds),
       missingKinds = List<ProvisioningKind>.unmodifiable(missingKinds),
       assert(
         state == ProvisioningState.ready ? data != null : data == null,
         'only a ready status carries provisioning data',
       );

  final ProvisioningState state;
  final TrustProvisioningData? data;
  final List<ProvisioningKind> providedKinds;
  final List<ProvisioningKind> missingKinds;
  final DateTime expiresAt;

  /// Serializa el estado. [data] incluye el PSK en claro y solo debe viajar al
  /// cliente local por loopback/Bearer, nunca a logs.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'state': state.name,
    if (data != null) 'data': data!.toMap(),
    'provided_kinds': <String>[for (final kind in providedKinds) kind.wireName],
    'missing_kinds': <String>[for (final kind in missingKinds) kind.wireName],
    'expires_at': expiresAt.toUtc().toIso8601String(),
  };

  /// Parsea y valida el estado. Devuelve `null` si la forma es inválida o si
  /// `data` no coincide con [state].
  static ProvisioningStatusView? fromMap(Map<String, dynamic> map) {
    final state = _readProvisioningState(map['state']);
    final providedKinds = _readProvisioningKinds(map['provided_kinds']);
    final missingKinds = _readProvisioningKinds(map['missing_kinds']);
    final expiresAt = _readProvisioningDate(map['expires_at']);
    if (state == null ||
        providedKinds == null ||
        missingKinds == null ||
        expiresAt == null ||
        providedKinds.any(missingKinds.contains)) {
      return null;
    }

    final rawData = map['data'];
    if (state == ProvisioningState.ready) {
      final dataMap = _asProvisioningMap(rawData);
      final data = dataMap == null
          ? null
          : TrustProvisioningData.fromMap(dataMap);
      if (data == null) return null;
      return ProvisioningStatusView(
        state: state,
        data: data,
        providedKinds: providedKinds,
        missingKinds: missingKinds,
        expiresAt: expiresAt,
      );
    }
    if (rawData != null) return null;
    return ProvisioningStatusView(
      state: state,
      providedKinds: providedKinds,
      missingKinds: missingKinds,
      expiresAt: expiresAt,
    );
  }

  @override
  List<Object?> get props => [
    state,
    data,
    providedKinds,
    missingKinds,
    expiresAt,
  ];

  @override
  String toString() =>
      'ProvisioningStatusView(state: ${state.name}, '
      'provided: ${providedKinds.map((kind) => kind.wireName).join(',')}, '
      'missing: ${missingKinds.map((kind) => kind.wireName).join(',')})';
}

/// Respuesta emitida por el respondedor, apta para la UI y la API.
final class ProvisioningResponseView extends Equatable {
  ProvisioningResponseView({
    required this.provisioningId,
    required this.status,
    List<ProvisioningKind> providedKinds = const <ProvisioningKind>[],
    List<ProvisioningKind> missingKinds = const <ProvisioningKind>[],
  }) : providedKinds = List<ProvisioningKind>.unmodifiable(providedKinds),
       missingKinds = List<ProvisioningKind>.unmodifiable(missingKinds);

  final String provisioningId;
  final ProvisioningStatus status;
  final List<ProvisioningKind> providedKinds;
  final List<ProvisioningKind> missingKinds;

  /// Serializa la respuesta sin sobres ni secretos.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'provisioning_id': provisioningId,
    'status': status.wireName,
    'provided_kinds': <String>[for (final kind in providedKinds) kind.wireName],
    'missing_kinds': <String>[for (final kind in missingKinds) kind.wireName],
  };

  /// Parsea y valida una respuesta. Devuelve `null` si la forma es inválida.
  static ProvisioningResponseView? fromMap(Map<String, dynamic> map) {
    final provisioningId = _readProvisioningString(map['provisioning_id']);
    final rawStatus = map['status'];
    final status = rawStatus is String
        ? ProvisioningStatus.tryParse(rawStatus)
        : null;
    final providedKinds = _readProvisioningKinds(map['provided_kinds']);
    final missingKinds = _readProvisioningKinds(map['missing_kinds']);
    if (provisioningId == null ||
        status == null ||
        providedKinds == null ||
        missingKinds == null ||
        providedKinds.any(missingKinds.contains)) {
      return null;
    }
    return ProvisioningResponseView(
      provisioningId: provisioningId,
      status: status,
      providedKinds: providedKinds,
      missingKinds: missingKinds,
    );
  }

  @override
  List<Object?> get props => [
    provisioningId,
    status,
    providedKinds,
    missingKinds,
  ];

  @override
  String toString() =>
      'ProvisioningResponseView(id: $provisioningId, '
      'status: ${status.wireName}, '
      'provided: ${providedKinds.map((kind) => kind.wireName).join(',')}, '
      'missing: ${missingKinds.map((kind) => kind.wireName).join(',')})';
}

/// Estado de la aplicación local de un aprovisionamiento ya descifrado.
enum ProvisioningApplyState { pending, applied, rejected, expired }

/// Resultado de aplicar (o intentar aplicar) un aprovisionamiento.
///
/// No incluye la PSK: el cliente local solo necesita saber qué se aplicó.
final class ProvisioningApplyView extends Equatable {
  ProvisioningApplyView({
    required this.provisioningId,
    required this.state,
    List<ProvisioningKind> appliedKinds = const <ProvisioningKind>[],
    List<ProvisioningKind> missingKinds = const <ProvisioningKind>[],
    required this.expiresAt,
    this.ssid,
    this.bluetoothAddress,
  }) : appliedKinds = List<ProvisioningKind>.unmodifiable(appliedKinds),
       missingKinds = List<ProvisioningKind>.unmodifiable(missingKinds);

  final String provisioningId;
  final ProvisioningApplyState state;
  final List<ProvisioningKind> appliedKinds;
  final List<ProvisioningKind> missingKinds;
  final DateTime expiresAt;
  final String? ssid;
  final String? bluetoothAddress;

  Map<String, dynamic> toMap() => <String, dynamic>{
    'provisioning_id': provisioningId,
    'state': state.name,
    'applied_kinds': <String>[for (final kind in appliedKinds) kind.wireName],
    'missing_kinds': <String>[for (final kind in missingKinds) kind.wireName],
    'expires_at': expiresAt.toUtc().toIso8601String(),
    if (ssid != null) 'ssid': ssid,
    if (bluetoothAddress != null) 'bluetooth_address': bluetoothAddress,
  };

  static ProvisioningApplyView? fromMap(Map<String, dynamic> map) {
    final provisioningId = _readProvisioningString(map['provisioning_id']);
    final rawState = map['state'];
    final state = rawState is String
        ? _readProvisioningApplyState(rawState)
        : null;
    final appliedKinds = _readProvisioningKinds(map['applied_kinds']);
    final missingKinds = _readProvisioningKinds(map['missing_kinds']);
    final expiresAt = _readProvisioningDate(map['expires_at']);
    final rawSsid = map['ssid'];
    final rawBt = map['bluetooth_address'];
    if (provisioningId == null ||
        state == null ||
        appliedKinds == null ||
        missingKinds == null ||
        expiresAt == null ||
        appliedKinds.any(missingKinds.contains) ||
        (rawSsid != null && rawSsid is! String) ||
        (rawBt != null && rawBt is! String)) {
      return null;
    }
    return ProvisioningApplyView(
      provisioningId: provisioningId,
      state: state,
      appliedKinds: appliedKinds,
      missingKinds: missingKinds,
      expiresAt: expiresAt,
      ssid: rawSsid as String?,
      bluetoothAddress: rawBt as String?,
    );
  }

  @override
  List<Object?> get props => [
    provisioningId,
    state,
    appliedKinds,
    missingKinds,
    expiresAt,
    ssid,
    bluetoothAddress,
  ];

  @override
  String toString() =>
      'ProvisioningApplyView(id: $provisioningId, state: ${state.name}, '
      'applied: ${appliedKinds.map((kind) => kind.wireName).join(',')}, '
      'missing: ${missingKinds.map((kind) => kind.wireName).join(',')})';
}

ProvisioningApplyState? _readProvisioningApplyState(Object? raw) =>
    switch (raw) {
      'pending' => ProvisioningApplyState.pending,
      'applied' => ProvisioningApplyState.applied,
      'rejected' => ProvisioningApplyState.rejected,
      'expired' => ProvisioningApplyState.expired,
      _ => null,
    };

String? _readProvisioningString(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

DateTime? _readProvisioningDate(Object? raw) {
  if (raw is! String) return null;
  return DateTime.tryParse(raw)?.toUtc();
}

List<ProvisioningKind>? _readProvisioningKinds(Object? raw) {
  if (raw is! List) return null;
  final kinds = <ProvisioningKind>[];
  final seen = <ProvisioningKind>{};
  for (final item in raw) {
    if (item is! String) return null;
    final kind = ProvisioningKind.tryParse(item);
    if (kind == null || !seen.add(kind)) return null;
    kinds.add(kind);
  }
  return List<ProvisioningKind>.unmodifiable(kinds);
}

PairingTransport? _readProvisioningTransport(Object? raw) =>
    raw is String ? PairingTransport.tryParse(raw) : null;

ProvisioningState? _readProvisioningState(Object? raw) => switch (raw) {
  'pending' => ProvisioningState.pending,
  'ready' => ProvisioningState.ready,
  'rejected' => ProvisioningState.rejected,
  'expired' => ProvisioningState.expired,
  _ => null,
};

Map<String, dynamic>? _asProvisioningMap(Object? raw) {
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
