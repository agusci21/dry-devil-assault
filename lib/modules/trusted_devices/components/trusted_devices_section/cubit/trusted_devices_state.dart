// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Estado inmutable de `TrustedDevicesCubit`.
///
/// La lista de dispositivos es de presentación (en memoria): todavía no hay
/// persistencia ni revocación real. `canPair` resume las condiciones que ya
/// valida el caso de uso para habilitar la acción en la UI.
final class TrustedDevicesState extends Equatable {
  const TrustedDevicesState({
    this.devices = const <TrustedDevice>[],
    this.pairingActive = false,
    this.transport = TrustTransport.http,
    this.label = '',
    this.code = '',
    this.fingerprint = '',
    this.localConfirmed = false,
    this.remoteConfirmed = false,
    this.busy = false,
    this.error,
    this.notice,
  });

  final List<TrustedDevice> devices;
  final bool pairingActive;
  final TrustTransport transport;
  final String label;
  final String code;
  final String fingerprint;
  final bool localConfirmed;
  final bool remoteConfirmed;
  final bool busy;
  final AppError? error;
  final String? notice;

  bool get canPair =>
      pairingActive && localConfirmed && remoteConfirmed && !busy;

  TrustedDevicesState copyWith({
    List<TrustedDevice>? devices,
    bool? pairingActive,
    TrustTransport? transport,
    String? label,
    String? code,
    String? fingerprint,
    bool? localConfirmed,
    bool? remoteConfirmed,
    bool? busy,
    AppError? error,
    String? notice,
    bool clearError = false,
    bool clearNotice = false,
  }) {
    return TrustedDevicesState(
      devices: devices ?? this.devices,
      pairingActive: pairingActive ?? this.pairingActive,
      transport: transport ?? this.transport,
      label: label ?? this.label,
      code: code ?? this.code,
      fingerprint: fingerprint ?? this.fingerprint,
      localConfirmed: localConfirmed ?? this.localConfirmed,
      remoteConfirmed: remoteConfirmed ?? this.remoteConfirmed,
      busy: busy ?? this.busy,
      error: clearError ? null : (error ?? this.error),
      notice: clearNotice ? null : (notice ?? this.notice),
    );
  }

  @override
  List<Object?> get props => [
    Object.hashAll(devices.map((device) => device.id)),
    pairingActive,
    transport,
    label,
    code,
    fingerprint,
    localConfirmed,
    remoteConfirmed,
    busy,
    error,
    notice,
  ];
}
