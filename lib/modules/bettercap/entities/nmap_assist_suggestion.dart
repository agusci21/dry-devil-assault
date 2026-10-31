import 'package:equatable/equatable.dart';

/// Host data discovered by the Nmap assist scan and offered to the Bettercap
/// host inventory.
///
/// [mac] is the deduplication key and is always lowercase. [ipv4] may be
/// `null` for callers that build the entity by hand, but the assist service
/// discards hosts without an address.
final class NmapAssistSuggestion extends Equatable {
  const NmapAssistSuggestion({
    required this.mac,
    this.ipv4,
    this.hostname,
    this.vendor,
  });

  final String mac;
  final String? ipv4;
  final String? hostname;
  final String? vendor;

  @override
  List<Object?> get props => [mac, ipv4, hostname, vendor];
}
