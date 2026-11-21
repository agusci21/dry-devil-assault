// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/core/widgets/dd_text_field.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_cubit.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_data.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_views.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_transport_info.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_status.dart';

/// Diálogo local para aprobar un pedido de aprovisionamiento.
///
/// El operador elige un perfil guardado (o escribe SSID/clave) y confirma el
/// Bluetooth local. La PSK nunca se muestra en logs ni se devuelve al peer en
/// claro: se cifra en el daemon antes de salir.
final class ProvisioningApprovalDialog extends StatefulWidget {
  const ProvisioningApprovalDialog({
    super.key,
    required this.pending,
    required this.transportInfo,
    required this.cubit,
  });

  final ProvisioningPendingView pending;
  final TrustTransportInfo? transportInfo;
  final TrustedDevicesCubit cubit;

  @override
  State<ProvisioningApprovalDialog> createState() =>
      _ProvisioningApprovalDialogState();
}

class _ProvisioningApprovalDialogState
    extends State<ProvisioningApprovalDialog> {
  late bool _wifi = widget.pending.kinds.contains(ProvisioningKind.wifi);
  late bool _bluetooth = widget.pending.kinds.contains(
    ProvisioningKind.bluetooth,
  );

  WifiStatus? _status;
  String _ssid = '';
  String _psk = '';
  String? _error;
  bool _loadingProfiles = true;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    if (!_wifi) {
      setState(() => _loadingProfiles = false);
      return;
    }
    final status = await widget.cubit.loadWifiProfiles();
    if (!mounted) return;
    setState(() {
      _status = status;
      _loadingProfiles = false;
    });
    final candidate = status?.ssid;
    if (candidate != null &&
        (status?.savedConnections.contains(candidate) ?? false)) {
      await _selectProfile(candidate);
    } else if (status?.savedConnections.isNotEmpty ?? false) {
      await _selectProfile(status!.savedConnections.first);
    }
  }

  Future<void> _selectProfile(String connectionName) async {
    final secret = await widget.cubit.readWifiProfileSecret(connectionName);
    if (!mounted) return;
    setState(() {
      _ssid = secret?.ssid ?? connectionName;
      _psk = secret?.psk ?? '';
      _error = null;
    });
  }

  Future<void> _approve() async {
    if (_working) return;
    final wifi = _wifi ? _buildWifi() : null;
    if (_wifi && wifi == null) return;
    final bluetooth = _bluetooth ? _buildBluetooth() : null;
    if (_bluetooth && bluetooth == null) return;
    if (wifi == null && bluetooth == null) {
      setState(() => _error = 'Elegí al menos un servicio para compartir.');
      return;
    }

    setState(() {
      _working = true;
      _error = null;
    });
    final ok = await widget.cubit.approveProvisioning(
      widget.pending,
      TrustProvisioningData(wifi: wifi, bluetooth: bluetooth),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _working = false;
      _error = 'No se pudo enviar el aprovisionamiento.';
    });
  }

  TrustProvisioningWifi? _buildWifi() {
    final ssid = _ssid.trim();
    if (ssid.isEmpty) {
      setState(() => _error = 'Indicá el SSID de la red.');
      return null;
    }
    return TrustProvisioningWifi(
      ssid: ssid,
      security: _psk.isEmpty ? 'open' : 'wpa-psk',
      psk: _psk,
    );
  }

  TrustProvisioningBluetooth? _buildBluetooth() {
    final info = widget.transportInfo;
    final mac = info?.bluetoothAddress;
    if (mac == null || mac.isEmpty) {
      setState(
        () => _error = 'Bluetooth local no detectado; no se puede compartir esa configuración.',
      );
      return null;
    }
    return TrustProvisioningBluetooth(
      mac: mac,
      channel:
          info?.bluetoothChannel ?? TrustTransportInfo.defaultBluetoothChannel,
      bridge: info?.bluetoothBridge ?? false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final saved = _status?.savedConnections ?? const <String>[];
    final info = widget.transportInfo;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DdText(
          '${widget.pending.deviceName} pide completar el pareo.',
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: DdSpacing.sm),
        if (_error != null) ...[
          DdAlert(message: _error!),
          const SizedBox(height: DdSpacing.sm),
        ],
        if (widget.pending.kinds.contains(ProvisioningKind.wifi)) ...[
          DdSwitch(
            label: 'Compartir WiFi',
            subtitle: 'SSID y clave de un perfil guardado',
            value: _wifi,
            onChanged: _working
                ? null
                : (value) => setState(() => _wifi = value),
          ),
          if (_wifi) ...[
            const SizedBox(height: DdSpacing.xs),
            if (_loadingProfiles)
              const DdText('Leyendo perfiles WiFi…')
            else if (saved.isEmpty)
              const DdText(
                'No hay perfiles guardados; escribí SSID y clave.',
                variant: DdTextVariant.caption,
                color: AppColors.warning,
              )
            else
              for (final name in saved)
                Padding(
                  padding: const EdgeInsets.only(bottom: DdSpacing.xs),
                  child: DdButton(
                    label: name,
                    dense: true,
                    icon: Icons.wifi,
                    onPressed: _working ? null : () => _selectProfile(name),
                  ),
                ),
            const SizedBox(height: DdSpacing.xs),
            DdTextField(
              label: 'SSID',
              initialValue: _ssid,
              onChanged: (value) {
                if (value != _ssid) {
                  setState(() {
                    _ssid = value;
                    _psk = '';
                  });
                }
              },
              enabled: !_working,
            ),
            const SizedBox(height: DdSpacing.xs),
            DdTextField(
              label: 'Clave WiFi',
              initialValue: _psk,
              onChanged: (value) => _psk = value,
              obscureText: true,
              enabled: !_working,
            ),
          ],
        ],
        if (widget.pending.kinds.contains(ProvisioningKind.bluetooth)) ...[
          const SizedBox(height: DdSpacing.sm),
          DdSwitch(
            label: 'Compartir Bluetooth',
            subtitle: 'MAC, canal y estado del puente',
            value: _bluetooth,
            onChanged: _working
                ? null
                : (value) => setState(() => _bluetooth = value),
          ),
          if (_bluetooth) ...[
            const SizedBox(height: DdSpacing.xs),
            DdInfoRow(
              label: 'MAC local',
              value: info?.bluetoothAddress ?? 'No detectada',
              mono: true,
            ),
            DdInfoRow(label: 'Canal', value: '${info?.bluetoothChannel ?? 2}'),
            DdInfoRow(
              label: 'Puente',
              value: (info?.bluetoothBridge ?? false) ? 'Activo' : 'Inactivo',
            ),
          ],
        ],
      ],
    );

    final actions = Row(
      children: [
        Expanded(
          child: DdButton(
            label: 'Cancelar',
            onPressed: _working ? null : () => Navigator.of(context).pop(),
          ),
        ),
        const SizedBox(width: DdSpacing.sm),
        Expanded(
          child: DdButton(
            label: 'Aprobar y enviar',
            icon: Icons.send,
            selected: true,
            onPressed: _working ? null : _approve,
          ),
        ),
      ],
    );

    final scrollable = DdLayout.isCompact(context)
        ? ConstrainedBox(
            constraints: BoxConstraints(
              // El chrome del panel y la fila fija de acciones no se
              // desplazan: se descuentan para que nada desborde en 480x320.
              maxHeight: MediaQuery.sizeOf(context).height * 0.8 - 56 - 64,
            ),
            child: DdScrollArea(
              hideControlsWhenNotScrollable: true,
              buttonSize: 40,
              child: content,
            ),
          )
        : content;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(DdSpacing.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: DdPanel(
          title: 'Aprobar aprovisionamiento',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              scrollable,
              const SizedBox(height: DdSpacing.sm),
              actions,
            ],
          ),
        ),
      ),
    );
  }
}
