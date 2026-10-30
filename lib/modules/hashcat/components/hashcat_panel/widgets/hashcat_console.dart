import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_console_line.dart';

/// Removes ANSI control sequences without interpreting them.
///
/// hashcat can emit colour codes even when stdout is redirected; the console
/// shows the plain text so the kiosk never renders escape garbage.
String cleanConsoleText(String text) {
  return text.replaceAll(_ansi, '').replaceAll('\r', '');
}

final RegExp _ansi = RegExp(
  r'\x1B\[[0-9;?]*[ -/]*[@-~]'
  r'|\x1B\][^\x07\x1B]*(?:\x07|\x1B\\)'
  r'|\x1B[@-_]',
);

/// Scrollable monospace log of the running job.
///
/// Rows keep their own [ScrollController] and a permanent "go to end" button;
/// the height is bounded so the console never pushes the actions off the
/// 480x320 LCD.
final class HashcatConsole extends StatefulWidget {
  const HashcatConsole({
    super.key,
    required this.lines,
    this.truncated = false,
    this.height = 140,
    this.controller,
  });

  final List<HashcatConsoleLine> lines;
  final bool truncated;

  /// Fixed viewport height of the log. The whole run view scrolls outside.
  final double height;

  /// Optional external controller, mainly for tests.
  final ScrollController? controller;

  @override
  State<HashcatConsole> createState() => _HashcatConsoleState();
}

class _HashcatConsoleState extends State<HashcatConsole> {
  late final ScrollController _controller =
      widget.controller ?? ScrollController();
  late final bool _ownsController = widget.controller == null;

  @override
  void initState() {
    super.initState();
    _scheduleScrollToEnd();
  }

  @override
  void didUpdateWidget(HashcatConsole oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lines.length != widget.lines.length) {
      _scheduleScrollToEnd();
    }
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  /// Follows new lines only when the list grows; never fights a manual scroll.
  void _scheduleScrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.hasClients) {
        _controller.jumpTo(_controller.position.maxScrollExtent);
      }
    });
  }

  void _scrollToEnd() {
    if (_controller.hasClients) {
      _controller.animateTo(
        _controller.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = DdLayout.isCompact(context);
    final visible = <HashcatConsoleLine>[];
    for (final line in widget.lines) {
      final text = cleanConsoleText(line.text);
      if (text.trim().isEmpty) continue;
      visible.add(HashcatConsoleLine(text: text, isError: line.isError));
    }

    return DdPanel(
      title: 'Consola',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: compact ? 108 : widget.height,
            child: visible.isEmpty
                ? const Center(
                    child: DdText(
                      'Sin actividad todavía.',
                      key: ValueKey<String>('console-empty'),
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                    ),
                  )
                : DdScrollArea(
                    controller: _controller,
                    buttonSize: 40,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var index = 0; index < visible.length; index++)
                          DdText(
                            visible[index].isError
                                ? 'stderr: ${visible[index].text}'
                                : visible[index].text,
                            key: ValueKey<String>(
                              'hashcat-console-line-$index',
                            ),
                            variant: DdTextVariant.mono,
                            color: visible[index].isError
                                ? AppColors.danger
                                : AppColors.textPrimary,
                          ),
                      ],
                    ),
                  ),
          ),
          if (widget.truncated) ...[
            const SizedBox(height: DdSpacing.xs),
            const DdText(
              'Consola truncada: se descartaron líneas anteriores.',
              key: ValueKey<String>('console-truncated'),
              variant: DdTextVariant.caption,
              color: AppColors.warning,
            ),
          ],
          const SizedBox(height: DdSpacing.xs),
          DdButton(
            key: const ValueKey<String>('console-to-end'),
            label: 'Ir al final',
            icon: Icons.keyboard_double_arrow_down,
            onPressed: visible.isEmpty ? null : _scrollToEnd,
          ),
        ],
      ),
    );
  }
}
