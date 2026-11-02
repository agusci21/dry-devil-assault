import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_checkbox.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/cubit/router_audit_cubit.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/cubit/router_audit_state.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/widgets/router_audit_tool_tile.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_exception_texts.dart';
import 'package:dry_devil/modules/router_audit/entities/router_wordlist_preset.dart';

/// Cuerpo de la auditoría: aviso obligatorio, confirmación y configuración.
final class RouterAuditView extends StatelessWidget {
  const RouterAuditView({super.key, required this.cubit});

  final RouterAuditCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RouterAuditCubit, RouterAuditState>(
      bloc: cubit,
      builder: (context, state) {
        final tool = state.selectedTool;
        return DdScrollArea(
          buttonSize: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const DdAlert(
                key: ValueKey<String>('router-audit-warning'),
                message:
                    'USO EXCLUSIVO PARA AUDITORÍAS AUTORIZADAS EN EL 100% DE '
                    'LOS CASOS. Esta función sólo debe usarse en redes propias '
                    'o ajenas bajo contrato o permiso escrito. El acceso no '
                    'autorizado a equipos ajenos es ilegal. La auditoría es de '
                    'sólo lectura, no modifica la configuración y no explota '
                    'vulnerabilidades. Los intentos de credenciales débiles '
                    'pueden bloquear temporalmente la cuenta del panel. Las '
                    'contraseñas nunca se muestran ni se guardan.',
              ),
              const SizedBox(height: DdSpacing.sm),
              DdCheckbox(
                key: const ValueKey<String>('router-audit-authorization'),
                label: 'Confirmo que tengo autorización para auditar esta red',
                subtitle: 'Dry Devil es una herramienta de auditoría',
                value: state.acknowledged,
                onChanged: state.running ? null : cubit.acknowledge,
              ),
              const SizedBox(height: DdSpacing.xs),
              if (state.loadingTools)
                const DdProgress(label: 'Detectando herramientas…')
              else
                DdExpansionPanel(
                  key: const ValueKey<String>('router-audit-tools'),
                  title: 'Herramientas',
                  subtitle: '${tool.label} · orden liviano → pesado',
                  icon: Icons.build_outlined,
                  initiallyExpanded: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const DdText(
                        'Elegí la herramienta inicial. Podés ir directo a la '
                        'más pesada.',
                        variant: DdTextVariant.caption,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(height: DdSpacing.xs),
                      for (final option in RouterAuditTool.values) ...[
                        RouterAuditToolTile(
                          tool: option,
                          installed: state.isToolInstalled(option),
                          selected: state.selectedTool == option,
                          enabled:
                              !state.running &&
                              !state.started &&
                              state.isToolAvailable(option),
                          onTap: () => cubit.selectTool(option),
                        ),
                        const SizedBox(height: DdSpacing.xs),
                      ],
                      DdCheckbox(
                        key: const ValueKey<String>(
                          'router-audit-auto-escalate',
                        ),
                        label: 'Ejecutar también las herramientas siguientes',
                        subtitle: 'Si una no logra acceso, pasa a la siguiente',
                        value: state.autoEscalate,
                        onChanged: state.running ? null : cubit.setAutoEscalate,
                      ),
                      const SizedBox(height: DdSpacing.xs),
                      DdButton(
                        key: const ValueKey<String>(
                          'router-audit-refresh-tools',
                        ),
                        label: 'Volver a detectar herramientas',
                        dense: true,
                        onPressed: state.running ? null : cubit.initialize,
                      ),
                      const SizedBox(height: DdSpacing.xs),
                      const DdText(
                        'Las herramientas no instaladas se muestran en '
                        'amarillo. El orden es de menor a mayor impacto.',
                        variant: DdTextVariant.caption,
                        color: AppColors.warning,
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: DdSpacing.xs),
              const DdText(
                'Marcá la casilla y usá ▶ en la barra superior para iniciar.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
              if (state.loadingGateway) ...[
                const SizedBox(height: DdSpacing.sm),
                const DdProgress(label: 'Detectando gateway…'),
              ] else if (state.error != null) ...[
                const SizedBox(height: DdSpacing.sm),
                DdAlert(
                  key: const ValueKey<String>('router-audit-error'),
                  message: RouterAuditExceptionTexts.textForError(state.error!),
                  onRetry: state.running ? null : cubit.initialize,
                ),
              ] else if (state.gateway != null) ...[
                const SizedBox(height: DdSpacing.sm),
                DdInfoRow(label: 'Gateway', value: state.gateway!, mono: true),
                DdInfoRow(
                  label: 'Puertos',
                  value: '80 · 8080 · 443 · 8443',
                  mono: true,
                ),
                DdInfoRow(label: 'Inicio', value: tool.label),
                DdInfoRow(
                  label: 'Credenciales',
                  value: tool.usesDictionary
                      ? 'Defaults + diccionario seleccionado'
                      : 'No usa diccionario',
                ),
              ],
              const SizedBox(height: DdSpacing.sm),
              DdExpansionPanel(
                key: const ValueKey<String>('router-audit-wordlists'),
                title: 'Diccionario',
                subtitle: state.selectedWordlist?.name ?? 'Sin diccionario',
                icon: Icons.menu_book_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const DdText(
                      'Se usan los mismos diccionarios que hashcat.',
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                    ),
                    if (state.loadingWordlists) ...[
                      const SizedBox(height: DdSpacing.xs),
                      const DdProgress(label: 'Cargando diccionarios…'),
                    ],
                    if (state.wordlistError != null) ...[
                      const SizedBox(height: DdSpacing.xs),
                      DdAlert(
                        message: RouterAuditExceptionTexts.textForError(
                          state.wordlistError!,
                        ),
                      ),
                    ],
                    if (state.selectedWordlist != null) ...[
                      const SizedBox(height: DdSpacing.xs),
                      DdInfoRow(
                        label: 'Seleccionado',
                        value:
                            '${state.selectedWordlist!.name} · '
                            '${_sizeLabel(state.selectedWordlist!.sizeBytes)}',
                      ),
                    ],
                    const SizedBox(height: DdSpacing.xs),
                    for (final preset in RouterWordlistCatalog.presets) ...[
                      DdButton(
                        label:
                            'Descargar ${preset.name} '
                            '(${_sizeLabel(preset.approxBytes)})',
                        dense: true,
                        onPressed:
                            state.downloadingWordlistId == null &&
                                !state.running
                            ? () => cubit.downloadWordlist(preset)
                            : null,
                      ),
                      if (state.downloadingWordlistId == preset.id) ...[
                        const SizedBox(height: DdSpacing.xs),
                        const DdProgress(label: 'Descargando diccionario…'),
                      ],
                      const SizedBox(height: DdSpacing.xs),
                    ],
                    for (final wordlist in state.wordlists.take(20)) ...[
                      DdButton(
                        label:
                            '${wordlist.name} · '
                            '${_sizeLabel(wordlist.sizeBytes)}',
                        dense: true,
                        selected: state.selectedWordlist?.path == wordlist.path,
                        onPressed: state.running
                            ? null
                            : () => cubit.selectWordlist(wordlist),
                      ),
                      const SizedBox(height: DdSpacing.xs),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

String _sizeLabel(int? bytes) {
  if (bytes == null || bytes <= 0) return '—';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
