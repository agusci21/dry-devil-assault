import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/entities/router_audit_log_line.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/entities/router_tool_availability.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/cubit/router_audit_state.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_result.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_step.dart';
import 'package:dry_devil/modules/router_audit/entities/router_wordlist_preset.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/i_router_audit_service.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/find_gateway/find_router_gateway_input.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/find_gateway/find_router_gateway_output.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/installed_tools/installed_router_tools_input.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/installed_tools/installed_router_tools_output.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/run_tool/run_router_tool_input.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/run_tool/run_router_tool_output.dart';
import 'package:dry_devil/modules/router_audit/services/router_wordlist/router_wordlist_service.dart';

/// Coordina la autorización, el gateway, los diccionarios y la auditoría.
final class RouterAuditCubit extends Cubit<RouterAuditState> {
  RouterAuditCubit({
    required IRouterAuditService service,
    required RouterWordlistService wordlistService,
  }) : _service = service,
       _wordlistService = wordlistService,
       super(const RouterAuditState.initial());

  final IRouterAuditService _service;
  final RouterWordlistService _wordlistService;

  static const int _maxLogLines = 500;

  /// Detecta el gateway, los diccionarios y las herramientas instaladas.
  Future<void> initialize() async {
    if (isClosed) return;
    emit(
      state.copyWith(
        loadingGateway: true,
        loadingTools: true,
        clearError: true,
        clearResult: true,
      ),
    );

    final gatewayOutput = await _service.findGateway(
      const FindRouterGatewayInput(),
    );
    if (isClosed) return;
    switch (gatewayOutput) {
      case FindRouterGatewaySuccess(gateway: final gateway):
        emit(
          state.copyWith(
            loadingGateway: false,
            gateway: gateway,
            clearError: true,
          ),
        );
      case FindRouterGatewayFailed(error: final error):
        emit(state.copyWith(loadingGateway: false, error: error));
    }

    await loadWordlists();
    if (isClosed) return;

    final toolsOutput = await _service.installedTools(
      const InstalledRouterToolsInput(),
    );
    if (isClosed) return;

    final tools = <RouterAuditTool, RouterToolAvailability>{};
    switch (toolsOutput) {
      case InstalledRouterToolsSuccess(tools: final detected):
        tools.addAll(detected);
      case InstalledRouterToolsFailed():
        break;
    }
    tools.putIfAbsent(
      RouterAuditTool.http,
      () => const RouterToolAvailability(installed: true),
    );

    final selected = _isAvailable(state.selectedTool, tools)
        ? state.selectedTool
        : _firstAvailable(tools);
    emit(
      state.copyWith(
        loadingTools: false,
        installedTools:
            Map<RouterAuditTool, RouterToolAvailability>.unmodifiable(tools),
        selectedTool: selected,
      ),
    );
  }

  /// Carga los diccionarios del mismo catálogo que hashcat.
  Future<void> loadWordlists({String? preferPath}) async {
    if (isClosed) return;
    emit(state.copyWith(loadingWordlists: true, clearWordlistError: true));
    final output = await _wordlistService.list();
    if (isClosed) return;
    switch (output) {
      case Success(value: final wordlists):
        final currentPath = preferPath ?? state.selectedWordlist?.path;
        HashcatWordlist? selected;
        if (currentPath != null) {
          for (final wordlist in wordlists) {
            if (wordlist.path == currentPath) {
              selected = wordlist;
              break;
            }
          }
        }
        if (selected == null) {
          for (final wordlist in wordlists) {
            if (wordlist.source == HashcatWordlistSource.bundled) {
              selected = wordlist;
              break;
            }
          }
        }
        selected ??= wordlists.isEmpty ? null : wordlists.first;
        emit(
          state.copyWith(
            loadingWordlists: false,
            wordlists: wordlists,
            selectedWordlist: selected,
            clearSelectedWordlist: selected == null,
            clearWordlistError: true,
          ),
        );
      case Failure(error: final error):
        emit(state.copyWith(loadingWordlists: false, wordlistError: error));
    }
  }

  /// Selecciona un diccionario de la lista.
  void selectWordlist(HashcatWordlist wordlist) {
    if (state.running) return;
    emit(state.copyWith(selectedWordlist: wordlist, clearWordlistError: true));
  }

  /// Descarga un preset y lo deja seleccionado.
  Future<void> downloadWordlist(RouterWordlistPreset preset) async {
    if (state.running || state.downloadingWordlistId != null) return;
    emit(
      state.copyWith(
        downloadingWordlistId: preset.id,
        clearWordlistError: true,
      ),
    );
    final output = await _wordlistService.download(preset);
    if (isClosed) return;
    switch (output) {
      case Success(value: final wordlist):
        emit(state.copyWith(clearDownloadingWordlist: true));
        await loadWordlists(preferPath: wordlist.path);
      case Failure(error: final error):
        emit(
          state.copyWith(clearDownloadingWordlist: true, wordlistError: error),
        );
    }
  }

  /// Selecciona la herramienta inicial de la secuencia.
  void selectTool(RouterAuditTool tool) {
    if (state.running || state.started) return;
    if (!state.isToolAvailable(tool)) return;
    emit(
      state.copyWith(selectedTool: tool, clearError: true, clearResult: true),
    );
  }

  /// Activa o desactiva el escalado automático entre herramientas.
  void setAutoEscalate(bool value) {
    if (state.running) return;
    emit(state.copyWith(autoEscalate: value));
  }

  /// Marca o desmarca la confirmación de uso autorizado.
  void acknowledge(bool value) {
    if (state.running) return;
    emit(state.copyWith(acknowledged: value, clearError: true));
  }

  /// Lanza la secuencia de herramientas contra el gateway detectado.
  Future<void> start() async {
    if (!state.canStart) return;
    final gateway = state.gateway;
    if (gateway == null) return;

    final tools = state.autoEscalate
        ? RouterAuditTool.values
              .where((tool) => tool.index >= state.selectedTool.index)
              .toList()
        : <RouterAuditTool>[state.selectedTool];
    if (tools.isEmpty) return;

    var dictionary = const <String>[];
    final needsDictionary = tools.any(
      (tool) => tool.usesDictionary && state.isToolAvailable(tool),
    );
    if (needsDictionary) {
      final selected = state.selectedWordlist;
      if (selected != null) {
        final read = await _wordlistService.read(selected);
        if (isClosed) return;
        switch (read) {
          case Success(value: final lines):
            dictionary = lines;
          case Failure(error: final error):
            emit(state.copyWith(wordlistError: error));
            return;
        }
      }
    }

    var steps = <RouterAuditStep>[
      for (final tool in tools) RouterAuditStep(tool: tool),
    ];
    emit(
      state.copyWith(
        running: true,
        steps: List<RouterAuditStep>.unmodifiable(steps),
        activeStepIndex: 0,
        clearError: true,
        clearResult: true,
        clearWordlistError: true,
      ),
    );

    RouterAuditResult? merged;
    AppError? fatalError;

    for (var index = 0; index < tools.length; index++) {
      if (isClosed) return;
      final tool = tools[index];
      final current = steps[index];

      if (!state.isToolInstalled(tool)) {
        var step = current.copyWith(
          status: RouterAuditStepStatus.notInstalled,
          summary: 'No instalada. (Requiere instalar software).',
          finishedAt: DateTime.now(),
        );
        step = _withLog(
          step,
          const RouterAuditLogLine(
            text: 'No instalada. (Requiere instalar software).',
          ),
        );
        step = _withLog(step, RouterAuditLogLine(text: tool.installHint));
        steps = _replaceStep(steps, index, step);
        emit(state.copyWith(steps: List<RouterAuditStep>.unmodifiable(steps)));
        continue;
      }

      if (!state.isToolIntegrated(tool)) {
        var step = current.copyWith(
          status: RouterAuditStepStatus.integrationPending,
          summary: 'Integración pendiente.',
          finishedAt: DateTime.now(),
        );
        step = _withLog(
          step,
          const RouterAuditLogLine(text: 'Integración pendiente.'),
        );
        steps = _replaceStep(steps, index, step);
        emit(state.copyWith(steps: List<RouterAuditStep>.unmodifiable(steps)));
        continue;
      }

      steps = _replaceStep(
        steps,
        index,
        current.copyWith(
          status: RouterAuditStepStatus.running,
          startedAt: DateTime.now(),
        ),
      );
      emit(
        state.copyWith(
          steps: List<RouterAuditStep>.unmodifiable(steps),
          activeStepIndex: index,
        ),
      );

      final output = await _service.runTool(
        RunRouterToolInput(
          gateway: gateway,
          tool: tool,
          dictionary: tool.usesDictionary ? dictionary : const [],
        ),
        onLog: (line) => _appendLog(index, line),
      );
      if (isClosed) return;
      steps = List<RouterAuditStep>.of(state.steps);

      switch (output) {
        case RunRouterToolSuccess(
          result: final result,
          summary: final summary,
          conclusive: final conclusive,
        ):
          var step = steps[index].copyWith(
            status: conclusive
                ? RouterAuditStepStatus.accessFound
                : RouterAuditStepStatus.noAccess,
            result: result,
            summary: summary,
            finishedAt: DateTime.now(),
          );
          if (result != null) {
            for (final finding in result.findings) {
              final severity = switch (finding.severity) {
                RouterAuditSeverity.critical => 'Crítico',
                RouterAuditSeverity.warning => 'Aviso',
                RouterAuditSeverity.info => 'Info',
              };
              step = _withLog(
                step,
                RouterAuditLogLine(
                  text: '$severity: ${finding.title} — ${finding.detail}',
                  isError: finding.severity == RouterAuditSeverity.critical,
                ),
              );
            }
          }
          steps = _replaceStep(steps, index, step);
          if (result != null) {
            merged = RouterAuditResult.mergeRouterAuditResults([
              ?merged,
              result,
            ]);
          }
          emit(
            state.copyWith(
              steps: List<RouterAuditStep>.unmodifiable(steps),
              result: merged,
              clearResult: merged == null,
            ),
          );

          if (conclusive) {
            final skipText =
                'No ejecutada: se encontró acceso con ${tool.shortLabel}';
            for (var pending = index + 1; pending < steps.length; pending++) {
              var skipped = steps[pending].copyWith(
                status: RouterAuditStepStatus.skipped,
                summary: skipText,
                finishedAt: DateTime.now(),
              );
              skipped = _withLog(skipped, RouterAuditLogLine(text: skipText));
              steps = _replaceStep(steps, pending, skipped);
            }
            emit(
              state.copyWith(
                steps: List<RouterAuditStep>.unmodifiable(steps),
                activeStepIndex: index,
              ),
            );
            break;
          }

        case RunRouterToolFailed(error: final error):
          var step = steps[index].copyWith(
            status: RouterAuditStepStatus.failed,
            summary: error.message,
            finishedAt: DateTime.now(),
          );
          step = _withLog(
            step,
            RouterAuditLogLine(text: error.message, isError: true),
          );
          steps = _replaceStep(steps, index, step);
          emit(
            state.copyWith(steps: List<RouterAuditStep>.unmodifiable(steps)),
          );
          if (error is InvalidOperation &&
              error.code == 'router_gateway_invalid') {
            fatalError = error;
          }
      }
    }

    if (isClosed) return;
    var active = steps.indexWhere(
      (step) => step.status == RouterAuditStepStatus.accessFound,
    );
    if (active < 0) {
      active = steps.lastIndexWhere(
        (step) =>
            step.status == RouterAuditStepStatus.noAccess ||
            step.status == RouterAuditStepStatus.failed,
      );
    }
    if (active < 0) active = steps.length - 1;
    emit(
      state.copyWith(
        running: false,
        result: merged,
        clearResult: merged == null,
        activeStepIndex: active < 0 ? 0 : active,
        error: merged == null ? fatalError : null,
        clearError: merged != null || fatalError == null,
      ),
    );
  }

  /// Selecciona un paso de la secuencia para ver sus logs.
  void selectStep(int index) {
    if (index < 0 || index >= state.steps.length) return;
    emit(state.copyWith(activeStepIndex: index));
  }

  /// Limpia la secuencia para poder volver a ejecutarla.
  void resetRun() {
    if (state.running) return;
    emit(
      state.copyWith(
        steps: const [],
        activeStepIndex: 0,
        clearResult: true,
        clearError: true,
      ),
    );
  }

  void _appendLog(int index, RouterAuditLogLine line) {
    if (isClosed) return;
    final steps = state.steps;
    if (index < 0 || index >= steps.length) return;
    final next = _replaceStep(steps, index, _withLog(steps[index], line));
    emit(state.copyWith(steps: List<RouterAuditStep>.unmodifiable(next)));
  }

  RouterAuditStep _withLog(RouterAuditStep step, RouterAuditLogLine line) {
    final logs = [...step.logs, line];
    if (logs.length <= _maxLogLines) {
      return step.copyWith(logs: List<RouterAuditLogLine>.unmodifiable(logs));
    }
    return step.copyWith(
      logs: List<RouterAuditLogLine>.unmodifiable(
        logs.sublist(logs.length - _maxLogLines),
      ),
      truncated: true,
    );
  }

  List<RouterAuditStep> _replaceStep(
    List<RouterAuditStep> steps,
    int index,
    RouterAuditStep step,
  ) {
    final next = [...steps];
    next[index] = step;
    return next;
  }

  bool _isInstalled(
    RouterAuditTool tool,
    Map<RouterAuditTool, RouterToolAvailability> tools,
  ) {
    if (!tool.requiresSoftware) return true;
    return tools[tool]?.installed ?? false;
  }

  bool _isAvailable(
    RouterAuditTool tool,
    Map<RouterAuditTool, RouterToolAvailability> tools,
  ) {
    return tool.integrated && _isInstalled(tool, tools);
  }

  RouterAuditTool _firstAvailable(
    Map<RouterAuditTool, RouterToolAvailability> tools,
  ) {
    for (final tool in RouterAuditTool.values) {
      if (_isAvailable(tool, tools)) return tool;
    }
    return RouterAuditTool.http;
  }
}
