import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/widgets/router_audit_step_style.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_step.dart';

/// Tira horizontal de pasos de auditoría con navegación táctil.
///
/// Usa un scroll horizontal propio con botones ‹ › porque [DdScrollArea] sólo
/// soporta desplazamiento vertical. Es una excepción intencional y acotada a
/// esta fila de tabs.
final class RouterAuditStepTabs extends StatefulWidget {
  const RouterAuditStepTabs({
    super.key,
    required this.steps,
    required this.activeIndex,
    required this.onSelected,
  });

  final List<RouterAuditStep> steps;
  final int activeIndex;
  final ValueChanged<int> onSelected;

  @override
  State<RouterAuditStepTabs> createState() => _RouterAuditStepTabsState();
}

class _RouterAuditStepTabsState extends State<RouterAuditStepTabs> {
  final ScrollController _controller = ScrollController();
  final Map<RouterAuditTool, GlobalKey> _tabKeys = {};

  @override
  void initState() {
    super.initState();
    _scheduleEnsureVisible();
  }

  @override
  void didUpdateWidget(covariant RouterAuditStepTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIndex != widget.activeIndex ||
        oldWidget.steps.length != widget.steps.length) {
      _scheduleEnsureVisible();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(RouterAuditTool tool) =>
      _tabKeys.putIfAbsent(tool, GlobalKey.new);

  void _scheduleEnsureVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.steps.isEmpty) return;
      final index = widget.activeIndex.clamp(0, widget.steps.length - 1);
      final context = _tabKeys[widget.steps[index].tool]?.currentContext;
      if (context == null) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  void _scrollBy(double delta) {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    final target = (_controller.offset + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Pasos anteriores',
            child: DdIconButton(
              icon: Icons.chevron_left,
              size: 40,
              onPressed: () => _scrollBy(-120),
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          Expanded(
            child: SingleChildScrollView(
              controller: _controller,
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var index = 0; index < widget.steps.length; index++)
                    _StepTab(
                      key: _keyFor(widget.steps[index].tool),
                      step: widget.steps[index],
                      active: index == widget.activeIndex,
                      onTap: () => widget.onSelected(index),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          Semantics(
            button: true,
            label: 'Pasos siguientes',
            child: DdIconButton(
              icon: Icons.chevron_right,
              size: 40,
              onPressed: () => _scrollBy(120),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepTab extends StatelessWidget {
  const _StepTab({
    super.key,
    required this.step,
    required this.active,
    required this.onTap,
  });

  final RouterAuditStep step;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = step.status;
    final installed = status != RouterAuditStepStatus.notInstalled;

    return Container(
      margin: const EdgeInsets.only(right: 4),
      height: 36,
      child: Semantics(
        button: true,
        selected: active,
        label: '${step.tool.label}: ${status.label}',
        child: Material(
          color: status.background,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: active ? AppColors.primary : Colors.transparent,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: status.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: DdSpacing.xs),
                  DdText(
                    step.tool.shortLabel,
                    variant: DdTextVariant.label,
                    color: status.color,
                  ),
                  if (!installed) ...[
                    const SizedBox(width: DdSpacing.xs),
                    const Icon(
                      Icons.warning_amber,
                      size: 14,
                      color: AppColors.warning,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
