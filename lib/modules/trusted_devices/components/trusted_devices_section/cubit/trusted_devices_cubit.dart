// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_state.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/preview_pairing_code.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/pair_trusted_device/i_pair_trusted_device_use_case.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/pair_trusted_device/input_output/pair_trusted_device/pair_trusted_device_input.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/pair_trusted_device/input_output/pair_trusted_device/pair_trusted_device_output.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Coordina la vista previa de dispositivos de confianza.
///
/// Guarda estado de presentación e invoca el caso de uso de vinculación. La
/// lista y la revocación todavía son en memoria: la persistencia y la
/// revocación reales llegan con el caso de uso posterior.
final class TrustedDevicesCubit extends Cubit<TrustedDevicesState> {
  TrustedDevicesCubit({required IPairTrustedDeviceUseCase pair})
    : _pair = pair,
      super(const TrustedDevicesState());

  final IPairTrustedDeviceUseCase _pair;

  static const String _pairedNotice = 'Dispositivo vinculado.';
  static const String _revokedNotice = 'Dispositivo revocado.';

  /// Carga inicial síncrona: todavía no hay repositorio.
  ///
  /// No reinicia la lista: el panel de Ajustes conserva este cubit, así que
  /// volver a la sección no debe borrar los dispositivos ya vinculados. Solo
  /// limpia el error y el aviso transitorios.
  void load() {
    if (isClosed) {
      return;
    }
    emit(state.copyWith(clearError: true, clearNotice: true));
  }

  /// Abre la vista previa de vinculación con un código y huella efímeros.
  void startPairing() {
    if (isClosed) {
      return;
    }
    final preview = PreviewPairingCode.generate();
    emit(
      state.copyWith(
        pairingActive: true,
        label: '',
        code: preview.code,
        fingerprint: preview.fingerprint,
        localConfirmed: false,
        remoteConfirmed: false,
        busy: false,
        clearError: true,
        clearNotice: true,
      ),
    );
  }

  void cancelPairing() {
    if (isClosed) {
      return;
    }
    emit(
      state.copyWith(
        pairingActive: false,
        code: '',
        fingerprint: '',
        localConfirmed: false,
        remoteConfirmed: false,
        busy: false,
        clearError: true,
        clearNotice: true,
      ),
    );
  }

  void setTransport(TrustTransport transport) {
    if (isClosed) {
      return;
    }
    emit(state.copyWith(transport: transport, clearError: true));
  }

  void setLabel(String label) {
    if (isClosed) {
      return;
    }
    emit(state.copyWith(label: label, clearError: true));
  }

  void setLocalConfirmed(bool confirmed) {
    if (isClosed) {
      return;
    }
    emit(state.copyWith(localConfirmed: confirmed, clearError: true));
  }

  void setRemoteConfirmed(bool confirmed) {
    if (isClosed) {
      return;
    }
    emit(state.copyWith(remoteConfirmed: confirmed, clearError: true));
  }

  /// Vincula el dispositivo actual si las condiciones de presentación se
  /// cumplen; el caso de uso vuelve a validar la entrada.
  Future<void> pair() async {
    final current = state;
    if (isClosed || !current.canPair) {
      return;
    }

    emit(current.copyWith(busy: true, clearError: true, clearNotice: true));

    final output = await _pair.execute(
      PairTrustedDeviceInput(
        transport: current.transport,
        label: current.label,
        code: current.code,
        fingerprint: current.fingerprint,
        localConfirmed: current.localConfirmed,
        remoteConfirmed: current.remoteConfirmed,
      ),
    );
    if (isClosed) {
      return;
    }

    switch (output) {
      case PairTrustedDeviceSuccess(:final device):
        emit(
          state.copyWith(
            devices: <TrustedDevice>[device, ...state.devices],
            pairingActive: false,
            label: '',
            code: '',
            fingerprint: '',
            localConfirmed: false,
            remoteConfirmed: false,
            busy: false,
            notice: _pairedNotice,
            clearError: true,
          ),
        );
      case PairTrustedDeviceFailed(:final error):
        emit(state.copyWith(busy: false, error: error, clearNotice: true));
    }
  }

  /// Revoca en memoria un dispositivo de la vista previa.
  void revoke(String id) {
    if (isClosed) {
      return;
    }
    final remaining = state.devices
        .where((device) => device.id != id)
        .toList(growable: false);
    if (remaining.length == state.devices.length) {
      return;
    }
    emit(
      state.copyWith(
        devices: remaining,
        notice: _revokedNotice,
        clearError: true,
      ),
    );
  }
}
