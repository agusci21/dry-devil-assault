// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

/// Marker state: placeholders hold no data.
final class PlaceholderUiState {
  const PlaceholderUiState();
}

/// Placeholder for modules whose remote UI is not implemented yet.
final class PlaceholderUiScreen implements IUiScreenDefinition {
  PlaceholderUiScreen({required this.id, required this.title});

  @override
  final String id;

  @override
  final String title;

  @override
  Object createState() => const PlaceholderUiState();

  @override
  Future<void> initialize(Object state) async {}

  @override
  bool isBusy(Object state) => false;

  @override
  UiScreen build(Object state) {
    return UiScreen(
      id: id,
      title: title,
      revision: 0,
      root: UiNode(
        type: 'screen',
        children: [
          UiNode(type: 'header', props: {'title': title, 'subtitle': 'Módulo'}),
          UiNode(
            type: 'section',
            props: {'title': 'Estado'},
            children: [
              const UiNode(
                type: 'text',
                props: {
                  'text':
                      'La UI remota de este módulo todavía no está '
                      'implementada.',
                },
              ),
              const UiNode(
                id: 'module-status',
                type: 'info',
                props: {'label': 'Estado', 'value': 'Próximamente'},
              ),
            ],
          ),
          UiNode(
            type: 'actions',
            children: [
              UiNode(
                id: 'nav.home',
                type: 'button',
                props: {'label': 'Volver al inicio', 'style': 'secondary'},
                action: const UiAction.navigate('home'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Future<UiReduceResult> reduce(
    Object state,
    UiEvent event,
    UiScreenContext context,
  ) async {
    return UiReduceResult(
      state: state,
      error: const InvalidOperation('invalid_event'),
    );
  }
}
