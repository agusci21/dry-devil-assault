import 'package:equatable/equatable.dart';

/// Resultado de un descubrimiento de hosts.
final class BettercapDiscoveryReport extends Equatable {
  const BettercapDiscoveryReport({this.found = 0, this.cancelled = false});

  /// Hosts visibles al terminar el descubrimiento.
  final int found;

  /// El operador canceló la espera antes de que venciera.
  final bool cancelled;

  @override
  List<Object?> get props => [found, cancelled];
}
