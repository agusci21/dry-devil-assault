import 'package:equatable/equatable.dart';

import 'bettercap_constants.dart';
import 'bettercap_parameters.dart';
import 'bettercap_technique.dart';

const Object _unsetDraft = Object();

/// Borrador editable del plan.
///
/// Vive solo en memoria y se persiste parcialmente con
/// `BettercapDraftCodec`. Nunca contiene objetivos ni credenciales.
final class BettercapPlanDraft extends Equatable {
  const BettercapPlanDraft({
    this.interfaceName,
    this.durationMinutes = BettercapConstants.defaultPlanMinutes,
    this.techniques = const {},
    this.arp = const ArpSpoofOptions(),
    this.sniff = const NetSniffOptions(),
    this.dns = const DnsSpoofOptions(),
    this.http = ProxyOptions.httpDefaults,
    this.https = ProxyOptions.httpsDefaults,
    this.exportEvents = false,
  });

  /// Interfaz elegida; `null` mientras no se selecciona.
  final String? interfaceName;

  /// Duración del plan en minutos. `0` = sin límite (sin corte automático).
  final int durationMinutes;

  /// Técnicas seleccionadas (sin el setup implícito recon/probe).
  final Set<BettercapTechnique> techniques;

  final ArpSpoofOptions arp;
  final NetSniffOptions sniff;
  final DnsSpoofOptions dns;
  final ProxyOptions http;
  final ProxyOptions https;

  /// Exporta los eventos a JSONL al terminar.
  final bool exportEvents;

  /// Indica si la técnica está seleccionada.
  bool isSelected(BettercapTechnique technique) =>
      techniques.contains(technique);

  /// Devuelve una copia con la técnica alternada.
  ///
  /// `arp.spoof` y `arp.ban` son mutuamente excluyentes: activar una quita la
  /// otra. Desactivar una no reactiva la otra.
  BettercapPlanDraft toggleTechnique(BettercapTechnique technique) {
    final next = {...techniques};
    if (!next.remove(technique)) {
      if (technique == BettercapTechnique.arpSpoof) {
        next.remove(BettercapTechnique.arpBan);
      } else if (technique == BettercapTechnique.arpBan) {
        next.remove(BettercapTechnique.arpSpoof);
      }
      next.add(technique);
    }
    return copyWith(techniques: next);
  }

  BettercapPlanDraft copyWith({
    Object? interfaceName = _unsetDraft,
    int? durationMinutes,
    Set<BettercapTechnique>? techniques,
    ArpSpoofOptions? arp,
    NetSniffOptions? sniff,
    DnsSpoofOptions? dns,
    ProxyOptions? http,
    ProxyOptions? https,
    bool? exportEvents,
  }) {
    return BettercapPlanDraft(
      interfaceName: identical(interfaceName, _unsetDraft)
          ? this.interfaceName
          : interfaceName as String?,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      techniques: techniques ?? this.techniques,
      arp: arp ?? this.arp,
      sniff: sniff ?? this.sniff,
      dns: dns ?? this.dns,
      http: http ?? this.http,
      https: https ?? this.https,
      exportEvents: exportEvents ?? this.exportEvents,
    );
  }

  @override
  List<Object?> get props => [
    interfaceName,
    durationMinutes,
    BettercapTechnique.idsOf(techniques).join(','),
    arp,
    sniff,
    dns,
    http,
    https,
    exportEvents,
  ];
}
