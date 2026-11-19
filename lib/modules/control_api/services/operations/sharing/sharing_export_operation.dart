import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/i_export_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/input_output/export_bundle/export_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/input_output/export_bundle/export_bundle_output.dart';

/// `sharing.export`: empaqueta una captura o un job en un `.ddshare`.
///
/// La selección, el manifest, el cipher y la escritura quedan en
/// `IExportBundleUseCase`; la operación solo traduce argumentos y resultado.
/// La contraseña nunca se refleja en el output ni en el descriptor.
final class SharingExportOperation implements IControlOperation {
  SharingExportOperation(this._useCase);

  final IExportBundleUseCase _useCase;

  /// Marca de cancelación; se consume al inicio del próximo `execute`.
  bool _cancelled = false;

  static const _descriptor = ControlActionDescriptor(
    id: 'export',
    label: 'Exportar paquete',
    arguments: [
      ControlArgumentSchema(
        name: 'source',
        label: 'Origen',
        type: ControlArgumentType.enumeration,
        required: true,
        choices: ['handshake', 'hashcat'],
      ),
      ControlArgumentSchema(
        name: 'id',
        label: 'Identificador',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'includeCaptures',
        label: 'Incluir capturas',
        type: ControlArgumentType.boolean,
        defaultValue: false,
      ),
      ControlArgumentSchema(
        name: 'encrypt',
        label: 'Cifrar',
        type: ControlArgumentType.boolean,
        defaultValue: true,
      ),
      ControlArgumentSchema(
        name: 'passphrase',
        label: 'Contraseña',
        type: ControlArgumentType.string,
      ),
      ControlArgumentSchema(
        name: 'note',
        label: 'Nota del operador',
        type: ControlArgumentType.string,
      ),
      ControlArgumentSchema(
        name: 'scopeNote',
        label: 'Alcance autorizado',
        type: ControlArgumentType.string,
      ),
    ],
  );

  @override
  String get module => 'sharing';

  @override
  String get action => 'export';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Marca la intención de cancelar; el IO en curso no se interrumpe.
  @override
  void cancel() {
    _cancelled = true;
  }

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    if (_cancelled) {
      _cancelled = false;
      return const Failure(InvalidOperation('cancelled'));
    }

    final sourceResult = context.arguments.string('source');
    if (sourceResult is Failure<String>) return Failure(sourceResult.error);
    final source = _source((sourceResult as Success<String>).value);
    if (source == null) {
      return const Failure(InvalidOperation('invalid_argument:source'));
    }

    final idResult = context.arguments.string('id');
    if (idResult is Failure<String>) return Failure(idResult.error);

    final includeCaptures = context.arguments.boolean('includeCaptures');
    if (includeCaptures is Failure<bool>) return Failure(includeCaptures.error);

    final encrypt = context.arguments.boolean('encrypt', fallback: true);
    if (encrypt is Failure<bool>) return Failure(encrypt.error);

    final passphrase = _optionalString(context.arguments, 'passphrase');
    if (passphrase is Failure<String?>) return Failure(passphrase.error);
    final note = _optionalString(context.arguments, 'note');
    if (note is Failure<String?>) return Failure(note.error);
    final scopeNote = _optionalString(context.arguments, 'scopeNote');
    if (scopeNote is Failure<String?>) return Failure(scopeNote.error);

    final output = await _useCase.execute(
      ExportBundleInput(
        source: source,
        id: (idResult as Success<String>).value,
        includeCaptures: (includeCaptures as Success<bool>).value,
        encrypt: (encrypt as Success<bool>).value,
        passphrase: (passphrase as Success<String?>).value,
        note: (note as Success<String?>).value,
        scopeNote: (scopeNote as Success<String?>).value,
      ),
    );
    // La cancelación durante el IO solo se consume para la próxima ejecución.
    _cancelled = false;

    return switch (output) {
      ExportBundleSuccess(
        :final bundle,
        :final path,
        :final capturesCount,
        :final resultsCount,
      ) =>
        Success({
          'bundle': bundle.toMap(),
          'path': path,
          'capturesCount': capturesCount,
          'resultsCount': resultsCount,
        }),
      ExportBundleFailed(:final error) => Failure(error),
    };
  }

  SharingExportSource? _source(String raw) {
    final value = raw.trim().toLowerCase();
    for (final source in SharingExportSource.values) {
      if (source.name == value) return source;
    }
    return null;
  }
}

/// Lee un argumento opcional sin convertirlo en obligatorio; ausente es `null`.
Result<String?> _optionalString(ControlArguments arguments, String name) {
  if (!arguments.contains(name)) return const Success(null);
  final result = arguments.string(name);
  return switch (result) {
    Success(:final value) => Success(value),
    Failure(:final error) => Failure(error),
  };
}
