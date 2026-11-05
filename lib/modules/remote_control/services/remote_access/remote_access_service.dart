import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/security/i_token_generator.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/i_remote_access_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/query/read_remote_access_query.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/query/save_remote_access_command.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/i_remote_access_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_output.dart';

/// `IRemoteAccessService` implementation.
///
/// Validates the listener ports and owns token regeneration. Persistence and
/// parsing stay in [IRemoteAccessRepository].
final class RemoteAccessService implements IRemoteAccessService {
  RemoteAccessService({
    required IRemoteAccessRepository repository,
    required ITokenGenerator tokenGenerator,
  }) : _repository = repository,
       _tokenGenerator = tokenGenerator;

  final IRemoteAccessRepository _repository;
  final ITokenGenerator _tokenGenerator;

  @override
  Future<ReadRemoteAccessOutput> read(ReadRemoteAccessInput input) async {
    final result = await _repository.read(const ReadRemoteAccessQuery());
    return result.fold(
      onSuccess: ReadRemoteAccessSuccess.new,
      onFailure: ReadRemoteAccessFailed.new,
    );
  }

  @override
  Future<SetRemoteAccessOutput> set(SetRemoteAccessInput input) async {
    final config = input.config;
    if (config.httpPort < 1 || config.httpPort > 65535) {
      return const SetRemoteAccessFailed(
        InvalidOperation('invalid_remote_http_port'),
      );
    }
    if (config.httpsPort < 1 || config.httpsPort > 65535) {
      return const SetRemoteAccessFailed(
        InvalidOperation('invalid_remote_https_port'),
      );
    }
    if (config.httpPort == config.httpsPort) {
      return const SetRemoteAccessFailed(
        InvalidOperation('remote_ports_must_differ'),
      );
    }

    final result = await _repository.save(SaveRemoteAccessCommand(config));
    return result.fold(
      onSuccess: (_) => SetRemoteAccessSuccess(config: config, persisted: true),
      onFailure: SetRemoteAccessFailed.new,
    );
  }

  @override
  Future<RegenerateTokenOutput> regenerateToken(
    RegenerateTokenInput input,
  ) async {
    final readResult = await _repository.read(const ReadRemoteAccessQuery());
    switch (readResult) {
      case Failure(:final error):
        return RegenerateTokenFailed(error);
      case Success(:final value):
        final updated = value.copyWith(token: _tokenGenerator.generate());
        final saveResult = await _repository.save(
          SaveRemoteAccessCommand(updated),
        );
        return saveResult.fold(
          onSuccess: (_) => RegenerateTokenSuccess(updated),
          onFailure: RegenerateTokenFailed.new,
        );
    }
  }
}
