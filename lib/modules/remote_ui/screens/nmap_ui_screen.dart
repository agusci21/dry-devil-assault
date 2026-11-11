// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/i_nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_input.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/i_nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_output.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_patch.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

/// Lifecycle of the remote Nmap screen.
enum NmapPhase { configuring, running, finished, failed, cancelled }

/// Mutable server-side state of the remote Nmap wizard.
final class NmapUiState {
  NmapUiState({this.config = const NmapScanConfig()});

  NmapScanConfig config;
  NmapStep step = NmapStep.target;
  NmapPhase phase = NmapPhase.configuring;
  final List<String> lines = [];
  String? error;
  NmapScanReport? report;
  int? exitCode;
  String? commandText;
  bool timedOut = false;

  final List<String> _pending = [];
  Timer? _flushTimer;
  bool _runActive = false;
  bool _cancelled = false;
  int _runToken = 0;
}

/// Server-driven Nmap screen: configuration wizard, execution and result.
final class NmapUiScreen implements IUiScreenDefinition {
  NmapUiScreen({
    required INmapCommandBuilder builder,
    required INmapRunService runService,
  }) : _builder = builder,
       _runService = runService;

  static const int _maxLines = 2000;
  static const Duration _batchWindow = Duration(milliseconds: 100);

  final INmapCommandBuilder _builder;
  final INmapRunService _runService;

  @override
  String get id => 'nmap';

  @override
  String get title => 'Nmap';

  @override
  Object createState() => NmapUiState();

  @override
  Future<void> initialize(Object state) async {}

  @override
  bool isBusy(Object state) => state is NmapUiState && state._runActive;

  @override
  UiScreen build(Object rawState) {
    final state = rawState as NmapUiState;
    final root = switch (state.phase) {
      NmapPhase.configuring => _configuringRoot(state),
      NmapPhase.running => _runningRoot(state),
      NmapPhase.finished ||
      NmapPhase.failed ||
      NmapPhase.cancelled => _resultRoot(state),
    };
    return UiScreen(id: id, title: title, revision: 0, root: root);
  }

  @override
  Future<UiReduceResult> reduce(
    Object rawState,
    UiEvent event,
    UiScreenContext context,
  ) async {
    if (rawState is! NmapUiState) {
      return UiReduceResult(
        state: rawState,
        error: const InvalidOperation('invalid_event'),
      );
    }
    final state = rawState;
    return switch (event.event) {
      'change' => _change(state, event),
      'press' => _press(state, event, context),
      _ => _invalid(state),
    };
  }

  UiReduceResult _press(
    NmapUiState state,
    UiEvent event,
    UiScreenContext context,
  ) {
    return switch (event.node) {
      'next' => _next(state),
      'back' => _back(state),
      'scan.start' => _start(state, context),
      'scan.cancel' => _cancel(state, context),
      'scan.new' => _reset(state),
      _ => _invalid(state),
    };
  }

  UiReduceResult _change(NmapUiState state, UiEvent event) {
    final node = event.node;
    if (node == null) return _invalid(state);
    final value = event.value;
    final hadError = state.error != null;
    var config = state.config;

    switch (node) {
      case 'target':
        if (value is! String) return _invalid(state);
        config = config.copyWith(targets: value);
      case 'exclude':
        if (value is! String) return _invalid(state);
        config = config.copyWith(excludeTargets: value);
      case 'technique':
        final technique = _byName(NmapTechnique.values, value);
        if (technique == null) return _invalid(state);
        config = config.copyWith(technique: technique);
      case 'idleZombie':
        if (value is! String) return _invalid(state);
        config = config.copyWith(idleZombie: value);
      case 'portPreset':
        final preset = _byName(NmapPortPreset.values, value);
        if (preset == null) return _invalid(state);
        config = config.copyWith(portPreset: preset);
      case 'topPorts':
        final text = _intText(value);
        if (text == null) return _invalid(state);
        config = config.copyWith(topPorts: text);
      case 'customPorts':
        if (value is! String) return _invalid(state);
        config = config.copyWith(customPorts: value);
      case 'serviceVersion':
        if (value is! bool) return _invalid(state);
        config = config.copyWith(
          detectionFlags: _toggleDetection(
            config.detectionFlags,
            NmapDetectionFlag.serviceVersion,
            value,
          ),
        );
      case 'osDetection':
        if (value is! bool) return _invalid(state);
        config = config.copyWith(
          detectionFlags: _toggleDetection(
            config.detectionFlags,
            NmapDetectionFlag.osDetection,
            value,
          ),
        );
      case 'aggressive':
        if (value is! bool) return _invalid(state);
        config = config.copyWith(
          detectionFlags: _toggleDetection(
            config.detectionFlags,
            NmapDetectionFlag.aggressive,
            value,
          ),
        );
      case 'openOnly':
        if (value is! bool) return _invalid(state);
        config = config.copyWith(
          detectionFlags: _toggleDetection(
            config.detectionFlags,
            NmapDetectionFlag.openOnly,
            value,
          ),
        );
      case 'versionIntensity':
        final text = _intText(value);
        if (text == null) return _invalid(state);
        config = config.copyWith(versionIntensity: text);
      case 'timing':
        final timing = _byName(NmapTiming.values, value);
        if (timing == null) return _invalid(state);
        config = config.copyWith(timing: timing);
      case 'minRate':
        final text = _intText(value);
        if (text == null) return _invalid(state);
        config = config.copyWith(minRate: text);
      case 'maxRate':
        final text = _intText(value);
        if (text == null) return _invalid(state);
        config = config.copyWith(maxRate: text);
      case 'hostTimeout':
        if (value is! String) return _invalid(state);
        config = config.copyWith(hostTimeout: value);
      case 'noPing':
        if (value is! bool) return _invalid(state);
        config = config.copyWith(
          discoveryFlags: _toggleDiscovery(
            config.discoveryFlags,
            NmapDiscoveryFlag.noPing,
            value,
          ),
        );
      default:
        return _invalid(state);
    }

    state.config = config;
    state.error = null;
    // The client already owns the field value while editing. Only acknowledge
    // the change when there was a validation alert to clear; echoing every
    // keystroke back over Bluetooth doubles the traffic for no benefit.
    return UiReduceResult(
      state: state,
      patches: hadError
          ? const [UiSetPatch(id: 'validation', path: 'message', value: null)]
          : const [],
    );
  }

  UiReduceResult _next(NmapUiState state) {
    switch (_build(state.config)) {
      case BuildNmapCommandFailed(:final error):
        state.error = error.message;
        return UiReduceResult(state: state, screen: build(state));
      case BuildNmapCommandSuccess():
        final index = NmapStep.values.indexOf(state.step);
        final next = index + 1;
        state.step =
            NmapStep.values[next >= NmapStep.values.length
                ? NmapStep.values.length - 1
                : next];
        state.error = null;
        return UiReduceResult(state: state, screen: build(state));
    }
  }

  UiReduceResult _back(NmapUiState state) {
    final index = NmapStep.values.indexOf(state.step);
    if (index > 0) state.step = NmapStep.values[index - 1];
    state.error = null;
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _start(NmapUiState state, UiScreenContext context) {
    switch (_build(state.config)) {
      case BuildNmapCommandFailed(:final error):
        state.error = error.message;
        return UiReduceResult(state: state, screen: build(state));
      case BuildNmapCommandSuccess(:final command):
        state
          ..phase = NmapPhase.running
          ..commandText = command.display
          ..error = null
          ..report = null
          ..exitCode = null
          ..timedOut = false
          .._cancelled = false;
        state.lines.clear();
        state._pending.clear();
        state._flushTimer?.cancel();
        state._flushTimer = null;
        state._runActive = true;
        final token = ++state._runToken;
        unawaited(_run(state, context, command, token));
        return UiReduceResult(state: state, screen: build(state));
    }
  }

  UiReduceResult _cancel(NmapUiState state, UiScreenContext context) {
    if (!state._runActive) {
      return UiReduceResult(state: state, screen: build(state));
    }
    state._cancelled = true;
    _runService.cancel();
    state._flushTimer?.cancel();
    state._flushTimer = null;
    _flush(state, context, emit: false);
    state.phase = NmapPhase.cancelled;
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _reset(NmapUiState state) {
    state
      ..phase = NmapPhase.configuring
      ..step = NmapStep.target
      ..error = null
      ..report = null
      ..exitCode = null
      ..commandText = null
      ..timedOut = false
      .._cancelled = false
      .._runActive = false
      .._runToken = state._runToken + 1;
    state.lines.clear();
    state._pending.clear();
    state._flushTimer?.cancel();
    state._flushTimer = null;
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _invalid(NmapUiState state) {
    return UiReduceResult(
      state: state,
      error: const InvalidOperation('invalid_event'),
    );
  }

  Future<void> _run(
    NmapUiState state,
    UiScreenContext context,
    NmapCommand command,
    int token,
  ) async {
    RunNmapScanOutput output;
    try {
      output = await _runService.run(
        RunNmapScanInput(
          command: command,
          origin: 'remote-ui',
          // Guardarraíl de sesión de la config vigente: un escaneo lanzado
          // por SDUI nunca queda ilimitado.
          timeout: state.config.inactivityTimeout,
          onLine: (line) => _onLine(state, context, line),
        ),
      );
    } catch (error) {
      output = RunNmapScanFailed(UnexpectedError('$error'));
    }

    if (token != state._runToken) return;
    final cancelled = state._cancelled;
    _flush(state, context, emit: !cancelled);

    switch (output) {
      case RunNmapScanSuccess(:final report, :final exitCode, :final timedOut):
        state.report = report;
        state.exitCode = exitCode;
        state.timedOut = timedOut && !cancelled;
        if (!cancelled) {
          if (timedOut) {
            // La app abortó el escaneo: el reporte es parcial y el exit code
            // no es un fallo de nmap.
            state.phase = NmapPhase.finished;
            state.error = null;
          } else if (exitCode == 0) {
            state.phase = NmapPhase.finished;
            state.error = null;
          } else {
            state.phase = NmapPhase.failed;
            state.error = 'Nmap terminó con el código $exitCode.';
          }
        }
      case RunNmapScanFailed(:final error):
        if (!cancelled) {
          state.phase = NmapPhase.failed;
          state.error = error.message;
        }
    }

    state._runActive = false;
    if (cancelled) state.phase = NmapPhase.cancelled;
    context.emitScreen(build(state));
  }

  void _onLine(NmapUiState state, UiScreenContext context, String line) {
    if (state._cancelled) return;
    state._pending.add(line);
    state._flushTimer ??= Timer(_batchWindow, () {
      _flush(state, context);
    });
  }

  void _flush(NmapUiState state, UiScreenContext context, {bool emit = true}) {
    state._flushTimer?.cancel();
    state._flushTimer = null;
    if (state._pending.isEmpty) return;
    final batch = List<String>.from(state._pending);
    state._pending.clear();
    state.lines.addAll(batch);
    if (state.lines.length > _maxLines) {
      state.lines.removeRange(0, state.lines.length - _maxLines);
    }
    if (emit) {
      context.emitPatches([
        UiAppendPatch(id: 'scan-console', value: batch, max: _maxLines),
      ]);
    }
  }

  BuildNmapCommandOutput _build(NmapScanConfig config) {
    final output = _builder.build(
      BuildNmapCommandInput(config: config, useSudo: false),
    );
    if (output is! BuildNmapCommandSuccess) return output;
    final command = output.command;
    // Ask Nmap for periodic stats so the remote console receives live output
    // even when its normal stdout would stay buffered until the end.
    return BuildNmapCommandSuccess(
      NmapCommand(
        executable: command.executable,
        arguments: [...command.arguments, '-v', '--stats-every', '2s'],
        tokens: [
          ...command.tokens,
          const NmapCommandToken(
            text: '-v',
            kind: NmapTokenKind.option,
            step: NmapStep.advanced,
          ),
          const NmapCommandToken(
            text: '--stats-every 2s',
            kind: NmapTokenKind.option,
            step: NmapStep.advanced,
          ),
        ],
        segments: [
          ...command.segments,
          const NmapCommandSegment(
            title: '-v',
            description:
                'Muestra puertos descubiertos y progreso mientras escanea.',
            step: NmapStep.advanced,
          ),
          const NmapCommandSegment(
            title: '--stats-every 2s',
            description: 'Emite progreso periódico para la consola remota.',
            step: NmapStep.advanced,
          ),
        ],
        summary: '${command.summary} Salida detallada y progreso cada 2 s.',
        isSudo: command.isSudo,
        targets: command.targets,
      ),
    );
  }

  UiNode _configuringRoot(NmapUiState state) {
    return UiNode(
      type: 'screen',
      children: [
        _header(state),
        _stepBody(state),
        _validationAlert(state),
        _wizardActions(state),
      ],
    );
  }

  UiNode _runningRoot(NmapUiState state) {
    return UiNode(
      type: 'screen',
      children: [
        _header(state, subtitle: 'Ejecutando'),
        const UiNode(
          id: 'scan-progress',
          type: 'progress',
          props: {'label': 'Escaneo en curso', 'indeterminate': true},
        ),
        _info('scan-command', 'Comando', state.commandText ?? '', mono: true),
        _console(state),
        UiNode(
          type: 'actions',
          children: [_button('scan.cancel', 'Cancelar', style: 'danger')],
        ),
      ],
    );
  }

  UiNode _resultRoot(NmapUiState state) {
    final subtitle = switch (state.phase) {
      NmapPhase.finished => state.timedOut ? 'Sin actividad' : 'Completado',
      NmapPhase.cancelled => 'Cancelado',
      NmapPhase.failed => 'Falló',
      NmapPhase.configuring || NmapPhase.running => 'Resultado',
    };
    final report = state.report;
    final openPorts =
        report?.hosts
            .expand((host) => host.ports)
            .where((port) => port.state == 'open')
            .length ??
        0;
    return UiNode(
      type: 'screen',
      children: [
        _header(state, subtitle: subtitle),
        UiNode(
          type: 'section',
          props: {'title': 'Resultado'},
          children: [
            _info('result-hosts', 'Hosts', '${report?.hosts.length ?? 0}'),
            _info('result-open-ports', 'Puertos abiertos', '$openPorts'),
            _info(
              'result-exit-code',
              'Código de salida',
              state.exitCode?.toString() ?? '—',
            ),
          ],
        ),
        if (state.timedOut)
          const UiNode(
            id: 'timeout-alert',
            type: 'alert',
            props: {
              'severity': 'warning',
              'message': 'Sin actividad: se abortó el escaneo y se conserva el reporte parcial.',
            },
          ),
        if (state.error != null)
          UiNode(
            id: 'validation',
            type: 'alert',
            props: {'severity': 'error', 'message': state.error},
          ),
        _console(state),
        UiNode(
          type: 'actions',
          children: [_button('scan.new', 'Nuevo escaneo', style: 'primary')],
        ),
      ],
    );
  }

  UiNode _header(NmapUiState state, {String? subtitle}) {
    final index = NmapStep.values.indexOf(state.step);
    return UiNode(
      type: 'header',
      props: {
        'title': 'Nmap',
        'subtitle': subtitle ?? state.step.label,
        'step': index + 1,
        'steps': NmapStep.values.length,
      },
    );
  }

  UiNode _stepBody(NmapUiState state) {
    return switch (state.step) {
      NmapStep.target => UiNode(
        type: 'section',
        props: {'title': 'Objetivo'},
        children: [
          _textField(
            'target',
            'Objetivo (IP, CIDR, rango o nombre)',
            state.config.targets,
            hint: 'Ej.: 192.168.1.0/24, 10.0.0.1-20 o host.local',
          ),
          _textField(
            'exclude',
            'Excluir objetivos',
            state.config.excludeTargets,
          ),
        ],
      ),
      NmapStep.scan => UiNode(
        type: 'section',
        props: {'title': 'Escaneo'},
        children: [
          _enumField('technique', 'Técnica', state.config.technique.name, [
            for (final value in NmapTechnique.values) (value.name, value.label),
          ]),
          _enumField('portPreset', 'Puertos', state.config.portPreset.name, [
            for (final value in NmapPortPreset.values)
              (value.name, value.label),
          ]),
          _textField(
            'idleZombie',
            'Host zombie (solo Idle scan)',
            state.config.idleZombie,
            hint: 'Opcional; solo se usa con la técnica Idle',
          ),
          _intField(
            'topPorts',
            'Cantidad de puertos top',
            state.config.topPorts,
            min: 1,
            max: 65535,
          ),
          _textField(
            'customPorts',
            'Puertos personalizados',
            state.config.customPorts,
          ),
        ],
      ),
      NmapStep.detection => UiNode(
        type: 'section',
        props: {'title': 'Detección'},
        children: [
          _boolField(
            'serviceVersion',
            'Detección de versiones (-sV)',
            state.config.detectionFlags.contains(
              NmapDetectionFlag.serviceVersion,
            ),
          ),
          _boolField(
            'osDetection',
            'Detección de sistema operativo (-O)',
            state.config.detectionFlags.contains(NmapDetectionFlag.osDetection),
          ),
          _boolField(
            'aggressive',
            'Modo agresivo (-A)',
            state.config.detectionFlags.contains(NmapDetectionFlag.aggressive),
          ),
          _boolField(
            'openOnly',
            'Solo puertos abiertos (--open)',
            state.config.detectionFlags.contains(NmapDetectionFlag.openOnly),
          ),
          _intField(
            'versionIntensity',
            'Intensidad de versión (0-9)',
            state.config.versionIntensity,
            min: 0,
            max: 9,
          ),
        ],
      ),
      NmapStep.advanced => UiNode(
        type: 'section',
        props: {'title': 'Avanzado'},
        children: [
          _enumField(
            'timing',
            'Plantilla de timing',
            state.config.timing.name,
            [for (final value in NmapTiming.values) (value.name, value.label)],
          ),
          _intField(
            'minRate',
            'Paquetes por segundo (mínimo)',
            state.config.minRate,
          ),
          _intField(
            'maxRate',
            'Paquetes por segundo (máximo)',
            state.config.maxRate,
          ),
          _textField(
            'hostTimeout',
            'Tiempo máximo por host',
            state.config.hostTimeout,
          ),
          _boolField(
            'noPing',
            'Sin ping (-Pn)',
            state.config.discoveryFlags.contains(NmapDiscoveryFlag.noPing),
          ),
        ],
      ),
      NmapStep.confirm => _confirmBody(state),
    };
  }

  UiNode _confirmBody(NmapUiState state) {
    final output = _build(state.config);
    final command = output is BuildNmapCommandSuccess
        ? output.command.display
        : '—';
    return UiNode(
      type: 'section',
      props: {'title': 'Confirmar'},
      children: [
        _info('confirm-target', 'Objetivo', state.config.targets),
        _info('confirm-command', 'Comando', command, mono: true),
      ],
    );
  }

  UiNode _validationAlert(NmapUiState state) {
    var message = state.error;
    if (message == null) {
      final output = _build(state.config);
      if (output is BuildNmapCommandFailed) message = output.error.message;
    }
    return UiNode(
      id: 'validation',
      type: 'alert',
      props: {'severity': 'error', 'message': message},
    );
  }

  UiNode _wizardActions(NmapUiState state) {
    if (state.step == NmapStep.confirm) {
      final valid = _build(state.config) is BuildNmapCommandSuccess;
      return UiNode(
        type: 'actions',
        children: [
          _button('back', 'Atrás'),
          _button('scan.start', 'Escanear', style: 'primary', enabled: valid),
          _navButton('nav.home', 'Inicio', 'home'),
        ],
      );
    }
    final index = NmapStep.values.indexOf(state.step);
    return UiNode(
      type: 'actions',
      children: [
        if (index > 0) _button('back', 'Atrás'),
        _button('next', 'Siguiente', style: 'primary'),
        _navButton('nav.home', 'Inicio', 'home'),
      ],
    );
  }

  UiNode _console(NmapUiState state) {
    return UiNode(
      id: 'scan-console',
      type: 'console',
      props: {'lines': state.lines, 'max': _maxLines},
    );
  }

  UiNode _textField(String id, String label, String value, {String? hint}) {
    return UiNode(
      id: id,
      type: 'field',
      props: {'kind': 'text', 'label': label, 'value': value, 'hint': ?hint},
      action: const UiAction(type: 'event', event: 'change'),
    );
  }

  UiNode _intField(String id, String label, String raw, {int? min, int? max}) {
    return UiNode(
      id: id,
      type: 'field',
      props: {
        'kind': 'integer',
        'label': label,
        'value': int.tryParse(raw.trim()),
        'min': ?min,
        'max': ?max,
      },
      action: const UiAction(type: 'event', event: 'change'),
    );
  }

  UiNode _boolField(String id, String label, bool value) {
    return UiNode(
      id: id,
      type: 'field',
      props: {'kind': 'bool', 'label': label, 'value': value},
      action: const UiAction(type: 'event', event: 'change'),
    );
  }

  UiNode _enumField(
    String id,
    String label,
    String value,
    List<(String, String)> choices,
  ) {
    return UiNode(
      id: id,
      type: 'field',
      props: {
        'kind': 'enum',
        'label': label,
        'value': value,
        'choices': [
          for (final choice in choices)
            {'value': choice.$1, 'label': choice.$2},
        ],
      },
      action: const UiAction(type: 'event', event: 'change'),
    );
  }

  UiNode _info(String id, String label, String value, {bool mono = false}) {
    return UiNode(
      id: id,
      type: 'info',
      props: {'label': label, 'value': value, 'mono': mono},
    );
  }

  UiNode _button(
    String id,
    String label, {
    String style = 'secondary',
    bool enabled = true,
  }) {
    return UiNode(
      id: id,
      type: 'button',
      props: {'label': label, 'style': style, 'enabled': enabled},
      action: const UiAction(type: 'event', event: 'press'),
    );
  }

  /// Navigation button: the client sends `ui.navigate` instead of an event.
  UiNode _navButton(String id, String label, String target) {
    return UiNode(
      id: id,
      type: 'button',
      props: {'label': label, 'style': 'secondary', 'enabled': true},
      action: UiAction.navigate(target),
    );
  }

  T? _byName<T extends Enum>(List<T> values, Object? raw) {
    if (raw is! String) return null;
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return null;
  }

  String? _intText(Object? value) {
    if (value == null) return '';
    if (value is int) return '$value';
    if (value is num) return value.toInt().toString();
    if (value is String) return value.trim();
    return null;
  }

  Set<NmapDetectionFlag> _toggleDetection(
    Set<NmapDetectionFlag> flags,
    NmapDetectionFlag flag,
    bool enabled,
  ) {
    final next = Set<NmapDetectionFlag>.of(flags);
    if (enabled) {
      next.add(flag);
    } else {
      next.remove(flag);
    }
    return next;
  }

  Set<NmapDiscoveryFlag> _toggleDiscovery(
    Set<NmapDiscoveryFlag> flags,
    NmapDiscoveryFlag flag,
    bool enabled,
  ) {
    final next = Set<NmapDiscoveryFlag>.of(flags);
    if (enabled) {
      next.add(flag);
    } else {
      next.remove(flag);
    }
    return next;
  }
}
