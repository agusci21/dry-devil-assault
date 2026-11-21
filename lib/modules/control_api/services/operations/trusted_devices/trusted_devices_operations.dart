// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/trusted_devices_client/trusted_devices_client.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_data.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_views.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';

/// Operaciones del catálogo para el mismo cliente de confianza que usan la UI
/// local y la SDUI. No reimplementan protocolo ni criptografía.
List<IControlOperation> trustedDevicesOperations(TrustedDevicesClient client) {
  return <IControlOperation>[
    TrustedDevicesStatusOperation(client),
    TrustedDevicesEventsOperation(client),
    TrustedDevicesPairStartOperation(client),
    TrustedDevicesPairActionOperation(client, action: 'pair.refresh'),
    TrustedDevicesPairActionOperation(client, action: 'pair.confirm'),
    TrustedDevicesPairActionOperation(client, action: 'pair.reject'),
    TrustedDevicesPairActionOperation(client, action: 'pair.cancel'),
    TrustedDevicesUnpairOperation(client),
    TrustedDevicesPingOperation(client),
    TrustedDevicesBluetoothOperation(client),
    TrustedProvisionRequestOperation(client),
    TrustedProvisionApplyOperation(client),
    TrustedProvisionPendingOperation(client),
    TrustedProvisionConfirmOperation(client),
    TrustedProvisionRejectOperation(client),
  ];
}

final class TrustedDevicesStatusOperation implements IControlOperation {
  const TrustedDevicesStatusOperation(this._client);

  final TrustedDevicesClient _client;

  static const _descriptor = ControlActionDescriptor(
    id: 'status',
    label: 'Estado de confianza, pareos y aprovisionamiento',
  );

  @override
  String get module => 'trusted_devices';

  @override
  String get action => 'status';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final identity = await _client.identity();
    if (identity is Failure) return Failure(identity.errorOrNull!);
    final devices = await _client.listDevices();
    if (devices is Failure) return Failure(devices.errorOrNull!);
    final pairings = await _client.pending();
    if (pairings is Failure) return Failure(pairings.errorOrNull!);
    final provisionings = await _client.pendingProvisionings();
    if (provisionings is Failure) return Failure(provisionings.errorOrNull!);
    final transport = await _client.transportInfo();
    if (transport is Failure) return Failure(transport.errorOrNull!);

    return Success(<String, dynamic>{
      'identity': (identity as Success).value.toMap(),
      'devices': <Map<String, dynamic>>[
        for (final device in (devices as Success).value) device.toMap(),
      ],
      'pairings': <Map<String, dynamic>>[
        for (final pairing in (pairings as Success).value) pairing.toMap(),
      ],
      'pending_provisionings': <Map<String, dynamic>>[
        for (final provisioning in (provisionings as Success).value)
          provisioning.toMap(),
      ],
      'transport': (transport as Success).value.toMap(),
    });
  }
}

final class TrustedDevicesEventsOperation implements IControlOperation {
  const TrustedDevicesEventsOperation(this._client);

  final TrustedDevicesClient _client;

  static const _descriptor = ControlActionDescriptor(
    id: 'events',
    label: 'Eventos recientes de confianza',
    arguments: [
      ControlArgumentSchema(
        name: 'since',
        label: 'Desde el evento',
        type: ControlArgumentType.integer,
        min: 0,
      ),
    ],
  );

  @override
  String get module => 'trusted_devices';

  @override
  String get action => 'events';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    int? since;
    if (context.arguments.contains('since')) {
      final value = context.arguments.integer('since', min: 0);
      if (value is Failure) return Failure(value.errorOrNull!);
      since = (value as Success<int>).value;
    }
    final result = await _client.events(since: since);
    return result.fold(
      onSuccess: (events) => Success(<String, dynamic>{
        'events': <Map<String, dynamic>>[
          for (final event in events) event.toMap(),
        ],
      }),
      onFailure: Failure.new,
    );
  }
}

final class TrustedDevicesPairStartOperation implements IControlOperation {
  const TrustedDevicesPairStartOperation(this._client);

  final TrustedDevicesClient _client;

  static const _descriptor = ControlActionDescriptor(
    id: 'pair.start',
    label: 'Iniciar pareo de un dispositivo',
    arguments: [
      ControlArgumentSchema(
        name: 'transport',
        label: 'Transporte',
        type: ControlArgumentType.enumeration,
        required: true,
        choices: ['http', 'bt'],
        defaultValue: 'http',
      ),
      ControlArgumentSchema(
        name: 'host',
        label: 'IP o MAC',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'port',
        label: 'Puerto HTTP',
        type: ControlArgumentType.integer,
        min: 1,
        max: 65535,
        defaultValue: 8768,
      ),
    ],
  );

  @override
  String get module => 'trusted_devices';

  @override
  String get action => 'pair.start';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final transport = _transport(context, required: false);
    if (transport is Failure) {
      return Failure(transport.errorOrNull!);
    }
    final host = context.arguments.string('host');
    if (host is Failure) return Failure(host.errorOrNull!);
    final port = context.arguments.integer(
      'port',
      fallback: 8768,
      min: 1,
      max: 65535,
    );
    if (port is Failure) return Failure(port.errorOrNull!);
    final selected =
        (transport as Success<PairingTransport?>).value ??
        PairingTransport.http;
    final result = await _client.start(
      transport: selected,
      host: (host as Success<String>).value,
      port: selected == PairingTransport.http
          ? (port as Success<int>).value
          : null,
    );
    return _view(result);
  }
}

final class TrustedDevicesPairActionOperation implements IControlOperation {
  const TrustedDevicesPairActionOperation(this._client, {required this.action});

  final TrustedDevicesClient _client;

  @override
  final String action;

  static const _descriptor = ControlActionDescriptor(
    id: 'pair.action',
    label: 'Actualizar, confirmar, rechazar o cancelar un pareo',
    arguments: [
      ControlArgumentSchema(
        name: 'pairing_id',
        label: 'ID del pareo',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'sas',
        label: 'Código SAS',
        type: ControlArgumentType.string,
      ),
    ],
  );

  @override
  String get module => 'trusted_devices';

  @override
  ControlActionDescriptor get descriptor => ControlActionDescriptor(
    id: action,
    label: _label,
    arguments: _descriptor.arguments,
  );

  String get _label => switch (action) {
    'pair.refresh' => 'Consultar el pareo al peer',
    'pair.confirm' => 'Confirmar el pareo local',
    'pair.reject' => 'Rechazar el pareo',
    'pair.cancel' => 'Cancelar el pareo',
    _ => 'Acción de pareo',
  };

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final id = context.arguments.string('pairing_id');
    if (id is Failure) return Failure(id.errorOrNull!);
    final pairingId = (id as Success<String>).value;
    final String? sas;
    if (context.arguments.contains('sas')) {
      final value = context.arguments.string('sas');
      if (value is Failure) return Failure(value.errorOrNull!);
      sas = (value as Success<String>).value;
    } else {
      sas = null;
    }

    final result = switch (action) {
      'pair.refresh' => await _client.refresh(pairingId),
      'pair.confirm' => await _client.confirm(pairingId, sas: sas),
      'pair.reject' => await _client.reject(pairingId),
      'pair.cancel' => await _client.cancel(pairingId),
      _ => null,
    };
    if (result == null) {
      return const Failure(InvalidOperation('trusted_action_invalid'));
    }
    return _view(result);
  }
}

final class TrustedDevicesUnpairOperation implements IControlOperation {
  const TrustedDevicesUnpairOperation(this._client);

  final TrustedDevicesClient _client;

  static const _descriptor = ControlActionDescriptor(
    id: 'device.unpair',
    label: 'Desvincular un dispositivo',
    arguments: [
      ControlArgumentSchema(
        name: 'device_id',
        label: 'GUID del dispositivo',
        type: ControlArgumentType.string,
        required: true,
      ),
    ],
  );

  @override
  String get module => 'trusted_devices';

  @override
  String get action => 'device.unpair';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final id = context.arguments.string('device_id');
    if (id is Failure) return Failure(id.errorOrNull!);
    final result = await _client.unpair((id as Success<String>).value);
    return result.fold(
      onSuccess: (receipt) => Success(<String, dynamic>{
        'device_id': id.value,
        'peer_notified': receipt.peerNotified,
      }),
      onFailure: Failure.new,
    );
  }
}

final class TrustedDevicesPingOperation implements IControlOperation {
  const TrustedDevicesPingOperation(this._client);

  final TrustedDevicesClient _client;

  static const _descriptor = ControlActionDescriptor(
    id: 'device.ping',
    label: 'Hacer ping a un dispositivo de confianza',
    arguments: [
      ControlArgumentSchema(
        name: 'device_id',
        label: 'GUID del dispositivo',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'transport',
        label: 'Transporte',
        type: ControlArgumentType.enumeration,
        choices: ['http', 'bt'],
      ),
    ],
  );

  @override
  String get module => 'trusted_devices';

  @override
  String get action => 'device.ping';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final id = context.arguments.string('device_id');
    if (id is Failure) return Failure(id.errorOrNull!);
    final transport = _transport(context, required: false);
    if (transport is Failure) {
      return Failure(transport.errorOrNull!);
    }
    final result = await _client.ping(
      (id as Success<String>).value,
      transport: (transport as Success<PairingTransport?>).value,
    );
    return result.fold(
      onSuccess: (receipt) => Success(<String, dynamic>{
        'device': receipt.device.toMap(),
        'latency_ms': receipt.latency.inMilliseconds,
      }),
      onFailure: Failure.new,
    );
  }
}

final class TrustedDevicesBluetoothOperation implements IControlOperation {
  const TrustedDevicesBluetoothOperation(this._client);

  final TrustedDevicesClient _client;

  static const _descriptor = ControlActionDescriptor(
    id: 'bluetooth.list',
    label: 'Listar o escanear dispositivos Bluetooth',
    arguments: [
      ControlArgumentSchema(
        name: 'scan',
        label: 'Escanear',
        type: ControlArgumentType.boolean,
        defaultValue: false,
      ),
    ],
  );

  @override
  String get module => 'trusted_devices';

  @override
  String get action => 'bluetooth.list';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final scan = context.arguments.boolean('scan');
    final result = (scan as Success<bool>).value
        ? await _client.scanBluetoothPeers()
        : await _client.listBluetoothPeers();
    return result.fold(
      onSuccess: (peers) => Success(<String, dynamic>{
        'devices': <Map<String, dynamic>>[
          for (final peer in peers) peer.toMap(),
        ],
      }),
      onFailure: Failure.new,
    );
  }
}

final class TrustedProvisionRequestOperation implements IControlOperation {
  const TrustedProvisionRequestOperation(this._client);

  final TrustedDevicesClient _client;

  static const _descriptor = ControlActionDescriptor(
    id: 'provision.request',
    label: 'Pedir WiFi/BT o completar el pareo',
    arguments: [
      ControlArgumentSchema(
        name: 'device_id',
        label: 'GUID del dispositivo',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'kind',
        label: 'Servicios',
        type: ControlArgumentType.enumeration,
        required: true,
        choices: ['wifi', 'bt', 'both'],
        defaultValue: 'both',
      ),
      ControlArgumentSchema(
        name: 'transport',
        label: 'Transporte',
        type: ControlArgumentType.enumeration,
        choices: ['http', 'bt'],
      ),
    ],
  );

  @override
  String get module => 'trusted_devices';

  @override
  String get action => 'provision.request';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final id = context.arguments.string('device_id');
    if (id is Failure) return Failure(id.errorOrNull!);
    final kind = context.arguments.string('kind', fallback: 'both');
    if (kind is Failure) return Failure(kind.errorOrNull!);
    final kinds = switch ((kind as Success<String>).value) {
      'wifi' => const <ProvisioningKind>[ProvisioningKind.wifi],
      'bt' => const <ProvisioningKind>[ProvisioningKind.bluetooth],
      'both' => const <ProvisioningKind>[
        ProvisioningKind.wifi,
        ProvisioningKind.bluetooth,
      ],
      _ => null,
    };
    if (kinds == null) {
      return const Failure(InvalidOperation('trust_provisioning_invalid'));
    }
    final transport = _transport(context, required: false);
    if (transport is Failure) {
      return Failure(transport.errorOrNull!);
    }
    final result = await _client.requestProvisioning(
      deviceId: (id as Success<String>).value,
      kinds: kinds,
      transport: (transport as Success<PairingTransport?>).value,
    );
    return _view(result);
  }
}

final class TrustedProvisionApplyOperation implements IControlOperation {
  const TrustedProvisionApplyOperation(this._client);

  final TrustedDevicesClient _client;

  static const _descriptor = ControlActionDescriptor(
    id: 'provision.apply',
    label: 'Consultar y aplicar el aprovisionamiento',
    arguments: [
      ControlArgumentSchema(
        name: 'provisioning_id',
        label: 'ID del aprovisionamiento',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'device_id',
        label: 'GUID del dispositivo',
        type: ControlArgumentType.string,
        required: true,
      ),
    ],
  );

  @override
  String get module => 'trusted_devices';

  @override
  String get action => 'provision.apply';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final provisioningId = context.arguments.string('provisioning_id');
    if (provisioningId is Failure) return Failure(provisioningId.errorOrNull!);
    final deviceId = context.arguments.string('device_id');
    if (deviceId is Failure) return Failure(deviceId.errorOrNull!);
    final result = await _client.applyProvisioning(
      provisioningId: (provisioningId as Success<String>).value,
      deviceId: (deviceId as Success<String>).value,
    );
    return result.fold(
      onSuccess: (view) => Success(view.toMap()),
      onFailure: Failure.new,
    );
  }
}

final class TrustedProvisionPendingOperation implements IControlOperation {
  const TrustedProvisionPendingOperation(this._client);

  final TrustedDevicesClient _client;

  static const _descriptor = ControlActionDescriptor(
    id: 'provision.pending',
    label: 'Pedidos de aprovisionamiento pendientes',
  );

  @override
  String get module => 'trusted_devices';

  @override
  String get action => 'provision.pending';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final result = await _client.pendingProvisionings();
    return result.fold(
      onSuccess: (items) => Success(<String, dynamic>{
        'pending': <Map<String, dynamic>>[
          for (final item in items) item.toMap(),
        ],
      }),
      onFailure: Failure.new,
    );
  }
}

final class TrustedProvisionConfirmOperation implements IControlOperation {
  const TrustedProvisionConfirmOperation(this._client);

  final TrustedDevicesClient _client;

  static const _descriptor = ControlActionDescriptor(
    id: 'provision.confirm',
    label: 'Aprobar y enviar WiFi/BT al peer',
    arguments: [
      ControlArgumentSchema(
        name: 'provisioning_id',
        label: 'ID del aprovisionamiento',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'wifi_ssid',
        label: 'SSID WiFi',
        type: ControlArgumentType.string,
      ),
      ControlArgumentSchema(
        name: 'wifi_password',
        label: 'Clave WiFi',
        type: ControlArgumentType.string,
      ),
      ControlArgumentSchema(
        name: 'wifi_security',
        label: 'Seguridad WiFi',
        type: ControlArgumentType.string,
        defaultValue: 'wpa-psk',
      ),
      ControlArgumentSchema(
        name: 'wifi_hidden',
        label: 'Red oculta',
        type: ControlArgumentType.boolean,
        defaultValue: false,
      ),
      ControlArgumentSchema(
        name: 'bluetooth',
        label: 'Compartir Bluetooth local',
        type: ControlArgumentType.boolean,
        defaultValue: false,
      ),
    ],
  );

  @override
  String get module => 'trusted_devices';

  @override
  String get action => 'provision.confirm';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final id = context.arguments.string('provisioning_id');
    if (id is Failure) return Failure(id.errorOrNull!);

    TrustProvisioningWifi? wifi;
    if (context.arguments.contains('wifi_ssid')) {
      final ssid = context.arguments.string('wifi_ssid');
      if (ssid is Failure) return Failure(ssid.errorOrNull!);
      final password = context.arguments.contains('wifi_password')
          ? context.arguments.string('wifi_password')
          : const Success<String>('');
      if (password is Failure) return Failure(password.errorOrNull!);
      final security = context.arguments.string(
        'wifi_security',
        fallback: 'wpa-psk',
      );
      if (security is Failure) return Failure(security.errorOrNull!);
      final hidden = context.arguments.boolean('wifi_hidden');
      if (hidden is Failure) return Failure(hidden.errorOrNull!);
      final ssidValue = (ssid as Success<String>).value.trim();
      final psk = (password as Success<String>).value;
      if (ssidValue.isEmpty) {
        return const Failure(InvalidOperation('trust_provisioning_invalid'));
      }
      wifi = TrustProvisioningWifi(
        ssid: ssidValue,
        security: (security as Success<String>).value,
        psk: psk,
        hidden: (hidden as Success<bool>).value,
      );
    }

    TrustProvisioningBluetooth? bluetooth;
    final wantsBluetooth = context.arguments.boolean('bluetooth');
    if (wantsBluetooth is Failure) return Failure(wantsBluetooth.errorOrNull!);
    if ((wantsBluetooth as Success<bool>).value) {
      final info = await _client.transportInfo();
      if (info is Failure) return Failure(info.errorOrNull!);
      final transport = (info as Success).value;
      final mac = transport.bluetoothAddress;
      if (mac == null || mac.isEmpty) {
        return const Failure(
          InvalidOperation('trust_provisioning_bt_unavailable'),
        );
      }
      bluetooth = TrustProvisioningBluetooth(
        mac: mac,
        channel: transport.bluetoothChannel,
        bridge: transport.bluetoothBridge,
      );
    }

    if (wifi == null && bluetooth == null) {
      return const Failure(InvalidOperation('trust_provisioning_empty'));
    }
    final result = await _client.confirmProvisioning(
      provisioningId: (id as Success<String>).value,
      data: TrustProvisioningData(wifi: wifi, bluetooth: bluetooth),
    );
    return _view(result);
  }
}

final class TrustedProvisionRejectOperation implements IControlOperation {
  const TrustedProvisionRejectOperation(this._client);

  final TrustedDevicesClient _client;

  static const _descriptor = ControlActionDescriptor(
    id: 'provision.reject',
    label: 'Rechazar un pedido de aprovisionamiento',
    arguments: [
      ControlArgumentSchema(
        name: 'provisioning_id',
        label: 'ID del aprovisionamiento',
        type: ControlArgumentType.string,
        required: true,
      ),
    ],
  );

  @override
  String get module => 'trusted_devices';

  @override
  String get action => 'provision.reject';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final id = context.arguments.string('provisioning_id');
    if (id is Failure) return Failure(id.errorOrNull!);
    final result = await _client.rejectProvisioning(
      (id as Success<String>).value,
    );
    return _view(result);
  }
}

Result<Map<String, dynamic>> _view(Result<dynamic> result) {
  return result.fold(
    onSuccess: (view) => Success(<String, dynamic>{
      'view': view is TrustedDevice
          ? view.toMap()
          : view is PairingSessionView
          ? view.toMap()
          : view is ProvisioningRequestView
          ? view.toMap()
          : view is ProvisioningApplyView
          ? view.toMap()
          : view is ProvisioningResponseView
          ? view.toMap()
          : <String, dynamic>{},
    }),
    onFailure: Failure.new,
  );
}

Result<PairingTransport?> _transport(
  ControlOperationContext context, {
  required bool required,
}) {
  if (!context.arguments.contains('transport')) {
    return required
        ? const Failure(InvalidOperation('invalid_argument:transport'))
        : const Success<PairingTransport?>(null);
  }
  final value = context.arguments.string('transport');
  if (value is Failure<String>) return Failure(value.errorOrNull!);
  final transport = PairingTransport.tryParse((value as Success<String>).value);
  if (transport == null) {
    return const Failure(InvalidOperation('invalid_argument:transport'));
  }
  return Success<PairingTransport?>(transport);
}
