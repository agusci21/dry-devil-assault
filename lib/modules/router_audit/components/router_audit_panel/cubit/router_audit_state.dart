import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/entities/router_tool_availability.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_result.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_step.dart';

/// Estado de la pantalla de auditoría del router.
final class RouterAuditState extends Equatable {
  const RouterAuditState({
    this.acknowledged = false,
    this.loadingGateway = false,
    this.gateway,
    this.selectedTool = RouterAuditTool.http,
    this.autoEscalate = true,
    this.loadingTools = false,
    this.installedTools = const {},
    this.running = false,
    this.steps = const [],
    this.activeStepIndex = 0,
    this.result,
    this.wordlists = const [],
    this.selectedWordlist,
    this.loadingWordlists = false,
    this.downloadingWordlistId,
    this.error,
    this.wordlistError,
  });

  const RouterAuditState.initial()
    : acknowledged = false,
      loadingGateway = true,
      gateway = null,
      selectedTool = RouterAuditTool.http,
      autoEscalate = true,
      loadingTools = false,
      installedTools = const {},
      running = false,
      steps = const [],
      activeStepIndex = 0,
      result = null,
      wordlists = const [],
      selectedWordlist = null,
      loadingWordlists = false,
      downloadingWordlistId = null,
      error = null,
      wordlistError = null;

  /// El operador confirmó que la auditoría es autorizada.
  final bool acknowledged;
  final bool loadingGateway;
  final String? gateway;
  final RouterAuditTool selectedTool;
  final bool autoEscalate;
  final bool loadingTools;
  final Map<RouterAuditTool, RouterToolAvailability> installedTools;
  final bool running;
  final List<RouterAuditStep> steps;
  final int activeStepIndex;
  final RouterAuditResult? result;
  final List<HashcatWordlist> wordlists;
  final HashcatWordlist? selectedWordlist;
  final bool loadingWordlists;
  final String? downloadingWordlistId;
  final AppError? error;
  final AppError? wordlistError;

  /// Ya se lanzó una secuencia de pasos.
  bool get started => steps.isNotEmpty;

  /// Paso actualmente activo, o `null` si no hay pasos.
  RouterAuditStep? get activeStep {
    if (steps.isEmpty) return null;
    final index = activeStepIndex < 0
        ? 0
        : (activeStepIndex >= steps.length
              ? steps.length - 1
              : activeStepIndex);
    return steps[index];
  }

  /// Primer paso en ejecución, o `null` si ninguno corre.
  RouterAuditStep? get runningStep {
    for (final step in steps) {
      if (step.status == RouterAuditStepStatus.running) return step;
    }
    return null;
  }

  /// La herramienta está instalada (las integradas siempre lo están).
  bool isToolInstalled(RouterAuditTool tool) {
    if (!tool.requiresSoftware) return true;
    return installedTools[tool]?.installed ?? false;
  }

  /// Dry Devil puede ejecutar la herramienta.
  bool isToolIntegrated(RouterAuditTool tool) => tool.integrated;

  /// La herramienta está instalada y además es ejecutable por la app.
  bool isToolAvailable(RouterAuditTool tool) =>
      isToolInstalled(tool) && isToolIntegrated(tool);

  /// Se puede iniciar la secuencia.
  bool get canStart =>
      acknowledged &&
      !running &&
      gateway != null &&
      !loadingGateway &&
      !loadingTools &&
      !started &&
      isToolAvailable(selectedTool);

  /// La secuencia terminó y todos los pasos son terminales.
  bool get finished =>
      steps.isNotEmpty &&
      !running &&
      steps.every((step) => step.status.isTerminal);

  /// El último resultado encontró una credencial o un panel sin auth.
  bool get lastWasConclusive =>
      result?.panels.any((p) => p.cracked || p.accessibleWithoutAuth) ?? false;

  RouterAuditState copyWith({
    bool? acknowledged,
    bool? loadingGateway,
    String? gateway,
    RouterAuditTool? selectedTool,
    bool? autoEscalate,
    bool? loadingTools,
    Map<RouterAuditTool, RouterToolAvailability>? installedTools,
    bool? running,
    List<RouterAuditStep>? steps,
    int? activeStepIndex,
    RouterAuditResult? result,
    List<HashcatWordlist>? wordlists,
    HashcatWordlist? selectedWordlist,
    bool clearSelectedWordlist = false,
    bool? loadingWordlists,
    String? downloadingWordlistId,
    bool clearDownloadingWordlist = false,
    AppError? error,
    AppError? wordlistError,
    bool clearError = false,
    bool clearResult = false,
    bool clearWordlistError = false,
  }) {
    return RouterAuditState(
      acknowledged: acknowledged ?? this.acknowledged,
      loadingGateway: loadingGateway ?? this.loadingGateway,
      gateway: gateway ?? this.gateway,
      selectedTool: selectedTool ?? this.selectedTool,
      autoEscalate: autoEscalate ?? this.autoEscalate,
      loadingTools: loadingTools ?? this.loadingTools,
      installedTools: installedTools ?? this.installedTools,
      running: running ?? this.running,
      steps: steps ?? this.steps,
      activeStepIndex: activeStepIndex ?? this.activeStepIndex,
      result: clearResult ? null : (result ?? this.result),
      wordlists: wordlists ?? this.wordlists,
      selectedWordlist: clearSelectedWordlist
          ? null
          : (selectedWordlist ?? this.selectedWordlist),
      loadingWordlists: loadingWordlists ?? this.loadingWordlists,
      downloadingWordlistId: clearDownloadingWordlist
          ? null
          : (downloadingWordlistId ?? this.downloadingWordlistId),
      error: clearError ? null : (error ?? this.error),
      wordlistError: clearWordlistError
          ? null
          : (wordlistError ?? this.wordlistError),
    );
  }

  @override
  List<Object?> get props => [
    acknowledged,
    loadingGateway,
    gateway,
    selectedTool,
    autoEscalate,
    loadingTools,
    installedTools,
    running,
    steps,
    activeStepIndex,
    result,
    wordlists,
    selectedWordlist,
    loadingWordlists,
    downloadingWordlistId,
    error,
    wordlistError,
  ];
}
