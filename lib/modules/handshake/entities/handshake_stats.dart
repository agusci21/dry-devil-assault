import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_event.dart';

/// Live counters rendered as compact metric dials.
final class HandshakeStats extends Equatable {
  const HandshakeStats({
    this.accessPoints = 0,
    this.clients = 0,
    this.eapol = 0,
    this.complete = 0,
    this.pmkid = 0,
    this.errors = 0,
  });

  final int accessPoints;
  final int clients;
  final int eapol;
  final int complete;
  final int pmkid;
  final int errors;

  bool get hasCapture => eapol > 0 || pmkid > 0;

  HandshakeStats copyWith({
    int? accessPoints,
    int? clients,
    int? eapol,
    int? complete,
    int? pmkid,
    int? errors,
  }) {
    return HandshakeStats(
      accessPoints: accessPoints ?? this.accessPoints,
      clients: clients ?? this.clients,
      eapol: eapol ?? this.eapol,
      complete: complete ?? this.complete,
      pmkid: pmkid ?? this.pmkid,
      errors: errors ?? this.errors,
    );
  }

  /// Adds one parsed event. [newAccessPoint] and [newClient] are computed by
  /// the cubit from its deduplication sets, so the stats object stays pure.
  HandshakeStats add(
    HandshakeEvent event, {
    required bool newAccessPoint,
    required bool newClient,
  }) {
    return HandshakeStats(
      accessPoints: accessPoints + (newAccessPoint ? 1 : 0),
      clients: clients + (newClient ? 1 : 0),
      eapol:
          eapol +
          (event.kind == HandshakeEventKind.eapol ||
                  event.kind == HandshakeEventKind.complete
              ? 1
              : 0),
      complete: complete + (event.kind == HandshakeEventKind.complete ? 1 : 0),
      pmkid: pmkid + (event.kind == HandshakeEventKind.pmkid ? 1 : 0),
      errors: errors + (event.kind == HandshakeEventKind.error ? 1 : 0),
    );
  }

  @override
  List<Object?> get props => [
    accessPoints,
    clients,
    eapol,
    complete,
    pmkid,
    errors,
  ];
}
