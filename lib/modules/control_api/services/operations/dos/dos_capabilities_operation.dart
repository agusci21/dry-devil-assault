import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_param_spec.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_output.dart';

/// `dos.capabilities`: snapshot of the tools, interfaces and techniques that
/// can run on this device.
final class DosCapabilitiesOperation implements IControlOperation {
  const DosCapabilitiesOperation(this._service, this._catalog);

  final IDosService _service;
  final DosTechniqueCatalog _catalog;

  static const _descriptor = ControlActionDescriptor(
    id: 'capabilities',
    label: 'Capacidades DoS',
  );

  @override
  String get module => 'dos';

  @override
  String get action => 'capabilities';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Reading capabilities has no side effects and cannot be cancelled.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final output = await _service.checkCapabilities(
      const CheckDosCapabilitiesInput(),
    );
    return switch (output) {
      CheckDosCapabilitiesSuccess(:final capabilities) => Success(
        _capabilitiesJson(capabilities),
      ),
      CheckDosCapabilitiesFailed(:final error) => Failure(error),
    };
  }

  Map<String, dynamic> _capabilitiesJson(DosCapabilities capabilities) {
    return {
      'isRoot': capabilities.isRoot,
      'tools': {
        for (final status in capabilities.tools.values)
          status.toolId.binary: {
            'installed': status.installed,
            if (status.version != null) 'version': status.version,
          },
      },
      'interfaces': capabilities.interfaces,
      'monitorInterfaces': capabilities.monitorInterfaces,
      'wirelessInterfaces': [
        for (final iface in capabilities.wirelessInterfaces)
          {
            'name': iface.name,
            'type': iface.type.name,
            if (iface.phy != null) 'phy': iface.phy,
            if (iface.channel != null) 'channel': iface.channel,
            if (iface.frequencyMhz != null) 'frequencyMhz': iface.frequencyMhz,
          },
      ],
      'monitorableInterfaces': capabilities.monitorableInterfaces,
      'wirelessInterfaceOptions': capabilities.wirelessInterfaceOptions,
      'iwAvailable': capabilities.iwAvailable,
      'wirelessUnavailableReason': capabilities.wirelessUnavailableReason,
      'activeSessionId': capabilities.activeSessionId,
      'techniques': [
        for (final spec in _catalog.all) _techniqueJson(spec, capabilities),
      ],
    };
  }

  Map<String, dynamic> _techniqueJson(
    DosTechniqueSpec spec,
    DosCapabilities capabilities,
  ) {
    final availability = _catalog.availability(spec, capabilities);
    return {
      'id': spec.id,
      'family': spec.family.name,
      'label': spec.label,
      'risk': spec.risk.name,
      'riskLabel': spec.risk.label,
      'summary': spec.summary,
      'riskNote': spec.riskNote,
      'binary': spec.binary,
      'aptPackage': spec.aptPackage,
      'requiresTarget': spec.requiresTarget,
      'available': availability.available,
      'reason': availability.reason,
      'params': [for (final param in spec.params) _paramJson(param)],
    };
  }

  Map<String, dynamic> _paramJson(DosParamSpec param) {
    return {
      'name': param.name,
      'label': param.label,
      'type': param.type.name,
      'required': param.required,
      if (param.defaultValue != null) 'default': param.defaultValue,
      if (param.min != null) 'min': param.min,
      if (param.max != null) 'max': param.max,
      'advanced': param.advanced,
      'help': param.help,
      if (param.choices.isNotEmpty)
        'choices': [
          for (final choice in param.choices)
            {'value': choice.value, 'label': choice.label},
        ],
    };
  }
}
