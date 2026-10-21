import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_scaffold.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/system_info_panel.dart';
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

  @override
  Widget build(BuildContext context) {
    return DdScaffold(
      child: BlocBuilder<AppShellCubit, AppShellState>(
        bloc: _cubit,
        builder: (context, state) {
          final compact = DdLayout.isCompact(context);
          return Stack(
            fit: StackFit.expand,
            children: [
              _buildContent(state, compact),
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
    final gap = compact ? DdSpacing.sm : DdSpacing.md;
    final controlSize = compact
        ? AppConstants.minTouchTarget
        : AppConstants.largeControlSize;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            padding,
            compact ? DdSpacing.sm : DdSpacing.md,
            padding,
            0,
          ),
          child: Row(
            children: [
              DdIconButton(
                icon: Icons.menu,
                size: controlSize,
                onPressed: _cubit.togglePanel,
              ),
              SizedBox(width: gap),
              Expanded(
                child: DdText(
                  state.selected.label,
                  variant: compact
                      ? DdTextVariant.heading
                      : DdTextVariant.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: gap),
              DdIconButton(
                icon: Icons.power_settings_new,
                size: controlSize,
                onPressed: _cubit.closeApp,
              ),
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(padding, 0, padding, padding),
            child: _contentFor(state.selected),
          ),
        ),
      ],
    );
  }

  Widget _contentFor(FeatureOption option) => switch (option) {
    FeatureOption.home => const SystemInfoPanel(),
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
