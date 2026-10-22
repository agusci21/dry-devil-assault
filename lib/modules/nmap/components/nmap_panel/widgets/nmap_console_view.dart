import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';

/// Live nmap console with auto-follow and on-screen scrolling.
final class NmapConsoleView extends StatefulWidget {
  const NmapConsoleView({
    super.key,
    required this.lines,
    required this.truncated,
    this.statusLabel,
    this.statusDetail,
    this.statusColor,
    this.statusLoading = false,
    this.headerActions = const [],
  });

  final List<NmapConsoleLine> lines;
  final bool truncated;

  /// Extra icon-only actions rendered in the merged status header.
  final List<Widget> headerActions;

  /// Optional run status merged into the console header, so the execution
  /// screen does not stack a second status row above the console.
  final String? statusLabel;
  final String? statusDetail;
  final Color? statusColor;
  final bool statusLoading;

  @override
  State<NmapConsoleView> createState() => _NmapConsoleViewState();
}

class _NmapConsoleViewState extends State<NmapConsoleView> {
  final ScrollController _controller = ScrollController();
  bool _autoFollow = true;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleScroll);
  }

  @override
  void didUpdateWidget(covariant NmapConsoleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lines.length != widget.lines.length) {
      _scheduleFollow();
    }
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
    return Container(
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
                if (widget.statusLabel == null)
                  const Icon(Icons.terminal, color: AppColors.primary, size: 20)
                else
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: widget.statusColor ?? AppColors.textSecondary,
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: DdSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DdText(
                        widget.statusLabel ?? 'Consola',
                        variant: DdTextVariant.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (widget.statusDetail != null)
                        DdText(
                          widget.statusDetail!,
                          variant: DdTextVariant.caption,
                          color: widget.statusLoading
                              ? AppColors.info
                              : AppColors.textSecondary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                for (final action in widget.headerActions) ...[
                  action,
                  const SizedBox(width: DdSpacing.xs),
                ],
                DdText(
                  '${widget.lines.length} líneas',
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
                    size: DdLayout.isCompact(context) ? 40 : 48,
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
              buttonSize: 40,
              padding: const EdgeInsets.all(DdSpacing.sm),
              child: widget.lines.isEmpty
                  ? const _EmptyConsole()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final line in widget.lines)
                          DdText(
                            line.text.isEmpty ? ' ' : line.text,
                            variant: DdTextVariant.mono,
                            color: line.isError
                                ? AppColors.danger
                                : AppColors.textPrimary,
                          ),
                        if (widget.truncated)
                          Padding(
                            padding: const EdgeInsets.only(top: DdSpacing.sm),
                            child: const DdText(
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
    );
  }
}

class _EmptyConsole extends StatelessWidget {
  const _EmptyConsole();

  @override
  Widget build(BuildContext context) {
    return const DdText(
      'Esperando salida de nmap…',
      variant: DdTextVariant.body,
      color: AppColors.textSecondary,
    );
  }
}
