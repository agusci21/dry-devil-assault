import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_bettercap_store.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_draft_codec.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/i_bettercap_settings_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/query/read_draft_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/query/save_draft_query.dart';

/// Implementación de [IBettercapSettingsRepository] sobre [IBettercapStore].
///
/// El saneado lo define [BettercapDraftCodec]; además se eliminan por defensa
/// claves sensibles antes de escribir. Un documento ausente, corrupto o con
/// versión desconocida devuelve [Success] con los defaults, no un fallo.
final class BettercapSettingsRepository
    implements IBettercapSettingsRepository {
  BettercapSettingsRepository({
    required IBettercapStore store,
    IAppLogger? logger,
  }) : _store = store,
       _logger = logger ?? const NoopAppLogger();

  /// Claves que jamás deben llegar a la caja de settings.
  static const Set<String> blockedKeys = <String>{
    'labmode',
    'lab_mode',
    'consent',
    'targets',
    'target',
    'password',
    'passwd',
    'username',
    'credentials',
    'secret',
    'token',
  };

  final IBettercapStore _store;
  final IAppLogger _logger;

  @override
  Future<Result<BettercapPlanDraft>> loadDraft([
    ReadBettercapDraftQuery query = const ReadBettercapDraftQuery(),
  ]) async {
    try {
      final raw = await _store.readSettings();
      if (raw == null) {
        _logger.warning(
          'bettercap.settings_missing',
          'No hay plan guardado; se usan los valores por defecto.',
        );
        return const Success<BettercapPlanDraft>(BettercapPlanDraft());
      }

      final draft = BettercapDraftCodec.decode(raw);
      if (draft == null) {
        _logger.warning(
          'bettercap.settings_corrupt',
          'Plan guardado corrupto; se usan los valores por defecto.',
        );
        return const Success<BettercapPlanDraft>(BettercapPlanDraft());
      }
      return Success(draft);
    } catch (error) {
      return _failure(
        'bettercap.settings_load_failed',
        const GenericError(),
        details: '$error',
      );
    }
  }

  @override
  Future<Result<void>> saveDraft(SaveBettercapDraftQuery query) async {
    try {
      // `BettercapDraftCodec.encode` no puede devolver `null`: si en el futuro
      // cambiara su firma, se persistirían los defaults del borrador.
      final encoded = BettercapDraftCodec.encode(query.draft);
      final document = <String, Object?>{
        ...encoded,
        'schema_version': BettercapDraftCodec.schemaVersion,
      };
      await _store.writeSettings(_sanitize(document));
      _logger.info('bettercap.settings_saved', 'Último plan guardado.');
      return const Success<void>(null);
    } catch (error) {
      return _failure(
        'bettercap.settings_save_failed',
        const GenericError(),
        details: '$error',
      );
    }
  }

  /// Copia el documento descartando claves sensibles a cualquier profundidad.
  Map<String, dynamic> _sanitize(Map<String, Object?> source) {
    final result = <String, dynamic>{};
    for (final entry in source.entries) {
      if (blockedKeys.contains(entry.key.toLowerCase())) continue;
      result[entry.key] = _sanitizeValue(entry.value);
    }
    return result;
  }

  Object? _sanitizeValue(Object? value) {
    if (value is Map) {
      final result = <String, dynamic>{};
      for (final entry in value.entries) {
        final key = entry.key.toString();
        if (blockedKeys.contains(key.toLowerCase())) continue;
        result[key] = _sanitizeValue(entry.value);
      }
      return result;
    }
    if (value is List) {
      return <Object?>[for (final item in value) _sanitizeValue(item)];
    }
    return value;
  }

  Failure<T> _failure<T>(String event, AppError error, {String? details}) {
    _logger.error(
      event,
      error.message,
      data: <String, Object?>{'code': error.code, 'details': ?details},
    );
    return Failure<T>(error);
  }
}
