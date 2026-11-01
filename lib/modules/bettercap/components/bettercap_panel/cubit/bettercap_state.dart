import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event_filter.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';

const Object _unset = Object();

/// Estado inmutable del panel Bettercap.
///
/// Las listas grandes (`events`) se comparan mediante `eventsRevision` y su
/// longitud, nunca elemento a elemento, para que cada emisión cueste O(1) en la
/// Pi Zero 2 W. Los topes de memoria viven en [BettercapConstants].
final class BettercapState extends Equatable {
  const BettercapState({
    required this.view,
    required this.enginePhase,
    required this.planPhase,
    required this.engine,
    required this.error,
    required this.interfaces,
    required this.selectedInterface,
    required this.hosts,
    required this.hostsRevision,
    required this.hostsLoading,
    required this.hostsError,
    required this.targetMacs,
    required this.allTargets,
    required this.events,
    required this.receivedEvents,
    required this.tagCounts,
    required this.eventsRevision,
    required this.visibleFrom,
    required this.droppedEvents,
    required this.malformedEvents,
    required this.paused,
    required this.follow,
    required this.filter,
    required this.draft,
    required this.plan,
    required this.validationErrors,
    required this.execution,
    required this.history,
    required this.exportEnabled,
    required this.restoreWarning,
    required this.pendingEvents,
    required this.elapsedSeconds,
    required this.busy,
    required this.initialized,
    required this.selectedEvent,
    required this.notice,
  });

  const BettercapState.initial()
    : view = BettercapView.session,
      enginePhase = BettercapEnginePhase.stopped,
      planPhase = BettercapPlanPhase.idle,
      engine = null,
      error = null,
      interfaces = const [],
      selectedInterface = null,
      hosts = const [],
      hostsRevision = 0,
      hostsLoading = false,
      hostsError = null,
      targetMacs = const {},
      allTargets = true,
      events = const [],
      receivedEvents = 0,
      tagCounts = const {},
      eventsRevision = 0,
      visibleFrom = 0,
      droppedEvents = 0,
      malformedEvents = 0,
      paused = false,
      follow = true,
      filter = BettercapEventFilter.all,
      draft = const BettercapPlanDraft(),
      plan = null,
      validationErrors = const [],
      execution = null,
      history = const [],
      exportEnabled = false,
      restoreWarning = null,
      pendingEvents = 0,
      elapsedSeconds = 0,
      busy = false,
      initialized = false,
      selectedEvent = null,
      notice = null;

  final BettercapView view;
  final BettercapEnginePhase enginePhase;
  final BettercapPlanPhase planPhase;
  final BettercapEngine? engine;
  final AppError? error;
  final List<BettercapInterface> interfaces;
  final String? selectedInterface;
  final List<BettercapHost> hosts;
  final int hostsRevision;
  final bool hostsLoading;
  final AppError? hostsError;
  final Set<String> targetMacs;

  /// `true` significa «todos los objetivos»: cada host con IPv4.
  ///
  /// [targetMacs] guarda solo la selección explícita; cuando este flag está
  /// activo la UI y la validación usan los getters `effective*`.
  final bool allTargets;
  final List<BettercapEvent> events;
  final int receivedEvents;
  final Map<String, int> tagCounts;
  final int eventsRevision;
  final int visibleFrom;
  final int droppedEvents;
  final int malformedEvents;
  final bool paused;
  final bool follow;
  final BettercapEventFilter filter;
  final BettercapPlanDraft draft;
  final BettercapPlan? plan;
  final List<AppError> validationErrors;
  final BettercapExecution? execution;
  final List<BettercapRun> history;
  final bool exportEnabled;
  final String? restoreWarning;
  final int pendingEvents;
  final int elapsedSeconds;
  final bool busy;
  final bool initialized;
  final BettercapEvent? selectedEvent;
  final String? notice;

  /// Interfaz efectiva: la elegida, la default, la primera o la del borrador.
  String? get effectiveInterface {
    final selected = selectedInterface;
    if (selected != null && selected.trim().isNotEmpty) return selected;
    for (final interface in interfaces) {
      if (interface.isDefault) return interface.name;
    }
    if (interfaces.isNotEmpty) return interfaces.first.name;
    final draftInterface = draft.interfaceName?.trim();
    return draftInterface == null || draftInterface.isEmpty
        ? null
        : draftInterface;
  }

  /// El motor existe y admite descubrimiento o ejecución.
  bool get isEngineReady {
    return engine != null &&
        (enginePhase == BettercapEnginePhase.ready ||
            enginePhase == BettercapEnginePhase.running ||
            enginePhase == BettercapEnginePhase.degraded);
  }

  /// Hay un plan arrancando, corriendo o deteniéndose.
  bool get isAttackActive =>
      planPhase == BettercapPlanPhase.starting ||
      planPhase == BettercapPlanPhase.running ||
      planPhase == BettercapPlanPhase.stopping;

  /// Los objetivos seleccionados difieren de los congelados en el plan.
  ///
  /// Se usa para habilitar «Aplicar cambios» sólo cuando hay algo que aplicar.
  bool get targetsChangedFromPlan {
    final currentPlan = plan;
    if (currentPlan == null) return false;
    final planned = {for (final target in currentPlan.targets) target.mac};
    final current = effectiveTargetMacs;
    return planned.length != current.length || !planned.containsAll(current);
  }

  /// Hosts marcados como objetivo, en el orden de la lista.
  List<BettercapHost> get targetHosts => [
    for (final host in hosts)
      if (targetMacs.contains(host.mac)) host,
  ];

  /// Cantidad de objetivos seleccionados.
  int get targetCount => targetMacs.length;

  /// Hosts accionables cuando el plan apunta a «todos».
  ///
  /// Solo incluye hosts con IPv4 válida, en el orden de [BettercapHost.sorted];
  /// los hosts sin IPv4 (o con una dirección IPv6 en ese campo) no son
  /// accionables.
  List<BettercapHost> get allTargetHosts {
    return BettercapHost.sorted([
      for (final host in hosts)
        if (host.actionableIpv4 != null) host,
    ]);
  }

  /// MACs realmente usadas por el plan.
  Set<String> get effectiveTargetMacs {
    if (allTargets) return {for (final host in allTargetHosts) host.mac};
    return targetMacs;
  }

  /// Hosts realmente usados por el plan, en el orden de la lista.
  List<BettercapHost> get effectiveTargetHosts =>
      allTargets ? allTargetHosts : targetHosts;

  /// Cantidad de objetivos que ejecutará el plan.
  int get effectiveTargetCount => effectiveTargetHosts.length;

  /// El plan apunta a todos los hosts accionables.
  bool get selectsAllTargets => allTargets;

  /// Eventos que cumplen el filtro y caen en la ventana visible.
  ///
  /// `visibleFrom` cuenta los eventos más nuevos ocultos para mostrar el bloque
  /// anterior; la ventana siempre es de [BettercapConstants.eventsVisibleWindow].
  List<BettercapEvent> get visibleEvents {
    final filtered = <BettercapEvent>[
      for (final event in events)
        if (filter.matches(event.tag)) event,
    ];
    final end = _visibleEnd(filtered.length);
    final start = end - BettercapConstants.eventsVisibleWindow;
    return filtered.sublist(start < 0 ? 0 : start, end);
  }

  /// Cantidad de eventos filtrados más antiguos que la ventana actual.
  int get olderEventsCount {
    final filtered = events.where((event) => filter.matches(event.tag)).length;
    final end = _visibleEnd(filtered);
    final start = end - BettercapConstants.eventsVisibleWindow;
    return start < 0 ? 0 : start;
  }

  int _visibleEnd(int filteredLength) {
    final end = filteredLength - visibleFrom;
    if (end < 0) return 0;
    return end > filteredLength ? filteredLength : end;
  }

  /// El plan activo (o el borrador) tiene un corte automático definido.
  bool get planHasTimeLimit =>
      (plan?.durationMinutes ?? draft.durationMinutes) > 0;

  /// Duración total del plan activo (o del borrador) en segundos.
  int get planTotalSeconds => planHasTimeLimit
      ? (plan?.durationMinutes ?? draft.durationMinutes) * 60
      : 0;

  /// Segundos restantes del plan, sin bajar de cero.
  int get remainingSeconds {
    if (!planHasTimeLimit) return 0;
    final remaining = planTotalSeconds - elapsedSeconds;
    return remaining < 0 ? 0 : remaining;
  }

  /// Tiempo del plan formateado para la cabecera.
  ///
  /// Mientras el plan corre muestra `transcurrido/restante`; con un plan
  /// congelado pero inactivo muestra solo la duración total. Sin plan devuelve
  /// `null` para que la UI use un guion.
  String? get timeLabel {
    final active =
        planPhase == BettercapPlanPhase.starting ||
        planPhase == BettercapPlanPhase.running ||
        planPhase == BettercapPlanPhase.stopping;
    if (active) {
      if (!planHasTimeLimit) return _formatClock(elapsedSeconds);
      return '${_formatClock(elapsedSeconds)}/'
          '${_formatClock(remainingSeconds)}';
    }
    if (plan != null) {
      return planHasTimeLimit ? _formatClock(planTotalSeconds) : 'Sin límite';
    }
    return null;
  }

  /// Estado y duración del plan en una línea compacta.
  String get planLabel {
    final currentPlan = plan;
    if (currentPlan == null) return 'Plan: ${planPhase.label}';
    final limit = currentPlan.durationMinutes > 0
        ? '${currentPlan.durationMinutes} min'
        : 'sin límite';
    return 'Plan: ${planPhase.label} · $limit';
  }

  BettercapState copyWith({
    BettercapView? view,
    BettercapEnginePhase? enginePhase,
    BettercapPlanPhase? planPhase,
    Object? engine = _unset,
    Object? error = _unset,
    List<BettercapInterface>? interfaces,
    Object? selectedInterface = _unset,
    List<BettercapHost>? hosts,
    int? hostsRevision,
    bool? hostsLoading,
    Object? hostsError = _unset,
    Set<String>? targetMacs,
    bool? allTargets,
    List<BettercapEvent>? events,
    int? receivedEvents,
    Map<String, int>? tagCounts,
    int? eventsRevision,
    int? visibleFrom,
    int? droppedEvents,
    int? malformedEvents,
    bool? paused,
    bool? follow,
    BettercapEventFilter? filter,
    BettercapPlanDraft? draft,
    Object? plan = _unset,
    List<AppError>? validationErrors,
    Object? execution = _unset,
    List<BettercapRun>? history,
    bool? exportEnabled,
    Object? restoreWarning = _unset,
    int? pendingEvents,
    int? elapsedSeconds,
    bool? busy,
    bool? initialized,
    Object? selectedEvent = _unset,
    Object? notice = _unset,
  }) {
    return BettercapState(
      view: view ?? this.view,
      enginePhase: enginePhase ?? this.enginePhase,
      planPhase: planPhase ?? this.planPhase,
      engine: identical(engine, _unset)
          ? this.engine
          : engine as BettercapEngine?,
      error: identical(error, _unset) ? this.error : error as AppError?,
      interfaces: interfaces ?? this.interfaces,
      selectedInterface: identical(selectedInterface, _unset)
          ? this.selectedInterface
          : selectedInterface as String?,
      hosts: hosts ?? this.hosts,
      hostsRevision: hostsRevision ?? this.hostsRevision,
      hostsLoading: hostsLoading ?? this.hostsLoading,
      hostsError: identical(hostsError, _unset)
          ? this.hostsError
          : hostsError as AppError?,
      targetMacs: targetMacs ?? this.targetMacs,
      allTargets: allTargets ?? this.allTargets,
      events: events ?? this.events,
      receivedEvents: receivedEvents ?? this.receivedEvents,
      tagCounts: tagCounts ?? this.tagCounts,
      eventsRevision: eventsRevision ?? this.eventsRevision,
      visibleFrom: visibleFrom ?? this.visibleFrom,
      droppedEvents: droppedEvents ?? this.droppedEvents,
      malformedEvents: malformedEvents ?? this.malformedEvents,
      paused: paused ?? this.paused,
      follow: follow ?? this.follow,
      filter: filter ?? this.filter,
      draft: draft ?? this.draft,
      plan: identical(plan, _unset) ? this.plan : plan as BettercapPlan?,
      validationErrors: validationErrors ?? this.validationErrors,
      execution: identical(execution, _unset)
          ? this.execution
          : execution as BettercapExecution?,
      history: history ?? this.history,
      exportEnabled: exportEnabled ?? this.exportEnabled,
      restoreWarning: identical(restoreWarning, _unset)
          ? this.restoreWarning
          : restoreWarning as String?,
      pendingEvents: pendingEvents ?? this.pendingEvents,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      busy: busy ?? this.busy,
      initialized: initialized ?? this.initialized,
      selectedEvent: identical(selectedEvent, _unset)
          ? this.selectedEvent
          : selectedEvent as BettercapEvent?,
      notice: identical(notice, _unset) ? this.notice : notice as String?,
    );
  }

  @override
  List<Object?> get props => [
    view,
    enginePhase,
    planPhase,
    engine,
    error,
    interfaces.length,
    selectedInterface,
    hostsRevision,
    hosts.length,
    hostsLoading,
    hostsError,
    targetMacs.length,
    targetMacs.hashCode,
    allTargets,
    eventsRevision,
    events.length,
    receivedEvents,
    tagCounts.length,
    tagCounts.values.fold<int>(0, (sum, value) => sum + value),
    visibleFrom,
    droppedEvents,
    malformedEvents,
    paused,
    follow,
    filter,
    draft,
    plan?.id,
    plan?.createdAt,
    validationErrors.map((error) => error.code).join(','),
    execution?.plan.id,
    execution?.startedAt,
    execution?.runningModules.join(','),
    history.length,
    history.isEmpty ? null : history.first.id,
    exportEnabled,
    restoreWarning,
    pendingEvents,
    elapsedSeconds,
    busy,
    initialized,
    selectedEvent?.seq,
    notice,
  ];
}

/// Formatea segundos como `MM:SS` o `H:MM:SS`.
String _formatClock(int seconds) {
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final rest = seconds % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${two(minutes)}:${two(rest)}'
      : '${two(minutes)}:${two(rest)}';
}
