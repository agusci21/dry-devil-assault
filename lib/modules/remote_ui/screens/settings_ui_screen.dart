// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/i_field_control_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_output.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

/// Mutable state of the remote Settings screen.
final class SettingsUiState {
  bool installed = false;
  bool supported = false;
  String mode = '';
  String selectedMode = 'gadget';
  bool running = false;
  bool rebootRequired = false;
  bool busy = false;
  bool confirmReboot = false;
  String message = '';
}

/// Remote settings screen: selects how the single USB data port is used.
final class SettingsUiScreen implements IUiScreenDefinition {
  SettingsUiScreen({required IFieldControlService service})
    : _service = service;

  final IFieldControlService _service;

  @override
  String get id => 'settings';

  @override
  String get title => 'Ajustes';

  @override
  Object createState() => SettingsUiState();

  @override
  Future<void> initialize(Object state) async {
    if (state is SettingsUiState) await _refresh(state);
  }

  @override
  bool isBusy(Object state) => state is SettingsUiState && state.busy;

  @override
  UiScreen build(Object rawState) {
    final state = rawState as SettingsUiState;
    final available = state.installed && state.supported;
    return UiScreen(
      id: id,
      title: title,
      revision: 0,
      root: UiNode(
        type: 'screen',
        children: [
          const UiNode(
            type: 'header',
            props: {'title': 'Ajustes', 'subtitle': 'Puerto de datos USB'},
          ),
          UiNode(
            type: 'section',
            props: {'title': 'Puerto de datos USB'},
            children: [
              if (!available) ...[
                UiNode(
                  type: 'text',
                  props: {
                    'text': !state.installed
                        ? 'El script dry-devil-data-port no está instalado. '
                              'Actualizá el paquete .deb.'
                        : 'Este equipo no tiene un único puerto de datos. La '
                              'selección gadget/host solo aplica a Raspberry '
                              'Pi Zero / Zero 2 W.',
                  },
                ),
                UiNode(
                  type: 'info',
                  props: {
                    'label': 'Estado',
                    'value': !state.installed
                        ? 'No instalado'
                        : 'No disponible',
                  },
                ),
              ] else ...[
                const UiNode(
                  type: 'text',
                  props: {
                    'text':
                        'Elegí cómo usar el único puerto de datos. Gadget '
                        'conecta el equipo a una PC/celular; host permite teclado '
                        'y mouse USB. El cambio requiere reiniciar.',
                  },
                ),
                UiNode(
                  id: 'data-port-mode',
                  type: 'field',
                  props: {
                    'kind': 'enum',
                    'label': 'Modo del puerto',
                    'value': state.selectedMode,
                    'choices': const [
                      {'value': 'gadget', 'label': 'Gadget (PC/celular)'},
                      {'value': 'host', 'label': 'Host (teclado/mouse)'},
                    ],
                  },
                  action: const UiAction(type: 'event', event: 'change'),
                ),
                if (state.rebootRequired)
                  const UiNode(
                    type: 'alert',
                    props: {
                      'severity': 'warning',
                      'message': 'Reiniciá el equipo para aplicar el cambio.',
                    },
                  ),
                if (state.confirmReboot)
                  const UiNode(
                    type: 'alert',
                    props: {
                      'severity': 'warning',
                      'message':
                          '¿Reiniciar ahora? Se cortará la conexión remota.',
                    },
                  ),
              ],
              if (state.message.isNotEmpty)
                UiNode(
                  type: 'alert',
                  props: {'severity': 'info', 'message': state.message},
                ),
            ],
          ),
          UiNode(
            type: 'actions',
            children: [
              if (available)
                const UiNode(
                  id: 'data-port-apply',
                  type: 'button',
                  props: {'label': 'Aplicar', 'style': 'primary'},
                  action: UiAction(type: 'event', event: 'press'),
                ),
              if (available && state.rebootRequired && !state.confirmReboot)
                const UiNode(
                  id: 'data-port-reboot',
                  type: 'button',
                  props: {
                    'label': 'Reiniciar para aplicar',
                    'style': 'secondary',
                  },
                  action: UiAction(type: 'event', event: 'press'),
                ),
              if (available && state.rebootRequired && state.confirmReboot) ...[
                const UiNode(
                  id: 'data-port-reboot-confirm',
                  type: 'button',
                  props: {'label': 'Confirmar reinicio', 'style': 'danger'},
                  action: UiAction(type: 'event', event: 'press'),
                ),
                const UiNode(
                  id: 'data-port-reboot-cancel',
                  type: 'button',
                  props: {'label': 'Cancelar', 'style': 'secondary'},
                  action: UiAction(type: 'event', event: 'press'),
                ),
              ],
              const UiNode(
                id: 'nav.home',
                type: 'button',
                props: {'label': 'Volver al inicio', 'style': 'secondary'},
                action: UiAction.navigate('home'),
              ),
            ],
          ),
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
    if (rawState is! SettingsUiState) {
      return UiReduceResult(
        state: rawState,
        error: const InvalidOperation('invalid_event'),
      );
    }
    final state = rawState;

    switch (event.node) {
      case 'data-port-mode':
        if (event.event != 'change') return _invalid(state);
        final value = event.value;
        if (value is String && (value == 'gadget' || value == 'host')) {
          state.selectedMode = value;
        }
        return UiReduceResult(state: state, screen: build(state));

      case 'data-port-apply':
        if (event.event != 'press') return _invalid(state);
        if (!_available(state) || state.busy) {
          return UiReduceResult(state: state, screen: build(state));
        }
        state
          ..busy = true
          ..message = ''
          ..confirmReboot = false;
        try {
          final output = await _service.runAction(
            RunFieldActionInput(
              service: FieldService.dataPort,
              action: state.selectedMode,
            ),
          );
          switch (output) {
            case RunFieldActionSuccess():
              await _refresh(state);
            case RunFieldActionFailed(:final error):
              state.message = error.message;
          }
        } catch (error) {
          state.message = UnexpectedError('$error').message;
        }
        state.busy = false;
        return UiReduceResult(state: state, screen: build(state));

      case 'data-port-reboot':
        if (event.event != 'press') return _invalid(state);
        state.confirmReboot = true;
        return UiReduceResult(state: state, screen: build(state));

      case 'data-port-reboot-cancel':
        if (event.event != 'press') return _invalid(state);
        state.confirmReboot = false;
        return UiReduceResult(state: state, screen: build(state));

      case 'data-port-reboot-confirm':
        if (event.event != 'press') return _invalid(state);
        if (!_available(state) || state.busy) {
          return UiReduceResult(state: state, screen: build(state));
        }
        state
          ..busy = true
          ..message = ''
          ..confirmReboot = false;
        try {
          final output = await _service.runAction(
            const RunFieldActionInput(
              service: FieldService.poweroff,
              action: 'reboot',
            ),
          );
          switch (output) {
            case RunFieldActionSuccess():
              state.message =
                  'Reinicio solicitado. La conexión puede cortarse.';
            case RunFieldActionFailed(:final error):
              state.message = error.message;
          }
        } catch (error) {
          state.message = UnexpectedError('$error').message;
        }
        state.busy = false;
        return UiReduceResult(state: state, screen: build(state));

      default:
        return _invalid(state);
    }
  }

  Future<void> _refresh(SettingsUiState state) async {
    try {
      final output = await _service.readStatus(
        const ReadFieldStatusInput(FieldService.dataPort),
      );
      switch (output) {
        case ReadFieldStatusSuccess(:final status):
          state
            ..installed = status.installed
            ..supported = status.supported
            ..mode = status.mode
            ..running = status.active
            ..rebootRequired = status.rebootRequired
            ..confirmReboot = false;
          if (status.mode == 'gadget' || status.mode == 'host') {
            state.selectedMode = status.mode;
          }
        case ReadFieldStatusFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    }
  }

  bool _available(SettingsUiState state) => state.installed && state.supported;

  UiReduceResult _invalid(SettingsUiState state) {
    return UiReduceResult(
      state: state,
      error: const InvalidOperation('invalid_event'),
    );
  }
}
