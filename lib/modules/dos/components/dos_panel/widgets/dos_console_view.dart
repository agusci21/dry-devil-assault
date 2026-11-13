import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_state.dart';

/// Live DoS console with auto-follow and on-screen scrolling.
///
/// Lines stay in a plain [Column] inside [DdScrollArea]; the cubit already caps
/// them at 2000, and the column keeps the console within the memory budget of
/// the target device without a lazy list.
final class DosConsoleView extends StatefulWidget {
  const DosConsoleView({super.key, required this.lines});

  final List<DosLogLine> lines;

  @override
  State<DosConsoleView> createState() => _DosConsoleViewState();
}

class _DosConsoleViewState extends State<DosConsoleView> {
  final ScrollController _controller = ScrollController();
  bool _autoFollow = true;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleScroll);
  }

  @override
  void didUpdateWidget(covariant DosConsoleView oldWidget) {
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
    _autoFollow = position.maxScrollExtent - position.pixels < 32;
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
                const Icon(Icons.terminal, color: AppColors.primary, size: 20),
                const SizedBox(width: DdSpacing.sm),
                const DdText('Consola', variant: DdTextVariant.body),
                const Spacer(),
                DdText(
                  '${widget.lines.length} líneas',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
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
                  ? const DdText(
                      'Esperando salida de la técnica…',
                      variant: DdTextVariant.body,
                      color: AppColors.textSecondary,
                    )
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
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
