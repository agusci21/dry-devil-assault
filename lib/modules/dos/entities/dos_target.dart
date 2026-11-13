import 'package:equatable/equatable.dart';

/// Normalized target of a DoS technique.
///
/// Not every technique uses all fields: transport/resource techniques only need
/// a host, HTTP techniques add port/path, and wireless techniques use the
/// interface instead. Keeping the value object separate avoids magic strings in
/// the UI and the builders.
final class DosTarget extends Equatable {
  const DosTarget({required this.host, this.port, this.path});

  final String host;
  final int? port;
  final String? path;

  bool get hasPort => port != null;

  String get authority => port == null ? host : '$host:$port';

  String? get httpUrl {
    final value = port;
    if (value == null) return null;
    final normalizedPath = (path == null || path!.isEmpty) ? '/' : path!;
    return 'http://$host:$value$normalizedPath';
  }

  DosTarget copyWith({String? host, int? port, String? path}) {
    return DosTarget(
      host: host ?? this.host,
      port: port ?? this.port,
      path: path ?? this.path,
    );
  }

  @override
  List<Object?> get props => [host, port, path];
}
