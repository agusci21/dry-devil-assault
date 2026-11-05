// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_navigation.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

/// Mutable state of the remote Home screen.
final class HomeUiState {
  String lastRefresh = _localTime();
  bool isBusy = false;
}

String _localTime() {
  final now = DateTime.now();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(now.hour)}:${two(now.minute)}:${two(now.second)}';
}

/// Remote landing screen: server snapshot plus the shortcuts to the modules.
final class HomeUiScreen implements IUiScreenDefinition {
  @override
  String get id => 'home';

  @override
  String get title => 'Inicio';

  @override
  Object createState() => HomeUiState();

  @override
  Future<void> initialize(Object state) async {}

  @override
  bool isBusy(Object state) => state is HomeUiState && state.isBusy;

  @override
  UiScreen build(Object rawState) {
    final state = rawState as HomeUiState;
    return UiScreen(
      id: id,
      title: title,
      revision: 0,
      root: UiNode(
        type: 'screen',
        children: [
          const UiNode(
            type: 'header',
            props: {'title': 'Dry Devil', 'subtitle': 'Servidor'},
          ),
          UiNode(
            type: 'section',
            props: {'title': 'Sistema'},
            children: [
              UiNode(
                id: 'hostname',
                type: 'info',
                props: {'label': 'Equipo', 'value': Platform.localHostname},
              ),
              const UiNode(
                id: 'remote-ui',
                type: 'info',
                props: {'label': 'UI remota', 'value': 'activa'},
              ),
              UiNode(
                id: 'modules',
                type: 'info',
                props: {
                  'label': 'Módulos',
                  'value': '${remoteUiModules.length}',
                },
              ),
            ],
          ),
          UiNode(
            type: 'section',
            props: {'title': 'Módulos'},
            children: [
              for (final module in remoteUiModules)
                if (module.id != id)
                  UiNode(
                    id: 'open-${module.id}',
                    type: 'button',
                    props: {
                      'label': module.label,
                      'style': module.id == 'nmap' ? 'primary' : 'secondary',
                    },
                    action: UiAction.navigate(module.id),
                  ),
            ],
          ),
          UiNode(
            type: 'section',
            props: {'title': 'Accesos'},
            children: [
              UiNode(
                id: 'last-refresh',
                type: 'info',
                props: {'label': 'Actualizado', 'value': state.lastRefresh},
              ),
              UiNode(
                id: 'refresh',
                type: 'button',
                props: {'label': 'Actualizar', 'style': 'secondary'},
                action: const UiAction(type: 'event', event: 'press'),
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
    if (rawState is! HomeUiState) {
      return UiReduceResult(
        state: rawState,
        error: const InvalidOperation('invalid_event'),
      );
    }
    if (event.node == 'refresh') {
      rawState.lastRefresh = _localTime();
      return UiReduceResult(state: rawState, screen: build(rawState));
    }
    return UiReduceResult(
      state: rawState,
      error: const InvalidOperation('invalid_event'),
    );
  }
}
