import 'dart:async';

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_hash_catalog.dart';

/// Read-only view of every captured hash and its cracking attempts.
///
/// The catalog order is preserved (capture date descending). Passwords are
/// masked until the operator explicitly reveals them; the attempt list never
/// prints a password. The panel already wraps this view in a `DdScrollArea`,
/// so no extra scrolling widget is added here.
final class HashesView extends StatefulWidget {
  const HashesView({super.key, required this.state, required this.cubit});

  final HashcatState state;
  final HashcatCubit cubit;

  @override
  State<HashesView> createState() => _HashesViewState();
}

class _HashesViewState extends State<HashesView> {
  /// Captures whose password block is currently revealed.
  final Set<int> _revealed = <int>{};

  /// Guards the one-shot refresh requested when the view is first mounted.
  bool _refreshRequested = false;

  @override
  void initState() {
    super.initState();
    if (_refreshRequested || widget.state.jobsLoading) return;
    _refreshRequested = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(widget.cubit.refreshHashes());
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final catalog = state.hashCatalog;
    final captures = state.capturedHashes;
    final loading = state.jobsLoading;
    final error = state.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: DdSpacing.sm,
                runSpacing: DdSpacing.xs,
                children: [
                  _SummaryChip(
                    id: 'captures',
                    label: 'Capturas',
                    value: catalog.captures.length,
                  ),
                  _SummaryChip(
                    id: 'hashes',
                    label: 'Hashes',
                    value: catalog.totalHashes,
                  ),
                  _SummaryChip(
                    id: 'cracked',
                    label: 'Crackeados',
                    value: catalog.crackedCaptures,
                  ),
                  _SummaryChip(
                    id: 'pending',
                    label: 'Pendientes',
                    value: catalog.pendingCaptures,
                  ),
                  _SummaryChip(
                    id: 'attempts',
                    label: 'Intentos',
                    value: catalog.totalAttempts,
                  ),
                ],
              ),
            ),
            const SizedBox(width: DdSpacing.sm),
            Semantics(
              label: 'Actualizar hashes',
              button: true,
              child: DdIconButton(
                key: const ValueKey<String>('hashes-refresh'),
                icon: Icons.refresh,
                size: 40,
                onPressed: loading ? null : () => unawaited(_refresh()),
              ),
            ),
          ],
        ),
        if (error != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdAlert(
            key: const ValueKey<String>('hashes-error'),
            message: error.message,
            onRetry: _retry,
          ),
        ],
        const SizedBox(height: DdSpacing.sm),
        if (loading && captures.isEmpty)
          const DdProgress(
            key: ValueKey<String>('hashes-loading'),
            label: 'Cargando hashes…',
          )
        else if (captures.isEmpty && error == null)
          const DdText(
            'No hay hashes capturados. '
            'Capturá un handshake y volvé a esta pantalla.',
            key: ValueKey<String>('hashes-empty'),
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          )
        else
          for (var index = 0; index < captures.length; index++) ...[
            if (index > 0) const SizedBox(height: DdSpacing.sm),
            _HashCard(
              capture: captures[index],
              index: index,
              revealed: _revealed.contains(index),
              onToggleReveal: () => _toggleReveal(index),
            ),
          ],
      ],
    );
  }

  Future<void> _refresh() => widget.cubit.refreshHashes();

  void _retry() {
    unawaited(widget.cubit.retry());
  }

  void _toggleReveal(int index) {
    setState(() {
      if (!_revealed.remove(index)) _revealed.add(index);
    });
  }
}

/// Small label/value chip used by the catalog summary.
final class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.id,
    required this.label,
    required this.value,
  });

  final String id;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey<String>('hashes-summary-$id'),
      padding: const EdgeInsets.symmetric(
        horizontal: DdSpacing.sm,
        vertical: DdSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: DdText(
        '$label $value',
        variant: DdTextVariant.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// One captured hash file with its metadata, findings and attempts.
final class _HashCard extends StatelessWidget {
  const _HashCard({
    required this.capture,
    required this.index,
    required this.revealed,
    required this.onToggleReveal,
  });

  final HashcatCapturedHash capture;
  final int index;
  final bool revealed;
  final VoidCallback onToggleReveal;

  @override
  Widget build(BuildContext context) {
    final compact = DdLayout.isCompact(context);
    final statusColor = _statusColor(capture.status);
    final ssid = _textOrNull(capture.ssid) ?? 'Red desconocida';
    final bssid = _textOrNull(capture.bssid) ?? 'Desconocido';
    final date = capture.captureAt == null
        ? 'Fecha desconocida'
        : Format.dateTime(capture.captureAt);
    final networks = _visibleNetworks(capture);
    final unsuccessful = capture.attempts.where(_isUnsuccessful).length;

    return Container(
      key: ValueKey<String>('hash-card-$index'),
      padding: EdgeInsets.all(compact ? DdSpacing.sm : DdSpacing.md),
      decoration: BoxDecoration(
        color: capture.isCracked ? AppColors.surfaceAlt : AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: statusColor,
          width: capture.isCracked || capture.isInProgress ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DdText(
                  ssid,
                  variant: DdTextVariant.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: DdSpacing.sm),
              Semantics(
                label: 'Estado: ${capture.status.label}',
                container: true,
                excludeSemantics: true,
                child: DdStatusIndicator(
                  key: ValueKey<String>('hash-status-$index'),
                  color: statusColor,
                  label: capture.status.label,
                ),
              ),
            ],
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            '$bssid · $date · ${capture.hashCount} hashes',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (capture.isCracked) _findingsBlock(),
          const SizedBox(height: DdSpacing.sm),
          DdExpansionPanel(
            key: ValueKey<String>('hash-details-$index'),
            title: 'Detalles de la captura',
            subtitle: 'Archivo, canal y redes',
            icon: Icons.info_outline,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DdInfoRow(label: 'BSSID', value: bssid),
                DdInfoRow(label: 'Captura', value: date),
                DdInfoRow(label: 'Hashes', value: '${capture.hashCount}'),
                if (capture.channel != null)
                  DdInfoRow(label: 'Canal', value: '${capture.channel}'),
                DdInfoRow(
                  label: 'Archivo',
                  value: _fileName(capture.hashPath),
                  mono: true,
                ),
                if (networks.isNotEmpty) ...[
                  const SizedBox(height: DdSpacing.xs),
                  const DdText(
                    'Redes',
                    variant: DdTextVariant.label,
                    color: AppColors.textSecondary,
                  ),
                  for (final network in networks)
                    DdInfoRow(
                      label: _textOrNull(network.ssid) ?? 'Red',
                      value: '${network.bssid} · ${network.hashCount} hashes',
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: DdSpacing.sm),
          if (capture.attempts.isEmpty)
            DdText(
              'Sin intentos todavía',
              key: ValueKey<String>('hash-attempts-empty-$index'),
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            )
          else
            DdExpansionPanel(
              key: ValueKey<String>('hash-attempts-$index'),
              title: 'Intentos (${capture.attempts.length})',
              subtitle: unsuccessful == 0
                  ? null
                  : '${capture.attempts.length} intentos · '
                        '$unsuccessful sin éxito',
              icon: Icons.history,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (
                    var attemptIndex = 0;
                    attemptIndex < capture.attempts.length;
                    attemptIndex++
                  ) ...[
                    if (attemptIndex > 0) const SizedBox(height: DdSpacing.sm),
                    _AttemptBlock(
                      attempt: capture.attempts[attemptIndex],
                      captureIndex: index,
                      attemptIndex: attemptIndex,
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Password block for a cracked capture. It only shows the real value when
  /// the operator toggles the reveal button.
  Widget _findingsBlock() {
    if (capture.findings.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: DdSpacing.xs),
        child: DdText(
          'Contraseña recuperada (no disponible en el registro)',
          variant: DdTextVariant.caption,
          color: AppColors.success,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: DdSpacing.sm),
        const DdText(
          'Contraseña encontrada',
          variant: DdTextVariant.label,
          color: AppColors.success,
        ),
        const SizedBox(height: DdSpacing.xs),
        DdButton(
          key: ValueKey<String>('hash-reveal-$index'),
          label: revealed ? 'Ocultar contraseña' : 'Ver contraseña',
          icon: revealed ? Icons.visibility_off : Icons.visibility,
          selected: revealed,
          onPressed: onToggleReveal,
        ),
        for (final finding in capture.findings)
          DdInfoRow(
            label: _truncateHash(finding.hash),
            value: revealed ? finding.password : finding.maskedPassword,
            mono: true,
          ),
      ],
    );
  }

  /// A single network is redundant when it repeats the card header.
  static List<HandshakeNetwork> _visibleNetworks(HashcatCapturedHash capture) {
    if (capture.networks.isEmpty) return const [];
    if (capture.networks.length == 1) {
      final network = capture.networks.single;
      if (_textOrNull(network.ssid) == _textOrNull(capture.ssid) &&
          _textOrNull(network.bssid) == _textOrNull(capture.bssid)) {
        return const [];
      }
    }
    return capture.networks;
  }

  static String? _textOrNull(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  static String _truncateHash(String hash) {
    const max = 12;
    final prefix = hash.length > max ? hash.substring(0, max) : hash;
    return '$prefix…';
  }

  /// Attempts that finished without recovering a password.
  static bool _isUnsuccessful(HashcatHashAttempt attempt) {
    return switch (attempt.outcome) {
      HashcatAttemptOutcome.exhausted ||
      HashcatAttemptOutcome.stopped ||
      HashcatAttemptOutcome.failed => true,
      _ => false,
    };
  }

  /// Only the file name is shown: absolute target paths stay off the LCD.
  static String _fileName(String path) {
    final normalized = path.replaceAll('\\', '/').trim();
    final index = normalized.lastIndexOf('/');
    final name = index < 0 ? normalized : normalized.substring(index + 1);
    return name.isEmpty ? '—' : name;
  }

  static Color _statusColor(HashcatCaptureStatus status) {
    return switch (status) {
      HashcatCaptureStatus.cracked => AppColors.success,
      HashcatCaptureStatus.inProgress => AppColors.primary,
      HashcatCaptureStatus.paused => AppColors.warning,
      HashcatCaptureStatus.unsuccessful => AppColors.danger,
      HashcatCaptureStatus.untried => AppColors.textSecondary,
    };
  }
}

/// One cracking attempt: dictionary, rules, profile and outcome. No password is
/// displayed here, even when the attempt succeeded.
final class _AttemptBlock extends StatelessWidget {
  const _AttemptBlock({
    required this.attempt,
    required this.captureIndex,
    required this.attemptIndex,
  });

  final HashcatHashAttempt attempt;
  final int captureIndex;
  final int attemptIndex;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey<String>('hash-attempt-$captureIndex-$attemptIndex'),
      padding: const EdgeInsets.all(DdSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdInfoRow(label: 'Diccionario', value: attempt.wordlistLabel),
          DdInfoRow(
            label: 'Reglas',
            value: attempt.ruleLabels.isEmpty
                ? 'Sin reglas'
                : attempt.ruleLabels.join(', '),
          ),
          DdInfoRow(label: 'Perfil', value: attempt.profileLabel),
          if (attempt.date != null)
            DdInfoRow(label: 'Fecha', value: Format.dateTime(attempt.date)),
          DdInfoRow(label: 'Resultado', value: _resultLabel()),
        ],
      ),
    );
  }

  String _resultLabel() {
    final label = attempt.outcome.label;
    if (attempt.isSuccessful) return '$label · contraseña encontrada';
    return switch (attempt.outcome) {
      HashcatAttemptOutcome.exhausted ||
      HashcatAttemptOutcome.stopped ||
      HashcatAttemptOutcome.failed => '$label · sin éxito',
      _ => label,
    };
  }
}
