import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/security/i_token_generator.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/services/provisioning/i_remote_provisioning_service.dart';
import 'package:dry_devil/modules/remote_control/services/provisioning/input_output/provision_remote/provision_remote_input.dart';
import 'package:dry_devil/modules/remote_control/services/provisioning/input_output/provision_remote/provision_remote_output.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';

/// Aprovisiona la API por WiFi directamente sobre [ISettingsStore].
///
/// Reproduce la misma caja Hive que usa la app y el daemon de control, pero sin
/// depender de Flutter ni de la UI. Nunca lanza excepciones: todo fallo se
/// devuelve como [ProvisionRemoteFailed] con un [AppError] normalizado.
final class RemoteProvisioningService implements IRemoteProvisioningService {
  RemoteProvisioningService({
    required ISettingsStore store,
    required ITokenGenerator tokenGenerator,
  }) : _store = store,
       _tokenGenerator = tokenGenerator;

  final ISettingsStore _store;
  final ITokenGenerator _tokenGenerator;

  @override
  Future<ProvisionRemoteOutput> provision(ProvisionRemoteInput input) async {
    final Map<String, Object?>? raw;
    try {
      raw = await _store.read();
    } catch (error) {
      return ProvisionRemoteFailed(
        CouldNotExecute('remote_provision_failed', details: 'read: $error'),
      );
    }

    final settings = AppSettings.fromMap(raw);
    final requested = input.enabled;
    if (requested == null) {
      return ProvisionRemoteSuccess(
        config: RemoteAccessConfig.fromSettings(settings),
        tokenGenerated: false,
      );
    }

    var token = settings.remoteApiToken;
    var tokenGenerated = false;

    if (requested && token.trim().isEmpty) {
      token = _tokenGenerator.generate();
      tokenGenerated = true;
    }

    final updated = settings.copyWith(
      remoteApiEnabled: requested,
      remoteAuthEnabled: true,
      remoteApiToken: token,
      remoteHttpPort: AppSettings.defaultRemoteHttpPort,
      remoteHttpsPort: AppSettings.defaultRemoteHttpsPort,
    );

    try {
      await _store.write(updated.toMap());
    } catch (error) {
      return ProvisionRemoteFailed(
        CouldNotExecute('remote_provision_failed', details: 'write: $error'),
      );
    }

    return ProvisionRemoteSuccess(
      config: RemoteAccessConfig.fromSettings(updated),
      tokenGenerated: tokenGenerated,
    );
  }
}
