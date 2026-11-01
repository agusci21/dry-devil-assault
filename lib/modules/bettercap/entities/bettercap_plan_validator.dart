import 'dart:math';

import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';

import 'bettercap_constants.dart';
import 'bettercap_host.dart';
import 'bettercap_interface.dart';
import 'bettercap_parameters.dart';
import 'bettercap_plan.dart';
import 'bettercap_plan_draft.dart';
import 'bettercap_run_id.dart';
import 'bettercap_technique.dart';

/// Códigos de validación del plan (ver §RF-13).
abstract final class BettercapValidationCodes {
  static const String engineNotReady = 'engine_not_ready';
  static const String invalidInterface = 'invalid_interface';
  static const String targetsEmpty = 'targets_empty';
  static const String targetsMax = 'targets_max';
  static const String targetStale = 'target_stale';
  static const String targetDuplicate = 'target_duplicate';
  static const String durationInvalid = 'plan_duration_invalid';
  static const String techniquesEmpty = 'techniques_empty';
  static const String dnsDomainsEmpty = 'dns_domains_empty';
  static const String dnsDomainInvalid = 'dns_domain_invalid';
  static const String dnsDomainsInvalid = 'dns_domains_invalid';
  static const String gatewayUnavailable = 'gateway_unavailable';
  static const String proxySamePort = 'proxy_same_port';
  static const String proxyPortInvalid = 'proxy_port_invalid';
  static const String proxyPortBusy = 'proxy_port_busy';
}

/// Entrada pura de la validación.
///
/// [hosts] son los objetivos efectivos (no necesariamente la lista completa del
/// motor), [busyPorts] los puertos ya ocupados y [availableInterfaces] las
/// interfaces vivas. Con [implicitTargets] activo el plan cubre todos los
/// accionables y no se aplica el tope de [BettercapConstants.maxTargets].
/// No se abre ningún socket ni se ejecuta nada.
final class BettercapPlanValidationInput extends Equatable {
  const BettercapPlanValidationInput({
    required this.draft,
    required this.hosts,
    this.implicitTargets = false,
    this.availableInterfaces = const [],
    this.busyPorts = const {},
    this.gatewayAvailable = true,
    this.engineReady = true,
    this.gatewayIpv4,
    this.now,
    this.random,
  });

  final BettercapPlanDraft draft;
  final List<BettercapHost> hosts;

  /// Los objetivos representan a todos los accionables del descubrimiento.
  final bool implicitTargets;
  final List<BettercapInterface> availableInterfaces;
  final Set<int> busyPorts;
  final bool gatewayAvailable;
  final bool engineReady;

  /// IPv4 del gateway, necesaria solo para `dns.spoof.address` en modo gateway.
  final String? gatewayIpv4;

  /// Reloj inyectable para el id y `createdAt`.
  final DateTime? now;

  /// Aleatorio inyectable para el sufijo del id.
  final Random? random;

  @override
  List<Object?> get props => [
    draft,
    hosts.map((host) => host.mac).join(','),
    implicitTargets,
    availableInterfaces.map((interface) => interface.name).join(','),
    (busyPorts.toList()..sort()).join(','),
    gatewayAvailable,
    engineReady,
    gatewayIpv4,
    now,
    random,
  ];
}

/// Resultado de la validación: plan congelado o lista de errores normalizados.
final class BettercapPlanValidationResult extends Equatable {
  const BettercapPlanValidationResult._({this.plan, this.errors = const []});

  const BettercapPlanValidationResult.valid(BettercapPlan plan)
    : this._(plan: plan);

  const BettercapPlanValidationResult.invalid(List<AppError> errors)
    : this._(errors: errors);

  final BettercapPlan? plan;
  final List<AppError> errors;

  bool get isValid => plan != null;

  /// Códigos en el orden en que se detectaron.
  List<String> get codes => [for (final error in errors) error.code];

  @override
  List<Object?> get props => [plan, codes.join(',')];
}

/// Validador puro del plan (§RF-13).
abstract final class BettercapPlanValidator {
  static BettercapPlanValidationResult validate(
    BettercapPlanValidationInput input,
  ) {
    final failures = _Failures();
    final draft = input.draft;

    if (!input.engineReady) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.engineNotReady),
      );
    }

    final interface = _findInterface(input);
    if (interface == null) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.invalidInterface),
      );
    }

    final targets = _targets(
      input.hosts,
      failures,
      implicitTargets: input.implicitTargets,
    );
    final effectiveTargets = draft.arp.excludeDevice && interface != null
        ? [
            for (final target in targets)
              if (target.ipv4 != interface.ipv4) target,
          ]
        : targets;
    if (effectiveTargets.isEmpty && targets.isNotEmpty) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.targetsEmpty),
      );
    }

    if (draft.durationMinutes < BettercapConstants.minPlanMinutes) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.durationInvalid),
      );
    }
    if (draft.techniques.isEmpty) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.techniquesEmpty),
      );
    }

    if (draft.techniques.contains(BettercapTechnique.dnsSpoof)) {
      _validateDns(draft.dns, input, failures);
    }

    // `arp.spoof` y `arp.ban` comparten requisito de gateway. El validador no
    // rechaza que ambas lleguen activas: la exclusividad la garantiza
    // `BettercapPlanDraft.toggleTechnique`.
    final usesArp =
        draft.techniques.contains(BettercapTechnique.arpSpoof) ||
        draft.techniques.contains(BettercapTechnique.arpBan);
    if (usesArp && !input.gatewayAvailable) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.gatewayUnavailable),
      );
    }

    _validateProxies(draft, input, failures);

    if (failures.isNotEmpty) {
      return BettercapPlanValidationResult.invalid(failures.errors);
    }

    final now = input.now ?? DateTime.now();
    final effectiveArp = draft.arp.copyWith(
      powerSaveOff: draft.arp.powerSaveOff && (interface?.isWireless ?? false),
    );
    return BettercapPlanValidationResult.valid(
      BettercapPlan(
        id: BettercapRunId.generate(now: now, random: input.random),
        interfaceName: interface!.name,
        targets: effectiveTargets,
        techniques: draft.techniques,
        durationMinutes: draft.durationMinutes,
        arp: effectiveArp,
        sniff: draft.sniff,
        dns: draft.dns,
        http: draft.http,
        https: draft.https,
        exportEvents: draft.exportEvents,
        createdAt: now,
        interfaceIpv4: interface.ipv4,
        gatewayIpv4: input.gatewayIpv4,
      ),
    );
  }

  static BettercapInterface? _findInterface(
    BettercapPlanValidationInput input,
  ) {
    final name = input.draft.interfaceName?.trim();
    if (name == null || name.isEmpty) return null;
    for (final interface in input.availableInterfaces) {
      if (interface.name == name) {
        return _isIpv4(interface.ipv4) ? interface : null;
      }
    }
    return null;
  }

  static List<BettercapRunTarget> _targets(
    List<BettercapHost> hosts,
    _Failures failures, {
    required bool implicitTargets,
  }) {
    if (hosts.isEmpty) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.targetsEmpty),
      );
      return const [];
    }
    if (!implicitTargets && hosts.length > BettercapConstants.maxTargets) {
      failures.add(const InvalidOperation(BettercapValidationCodes.targetsMax));
    }

    final targets = <BettercapRunTarget>[];
    final macs = <String>{};
    final ips = <String>{};
    for (final host in hosts) {
      final ipv4 = host.ipv4;
      if (ipv4 == null || !_isIpv4(ipv4) || host.mac.trim().isEmpty) {
        // En modo «todos» la lista se arma automáticamente: una entrada sin
        // IPv4 válida (por ejemplo, una IPv6 de la ayuda Nmap) se ignora en
        // lugar de bloquear todo el ataque.
        if (!implicitTargets) {
          failures.add(
            const InvalidOperation(BettercapValidationCodes.targetStale),
          );
        }
        continue;
      }
      if (!macs.add(host.mac) || !ips.add(ipv4)) {
        failures.add(
          const InvalidOperation(BettercapValidationCodes.targetDuplicate),
        );
        continue;
      }
      targets.add(BettercapRunTarget.fromHost(host));
    }
    if (targets.isEmpty) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.targetsEmpty),
      );
    }
    return targets;
  }

  static void _validateDns(
    DnsSpoofOptions dns,
    BettercapPlanValidationInput input,
    _Failures failures,
  ) {
    final domains = DnsDomainPresets.ordered(dns.domains);
    if (domains.isEmpty) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.dnsDomainsEmpty),
      );
    }
    if (dns.domains.any((domain) => !DnsDomainPresets.isAllowed(domain))) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.dnsDomainInvalid),
      );
    }
    if (dns.domains.length > DnsDomainPresets.values.length) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.dnsDomainsInvalid),
      );
    }
    if (dns.addressMode == AddressMode.gateway && !input.gatewayAvailable) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.gatewayUnavailable),
      );
    }
  }

  static void _validateProxies(
    BettercapPlanDraft draft,
    BettercapPlanValidationInput input,
    _Failures failures,
  ) {
    final http = draft.techniques.contains(BettercapTechnique.httpProxy);
    final https = draft.techniques.contains(BettercapTechnique.httpsProxy);
    if (!http && !https) return;

    if (http && !ProxyOptions.httpPorts.contains(draft.http.port)) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.proxyPortInvalid),
      );
    }
    if (https && !ProxyOptions.httpsPorts.contains(draft.https.port)) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.proxyPortInvalid),
      );
    }
    if (http && https && draft.http.port == draft.https.port) {
      failures.add(
        const InvalidOperation(BettercapValidationCodes.proxySamePort),
      );
    }
    if (http && input.busyPorts.contains(draft.http.port)) {
      failures.add(
        CouldNotExecute(
          BettercapValidationCodes.proxyPortBusy,
          details: '${draft.http.port}',
        ),
      );
    }
    if (https && input.busyPorts.contains(draft.https.port)) {
      failures.add(
        CouldNotExecute(
          BettercapValidationCodes.proxyPortBusy,
          details: '${draft.https.port}',
        ),
      );
    }
  }
}

final class _Failures {
  final List<AppError> errors = [];
  final Set<String> _codes = {};

  bool get isNotEmpty => errors.isNotEmpty;

  void add(AppError error) {
    if (_codes.add(error.code)) errors.add(error);
  }
}

final RegExp _ipv4Pattern = RegExp(
  r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$',
);

bool _isIpv4(String value) {
  final match = _ipv4Pattern.firstMatch(value.trim());
  if (match == null) return false;
  for (var index = 1; index <= 4; index++) {
    if (int.parse(match.group(index)!) > 255) return false;
  }
  return true;
}
