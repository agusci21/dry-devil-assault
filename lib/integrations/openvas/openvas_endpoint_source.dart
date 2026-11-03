import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/openvas/i_openvas_endpoint_source.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_endpoint.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';

/// [IOpenVasEndpointSource] sobre la caja de ajustes de la aplicación.
///
/// Reutiliza el documento de `AppSettings` para no abrir una caja Hive propia:
/// el endpoint es un ajuste del operador. Los fallos de lectura/escritura se
/// normalizan a [CouldNotExecute]; nunca se propaga una excepción.
final class OpenVasEndpointSource implements IOpenVasEndpointSource {
  OpenVasEndpointSource({required ISettingsStore store}) : _store = store;

  final ISettingsStore _store;

  @override
  Future<Result<OpenVasEndpoint?>> read() async {
    try {
      final values = await _store.read();
      if (values == null) {
        return const Success<OpenVasEndpoint?>(null);
      }
      return Success(AppSettings.fromMap(values).openvasEndpoint);
    } catch (error) {
      return Failure(
        CouldNotExecute('openvas_endpoint_read_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<void>> save(OpenVasEndpoint? endpoint) async {
    try {
      final values = await _store.read();
      final current = AppSettings.fromMap(values);
      final updated = endpoint == null
          ? current.copyWith(clearOpenvasEndpoint: true)
          : current.copyWith(openvasEndpoint: endpoint);
      await _store.write(updated.toMap());
      return const Success<void>(null);
    } catch (error) {
      return Failure(
        CouldNotExecute('openvas_endpoint_save_failed', details: '$error'),
      );
    }
  }
}
