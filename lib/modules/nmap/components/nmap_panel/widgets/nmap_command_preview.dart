import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Colour-coded, tappable preview of the exact nmap invocation.
final class NmapCommandPreview extends StatelessWidget {
  const NmapCommandPreview({
    super.key,
    required this.command,
    this.onStepTap,
    this.interactive = true,
  });

  final NmapCommand command;
  final ValueChanged<NmapStep>? onStepTap;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: DdSpacing.xs,
          runSpacing: DdSpacing.xs,
          children: [
            for (final token in command.tokens)
              _TokenChip(
                token: token,
                onTap: interactive && token.step != null && onStepTap != null
                    ? () => onStepTap!(token.step!)
                    : null,
              ),
          ],
        ),
        if (interactive) ...[
          const SizedBox(height: DdSpacing.sm),
          DdText(
            'Toca una opción resaltada para editar su paso.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ],
    );
  }
}

class _TokenChip extends StatelessWidget {
  const _TokenChip({required this.token, this.onTap});

  final NmapCommandToken token;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = _colorFor(token.kind);
    final text = DdText(token.text, variant: DdTextVariant.mono, color: color);

    if (onTap == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: DdSpacing.xs,
          vertical: DdSpacing.xs / 2,
        ),
        child: text,
      );
    }

    return Material(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DdSpacing.xs,
            vertical: DdSpacing.xs / 2,
          ),
          child: text,
        ),
      ),
    );
  }

  Color _colorFor(NmapTokenKind kind) {
    return switch (kind) {
      NmapTokenKind.executable => AppColors.primary,
      NmapTokenKind.sudo => AppColors.danger,
      NmapTokenKind.option => AppColors.info,
      NmapTokenKind.target => AppColors.success,
      NmapTokenKind.script => AppColors.warning,
      NmapTokenKind.value => AppColors.textSecondary,
    };
  }
}

/// Human-readable explanation of each command fragment.
final class NmapCommandExplanation extends StatelessWidget {
  const NmapCommandExplanation({
    super.key,
    required this.command,
    this.onStepTap,
  });

  final NmapCommand command;
  final ValueChanged<NmapStep>? onStepTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final segment in command.segments)
          _ExplanationRow(
            segment: segment,
            onTap: segment.step != null && onStepTap != null
                ? () => onStepTap!(segment.step!)
                : null,
          ),
      ],
    );
  }
}

class _ExplanationRow extends StatelessWidget {
  const _ExplanationRow({required this.segment, this.onTap});

  final NmapCommandSegment segment;
  final VoidCallback? onTap;

  Widget get _content {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: DdSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            onTap == null ? Icons.info_outline : Icons.edit_outlined,
            color: onTap == null ? AppColors.textSecondary : AppColors.info,
            size: 18,
          ),
          const SizedBox(width: DdSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DdText(
                  segment.title,
                  variant: DdTextVariant.mono,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                DdText(
                  segment.description,
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                ),
                if (segment.step != null)
                  DdText(
                    'Editar: ${segment.step!.label}',
                    variant: DdTextVariant.caption,
                    color: AppColors.info,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return _content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: _content,
    );
  }
}
