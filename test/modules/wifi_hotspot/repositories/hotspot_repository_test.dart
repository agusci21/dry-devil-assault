import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/hotspot/hotspot_runtime_file.dart';
import 'package:dry_devil/integrations/hotspot/i_hotspot_runtime_file.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/storage/i_hotspot_store.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_status.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/hotspot_repository.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/read_hotspot_config_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/read_hotspot_status_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/save_hotspot_config_command.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/set_hotspot_enabled_query.dart';

const _config = HotspotConfig(
  ssid: 'DryDevil-ABC123',
  password: 'Str0ng!Pass',
  hidden: false,
  channel: 11,
);

const _active = CommandResult(exitCode: 0, stdout: '', stderr: '');
const _inactive = CommandResult(exitCode: 3, stdout: '', stderr: '');

final class _FakeHotspotStore implements IHotspotStore {
  _FakeHotspotStore({
    Map<String, Object?>? storedValues,
    this.readError,
    this.writeError,
  }) : values = storedValues;

  Map<String, Object?>? values;
  Object? readError;
  Object? writeError;
  Map<String, Object?>? lastWritten;
  int writes = 0;

  @override
  Future<Map<String, Object?>?> read() async {
    if (readError != null) throw readError!;
    return values;
  }

  @override
  Future<void> write(Map<String, Object?> next) async {
    writes++;
    if (writeError != null) throw writeError!;
    lastWritten = next;
    values = next;
  }
}

final class _FakeProcessRunner implements IProcessRunner {
  final List<Object?> outcomes = <Object?>[];
  final List<List<String>> calls = <List<String>>[];

  void enqueue(CommandResult result) => outcomes.add(result);

  void enqueueError(Object error) => outcomes.add(error);

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    calls.add(<String>[executable, ...arguments]);
    final outcome = outcomes.isEmpty
        ? const CommandResult(exitCode: 0, stdout: '', stderr: '')
        : outcomes.removeAt(0);
    if (outcome is CommandResult) return outcome;
    throw outcome!;
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) =>
      throw UnimplementedError();
}

final class _FakeRuntimeFile implements IHotspotRuntimeFile {
  Object? error;
  Map<String, String>? values;
  int writes = 0;

  @override
  Future<void> write(Map<String, String> next) async {
    writes++;
    if (error != null) throw error!;
    values = next;
  }
}

HotspotRepository _repository({
  required IHotspotStore store,
  required IProcessRunner runner,
  required IHotspotRuntimeFile runtimeFile,
}) {
  return HotspotRepository(
    store: store,
    processRunner: runner,
    runtimeFile: runtimeFile,
  );
}

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('dry_devil_hotspot_repo');
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  group('HotspotRepository.readConfig', () {
    test('returns defaults when nothing is persisted', () async {
      final repository = _repository(
        store: _FakeHotspotStore(),
        runner: _FakeProcessRunner(),
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readConfig(
        const ReadHotspotConfigQuery(),
      );

      expect(result.valueOrNull, const HotspotConfig());
    });

    test('decodes a persisted document', () async {
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: _FakeProcessRunner(),
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readConfig(
        const ReadHotspotConfigQuery(),
      );

      expect(result.valueOrNull, _config);
    });

    test('normalizes a store failure', () async {
      final repository = _repository(
        store: _FakeHotspotStore(readError: StateError('broken box')),
        runner: _FakeProcessRunner(),
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readConfig(
        const ReadHotspotConfigQuery(),
      );

      expect(result.isFailure, isTrue);
      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, HotspotRepository.configErrorCode);
      expect(error.details, contains('broken box'));
    });
  });

  group('HotspotRepository.saveConfig', () {
    test('persists the map and returns the config', () async {
      final store = _FakeHotspotStore();
      final repository = _repository(
        store: store,
        runner: _FakeProcessRunner(),
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.saveConfig(
        const SaveHotspotConfigCommand(_config),
      );

      expect(result.valueOrNull, _config);
      expect(store.writes, 1);
      expect(store.lastWritten, _config.toMap());
    });

    test('normalizes a write failure', () async {
      final repository = _repository(
        store: _FakeHotspotStore(writeError: StateError('read-only')),
        runner: _FakeProcessRunner(),
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.saveConfig(
        const SaveHotspotConfigCommand(_config),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, HotspotRepository.configErrorCode);
      expect(error.details, contains('read-only'));
    });
  });

  group('HotspotRepository.readStatus', () {
    test('reports a running hotspot and SSH', () async {
      final runner = _FakeProcessRunner()
        ..enqueue(_active)
        ..enqueue(_active)
        ..enqueue(_active);
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readStatus(
        const ReadHotspotStatusQuery(),
      );

      final status = result.valueOrNull!;
      expect(status.running, isTrue);
      expect(status.hasSsh, isTrue);
      expect(status.config, _config);
      expect(runner.calls, <List<String>>[
        <String>[
          'systemctl',
          'is-active',
          '--quiet',
          'dry-devil-hotspot.service',
        ],
        <String>['/usr/local/sbin/dry-devil-hotspot', 'status'],
        <String>['systemctl', 'is-active', '--quiet', 'ssh'],
      ]);
    });

    test('reports an inactive hotspot and no SSH', () async {
      final runner = _FakeProcessRunner()
        ..enqueue(_inactive)
        ..enqueue(_inactive);
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readStatus(
        const ReadHotspotStatusQuery(),
      );

      final status = result.valueOrNull!;
      expect(status.running, isFalse);
      expect(status.hasSsh, isFalse);
      // An inactive systemd verdict short-circuits the runtime probe.
      expect(runner.calls, <List<String>>[
        <String>[
          'systemctl',
          'is-active',
          '--quiet',
          'dry-devil-hotspot.service',
        ],
        <String>['systemctl', 'is-active', '--quiet', 'ssh'],
      ]);
    });

    test('keeps the hotspot running when the probe exits 0', () async {
      final runner = _FakeProcessRunner()
        ..enqueue(_active)
        ..enqueue(const CommandResult(exitCode: 0, stdout: '', stderr: ''))
        ..enqueue(_inactive);
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readStatus(
        const ReadHotspotStatusQuery(),
      );

      expect(result.valueOrNull!.running, isTrue);
      expect(result.valueOrNull!.hasSsh, isFalse);
    });

    test('reports the hotspot stopped when the probe exits 1', () async {
      final runner = _FakeProcessRunner()
        ..enqueue(_active)
        ..enqueue(const CommandResult(exitCode: 1, stdout: '', stderr: ''))
        ..enqueue(_inactive);
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readStatus(
        const ReadHotspotStatusQuery(),
      );

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.running, isFalse);
    });

    test('keeps the systemd verdict when the probe exits 2', () async {
      final runner = _FakeProcessRunner()
        ..enqueue(_active)
        ..enqueue(const CommandResult(exitCode: 2, stdout: '', stderr: ''))
        ..enqueue(_inactive);
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readStatus(
        const ReadHotspotStatusQuery(),
      );

      expect(result.valueOrNull!.running, isTrue);
    });

    test('keeps the systemd verdict when the probe is missing', () async {
      final runner = _FakeProcessRunner()
        ..enqueue(_active)
        ..enqueueError(
          const ProcessException('/usr/local/sbin/dry-devil-hotspot', <String>[
            'status',
          ]),
        )
        ..enqueue(_inactive);
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readStatus(
        const ReadHotspotStatusQuery(),
      );

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.running, isTrue);
    });

    test('fails with stderr details when the hotspot check fails', () async {
      final runner = _FakeProcessRunner()
        ..enqueue(
          const CommandResult(
            exitCode: 1,
            stdout: '',
            stderr: 'No such unit\n',
          ),
        );
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readStatus(
        const ReadHotspotStatusQuery(),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, HotspotRepository.statusErrorCode);
      expect(error.details, 'No such unit');
    });

    test('falls back to the exit code when stderr is empty', () async {
      final runner = _FakeProcessRunner()
        ..enqueue(const CommandResult(exitCode: 4, stdout: '', stderr: ''));
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readStatus(
        const ReadHotspotStatusQuery(),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.details, 'exit_code=4');
    });

    test('normalizes a thrown systemctl error', () async {
      final runner = _FakeProcessRunner()..enqueueError(StateError('boom'));
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readStatus(
        const ReadHotspotStatusQuery(),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, HotspotRepository.statusErrorCode);
      expect(error.details, contains('boom'));
    });

    test('treats an SSH failure as no SSH instead of failing', () async {
      final runner = _FakeProcessRunner()
        ..enqueue(_active)
        ..enqueue(_active)
        ..enqueueError(StateError('ssh unavailable'));
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readStatus(
        const ReadHotspotStatusQuery(),
      );

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.hasSsh, isFalse);
    });

    test('fails when the config cannot be read', () async {
      final repository = _repository(
        store: _FakeHotspotStore(readError: StateError('broken box')),
        runner: _FakeProcessRunner(),
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.readStatus(
        const ReadHotspotStatusQuery(),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, HotspotRepository.statusErrorCode);
      expect(error.details, contains('broken box'));
    });
  });

  group('HotspotRepository.setEnabled', () {
    test('writes the env file with 0600 and restarts the unit', () async {
      final store = _FakeHotspotStore(storedValues: _config.toMap());
      final runner = _FakeProcessRunner()
        ..enqueue(_active)
        ..enqueue(_active)
        ..enqueue(_active)
        ..enqueue(_inactive);
      final path = '${directory.path}/etc/dry-devil/hotspot.env';
      final repository = _repository(
        store: store,
        runner: runner,
        runtimeFile: HotspotRuntimeFile(path: path),
      );

      final result = await repository.setEnabled(
        const SetHotspotEnabledQuery(true),
      );

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.running, isTrue);
      expect(result.valueOrNull!.config.enabled, isTrue);
      expect(runner.calls.first, <String>[
        'systemctl',
        'restart',
        HotspotStatus.unitName,
      ]);
      expect(store.lastWritten, _config.copyWith(enabled: true).toMap());

      final file = File(path);
      expect(
        await file.readAsString(),
        "SSID='DryDevil-ABC123'\n"
        "PASSWORD='Str0ng!Pass'\n"
        "HIDDEN='0'\n"
        "CHANNEL='11'\n"
        "IFACE='wlan0'\n",
      );
      expect(file.statSync().mode & 0x1FF, 0x180);
    });

    test('stops the unit without writing the env file', () async {
      final store = _FakeHotspotStore(
        storedValues: _config.copyWith(enabled: true).toMap(),
      );
      final runtimeFile = _FakeRuntimeFile();
      final runner = _FakeProcessRunner()
        ..enqueue(_active)
        ..enqueue(_inactive)
        ..enqueue(_inactive);
      final repository = _repository(
        store: store,
        runner: runner,
        runtimeFile: runtimeFile,
      );

      final result = await repository.setEnabled(
        const SetHotspotEnabledQuery(false),
      );

      expect(result.valueOrNull!.running, isFalse);
      expect(result.valueOrNull!.config.enabled, isFalse);
      expect(runner.calls.first, <String>[
        'systemctl',
        'stop',
        HotspotStatus.unitName,
      ]);
      expect(runtimeFile.writes, 0);
      expect(store.lastWritten, _config.copyWith(enabled: false).toMap());
    });

    test('fails before starting when the env file cannot be written', () async {
      final runner = _FakeProcessRunner();
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: _FakeRuntimeFile()..error = StateError('disk full'),
      );

      final result = await repository.setEnabled(
        const SetHotspotEnabledQuery(true),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, HotspotRepository.configErrorCode);
      expect(error.details, contains('disk full'));
      expect(runner.calls, isEmpty);
    });

    test('normalizes a chmod failure from the runtime file', () async {
      final runner = _FakeProcessRunner();
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: runner,
        runtimeFile: HotspotRuntimeFile(
          path: '${directory.path}/hotspot.env',
          chmod: (_) async => 1,
        ),
      );

      final result = await repository.setEnabled(
        const SetHotspotEnabledQuery(true),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, HotspotRepository.configErrorCode);
      expect(error.details, contains('chmod 0600 failed'));
      expect(runner.calls, isEmpty);
    });

    test('fails with stderr details when start fails', () async {
      final store = _FakeHotspotStore(storedValues: _config.toMap());
      final runner = _FakeProcessRunner()
        ..enqueue(
          const CommandResult(
            exitCode: 1,
            stdout: '',
            stderr: 'Access denied\n',
          ),
        );
      final repository = _repository(
        store: store,
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.setEnabled(
        const SetHotspotEnabledQuery(true),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, HotspotRepository.toggleErrorCode);
      expect(error.details, 'Access denied');
      expect(store.lastWritten, isNull);
    });

    test('falls back to the exit code when stop fails silently', () async {
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: _FakeProcessRunner()
          ..enqueue(const CommandResult(exitCode: 5, stdout: '', stderr: ' ')),
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.setEnabled(
        const SetHotspotEnabledQuery(false),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.details, 'exit_code=5');
    });

    test('normalizes a thrown systemctl error', () async {
      final repository = _repository(
        store: _FakeHotspotStore(storedValues: _config.toMap()),
        runner: _FakeProcessRunner()..enqueueError(StateError('boom')),
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.setEnabled(
        const SetHotspotEnabledQuery(true),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, HotspotRepository.toggleErrorCode);
      expect(error.details, contains('boom'));
    });

    test('fails when the updated config cannot be persisted', () async {
      final store = _FakeHotspotStore(
        storedValues: _config.toMap(),
        writeError: StateError('read-only'),
      );
      final repository = _repository(
        store: store,
        runner: _FakeProcessRunner()..enqueue(_active),
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.setEnabled(
        const SetHotspotEnabledQuery(true),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, HotspotRepository.configErrorCode);
      expect(error.details, contains('read-only'));
    });

    test('fails before systemctl when the config cannot be read', () async {
      final runner = _FakeProcessRunner();
      final repository = _repository(
        store: _FakeHotspotStore(readError: StateError('broken box')),
        runner: runner,
        runtimeFile: _FakeRuntimeFile(),
      );

      final result = await repository.setEnabled(
        const SetHotspotEnabledQuery(false),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, HotspotRepository.configErrorCode);
      expect(runner.calls, isEmpty);
    });
  });
}
