import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';

/// A fully built command line, safe to preview and execute.
final class HcxCommand extends Equatable {
  const HcxCommand({
    required this.executable,
    required this.arguments,
    required this.summary,
  });

  final String executable;
  final List<String> arguments;
  final String summary;

  /// Shell-like preview. Arguments are quoted only when they contain spaces.
  String get display => [executable, ...arguments].map(_quote).join(' ');

  static String _quote(String value) {
    if (!value.contains(' ') && !value.contains("'")) return value;
    return "'${value.replaceAll("'", "'\\''")}'";
  }

  @override
  List<Object?> get props => [executable, arguments, summary];
}

/// Versioned tool metadata returned by the environment check.
final class HcxToolInfo extends Equatable {
  const HcxToolInfo({
    required this.version,
    required this.dumpToolVersion,
    required this.convertToolVersion,
  });

  final HcxVersion version;
  final String dumpToolVersion;
  final String convertToolVersion;

  @override
  List<Object?> get props => [version, dumpToolVersion, convertToolVersion];
}
