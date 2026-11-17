import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_choice_list.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_ip_picker.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_mac_picker.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_param_field.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_param_spec.dart';
import 'package:dry_devil/modules/dos/entities/dos_requirement.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';

/// Step 3: touch-first target configuration, shaped by the selected technique.
/// IP/MAC values keep the spinner controls and allow direct per-octet/byte
/// manual editing.
///
/// The catalog's requirements decide which sections appear: IP for L4/L7 and
/// amplification, interface for resource/wireless, BSSID/client for wireless
/// and the spoofed victim for reflection.
final class DosTargetStep extends StatelessWidget {
  const DosTargetStep({
    super.key,
    required this.spec,
    required this.capabilities,
    required this.target,
    required this.params,
    required this.onTargetChanged,
    required this.onParamChanged,
  });

  final DosTechniqueSpec spec;
  final DosCapabilities? capabilities;
  final String target;
  final Map<String, Object?> params;
  final ValueChanged<String> onTargetChanged;
  final void Function(String name, Object? value) onParamChanged;

  bool get _isAmplification => spec.family == DosFamily.amplification;

  bool get _needsTargetIp =>
      spec.requiresTarget && spec.family != DosFamily.wireless;

  bool get _needsInterface => spec.param('interface') != null;

  /// Ports marked as advanced (amplification) keep their conservative default
  /// and are not shown; the rest are edited here, not in the params step.
  DosParamSpec? get _portParam {
    final port = spec.param('port');
    if (port == null || port.advanced) return null;
    return port;
  }

  DosParamSpec? get _pathParam => spec.param('path');

  DosParamSpec? get _tlsParam => spec.param('tls');

  List<DosChoice<String>> get _interfaceChoices {
    final caps = capabilities;
    if (caps == null) return const [];
    if (spec.family == DosFamily.wireless) {
      return [
        for (final name in caps.wirelessInterfaceOptions)
          DosChoice(
            value: name,
            label: name,
            description: caps.monitorInterfaces.contains(name)
                ? 'Ya en modo monitor'
                : 'Se cambiará a modo monitor',
          ),
      ];
    }
    final options = spec.requires(DosRequirement.monitorMode)
        ? caps.monitorInterfaces
        : caps.interfaces;
    return [
      for (final option in options) DosChoice(value: option, label: option),
    ];
  }

  String _text(String name) {
    final raw = params[name];
    if (raw == null) return '';
    return raw.toString();
  }

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[
      if (_needsTargetIp) _buildTargetSection(),
      if (_portParam != null || _pathParam != null || _tlsParam != null)
        _buildServiceSection(),
      if (_needsInterface) _buildInterfaceSection(),
      if (spec.family == DosFamily.wireless) ...[
        if (spec.param('bssid') != null) _buildBssidSection(),
        if (spec.param('client') != null) _buildClientSection(),
      ],
      if (_isAmplification && spec.param('spoofSource') != null)
        _buildSpoofSection(),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdText(
          spec.summary,
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: DdSpacing.sm),
        for (var index = 0; index < sections.length; index++) ...[
          if (index > 0) const SizedBox(height: DdSpacing.sm),
          sections[index],
        ],
      ],
    );
  }

  Widget _buildTargetSection() {
    return DdPanel(
      title: _isAmplification ? 'Resolver / amplificador' : 'Objetivo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isAmplification) ...[
            const DdText(
              'El objetivo es el resolver. La víctima que recibe el tráfico '
              'reflejado se configura como fuente spoofeada.',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: DdSpacing.xs),
          ],
          DosIpPicker(
            value: target,
            onChanged: onTargetChanged,
            label: _isAmplification ? 'IP del resolver' : 'IP del objetivo',
          ),
        ],
      ),
    );
  }

  Widget _buildServiceSection() {
    final port = _portParam;
    final path = _pathParam;
    final tls = _tlsParam;
    return DdPanel(
      title: 'Servicio',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (port != null)
            DosParamField(
              spec: port,
              value: params[port.name],
              onChanged: (next) => onParamChanged(port.name, next),
            ),
          if (path != null) ...[
            if (port != null) const SizedBox(height: DdSpacing.sm),
            DosParamField(
              spec: path,
              value: params[path.name],
              onChanged: (next) => onParamChanged(path.name, next),
            ),
          ],
          if (tls != null) ...[
            if (port != null || path != null)
              const SizedBox(height: DdSpacing.sm),
            DosParamField(
              spec: tls,
              value: params[tls.name],
              onChanged: (next) => onParamChanged(tls.name, next),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInterfaceSection() {
    final choices = _interfaceChoices;
    final isWireless = spec.family == DosFamily.wireless;
    final needsMonitor = spec.requires(DosRequirement.monitorMode);

    return DdPanel(
      title: isWireless
          ? 'Interfaz WiFi'
          : needsMonitor
          ? 'Interfaz en modo monitor'
          : 'Interfaz de red',
      child: choices.isEmpty
          ? DdText(
              isWireless
                  ? capabilities?.wirelessUnavailableReason ??
                        'No se pudieron comprobar las capacidades del equipo.'
                  : needsMonitor
                  ? 'No hay ninguna interfaz en modo monitor. Actívalo desde '
                        'Handshake antes de usar esta técnica.'
                  : 'No hay interfaces de red disponibles en este equipo.',
              variant: DdTextVariant.body,
              color: AppColors.warning,
            )
          : DosChoiceList<String>(
              choices: choices,
              value: _text('interface'),
              onChanged: (next) => onParamChanged('interface', next),
            ),
    );
  }

  Widget _buildBssidSection() {
    final bssidParam = spec.param('bssid');
    final bssid = _text('bssid');

    if (bssidParam == null || bssidParam.required) {
      return DdPanel(
        title: 'BSSID del punto de acceso',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DosMacPicker(
              label: 'BSSID',
              value: bssid,
              onChanged: (next) => onParamChanged('bssid', next),
            ),
          ],
        ),
      );
    }

    final active = bssid.isNotEmpty;
    return DdPanel(
      title: 'BSSID (opcional)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdSwitch(
            label: 'Fijar un BSSID',
            subtitle: 'Si se deja vacío, mdk4 elige los AP visibles.',
            value: active,
            onChanged: (enabled) => onParamChanged(
              'bssid',
              enabled ? (bssid.isEmpty ? '00:00:00:00:00:00' : bssid) : '',
            ),
          ),
          if (active) ...[
            const SizedBox(height: DdSpacing.sm),
            DosMacPicker(
              label: 'BSSID',
              value: bssid,
              onChanged: (next) => onParamChanged('bssid', next),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildClientSection() {
    final client = _text('client');
    final active = client.isNotEmpty;
    return DdPanel(
      title: 'Cliente (opcional)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdSwitch(
            label: 'Expulsar un cliente concreto',
            subtitle:
                'Si se deja vacío, la técnica afecta a todos los clientes.',
            value: active,
            onChanged: (enabled) => onParamChanged(
              'client',
              enabled ? (client.isEmpty ? '00:00:00:00:00:00' : client) : '',
            ),
          ),
          if (active) ...[
            const SizedBox(height: DdSpacing.sm),
            DosMacPicker(
              label: 'MAC del cliente',
              value: client,
              onChanged: (next) => onParamChanged('client', next),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSpoofSection() {
    return DdPanel(
      title: 'Fuente spoofeada (víctima)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DdText(
            'IP de la víctima que recibirá el tráfico reflejado. No es el '
            'resolver: el objetivo de arriba es el amplificador.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          DosIpPicker(
            label: 'IP de la víctima',
            value: _text('spoofSource'),
            onChanged: (next) => onParamChanged('spoofSource', next),
          ),
        ],
      ),
    );
  }
}
