import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_radial_menu.dart';
import 'package:dry_devil/core/widgets/dd_scaffold.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/system_info_panel.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/nmap_history_panel.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/nmap_panel.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_state.dart';
import 'package:dry_devil/modules/shell/components/coming_soon/coming_soon.dart';
import 'package:dry_devil/modules/shell/entities/feature_option.dart';

/// App shell: fullscreen layout with an overlay feature panel and a content
/// area.
///
/// The panel floats over the content instead of shrinking it, so closing it
/// leaves the full width available (critical on the 480x320 LCD). Lists are
/// navigated with on-screen buttons: never with a scroll view.
final class AppShell extends StatefulWidget {
  const AppShell({super.key, this.cubit});

  final AppShellCubit? cubit;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final AppShellCubit _cubit =
      widget.cubit ?? IoCManager.get<AppShellCubit>();
  NmapCubit? _nmapCubit;
  bool _actionsOpen = false;
  bool _historyDetailOpen = false;

  @override
  void dispose() {
    _disposeNmapCubit();
    super.dispose();
  }

  void _disposeNmapCubit() {
    _nmapCubit?.close();
    _nmapCubit = null;
  }

  NmapCubit _scanCubit() => _nmapCubit ??= IoCManager.get<NmapCubit>();

  void _rescanHost(NmapHost host) {
    _scanCubit().rescanHost(host);
    _cubit.select(FeatureOption.networkScan);
  }

  void _runSuggestion(NmapScanConfig config) {
    _scanCubit().applySuggestion(config);
    _cubit.select(FeatureOption.networkScan);
  }

  void _closeActions() {
    setState(() => _actionsOpen = false);
  }

  void _toggleActions() {
    setState(() => _actionsOpen = !_actionsOpen);
  }

  void _toggleFeaturePanel() {
    _cubit.togglePanel();
  }

  List<DdRadialAction> _radialActions(NmapCubit cubit, NmapState state) {
    return [
      if (state.view == NmapResultView.results)
        DdRadialAction(
          icon: Icons.article_outlined,
          label: 'Ver consola',
          onPressed: cubit.showConsole,
        )
      else if (state.canShowResults)
        DdRadialAction(
          icon: Icons.insights_outlined,
          label: 'Ver resultados',
          onPressed: cubit.showResults,
        ),
      if (state.canShowResults) ...[
        DdRadialAction(
          icon: Icons.view_list,
          label: 'Lista de hosts',
          selected:
              state.view == NmapResultView.results &&
              state.resultPane == NmapResultPane.list,
          onPressed: () => cubit.showResultPane(NmapResultPane.list),
        ),
        DdRadialAction(
          icon: Icons.hub_outlined,
          label: 'Topología',
          selected:
              state.view == NmapResultView.results &&
              state.resultPane == NmapResultPane.topology,
          onPressed: () => cubit.showResultPane(NmapResultPane.topology),
        ),
      ],
      DdRadialAction(
        icon: Icons.power_settings_new,
        label: 'Apagar',
        danger: true,
        onPressed: _cubit.closeApp,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return DdScaffold(
      child: BlocConsumer<AppShellCubit, AppShellState>(
        bloc: _cubit,
        listenWhen: (previous, current) =>
            previous.selected != current.selected,
        listener: (context, state) {
          if (state.selected != FeatureOption.networkScan) {
            _disposeNmapCubit();
          }
          _actionsOpen = false;
          _historyDetailOpen = false;
        },
        builder: (context, state) {
          final compact = DdLayout.isCompact(context);
          return Stack(
            fit: StackFit.expand,
            children: [
              _buildContent(state, compact),
              if (_actionsOpen && _nmapCubit != null)
                Positioned.fill(
                  child: BlocBuilder<NmapCubit, NmapState>(
                    bloc: _nmapCubit,
                    buildWhen: (previous, current) =>
                        previous.phase != current.phase ||
                        previous.view != current.view ||
                        previous.resultPane != current.resultPane ||
                        previous.report != current.report ||
                        previous.historySaved != current.historySaved,
                    builder: (context, nmapState) => DdRadialMenu(
                      actions: _radialActions(_nmapCubit!, nmapState),
                      onClose: _closeActions,
                    ),
                  ),
                ),
              if (state.panelExpanded) ...[
                Positioned.fill(child: _buildScrim()),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: compact
                      ? AppConstants.compactSidePanelWidth
                      : AppConstants.sidePanelWidth,
                  child: _buildPanel(state, compact),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildScrim() {
    return GestureDetector(
      key: const ValueKey('app-shell-scrim'),
      behavior: HitTestBehavior.opaque,
      onTap: _cubit.togglePanel,
      child: ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
    );
  }

  Widget _buildPanel(AppShellState state, bool compact) {
    final padding = compact ? DdSpacing.sm : DdSpacing.md;
    final controlSize = compact
        ? AppConstants.minTouchTarget
        : AppConstants.largeControlSize;

    return Material(
      color: AppColors.surface,
      elevation: 8,
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: DdText(
                    AppConstants.appName,
                    variant: DdTextVariant.heading,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: DdSpacing.sm),
                DdIconButton(
                  icon: Icons.chevron_left,
                  size: controlSize,
                  onPressed: _cubit.togglePanel,
                ),
              ],
            ),
            SizedBox(height: compact ? DdSpacing.sm : DdSpacing.md),
            Expanded(
              child: _FeatureList(
                selected: state.selected,
                compact: compact,
                onSelected: (option) {
                  _cubit.select(option);
                  if (state.panelExpanded) {
                    _cubit.togglePanel();
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(AppShellState state, bool compact) {
    final padding = compact ? DdSpacing.sm : DdSpacing.md;
    final nmapCubit = state.selected == FeatureOption.networkScan
        ? (_nmapCubit ??= IoCManager.get<NmapCubit>())
        : null;
    final hideHeader =
        state.selected == FeatureOption.history && _historyDetailOpen;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!hideHeader && nmapCubit != null)
          BlocBuilder<NmapCubit, NmapState>(
            bloc: nmapCubit,
            buildWhen: (previous, current) {
              final stepChanged = previous.step != current.step;
              final phaseChanged = previous.phase != current.phase;
              final nextChanged = previous.canGoNext != current.canGoNext;
              final previousChanged =
                  previous.hasPrevious != current.hasPrevious;
              final viewChanged = previous.view != current.view;
              final paneChanged = previous.resultPane != current.resultPane;
              final reportChanged = previous.report != current.report;
              final savedChanged =
                  previous.historySaved != current.historySaved;
              final hostChanged =
                  previous.selectedHostIndex != current.selectedHostIndex;
              final detailChanged =
                  previous.hostDetailOpen != current.hostDetailOpen;
              return stepChanged ||
                  phaseChanged ||
                  nextChanged ||
                  previousChanged ||
                  viewChanged ||
                  paneChanged ||
                  reportChanged ||
                  savedChanged ||
                  hostChanged ||
                  detailChanged;
            },
            builder: (context, nmapState) => _buildHeader(
              state,
              compact,
              nmapCubit: nmapCubit,
              nmapState: nmapState,
            ),
          )
        else if (!hideHeader)
          _buildHeader(state, compact),
        if (!hideHeader)
          SizedBox(height: compact ? DdSpacing.xs : DdSpacing.sm),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(padding, 0, padding, padding),
            child: _contentFor(state.selected, nmapCubit),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(
    AppShellState state,
    bool compact, {
    NmapCubit? nmapCubit,
    NmapState? nmapState,
  }) {
    final padding = compact ? DdSpacing.xs : DdSpacing.md;
    final gap = compact ? DdSpacing.sm : DdSpacing.md;
    final controlSize = compact ? 40.0 : 48.0;
    final configuring = nmapState?.phase == NmapPhase.configuring;
    final finished = nmapState?.phase == NmapPhase.finished;
    final results =
        finished &&
        nmapState?.view == NmapResultView.results &&
        nmapState?.report != null;
    final host = results ? nmapState!.selectedHost : null;
    final hostCount = results ? nmapState!.reportHosts.length : 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        padding,
        compact ? DdSpacing.xs : DdSpacing.md,
        padding,
        0,
      ),
      child: Row(
        children: [
          DdIconButton(
            icon: Icons.menu,
            size: controlSize,
            onPressed: _toggleFeaturePanel,
          ),
          SizedBox(width: gap),
          if (nmapCubit != null && configuring) ...[
            Semantics(
              button: true,
              label: 'Paso anterior',
              child: DdIconButton(
                icon: Icons.chevron_left,
                size: controlSize,
                onPressed: nmapState!.hasPrevious
                    ? nmapCubit.previousStep
                    : null,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
          ],
          if (nmapCubit != null && results && hostCount > 1) ...[
            Semantics(
              button: true,
              label: 'Host anterior',
              child: DdIconButton(
                icon: Icons.chevron_left,
                size: controlSize,
                onPressed: nmapCubit.previousHost,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
            Semantics(
              button: true,
              label: 'Host siguiente',
              child: DdIconButton(
                icon: Icons.chevron_right,
                size: controlSize,
                onPressed: nmapCubit.nextHost,
              ),
            ),
            SizedBox(width: gap),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DdText(
                  state.selected.label,
                  variant: compact ? DdTextVariant.body : DdTextVariant.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (host != null)
                  _hostSubtitle(nmapState!, host)
                else if (_subtitle(nmapState) != null)
                  DdText(
                    _subtitle(nmapState)!,
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (nmapCubit != null && configuring) ...[
            const SizedBox(width: DdSpacing.xs),
            Semantics(
              button: true,
              label: 'Paso siguiente',
              child: DdIconButton(
                icon: Icons.chevron_right,
                size: controlSize,
                onPressed: nmapState!.canGoNext ? nmapCubit.nextStep : null,
              ),
            ),
          ],
          SizedBox(width: gap),
          if (nmapCubit != null && finished && nmapState!.canShowResults)
            _actionsButton(nmapState, controlSize)
          else
            Semantics(
              button: true,
              label: 'Apagar',
              child: DdIconButton(
                icon: Icons.power_settings_new,
                size: controlSize,
                onPressed: _cubit.closeApp,
              ),
            ),
        ],
      ),
    );
  }

  Widget _hostSubtitle(NmapState state, NmapHost host) {
    final hostname = host.hostnames.isEmpty ? null : host.hostnames.first;
    final details = <String>[
      '${state.selectedHostNumber}/${state.reportHosts.length}',
      host.address,
      ?hostname,
    ].join(' · ');
    return Row(
      children: [
        Semantics(
          label: 'Estado del host: ${_hostStatusLabel(host.status)}',
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: _hostStatusColor(host.status),
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: DdSpacing.xs),
        Expanded(
          child: DdText(
            details,
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _actionsButton(NmapState nmapState, double size) {
    return Semantics(
      button: true,
      label: _actionsOpen ? 'Cerrar acciones' : 'Abrir acciones del escaneo',
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: DdIconButton(
                icon: Icons.apps,
                size: size,
                selected: _actionsOpen,
                onPressed: _toggleActions,
              ),
            ),
            if (nmapState.historySaved)
              const Positioned(
                top: 1,
                right: 1,
                child: Icon(
                  Icons.cloud_done_outlined,
                  color: AppColors.success,
                  size: 13,
                ),
              ),
          ],
        ),
      ),
    );
  }

  String? _subtitle(NmapState? state) {
    return switch (state?.phase) {
      NmapPhase.configuring =>
        'Paso ${state!.step.index + 1}/${NmapStep.values.length} · '
            '${state.step.label}',
      NmapPhase.running => 'Ejecutando… · ${state!.config.targets}',
      NmapPhase.finished => _resultSubtitle(state!),
      null => null,
    };
  }

  Color _hostStatusColor(NmapHostStatus status) {
    return switch (status) {
      NmapHostStatus.up => AppColors.success,
      NmapHostStatus.down => AppColors.danger,
      NmapHostStatus.unknown => AppColors.textSecondary,
    };
  }

  String _hostStatusLabel(NmapHostStatus status) {
    return switch (status) {
      NmapHostStatus.up => 'Activo',
      NmapHostStatus.down => 'Caído',
      NmapHostStatus.unknown => 'Desconocido',
    };
  }

  String _resultSubtitle(NmapState state) {
    final report = state.report;
    final hosts = report?.visibleHosts.length ?? 0;
    final openPorts = report?.openPortCount ?? 0;
    final target = state.config.targets;
    final saved = state.historySaved ? ' · Guardado' : '';
    return '$target · $hosts hosts · $openPorts abiertos$saved';
  }

  Widget _contentFor(FeatureOption option, NmapCubit? nmapCubit) =>
      switch (option) {
        FeatureOption.home => const SystemInfoPanel(),
        FeatureOption.networkScan => NmapPanel(
          cubit: nmapCubit,
          ownsCubit: false,
        ),
        FeatureOption.history => NmapHistoryPanel(
          onRescanHost: _rescanHost,
          onRunSuggestion: _runSuggestion,
          onDetailChanged: (open) {
            if (_historyDetailOpen != open) {
              setState(() => _historyDetailOpen = open);
            }
          },
        ),
        _ => ComingSoon(featureLabel: option.label),
      };
}

/// Feature list with button-based paging.
///
/// When there are more features than fit in the panel, the up/down buttons
/// move between pages. The list is never scrolled with a [ScrollView].
class _FeatureList extends StatefulWidget {
  const _FeatureList({
    required this.selected,
    required this.onSelected,
    required this.compact,
  });

  final FeatureOption selected;
  final ValueChanged<FeatureOption> onSelected;
  final bool compact;

  @override
  State<_FeatureList> createState() => _FeatureListState();
}

class _FeatureListState extends State<_FeatureList> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final itemHeight = widget.compact
        ? AppConstants.minTouchTarget
        : AppConstants.largeControlSize;
    final itemGap = widget.compact ? DdSpacing.sm : DdSpacing.md;
    final itemExtent = itemHeight + itemGap;
    final pagerHeight = widget.compact
        ? AppConstants.minTouchTarget
        : AppConstants.largeControlSize;

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = math.max(
          0.0,
          constraints.maxHeight - pagerHeight - DdSpacing.sm,
        );
        final perPage = math.max(1, (available / itemExtent).floor());
        final total = FeatureOption.values.length;
        final pageCount = math.max(1, (total / perPage).ceil());
        final page = math.min(_page, pageCount - 1);
        final start = page * perPage;
        final end = math.min(start + perPage, total);
        final visible = FeatureOption.values.sublist(start, end);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final option in visible)
                    Padding(
                      padding: EdgeInsets.only(bottom: itemGap),
                      child: SizedBox(
                        height: itemHeight,
                        child: DdButton(
                          label: option.label,
                          icon: option.icon,
                          selected: widget.selected == option,
                          dense: widget.compact,
                          onPressed: () => widget.onSelected(option),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: pagerHeight,
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Desplazar panel hacia arriba',
                    child: DdIconButton(
                      icon: Icons.keyboard_arrow_up,
                      size: pagerHeight,
                      onPressed: page > 0
                          ? () => setState(() => _page = page - 1)
                          : null,
                    ),
                  ),
                  const SizedBox(width: DdSpacing.sm),
                  Expanded(
                    child: Center(
                      child: DdText(
                        '${page + 1}/$pageCount',
                        variant: DdTextVariant.caption,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: DdSpacing.sm),
                  Semantics(
                    button: true,
                    label: 'Desplazar panel hacia abajo',
                    child: DdIconButton(
                      icon: Icons.keyboard_arrow_down,
                      size: pagerHeight,
                      onPressed: page < pageCount - 1
                          ? () => setState(() => _page = page + 1)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
