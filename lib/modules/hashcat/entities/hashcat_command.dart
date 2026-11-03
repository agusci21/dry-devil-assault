import 'package:equatable/equatable.dart';

/// Orden de hashcat lista para ejecutar o previsualizar.
final class HashcatCommand extends Equatable {
  const HashcatCommand({
    required this.executable,
    required this.arguments,
    this.workingDirectory,
  });

  final String executable;
  final List<String> arguments;
  final String? workingDirectory;

  /// Línea legible con quoting simple (comillas simples para argumentos con
  /// espacios o comillas).
  String get preview => [executable, ...arguments].map(_quote).join(' ');

  Map<String, dynamic> toMap() {
    return {
      'executable': executable,
      'arguments': arguments,
      'workingDirectory': workingDirectory,
    };
  }

  static HashcatCommand? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final map = {for (final entry in raw.entries) '${entry.key}': entry.value};
    final executable = map['executable']?.toString().trim() ?? '';
    if (executable.isEmpty) return null;
    final arguments = <String>[];
    final rawArguments = map['arguments'];
    if (rawArguments is List) {
      for (final argument in rawArguments) {
        arguments.add(argument?.toString() ?? '');
      }
    }
    final workdir = map['workingDirectory']?.toString().trim();
    return HashcatCommand(
      executable: executable,
      arguments: arguments,
      workingDirectory: workdir == null || workdir.isEmpty ? null : workdir,
    );
  }

  @override
  List<Object?> get props => [
    executable,
    arguments.join('|'),
    workingDirectory,
  ];
}

String _quote(String value) {
  if (value.isEmpty) return "''";
  final needsQuotes =
      value.contains(RegExp(r'\s')) ||
      value.contains("'") ||
      value.contains('"');
  if (!needsQuotes) return value;
  return "'${value.replaceAll("'", "'\\''")}'";
}
