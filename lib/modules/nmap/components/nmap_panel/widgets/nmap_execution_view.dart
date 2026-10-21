import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';

/// Live execution screen: status, output console and process controls.
final class NmapExecutionView extends StatefulWidget {
  const NmapExecutionView({super.key, required this.cubit});

  final NmapCubit cubit;

  @override
  State<NmapExecutionView> createState() => _NmapExecutionViewState();
}

class _NmapExecutionViewState extends State<NmapExecutionView> {
  final ScrollController _controller = ScrollController();
  bool _autoFollow = true;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _controller.removeListener(_handleScroll);
    _controller.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    final atBottom = position.maxScrollExtent - position.pixels < 32;
    if (atBottom != _autoFollow) {
      setState(() => _autoFollow = atBottom);
    }
  }

  void _follow() {
    setState(() => _autoFollow = true);
    if (_controller.hasClients) {
      _controller.jumpTo(_controller.position.maxScrollExtent);
    }
  }

  void _scheduleFollow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_autoFollow || !_controller.hasClients) return;
      _controller.jumpTo(_controller.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<NmapCubit, NmapState>(
      bloc: widget.cubit,
      listenWhen: (previous, current) =>
          previous.lines.length != current.lines.length,
      listener: (context, state) => _scheduleFollow(),
      builder: (context, state) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatusRow(cubit: widget.cubit, state: state),
            const SizedBox(height: DdSpacing.sm),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(DdSpacing.sm),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.terminal,
                            color: AppColors.primary,
                            size: 20,
                          ),
                          const SizedBox(width: DdSpacing.sm),
                          Expanded(
                            child: DdText(
                              'Consola',
                              variant: DdTextVariant.body,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DdText(
                            '${state.lines.length} líneas',
                            variant: DdTextVariant.caption,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: DdSpacing.sm),
                          Semantics(
                            button: true,
                            label: _autoFollow
                                ? 'Desactivar seguimiento'
                                : 'Seguir la salida',
                            child: DdIconButton(
                              icon: _autoFollow
                                  ? Icons.vertical_align_bottom
                                  : Icons.pause,
                              selected: _autoFollow,
                              onPressed: _follow,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(height: 1, color: AppColors.border),
                    Expanded(
                      child: DdScrollArea(
                        controller: _controller,
                        padding: const EdgeInsets.all(DdSpacing.sm),
                        child: state.lines.isEmpty
                            ? const _EmptyConsole()
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final line in state.lines)
                                    DdText(
                                      line.text.isEmpty ? ' ' : line.text,
                                      variant: DdTextVariant.mono,
                                      color: line.isError
                                          ? AppColors.danger
                                          : AppColors.textPrimary,
                                    ),
                                  if (state.truncated)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: DdSpacing.sm,
                                      ),
                                      child: DdText(
                                        'Salida recortada para ahorrar memoria.',
                                        variant: DdTextVariant.caption,
                                        color: AppColors.warning,
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.cubit, required this.state});

  final NmapCubit cubit;
  final NmapState state;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch ((state.phase, state.outcome)) {
      (NmapPhase.running, _) => (AppColors.info, 'Ejecutando…'),
      (_, NmapRunOutcome.completed) => (AppColors.success, 'Completado'),
      (_, NmapRunOutcome.cancelled) => (AppColors.warning, 'Detenido'),
      (_, NmapRunOutcome.failed) => (
        AppColors.danger,
        state.exitCode == null
            ? 'Falló al iniciar'
            : 'Falló (código ${state.exitCode})',
      ),
      _ => (AppColors.textSecondary, 'Sin estado'),
    };
    final elapsed = state.elapsed;
    final duration = elapsed == null ? '—' : Format.uptime(elapsed.inSeconds);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              DdStatusIndicator(color: color, label: label),
              const SizedBox(height: 2),
              DdText(
                duration,
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
        if (state.phase == NmapPhase.running)
          SizedBox(
            width: 110,
            child: DdButton(
              label: 'Detener',
              icon: Icons.stop,
              dense: true,
              danger: true,
              onPressed: cubit.stop,
            ),
          )
        else ...[
          SizedBox(
            width: 92,
            child: DdButton(
              label: 'Editar',
              icon: Icons.edit_outlined,
              dense: true,
              onPressed: cubit.edit,
            ),
          ),
          const SizedBox(width: DdSpacing.sm),
          SizedBox(
            width: 92,
            child: DdButton(
              label: 'Nuevo',
              icon: Icons.add,
              dense: true,
              onPressed: cubit.newScan,
            ),
          ),
        ],
      ],
    );
  }
}

class _EmptyConsole extends StatelessWidget {
  const _EmptyConsole();

  @override
  Widget build(BuildContext context) {
    return DdText(
      'Esperando salida de nmap…',
      variant: DdTextVariant.body,
      color: AppColors.textSecondary,
    );
  }
}
