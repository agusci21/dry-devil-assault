import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_event.dart';

/// Live, human-readable event console. Raw tool output is never shown.
final class HandshakeEventView extends StatefulWidget {
  const HandshakeEventView({
    super.key,
    required this.events,
    required this.truncated,
    this.emptyLabel = 'Esperando eventos de la captura…',
  });

  final List<HandshakeEvent> events;
  final bool truncated;
  final String emptyLabel;

  @override
  State<HandshakeEventView> createState() => _HandshakeEventViewState();
}

class _HandshakeEventViewState extends State<HandshakeEventView> {
  final ScrollController _controller = ScrollController();
  bool _autoFollow = true;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleScroll);
  }

  @override
  void didUpdateWidget(covariant HandshakeEventView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.events.length != widget.events.length) {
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
                const Icon(
                  Icons.notifications_active_outlined,
                  color: AppColors.primary,
                  size: 20,
                ),
                const SizedBox(width: DdSpacing.sm),
                Expanded(
                  child: DdText(
                    'Eventos',
                    variant: DdTextVariant.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DdText(
                  '${widget.events.length}',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: DdSpacing.sm),
                Semantics(
                  button: true,
                  label: _autoFollow
                      ? 'Desactivar seguimiento'
                      : 'Seguir eventos',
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
              child: widget.events.isEmpty
                  ? DdText(
                      widget.emptyLabel,
                      variant: DdTextVariant.body,
                      color: AppColors.textSecondary,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final event in widget.events)
                          _EventRow(event: event),
                        if (widget.truncated)
                          const Padding(
                            padding: EdgeInsets.only(top: DdSpacing.sm),
                            child: DdText(
                              'Eventos antiguos recortados para ahorrar memoria.',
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

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final HandshakeEvent event;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (event.kind) {
      HandshakeEventKind.accessPoint => (Icons.router_outlined, AppColors.info),
      HandshakeEventKind.client => (
        Icons.devices_other,
        AppColors.textSecondary,
      ),
      HandshakeEventKind.eapol => (Icons.swap_horiz, AppColors.warning),
      HandshakeEventKind.complete => (
        Icons.check_circle_outline,
        AppColors.success,
      ),
      HandshakeEventKind.pmkid => (Icons.vpn_key_outlined, AppColors.primary),
      HandshakeEventKind.warning => (Icons.warning_amber, AppColors.warning),
      HandshakeEventKind.error => (Icons.error_outline, AppColors.danger),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: DdSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: DdSpacing.xs),
          Expanded(
            child: DdText(
              event.text,
              variant: DdTextVariant.body,
              color: event.kind == HandshakeEventKind.error
                  ? AppColors.danger
                  : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
