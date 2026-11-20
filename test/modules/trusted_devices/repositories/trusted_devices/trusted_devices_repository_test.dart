// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_trusted_devices_store.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/query/trusted_device_queries.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/trusted_devices_repository.dart';

const String _fingerprint =
    'aa11bb22cc33dd44ee55ff6600778899aabbccddeeff00112233445566778899';

final class _FakeTrustedDevicesStore implements ITrustedDevicesStore {
  final Map<String, Map<String, dynamic>> documents = {};
  Object? readError;
  Object? readAllError;
  Object? writeError;
  Object? deleteError;

  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    if (writeError != null) throw writeError!;
    documents[key] = Map<String, dynamic>.of(value);
  }

  @override
  Future<Map<String, dynamic>?> read(String key) async {
    if (readError != null) throw readError!;
    final document = documents[key];
    return document == null ? null : Map<String, dynamic>.of(document);
  }

  @override
  Future<List<Map<String, dynamic>>> readAll() async {
    if (readAllError != null) throw readAllError!;
    return [for (final document in documents.values) Map.of(document)];
  }

  @override
  Future<void> delete(String key) async {
    if (deleteError != null) throw deleteError!;
    documents.remove(key);
  }
}

final class _RecordingLogger extends IAppLogger {
  final List<String> events = [];
  final List<Map<String, Object?>> payloads = [];

  @override
  AppLogLevel get minLevel => AppLogLevel.debug;

  @override
  void log(
    AppLogLevel level,
    String event,
    String message, {
    Map<String, Object?> data = const {},
  }) {
    events.add(event);
    payloads.add(data);
  }

  @override
  Future<void> flush() async {}

  @override
  Future<void> close() async {}
}

TrustedDevice _device(
  String deviceId, {
  String label = 'Equipo',
  DateTime? lastSeenAt,
}) => TrustedDevice(
  id: 'local-$deviceId',
  deviceId: deviceId,
  label: label,
  fingerprint: _fingerprint,
  transport: TrustTransport.http,
  pairedAt: DateTime.utc(2026, 1, 1),
  lastSeenAt: lastSeenAt ?? DateTime.utc(2026, 1, 2),
);

void main() {
  late _FakeTrustedDevicesStore store;
  late TrustedDevicesRepository repository;

  setUp(() {
    store = _FakeTrustedDevicesStore();
    repository = TrustedDevicesRepository(store: store);
  });

  test('saves, lists and finds a device by deviceId', () async {
    final device = _device('peer-1', label: 'Portátil');

    final saved = await repository.save(
      SaveTrustedDeviceCommand(device: device),
    );
    expect(saved, isA<Success<bool>>());
    expect((saved as Success<bool>).value, isTrue);

    final all = await repository.findAll(const FindAllTrustedDevicesQuery());
    expect((all as Success<List<TrustedDevice>>).value, [device]);

    final found = await repository.findByDeviceId(
      const FindTrustedDeviceQuery(deviceId: 'peer-1'),
    );
    expect((found as Success<TrustedDevice?>).value, device);
  });

  test('upserts by deviceId instead of duplicating', () async {
    await repository.save(
      SaveTrustedDeviceCommand(device: _device('peer-1', label: 'Viejo')),
    );
    await repository.save(
      SaveTrustedDeviceCommand(
        device: _device(
          'peer-1',
          label: 'Nuevo',
          lastSeenAt: DateTime.utc(2026, 1, 3),
        ),
      ),
    );

    expect(store.documents, hasLength(1));

    final all = await repository.findAll(const FindAllTrustedDevicesQuery());
    final devices = (all as Success<List<TrustedDevice>>).value;
    expect(devices, hasLength(1));
    expect(devices.single.label, 'Nuevo');
  });

  test(
    'ignores corrupt documents and sorts by lastSeen desc then label',
    () async {
      final logger = _RecordingLogger();
      repository = TrustedDevicesRepository(store: store, logger: logger);

      store.documents['corrupt'] = <String, dynamic>{'device_id': 'broken'};
      store.documents['peer-b'] = _device(
        'peer-b',
        label: 'Beta',
        lastSeenAt: DateTime.utc(2026, 1, 3),
      ).toMap();
      store.documents['peer-a'] = _device(
        'peer-a',
        label: 'Alfa',
        lastSeenAt: DateTime.utc(2026, 1, 3),
      ).toMap();
      store.documents['peer-c'] = _device(
        'peer-c',
        label: 'Zeta',
        lastSeenAt: DateTime.utc(2026, 1, 2),
      ).toMap();

      final result = await repository.findAll(
        const FindAllTrustedDevicesQuery(),
      );
      final devices = (result as Success<List<TrustedDevice>>).value;

      expect(
        [for (final device in devices) device.deviceId],
        ['peer-a', 'peer-b', 'peer-c'],
      );

      final warningIndex = logger.events.indexOf(
        'trusted_devices.devices_corrupt_ignored',
      );
      expect(warningIndex, isNot(-1));
      expect(logger.payloads[warningIndex]['corrupt'], 1);
    },
  );

  test(
    'findByDeviceId returns null when missing and fails when corrupt',
    () async {
      final missing = await repository.findByDeviceId(
        const FindTrustedDeviceQuery(deviceId: 'absent'),
      );
      expect(missing, isA<Success<TrustedDevice?>>());
      expect((missing as Success<TrustedDevice?>).value, isNull);

      store.documents['peer-1'] = <String, dynamic>{'device_id': 'peer-1'};

      final invalid = await repository.findByDeviceId(
        const FindTrustedDeviceQuery(deviceId: 'peer-1'),
      );
      expect(invalid, isA<Failure<TrustedDevice?>>());
      final error = (invalid as Failure<TrustedDevice?>).error;
      expect(error, isA<InvalidOperation>());
      expect(error.code, 'trusted_device_invalid');
    },
  );

  test('deletes a device by deviceId', () async {
    store.documents['peer-1'] = _device('peer-1').toMap();

    final deleted = await repository.delete(
      const DeleteTrustedDeviceCommand(deviceId: 'peer-1'),
    );
    expect((deleted as Success<bool>).value, isTrue);
    expect(store.documents, isEmpty);

    final found = await repository.findByDeviceId(
      const FindTrustedDeviceQuery(deviceId: 'peer-1'),
    );
    expect((found as Success<TrustedDevice?>).value, isNull);
  });

  test('maps store failures to stable codes without throwing', () async {
    store.readAllError = StateError('boom');
    final load = await repository.findAll(const FindAllTrustedDevicesQuery());
    expect(load, isA<Failure<List<TrustedDevice>>>());
    expect(
      (load as Failure<List<TrustedDevice>>).error.code,
      'trusted_devices_load_failed',
    );
    expect(load.error, isA<CouldNotExecute>());

    store.writeError = StateError('boom');
    final save = await repository.save(
      SaveTrustedDeviceCommand(device: _device('peer-1')),
    );
    expect(save, isA<Failure<bool>>());
    expect((save as Failure<bool>).error.code, 'trusted_devices_save_failed');

    store.deleteError = StateError('boom');
    final deleted = await repository.delete(
      const DeleteTrustedDeviceCommand(deviceId: 'peer-1'),
    );
    expect(
      (deleted as Failure<bool>).error.code,
      'trusted_devices_delete_failed',
    );

    store.readError = StateError('boom');
    final found = await repository.findByDeviceId(
      const FindTrustedDeviceQuery(deviceId: 'peer-1'),
    );
    expect(
      (found as Failure<TrustedDevice?>).error.code,
      'trusted_devices_find_failed',
    );
  });
}
