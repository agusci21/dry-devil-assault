import 'package:dry_devil/integrations/security/i_hotspot_credentials_generator.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/i_hotspot_repository.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/read_hotspot_config_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/read_hotspot_status_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/save_hotspot_config_command.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/set_hotspot_enabled_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/i_hotspot_service.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/read_status/read_hotspot_status_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/read_status/read_hotspot_status_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/regenerate_credentials/regenerate_credentials_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/regenerate_credentials/regenerate_credentials_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_enabled/set_hotspot_enabled_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_enabled/set_hotspot_enabled_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_hidden/set_hotspot_hidden_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_hidden/set_hotspot_hidden_output.dart';

/// `IHotspotService` implementation.
///
/// Owns credential regeneration and the "restart only if it was running"
/// rule; persistence and process control stay in the repository.
final class HotspotService implements IHotspotService {
  HotspotService({
    required IHotspotRepository repository,
    required IHotspotCredentialsGenerator credentialsGenerator,
  }) : _repository = repository,
       _credentialsGenerator = credentialsGenerator;

  final IHotspotRepository _repository;
  final IHotspotCredentialsGenerator _credentialsGenerator;

  @override
  Future<ReadHotspotStatusOutput> readStatus(
    ReadHotspotStatusInput input,
  ) async {
    final result = await _repository.readStatus(const ReadHotspotStatusQuery());
    return result.fold(
      onSuccess: ReadHotspotStatusSuccess.new,
      onFailure: ReadHotspotStatusFailed.new,
    );
  }

  @override
  Future<SetHotspotEnabledOutput> setEnabled(
    SetHotspotEnabledInput input,
  ) async {
    final result = await _repository.setEnabled(
      SetHotspotEnabledQuery(input.enabled),
    );
    return result.fold(
      onSuccess: SetHotspotEnabledSuccess.new,
      onFailure: SetHotspotEnabledFailed.new,
    );
  }

  @override
  Future<RegenerateCredentialsOutput> regenerateCredentials(
    RegenerateCredentialsInput input,
  ) async {
    final statusResult = await _repository.readStatus(
      const ReadHotspotStatusQuery(),
    );
    final status = statusResult.valueOrNull;
    if (status == null) {
      return RegenerateCredentialsFailed(statusResult.errorOrNull!);
    }

    final updated = status.config.copyWith(
      ssid: _credentialsGenerator.generateSsid(),
      password: _credentialsGenerator.generatePassword(),
    );
    final saveResult = await _repository.saveConfig(
      SaveHotspotConfigCommand(updated),
    );
    if (saveResult.isFailure) {
      return RegenerateCredentialsFailed(saveResult.errorOrNull!);
    }

    if (status.running) {
      final stopResult = await _repository.setEnabled(
        const SetHotspotEnabledQuery(false),
      );
      if (stopResult.isFailure) {
        return RegenerateCredentialsFailed(stopResult.errorOrNull!);
      }
      final startResult = await _repository.setEnabled(
        const SetHotspotEnabledQuery(true),
      );
      if (startResult.isFailure) {
        return RegenerateCredentialsFailed(startResult.errorOrNull!);
      }
    }

    return RegenerateCredentialsSuccess(updated);
  }

  @override
  Future<SetHotspotHiddenOutput> setHidden(SetHotspotHiddenInput input) async {
    final configResult = await _repository.readConfig(
      const ReadHotspotConfigQuery(),
    );
    final config = configResult.valueOrNull;
    if (config == null) {
      return SetHotspotHiddenFailed(configResult.errorOrNull!);
    }

    final result = await _repository.saveConfig(
      SaveHotspotConfigCommand(config.copyWith(hidden: input.hidden)),
    );
    return result.fold(
      onSuccess: SetHotspotHiddenSuccess.new,
      onFailure: SetHotspotHiddenFailed.new,
    );
  }
}
