import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

/// Completa la lista detectada con las herramientas esperadas.
///
/// El cubit puede devolver una lista vacía cuando el sondeo falla; la UI debe
/// seguir mostrando todas las opciones conocidas para explicar por qué no se
/// pueden ejecutar. Las que faltan se marcan como no disponibles.
List<VulnToolStatus> mergeVulnToolStatuses({
  required List<VulnToolStatus> detected,
  required Map<String, String> expected,
}) {
  final byId = <String, VulnToolStatus>{
    for (final status in detected) status.id: status,
  };
  return [
    for (final entry in expected.entries)
      byId[entry.key] ??
          VulnToolStatus(
            id: entry.key,
            label: entry.value,
            state: VulnToolState.unavailable,
            detail: 'No se pudo detectar en este equipo.',
          ),
  ];
}

/// Busca el estado de una herramienta por su identificador estable.
VulnToolStatus? vulnToolStatusFor(List<VulnToolStatus> statuses, String id) {
  for (final status in statuses) {
    if (status.id == id) return status;
  }
  return null;
}

/// Botonera táctil de herramientas con su disponibilidad.
///
/// No conoce servicios ni el locator: recibe los estados y notifica la
/// selección. Las herramientas no ejecutables siguen visibles y, al pulsarlas,
/// avisan por [onBlocked] en lugar de iniciar nada.
final class VulnToolList extends StatelessWidget {
  const VulnToolList({
    super.key,
    required this.statuses,
    required this.selectedId,
    required this.onSelected,
    this.onBlocked,
  });

  final List<VulnToolStatus> statuses;
  final String? selectedId;
  final ValueChanged<VulnToolStatus> onSelected;
  final ValueChanged<VulnToolStatus>? onBlocked;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < statuses.length; index++) ...[
          _ToolEntry(
            status: statuses[index],
            selected: statuses[index].id == selectedId,
            onSelected: onSelected,
            onBlocked: onBlocked,
          ),
          if (index != statuses.length - 1)
            const SizedBox(height: DdSpacing.sm),
        ],
      ],
    );
  }
}

class _ToolEntry extends StatelessWidget {
  const _ToolEntry({
    required this.status,
    required this.selected,
    required this.onSelected,
    required this.onBlocked,
  });

  final VulnToolStatus status;
  final bool selected;
  final ValueChanged<VulnToolStatus> onSelected;
  final ValueChanged<VulnToolStatus>? onBlocked;

  @override
  Widget build(BuildContext context) {
    final color = _stateColor(status.state);
    final detail = status.detail?.trim();
    final feedback = detail == null || detail.isEmpty
        ? status.state.label
        : '${status.state.label} · $detail';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdButton(
          label: status.label,
          icon: _stateIcon(status.state),
          selected: selected,
          dense: true,
          onPressed: () {
            if (status.isAvailable) {
              onSelected(status);
            } else {
              onBlocked?.call(status);
            }
          },
        ),
        const SizedBox(height: DdSpacing.xs),
        DdText(
          feedback,
          variant: DdTextVariant.caption,
          color: color,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Color _stateColor(VulnToolState state) {
    return switch (state) {
      VulnToolState.available => AppColors.success,
      VulnToolState.requiresConfig => AppColors.warning,
      VulnToolState.unavailable => AppColors.danger,
    };
  }

  IconData _stateIcon(VulnToolState state) {
    return switch (state) {
      VulnToolState.available => Icons.check_circle_outline,
      VulnToolState.requiresConfig => Icons.settings_outlined,
      VulnToolState.unavailable => Icons.block,
    };
  }
}
