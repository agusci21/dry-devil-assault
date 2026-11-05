import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/security/i_hotspot_credentials_generator.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_status.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/i_hotspot_repository.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/read_hotspot_config_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/read_hotspot_status_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/save_hotspot_config_command.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/set_hotspot_enabled_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/hotspot_service.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/read_status/read_hotspot_status_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/read_status/read_hotspot_status_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/regenerate_credentials/regenerate_credentials_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/regenerate_credentials/regenerate_credentials_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_enabled/set_hotspot_enabled_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_enabled/set_hotspot_enabled_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_hidden/set_hotspot_hidden_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_hidden/set_hotspot_hidden_output.dart';

const _config = HotspotConfig(
  ssid: 'DryDevil-OLD001',
  password: 'OldPassword1!',
  hidden: true,
  channel: 6,
);

const _runningStatus = HotspotStatus(
  running: true,
  config: _config,
  hasSsh: true,
);

const _stoppedStatus = HotspotStatus(running: false, config: _config);

final class _FakeHotspotRepository implements IHotspotRepository {
  _FakeHotspotRepository({
    this.configResult,
    this.saveResult,
    this.statusResult,
    List<Result<HotspotStatus>>? setEnabledResults,
  }) : setEnabledResults = setEnabledResults ?? <Result<HotspotStatus>>[];

  Result<HotspotConfig>? configResult;
  Result<HotspotConfig>? saveResult;
  Result<HotspotStatus>? statusResult;
  final List<Result<HotspotStatus>> setEnabledResults;

  int readConfigCalls = 0;
  int readStatusCalls = 0;
  final List<SaveHotspotConfigCommand> saves = <SaveHotspotConfigCommand>[];
  final List<SetHotspotEnabledQuery> enabledQueries =
      <SetHotspotEnabledQuery>[];

  @override
  Future<Result<HotspotConfig>> readConfig(ReadHotspotConfigQuery query) async {
    readConfigCalls++;
    return configResult!;
  }

  @override
  Future<Result<HotspotConfig>> saveConfig(
    SaveHotspotConfigCommand command,
  ) async {
    saves.add(command);
    return saveResult ?? Success<HotspotConfig>(command.config);
  }

  @override
  Future<Result<HotspotStatus>> readStatus(ReadHotspotStatusQuery query) async {
    readStatusCalls++;
    return statusResult!;
  }

  @override
  Future<Result<HotspotStatus>> setEnabled(SetHotspotEnabledQuery query) async {
    enabledQueries.add(query);
    if (setEnabledResults.isEmpty) {
      throw StateError('unexpected setEnabled call');
    }
    return setEnabledResults.removeAt(0);
  }
}

final class _FakeCredentialsGenerator implements IHotspotCredentialsGenerator {
  int ssidCalls = 0;
  int passwordCalls = 0;

  @override
  String generateSsid() {
    ssidCalls++;
    return 'DryDevil-FAKE01';
  }

  @override
  String generatePassword() {
    passwordCalls++;
    return 'FakePassword1!';
  }
}

HotspotService _service(
  _FakeHotspotRepository repository, {
  _FakeCredentialsGenerator? generator,
}) {
  return HotspotService(
    repository: repository,
    credentialsGenerator: generator ?? _FakeCredentialsGenerator(),
  );
}

void main() {
  group('HotspotService.readStatus', () {
    test('maps a successful repository result', () async {
      final repository = _FakeHotspotRepository(
        statusResult: const Success<HotspotStatus>(_runningStatus),
      );
      final service = _service(repository);

      final output = await service.readStatus(const ReadHotspotStatusInput());

      expect(output, isA<ReadHotspotStatusSuccess>());
      expect((output as ReadHotspotStatusSuccess).status, same(_runningStatus));
      expect(repository.readStatusCalls, 1);
    });

    test('maps a normalized repository failure', () async {
      const error = CouldNotExecute(
        'hotspot_status_failed',
        details: 'systemctl denied',
      );
      final service = _service(
        _FakeHotspotRepository(
          statusResult: const Failure<HotspotStatus>(error),
        ),
      );

      final output = await service.readStatus(const ReadHotspotStatusInput());

      expect(output, isA<ReadHotspotStatusFailed>());
      expect((output as ReadHotspotStatusFailed).error, same(error));
    });
  });

  group('HotspotService.setEnabled', () {
    test('forwards enabled: true and returns the resulting status', () async {
      final repository = _FakeHotspotRepository(
        setEnabledResults: <Result<HotspotStatus>>[
          const Success<HotspotStatus>(_runningStatus),
        ],
      );
      final service = _service(repository);

      final output = await service.setEnabled(
        const SetHotspotEnabledInput(true),
      );

      expect(output, isA<SetHotspotEnabledSuccess>());
      expect((output as SetHotspotEnabledSuccess).status, same(_runningStatus));
      expect(repository.enabledQueries.single.enabled, isTrue);
    });

    test('forwards enabled: false and normalizes failures', () async {
      const error = UnexpectedError('systemctl unavailable');
      final repository = _FakeHotspotRepository(
        setEnabledResults: <Result<HotspotStatus>>[
          const Failure<HotspotStatus>(error),
        ],
      );
      final service = _service(repository);

      final output = await service.setEnabled(
        const SetHotspotEnabledInput(false),
      );

      expect(output, isA<SetHotspotEnabledFailed>());
      expect((output as SetHotspotEnabledFailed).error, same(error));
      expect(repository.enabledQueries.single.enabled, isFalse);
    });
  });

  group('HotspotService.regenerateCredentials', () {
    test('generates and persists fresh credentials', () async {
      final repository = _FakeHotspotRepository(
        statusResult: const Success<HotspotStatus>(_stoppedStatus),
      );
      final generator = _FakeCredentialsGenerator();
      final service = _service(repository, generator: generator);

      final output = await service.regenerateCredentials(
        const RegenerateCredentialsInput(),
      );

      final saved = repository.saves.single.config;
      expect(output, isA<RegenerateCredentialsSuccess>());
      expect((output as RegenerateCredentialsSuccess).config, saved);
      expect(saved.ssid, 'DryDevil-FAKE01');
      expect(saved.password, 'FakePassword1!');
      expect(saved.hidden, isTrue);
      expect(saved.channel, 6);
      expect(generator.ssidCalls, 1);
      expect(generator.passwordCalls, 1);
      expect(repository.enabledQueries, isEmpty);
    });

    test('restarts the hotspot when it was running', () async {
      final repository = _FakeHotspotRepository(
        statusResult: const Success<HotspotStatus>(_runningStatus),
        setEnabledResults: <Result<HotspotStatus>>[
          const Success<HotspotStatus>(_stoppedStatus),
          const Success<HotspotStatus>(_runningStatus),
        ],
      );
      final service = _service(repository);

      final output = await service.regenerateCredentials(
        const RegenerateCredentialsInput(),
      );

      expect(output, isA<RegenerateCredentialsSuccess>());
      expect(repository.enabledQueries.map((query) => query.enabled), <bool>[
        false,
        true,
      ]);
    });

    test('fails when the current status cannot be read', () async {
      const error = CouldNotExecute('hotspot_status_failed');
      final repository = _FakeHotspotRepository(
        statusResult: const Failure<HotspotStatus>(error),
      );
      final service = _service(repository);

      final output = await service.regenerateCredentials(
        const RegenerateCredentialsInput(),
      );

      expect(output, isA<RegenerateCredentialsFailed>());
      expect((output as RegenerateCredentialsFailed).error, same(error));
      expect(repository.saves, isEmpty);
    });

    test('fails when the new credentials cannot be persisted', () async {
      const error = CouldNotExecute('hotspot_config_failed');
      final repository = _FakeHotspotRepository(
        statusResult: const Success<HotspotStatus>(_runningStatus),
        saveResult: const Failure<HotspotConfig>(error),
      );
      final service = _service(repository);

      final output = await service.regenerateCredentials(
        const RegenerateCredentialsInput(),
      );

      expect(output, isA<RegenerateCredentialsFailed>());
      expect((output as RegenerateCredentialsFailed).error, same(error));
      expect(repository.enabledQueries, isEmpty);
    });

    test('fails when stopping the previous instance fails', () async {
      const error = CouldNotExecute('hotspot_toggle_failed');
      final repository = _FakeHotspotRepository(
        statusResult: const Success<HotspotStatus>(_runningStatus),
        setEnabledResults: <Result<HotspotStatus>>[
          const Failure<HotspotStatus>(error),
        ],
      );
      final service = _service(repository);

      final output = await service.regenerateCredentials(
        const RegenerateCredentialsInput(),
      );

      expect(output, isA<RegenerateCredentialsFailed>());
      expect((output as RegenerateCredentialsFailed).error, same(error));
      expect(repository.enabledQueries, hasLength(1));
    });

    test('fails when restarting fails', () async {
      const error = CouldNotExecute('hotspot_toggle_failed');
      final repository = _FakeHotspotRepository(
        statusResult: const Success<HotspotStatus>(_runningStatus),
        setEnabledResults: <Result<HotspotStatus>>[
          const Success<HotspotStatus>(_stoppedStatus),
          const Failure<HotspotStatus>(error),
        ],
      );
      final service = _service(repository);

      final output = await service.regenerateCredentials(
        const RegenerateCredentialsInput(),
      );

      expect(output, isA<RegenerateCredentialsFailed>());
      expect((output as RegenerateCredentialsFailed).error, same(error));
      expect(repository.enabledQueries, hasLength(2));
    });
  });

  group('HotspotService.setHidden', () {
    test('persists the hidden flag and returns the updated config', () async {
      final repository = _FakeHotspotRepository(
        configResult: const Success<HotspotConfig>(_config),
      );
      final service = _service(repository);

      final output = await service.setHidden(
        const SetHotspotHiddenInput(false),
      );

      expect(output, isA<SetHotspotHiddenSuccess>());
      final saved = (output as SetHotspotHiddenSuccess).config;
      expect(saved.hidden, isFalse);
      expect(saved.ssid, _config.ssid);
      expect(repository.saves.single.config, saved);
      expect(repository.readConfigCalls, 1);
    });

    test('normalizes a config read failure', () async {
      const error = NotFound('hotspot_config_missing');
      final repository = _FakeHotspotRepository(
        configResult: const Failure<HotspotConfig>(error),
      );
      final service = _service(repository);

      final output = await service.setHidden(const SetHotspotHiddenInput(true));

      expect(output, isA<SetHotspotHiddenFailed>());
      expect((output as SetHotspotHiddenFailed).error, same(error));
      expect(repository.saves, isEmpty);
    });

    test('normalizes a config save failure', () async {
      const error = UnexpectedError('hive closed');
      final repository = _FakeHotspotRepository(
        configResult: const Success<HotspotConfig>(_config),
        saveResult: const Failure<HotspotConfig>(error),
      );
      final service = _service(repository);

      final output = await service.setHidden(
        const SetHotspotHiddenInput(false),
      );

      expect(output, isA<SetHotspotHiddenFailed>());
      expect((output as SetHotspotHiddenFailed).error, same(error));
    });
  });
}
