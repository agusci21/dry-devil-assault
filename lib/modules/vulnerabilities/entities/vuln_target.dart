import 'package:equatable/equatable.dart';

/// Objetivo IPv4 de los pasos de detección y explotación.
///
/// Pensado para el selector táctil `DdNumberSpinner`: no lanza excepciones.
/// La validación ocurre en [tryParse] y en [isValid].
final class VulnTarget extends Equatable {
  const VulnTarget(this.octets);

  /// Octetos en orden `a.b.c.d`.
  final List<int> octets;

  /// Valor inicial razonable para el spinner.
  static const VulnTarget defaultTarget = VulnTarget([192, 168, 1, 1]);

  static final RegExp _pattern = RegExp(
    r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$',
  );

  /// Parsea `a.b.c.d`; devuelve `null` si el texto o algún octeto no es válido.
  static VulnTarget? tryParse(String raw) {
    final match = _pattern.firstMatch(raw.trim());
    if (match == null) return null;

    final octets = [
      for (var index = 1; index <= 4; index++) int.parse(match.group(index)!),
    ];
    final target = VulnTarget(octets);
    return target.isValid ? target : null;
  }

  bool get isValid =>
      octets.length == 4 && octets.every((octet) => octet >= 0 && octet <= 255);

  /// Texto que esperan nmap/msf (`192.168.1.1`).
  String toNmapText() => octets.join('.');

  @override
  List<Object?> get props => [octets.join('.')];
}
