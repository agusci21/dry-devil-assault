// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_error_text.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_param_spec.dart';
import 'package:dry_devil/modules/dos/entities/dos_requirement.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/command_builder/dos_argv_support.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_output.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_patch.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

/// Lifecycle of the remote DoS screen.
enum DosUiPhase { configuring, running, finished, failed }

/// Mutable server-side state of the remote DoS screen.
///
/// The work lives here instead of in `DosCubit` so the control daemon can build
/// the exact same screen without importing Flutter.
final class DosUiState {
  bool initialized = false;
  DosUiPhase phase = DosUiPhase.configuring;

  DosCapabilities? capabilities;
  List<DosRunRecord> history = const <DosRunRecord>[];

  String? techniqueId;
  String target = '';
  Map<String, Object?> params = const <String, Object?>{};

  String? sessionId;
  final List<String> lines = <String>[];
  String? error;

  /// Context of the last request that reduced an event. Live session events
  /// may arrive after the request that started them has returned, so the
  /// subscription reads the freshest sinks from here.
  UiScreenContext? context;

  StreamSubscription<DosSessionEvent>? _events;

  bool get isBusy => phase == DosUiPhase.running || sessionId != null;
}

/// Server-driven DoS screen: capabilities, technique, target, parameters,
/// live console and the last runs.
final class DosUiScreen implements IUiScreenDefinition {
  DosUiScreen({
    required IDosService service,
    required DosTechniqueCatalog catalog,
  }) : _service = service,
       _catalog = catalog;

  static const int _maxLines = 500;
  static const int _historyLimit = 5;

  final IDosService _service;
  final DosTechniqueCatalog _catalog;

  @override
  String get id => 'dos';

  @override
  String get title => 'DoS';

  @override
  Object createState() => DosUiState();

  @override
  Future<void> initialize(Object rawState) async {
    if (rawState is! DosUiState) return;
    final state = rawState;
    if (state.initialized) return;
    state.initialized = true;

    CheckDosCapabilitiesOutput output;
    try {
      output = await _service.checkCapabilities(
        const CheckDosCapabilitiesInput(),
      );
    } catch (error) {
      output = CheckDosCapabilitiesFailed(UnexpectedError('$error'));
    }

    switch (output) {
      case CheckDosCapabilitiesSuccess(:final capabilities):
        final activeSessionId = capabilities.activeSessionId;
        state
          ..capabilities = capabilities
          ..phase = activeSessionId == null
              ? DosUiPhase.configuring
              : DosUiPhase.running
          ..sessionId = activeSessionId
          ..error = null;
        await _loadHistory(state);
        if (activeSessionId != null) _subscribe(state);
      case CheckDosCapabilitiesFailed(:final error):
        state
          ..phase = DosUiPhase.failed
          ..error = dosErrorMessage(error);
    }
  }

  @override
  bool isBusy(Object rawState) {
    return rawState is DosUiState && rawState.isBusy;
  }

  @override
  UiScreen build(Object rawState) {
    final state = rawState as DosUiState;
    final spec = _selectedSpec(state);
    final editable = !state.isBusy;
    final readiness = spec == null || state.isBusy
        ? null
        : _readinessError(spec, state);
    final ackRequired = state.phase == DosUiPhase.finished;

    return UiScreen(
      id: id,
      title: title,
      revision: 0,
      root: UiNode(
        type: 'screen',
        children: [
          _header(state),
          _capabilitiesSection(state),
          _techniqueSection(state, editable: editable),
          if (spec != null && spec.riskNote.trim().isNotEmpty)
            _riskNotice(spec),
          _targetSection(state, spec, editable: editable),
          if (spec != null && _advancedParams(spec).isNotEmpty)
            _advancedSection(state, spec, editable: editable),
          if (state.error != null) _errorAlert(state),
          if (readiness != null && state.error == null)
            _readinessNotice(readiness),
          if (ackRequired) _acknowledgementNotice(),
          _actions(state, spec),
          if (state.phase == DosUiPhase.running ||
              state.phase == DosUiPhase.finished)
            _console(state),
          _historySection(state),
        ],
      ),
    );
  }

  @override
  Future<UiReduceResult> reduce(
    Object rawState,
    UiEvent event,
    UiScreenContext context,
  ) async {
    if (rawState is! DosUiState) {
      return UiReduceResult(
        state: rawState,
        error: const InvalidOperation('invalid_event'),
      );
    }
    final state = rawState;
    state.context = context;
    return switch (event.event) {
      'change' => _change(state, event),
      'press' => await _press(state, event),
      _ => _invalid(state),
    };
  }

  // ---------------------------------------------------------------------
  // Events
  // ---------------------------------------------------------------------

  UiReduceResult _change(DosUiState state, UiEvent event) {
    final node = event.node;
    if (node == null) return _invalid(state);
    final value = event.value;

    switch (node) {
      case 'technique':
        if (value is! String) return _invalid(state);
        final selected = _availableTechnique(state, value);
        if (selected == null) return _invalid(state);
        state
          ..techniqueId = selected.id
          ..params = _initialParams(selected, state.capabilities)
          ..error = null;
      case 'target':
        if (value is! String) return _invalid(state);
        state
          ..target = value
          ..error = null;
      default:
        if (!node.startsWith('param:')) return _invalid(state);
        final name = node.substring('param:'.length);
        final spec = _selectedSpec(state);
        final param = spec?.param(name);
        if (spec == null || param == null) return _invalid(state);
        final next = _coerceParam(param, spec, state, value);
        if (next == null) return _invalid(state);
        state
          ..params = <String, Object?>{...state.params, name: next}
          ..error = null;
    }

    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _press(DosUiState state, UiEvent event) async {
    switch (event.node) {
      case 'dos.start':
        return _start(state);
      case 'dos.stop':
        return _stop(state);
      case 'dos.history':
        return _reloadHistory(state);
      case 'dos.reset':
        return _reset(state);
      default:
        return _invalid(state);
    }
  }

  Future<UiReduceResult> _start(DosUiState state) async {
    if (state.phase == DosUiPhase.running) {
      return UiReduceResult(state: state, screen: build(state));
    }
    // After a completed run the operator must acknowledge the outcome and the
    // risk notice by returning to configuration («Nueva prueba»), mirroring
    // the explicit confirmation step of the local panel. A failed capabilities
    // probe is not an outcome: retrying re-runs the probe instead.
    if (state.phase == DosUiPhase.finished) {
      state.error =
          'Revisá el aviso de riesgo y pulsá Nueva prueba antes de iniciar.';
      return UiReduceResult(state: state, screen: build(state));
    }
    if (state.capabilities == null) {
      state.initialized = false;
      await initialize(state);
      return UiReduceResult(state: state, screen: build(state));
    }
    final spec = _selectedSpec(state);
    if (spec == null) {
      state.error = 'Selecciona una técnica antes de iniciar.';
      return UiReduceResult(state: state, screen: build(state));
    }
    final target = state.target.trim();
    if (!_isReady(spec, state)) {
      state.error =
          _readinessError(spec, state) ??
          'Completa la configuración antes de iniciar.';
      return UiReduceResult(state: state, screen: build(state));
    }

    state
      ..error = null
      ..lines.clear();
    // Subscribe before starting so a very short run cannot finish before the
    // screen has attached to the supervisor event stream.
    _subscribe(state);
    StartDosAttackOutput output;
    try {
      output = await _service.start(
        StartDosAttackInput(
          config: DosRunConfig(
            techniqueId: spec.id,
            target: target,
            params: <String, Object?>{...state.params},
          ),
          confirmed: true,
        ),
      );
    } catch (error) {
      output = StartDosAttackFailed(UnexpectedError('$error'));
    }

    switch (output) {
      case StartDosAttackSuccess(:final session):
        state
          ..phase = DosUiPhase.running
          ..sessionId = session.id
          ..error = null;
      case StartDosAttackFailed(:final error):
        final subscription = state._events;
        state
          .._events = null
          ..error = dosErrorMessage(error);
        if (subscription != null) unawaited(subscription.cancel());
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _stop(DosUiState state) async {
    final hasActiveSession =
        state.phase == DosUiPhase.running ||
        (state.capabilities?.hasActiveSession ?? false);
    if (!hasActiveSession) {
      return UiReduceResult(state: state, screen: build(state));
    }

    StopDosAttackOutput output;
    try {
      output = await _service.stop(const StopDosAttackInput(sessionId: null));
    } catch (error) {
      output = StopDosAttackFailed(UnexpectedError('$error'));
    }

    switch (output) {
      case StopDosAttackSuccess():
        final subscription = state._events;
        state
          .._events = null
          ..phase = DosUiPhase.finished
          ..sessionId = null
          ..error = null;
        if (subscription != null) unawaited(subscription.cancel());
        await _loadHistory(state);
      case StopDosAttackFailed(:final error):
        final subscription = state._events;
        state
          .._events = null
          ..phase = DosUiPhase.finished
          ..sessionId = null
          ..error = dosErrorMessage(error);
        if (subscription != null) unawaited(subscription.cancel());
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _reloadHistory(DosUiState state) async {
    await _loadHistory(state);
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _reset(DosUiState state) async {
    final subscription = state._events;
    state._events = null;
    if (subscription != null) unawaited(subscription.cancel());

    state
      ..phase = DosUiPhase.configuring
      ..sessionId = null
      ..error = null;
    state.lines.clear();
    if (state.capabilities == null) {
      state.initialized = false;
      await initialize(state);
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _invalid(DosUiState state) {
    return UiReduceResult(
      state: state,
      error: const InvalidOperation('invalid_event'),
    );
  }

  // ---------------------------------------------------------------------
  // Live session
  // ---------------------------------------------------------------------

  void _subscribe(DosUiState state) {
    final previous = state._events;
    state._events = null;
    if (previous != null) unawaited(previous.cancel());
    state._events = _service.events.listen((event) => _onEvent(state, event));
  }

  void _onEvent(DosUiState state, DosSessionEvent event) {
    switch (event) {
      case DosSessionStarted(:final sessionId):
        state.sessionId = sessionId;
      case DosSessionLog(:final text):
        state.lines.add(text);
        if (state.lines.length > _maxLines) {
          state.lines.removeRange(0, state.lines.length - _maxLines);
        }
        state.context?.emitPatches([
          UiAppendPatch(id: 'dos-console', value: [text], max: _maxLines),
        ]);
      case DosSessionFinished():
        final subscription = state._events;
        state
          ..phase = DosUiPhase.finished
          ..sessionId = null
          .._events = null;
        if (subscription != null) unawaited(subscription.cancel());
        unawaited(_finish(state));
    }
  }

  Future<void> _finish(DosUiState state) async {
    await _loadHistory(state);
    state.context?.emitScreen(build(state));
  }

  Future<void> _loadHistory(DosUiState state) async {
    Result<List<DosRunRecord>> result;
    try {
      result = await _service.history(limit: _historyLimit);
    } catch (error) {
      result = Failure<List<DosRunRecord>>(UnexpectedError('$error'));
    }
    switch (result) {
      case Success(:final value):
        state
          ..history = value.take(_historyLimit).toList(growable: false)
          ..error = null;
      case Failure(:final error):
        state.error = dosErrorMessage(error);
    }
  }

  // ---------------------------------------------------------------------
  // Builders
  // ---------------------------------------------------------------------

  UiNode _header(DosUiState state) {
    return UiNode(
      type: 'header',
      props: {'title': title, 'subtitle': _phaseLabel(state.phase)},
    );
  }

  UiNode _capabilitiesSection(DosUiState state) {
    final capabilities = state.capabilities;
    final active = state.sessionId;
    return UiNode(
      type: 'section',
      props: {'title': 'Capacidades'},
      children: [
        _info(
          'dos-root',
          'Root',
          capabilities == null ? '—' : (capabilities.isRoot ? 'Sí' : 'No'),
        ),
        for (final toolId in DosToolId.values)
          _info(
            'dos-tool-${toolId.name}',
            toolId.label,
            _toolStatus(capabilities, toolId),
          ),
        _info('dos-session', 'Sesión activa', active ?? '—'),
      ],
    );
  }

  UiNode _techniqueSection(DosUiState state, {required bool editable}) {
    final available = _availableTechniques(state);
    return UiNode(
      type: 'section',
      props: {'title': 'Técnica'},
      children: [
        if (available.isEmpty)
          const UiNode(
            id: 'dos-techniques-empty',
            type: 'alert',
            props: {
              'severity': 'warning',
              'message':
                  'No hay técnicas ejecutables; revisá capacidades y '
                  'herramientas instaladas.',
            },
          )
        else
          _enumField('technique', 'Técnica', state.techniqueId ?? '', [
            for (final spec in available) (spec.id, spec.label),
          ], enabled: editable),
      ],
    );
  }

  UiNode _targetSection(
    DosUiState state,
    DosTechniqueSpec? spec, {
    required bool editable,
  }) {
    final basic = spec == null
        ? const <DosParamSpec>[]
        : [
            for (final param in spec.params)
              if (!param.advanced) param,
          ];
    final wireless = spec?.family == DosFamily.wireless;
    final showsTarget = spec == null || (spec.requiresTarget && !wireless);
    final monitorNotice = _monitorNotice(spec, state);
    return UiNode(
      type: 'section',
      props: {
        'title': showsTarget
            ? 'Objetivo y parámetros'
            : 'Interfaz y parámetros',
      },
      children: [
        ?monitorNotice,
        if (showsTarget)
          _textField(
            'target',
            'Objetivo',
            state.target,
            enabled: editable,
            hint: 'IP o nombre del objetivo',
          ),
        if (spec == null)
          const UiNode(
            id: 'dos-params-empty',
            type: 'text',
            props: {
              'text': 'Selecciona una técnica para configurar sus parámetros.',
            },
          ),
        if (spec != null)
          for (final param in basic)
            _paramField(param, spec, state, editable: editable),
      ],
    );
  }

  UiNode _advancedSection(
    DosUiState state,
    DosTechniqueSpec spec, {
    required bool editable,
  }) {
    return UiNode(
      type: 'section',
      props: {'title': 'Opciones avanzadas'},
      children: [
        for (final param in _advancedParams(spec))
          _paramField(param, spec, state, editable: editable),
      ],
    );
  }

  UiNode _paramField(
    DosParamSpec param,
    DosTechniqueSpec spec,
    DosUiState state, {
    required bool editable,
  }) {
    final value = state.params[param.name];
    final nodeId = 'param:${param.name}';

    switch (param.type) {
      case DosParamType.integer:
      case DosParamType.port:
        return UiNode(
          id: nodeId,
          type: 'field',
          props: {
            'kind': 'integer',
            'label': param.label,
            'value': _intValue(value, param),
            if (param.min != null) 'min': param.min,
            if (param.max != null) 'max': param.max,
            'enabled': editable,
          },
          action: const UiAction(type: 'event', event: 'change'),
        );
      case DosParamType.boolean:
        return UiNode(
          id: nodeId,
          type: 'field',
          props: {
            'kind': 'bool',
            'label': param.label,
            'value': value == true,
            'enabled': editable,
          },
          action: const UiAction(type: 'event', event: 'change'),
        );
      case DosParamType.choice:
      case DosParamType.payload:
        return _enumField(nodeId, param.label, _choiceValue(param, value), [
          for (final choice in param.choices) (choice.value, choice.label),
        ], enabled: editable);
      case DosParamType.ip:
        return _textField(
          nodeId,
          param.label,
          value?.toString() ?? '',
          enabled: editable,
        );
      case DosParamType.mac:
        return _macField(nodeId, param, value, enabled: editable);
      case DosParamType.interface:
        final options = _interfaceOptions(spec, state.capabilities);
        if (options.isEmpty) {
          return _textField(
            nodeId,
            param.label,
            value?.toString() ?? '',
            enabled: editable,
          );
        }
        return _enumField(
          nodeId,
          param.label,
          _interfaceValue(value, options),
          [
            for (final option in options)
              (option, _interfaceLabel(option, state.capabilities)),
          ],
          enabled: editable,
        );
    }
  }

  UiNode _errorAlert(DosUiState state) {
    return UiNode(
      id: 'dos-error',
      type: 'alert',
      props: {'severity': 'error', 'message': state.error},
    );
  }

  /// Every technique exposes its risk note before the operator starts.
  UiNode _riskNotice(DosTechniqueSpec spec) {
    return UiNode(
      id: 'dos-risk',
      type: 'alert',
      props: {
        'severity': 'warning',
        'message': 'Riesgo ${spec.risk.label}: ${spec.riskNote}',
      },
    );
  }

  /// Visible reason why «Iniciar» stays disabled.
  UiNode _readinessNotice(String message) {
    return UiNode(
      id: 'dos-readiness',
      type: 'alert',
      props: {'severity': 'warning', 'message': message},
    );
  }

  /// The local panel requires an explicit confirmation step before every run.
  /// The remote screen has no separate confirm phase, so returning to
  /// configuration with «Nueva prueba» is the explicit acknowledgement.
  UiNode _acknowledgementNotice() {
    return const UiNode(
      id: 'dos-ack-required',
      type: 'text',
      props: {
        'text':
            'Revisá el aviso de riesgo y pulsá Nueva prueba para volver a '
            'configurar antes de iniciar otra vez.',
      },
    );
  }

  UiNode _console(DosUiState state) {
    return UiNode(
      id: 'dos-console',
      type: 'console',
      props: {'lines': state.lines, 'max': _maxLines},
    );
  }

  UiNode _historySection(DosUiState state) {
    final records = state.history.take(_historyLimit).toList(growable: false);
    return UiNode(
      type: 'section',
      props: {'title': 'Historial'},
      children: [
        if (records.isEmpty)
          const UiNode(
            id: 'dos-history-empty',
            type: 'text',
            props: {'text': 'Sin ejecuciones registradas.'},
          )
        else
          for (var index = 0; index < records.length; index++)
            _historyItem(index, records[index]),
      ],
    );
  }

  UiNode _historyItem(int index, DosRunRecord record) {
    final spec = _catalog.byId(record.techniqueId);
    final label = spec?.label ?? record.techniqueId.replaceAll('_', ' ');
    final target = record.target.trim().isEmpty ? '—' : record.target.trim();
    return _info(
      'dos-history-$index',
      label,
      '$target · ${_outcomeLabel(record.outcome)} · '
          '${Format.dateTime(record.startedAt)}',
    );
  }

  UiNode _actions(DosUiState state, DosTechniqueSpec? spec) {
    final ackRequired = state.phase == DosUiPhase.finished;
    final canStart =
        !state.isBusy &&
        !ackRequired &&
        (state.capabilities == null || (spec != null && _isReady(spec, state)));
    return UiNode(
      type: 'actions',
      children: [
        _button('dos.start', 'Iniciar', style: 'primary', enabled: canStart),
        if (state.sessionId != null)
          _button('dos.stop', 'Detener', style: 'danger'),
        _button('dos.history', 'Actualizar historial'),
        if (ackRequired) _button('dos.reset', 'Nueva prueba'),
        _navButton('nav.home', 'Inicio', 'home'),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  List<DosTechniqueSpec> _availableTechniques(DosUiState state) {
    final capabilities = state.capabilities;
    if (capabilities == null) return const <DosTechniqueSpec>[];
    return [
      for (final family in DosFamily.values)
        if (_catalog.supportsFamily(family))
          for (final spec in _catalog.forFamily(family))
            if (_catalog.availability(spec, capabilities).available) spec,
    ];
  }

  DosTechniqueSpec? _availableTechnique(DosUiState state, String id) {
    for (final spec in _availableTechniques(state)) {
      if (spec.id == id) return spec;
    }
    return null;
  }

  DosTechniqueSpec? _selectedSpec(DosUiState state) {
    final id = state.techniqueId;
    return id == null ? null : _catalog.byId(id);
  }

  /// Whether [spec] has everything it needs to start with [state].
  ///
  /// The target is only mandatory for techniques that declare it, the
  /// interface must be selected when the technique exposes that parameter, and
  /// every required parameter needs a present, non-empty value.
  bool _isReady(DosTechniqueSpec spec, DosUiState state) =>
      _readinessError(spec, state) == null;

  /// Short, user-facing reason why [spec] cannot start yet, or `null`.
  String? _readinessError(DosTechniqueSpec spec, DosUiState state) {
    final wireless = spec.family == DosFamily.wireless;
    if (spec.requiresTarget && !wireless && state.target.trim().isEmpty) {
      return 'Selecciona un objetivo antes de iniciar.';
    }
    if (spec.param('interface') != null &&
        _isBlank(state.params['interface'])) {
      return wireless
          ? 'Selecciona la interfaz WiFi antes de iniciar.'
          : 'Selecciona la interfaz antes de iniciar.';
    }
    if (wireless) {
      final selected = _textParam(state, 'interface');
      final options = _interfaceOptions(spec, state.capabilities);
      if (options.isNotEmpty && !options.contains(selected)) {
        return 'Selecciona una interfaz WiFi válida.';
      }
    }
    final bssid = spec.param('bssid');
    if (bssid != null) {
      final value = _textParam(state, 'bssid');
      if (bssid.required && !DosArgvSupport.isUsableMac(value)) {
        return 'Completa el BSSID del punto de acceso.';
      }
      if (!bssid.required &&
          value.isNotEmpty &&
          !DosArgvSupport.isUsableMac(value)) {
        return 'Completa el BSSID opcional o déjalo vacío.';
      }
    }
    final client = spec.param('client');
    if (client != null) {
      final value = _textParam(state, 'client');
      if (value.isNotEmpty && !DosArgvSupport.isUsableMac(value)) {
        return 'Completa la MAC del cliente o déjala vacía.';
      }
    }
    for (final param in spec.params) {
      if (!param.required) continue;
      if (_isBlank(state.params[param.name])) {
        return 'Completa ${param.label} antes de iniciar.';
      }
    }
    return null;
  }

  String _textParam(DosUiState state, String name) {
    return state.params[name]?.toString().trim() ?? '';
  }

  bool _isBlank(Object? value) {
    if (value == null) return true;
    if (value is String) return value.trim().isEmpty;
    return false;
  }

  List<DosParamSpec> _advancedParams(DosTechniqueSpec spec) {
    return [
      for (final param in spec.params)
        if (param.advanced) param,
    ];
  }

  Map<String, Object?> _initialParams(
    DosTechniqueSpec spec,
    DosCapabilities? capabilities,
  ) {
    final values = <String, Object?>{};
    for (final param in spec.params) {
      if (param.defaultValue != null) {
        values[param.name] = param.defaultValue;
      }
    }
    if (spec.param('interface') != null) {
      final options = _interfaceOptions(spec, capabilities);
      values['interface'] = options.isEmpty ? '' : options.first;
    }
    return values;
  }

  List<String> _interfaceOptions(
    DosTechniqueSpec spec,
    DosCapabilities? capabilities,
  ) {
    if (capabilities == null) return const <String>[];
    if (spec.family == DosFamily.wireless) {
      return capabilities.wirelessInterfaceOptions;
    }
    return spec.requires(DosRequirement.monitorMode)
        ? capabilities.monitorInterfaces
        : capabilities.interfaces;
  }

  /// Short status for a wireless interface option.
  String _interfaceLabel(String name, DosCapabilities? capabilities) {
    if (capabilities == null) return name;
    final isMonitor =
        capabilities.monitorInterfaces.contains(name) ||
        capabilities.wirelessInterfaces.any(
          (iface) => iface.name == name && iface.isMonitor,
        );
    if (isMonitor) return '$name · ya en modo monitor';
    if (capabilities.monitorableInterfaces.contains(name)) {
      return '$name · se cambiará a modo monitor';
    }
    return name;
  }

  /// Warning shown before a monitor-mode run; `null` for other techniques.
  UiNode? _monitorNotice(DosTechniqueSpec? spec, DosUiState state) {
    if (spec == null || !spec.requires(DosRequirement.monitorMode)) {
      return null;
    }
    final iface = _textParam(state, 'interface');
    final alreadyMonitor =
        iface.isNotEmpty &&
        _interfaceLabel(iface, state.capabilities).contains('ya en modo');
    return UiNode(
      id: 'dos-monitor-notice',
      type: 'alert',
      props: {
        'severity': 'warning',
        'message': alreadyMonitor
            ? 'La interfaz ya está en modo monitor; el WiFi se cortará '
                  'durante la prueba.'
            : 'Se activará el modo monitor y se cortará el WiFi durante '
                  'la prueba.',
      },
    );
  }

  Object? _coerceParam(
    DosParamSpec param,
    DosTechniqueSpec spec,
    DosUiState state,
    Object? value,
  ) {
    switch (param.type) {
      case DosParamType.integer:
      case DosParamType.port:
        return _parseInt(value);
      case DosParamType.boolean:
        return value is bool ? value : null;
      case DosParamType.choice:
      case DosParamType.payload:
        if (value is! String) return null;
        for (final choice in param.choices) {
          if (choice.value == value) return value;
        }
        return null;
      case DosParamType.ip:
      case DosParamType.mac:
        return value is String ? value : null;
      case DosParamType.interface:
        if (value is! String) return null;
        final options = _interfaceOptions(spec, state.capabilities);
        if (options.isNotEmpty && !options.contains(value)) return null;
        return value;
    }
  }

  int? _parseInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  int _intValue(Object? value, DosParamSpec param) {
    final parsed = _parseInt(value);
    if (parsed != null) return parsed;
    final fallback = param.defaultValue;
    if (fallback is int) return fallback;
    if (fallback is num) return fallback.toInt();
    return param.min ?? 0;
  }

  String _choiceValue(DosParamSpec param, Object? value) {
    final current = value?.toString();
    for (final choice in param.choices) {
      if (choice.value == current) return current!;
    }
    final fallback = param.defaultValue?.toString();
    for (final choice in param.choices) {
      if (choice.value == fallback) return fallback!;
    }
    return param.choices.isEmpty ? '' : param.choices.first.value;
  }

  String _interfaceValue(Object? value, List<String> options) {
    final current = value?.toString();
    if (current != null && options.contains(current)) return current;
    return options.first;
  }

  String _toolStatus(DosCapabilities? capabilities, DosToolId toolId) {
    if (capabilities == null) return '—';
    return capabilities.isInstalled(toolId) ? 'Instalado' : 'Falta';
  }

  String _phaseLabel(DosUiPhase phase) => switch (phase) {
    DosUiPhase.configuring => 'Configurando',
    DosUiPhase.running => 'Ejecutando',
    DosUiPhase.finished => 'Finalizado',
    DosUiPhase.failed => 'Falló',
  };

  String _outcomeLabel(DosOutcome outcome) => switch (outcome) {
    DosOutcome.none => 'Sin resultado',
    DosOutcome.completed => 'Completado',
    DosOutcome.failed => 'Falló',
    DosOutcome.cancelled => 'Cancelado',
    DosOutcome.interrupted => 'Interrumpido',
  };

  /// Editable MAC field.
  ///
  /// The wire `kind` is `text` so clients without MAC support still render it
  /// as a validated text input. `format:mac` is optional metadata: renderers
  /// that understand it may split the value into six byte editors; the rest
  /// ignore it. The server validates the MAC on `change` either way.
  UiNode _macField(
    String id,
    DosParamSpec param,
    Object? value, {
    required bool enabled,
  }) {
    return UiNode(
      id: id,
      type: 'field',
      props: {
        'kind': 'text',
        'format': 'mac',
        'label': param.label,
        'value': value?.toString() ?? '',
        'bytes': 6,
        'separator': ':',
        'enabled': enabled,
        if (param.help.isNotEmpty) 'hint': param.help,
      },
      action: const UiAction(type: 'event', event: 'change'),
    );
  }

  UiNode _textField(
    String id,
    String label,
    String value, {
    required bool enabled,
    String? hint,
  }) {
    return UiNode(
      id: id,
      type: 'field',
      props: {
        'kind': 'text',
        'label': label,
        'value': value,
        'enabled': enabled,
        'hint': ?hint,
      },
      action: const UiAction(type: 'event', event: 'change'),
    );
  }

  UiNode _enumField(
    String id,
    String label,
    String value,
    List<(String, String)> choices, {
    required bool enabled,
  }) {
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
        'enabled': enabled,
      },
      action: const UiAction(type: 'event', event: 'change'),
    );
  }

  UiNode _info(String id, String label, String value) {
    return UiNode(
      id: id,
      type: 'info',
      props: {'label': label, 'value': value},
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

  UiNode _navButton(String id, String label, String target) {
    return UiNode(
      id: id,
      type: 'button',
      props: {'label': label, 'style': 'secondary', 'enabled': true},
      action: UiAction.navigate(target),
    );
  }
}
