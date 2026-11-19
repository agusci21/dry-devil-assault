import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_checkbox.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/core/widgets/dd_text_field.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/sharing/components/sharing_panel/cubit/sharing_cubit.dart';
import 'package:dry_devil/modules/sharing/components/sharing_panel/cubit/sharing_state.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/input_output/export_bundle/export_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/input_output/list_incoming_bundles/list_incoming_bundles_output.dart';
import 'package:dry_devil/modules/sharing/entities/cracked_network.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/services/peer/input_output/peer_models.dart';

/// Componente del intercambio entre equipos.
///
/// Cuatro pestañas sobre el mismo caso de uso: exportar una captura o un
/// trabajo, importar un `.ddshare`, gestionar equipos y consultar las claves
/// recuperadas. El panel solo mapea estado y delega toda la lógica en
/// [SharingCubit]; no construye rutas ni payloads.
final class SharingPanel extends StatefulWidget {
  const SharingPanel({
    super.key,
    this.cubit,
    this.ownsCubit = false,
    this.onTogglePanel,
  });

  /// Cubit inyectado. Cuando se omite se resuelve del contenedor IoC.
  final SharingCubit? cubit;

  /// Cierra el cubit al desmontarse. El shell pasa `false` porque lo cachea.
  final bool ownsCubit;

  /// Abre el menú lateral de navegación. La pantalla oculta la cabecera del
  /// shell, así que el acceso al menú vive aquí.
  final VoidCallback? onTogglePanel;

  @override
  State<SharingPanel> createState() => _SharingPanelState();
}

class _SharingPanelState extends State<SharingPanel> {
  static const int _maxListed = 30;
  static const int _maxPeers = 10;

  late final SharingCubit _cubit =
      widget.cubit ?? IoCManager.get<SharingCubit>();
  bool _showPassphrase = false;
  bool _showImportPassphrase = false;
  bool _showToken = false;

  @override
  void initState() {
    super.initState();
    _cubit.load();
  }

  @override
  void dispose() {
    if (widget.ownsCubit) _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SharingCubit, SharingState>(
      bloc: _cubit,
      builder: (context, state) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(state),
            const SizedBox(height: DdSpacing.sm),
            _buildTabs(state),
            const SizedBox(height: DdSpacing.sm),
            Expanded(
              child: DdScrollArea(
                key: ValueKey<String>('sharing-scroll-${state.tab.name}'),
                buttonSize: 40,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (state.error != null) ...[
                      DdAlert(
                        message: state.error!.message,
                        onRetry: _cubit.load,
                      ),
                      const SizedBox(height: DdSpacing.sm),
                    ],
                    if (state.notice != null) ...[
                      DdText(
                        state.notice!,
                        color: AppColors.success,
                        maxLines: 3,
                      ),
                      const SizedBox(height: DdSpacing.sm),
                    ],
                    if (state.busy) ...[
                      DdProgress(
                        label: state.busyLabel ?? 'Trabajando…',
                        key: const ValueKey<String>('sharing-busy'),
                      ),
                      const SizedBox(height: DdSpacing.sm),
                    ],
                    switch (state.tab) {
                      SharingTab.export => _buildExport(state),
                      SharingTab.import => _buildImport(state),
                      SharingTab.peers => _buildPeers(state),
                      SharingTab.results => _buildResults(state),
                    },
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeader(SharingState state) {
    // La pestaña activa ya se resalta arriba: la cabecera no repite su
    // etiqueta y usa el subtítulo para describir la vista.
    final subtitle = switch (state.tab) {
      SharingTab.export => 'Paquete .ddshare',
      SharingTab.import => 'Bandeja de entrada',
      SharingTab.peers => 'Equipos recordados',
      SharingTab.results => 'Redes descifradas',
    };
    return Row(
      children: [
        if (widget.onTogglePanel != null) ...[
          Semantics(
            button: true,
            label: 'Abrir menú de navegación',
            child: DdIconButton(
              key: const ValueKey<String>('sharing-app-menu'),
              icon: Icons.menu,
              size: 40,
              onPressed: widget.onTogglePanel,
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const DdText(
                'Compartir',
                variant: DdTextVariant.heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              DdText(
                subtitle,
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTabs(SharingState state) {
    const tabs = [
      (SharingTab.export, 'Exportar'),
      (SharingTab.import, 'Importar'),
      (SharingTab.peers, 'Equipos'),
      (SharingTab.results, 'Claves'),
    ];
    return Row(
      children: [
        for (var index = 0; index < tabs.length; index++) ...[
          if (index > 0) const SizedBox(width: DdSpacing.xs),
          Expanded(
            child: DdButton(
              key: ValueKey<String>('sharing-tab-${tabs[index].$1.name}'),
              label: tabs[index].$2,
              dense: true,
              selected: state.tab == tabs[index].$1,
              onPressed: () => _cubit.selectTab(tabs[index].$1),
            ),
          ),
        ],
      ],
    );
  }

  // ── Exportar ──────────────────────────────────────────────────────────────

  Widget _buildExport(SharingState state) {
    final byHandshake = state.source == SharingExportSource.handshake;
    final count = byHandshake ? state.handshakes.length : state.jobs.length;
    // Un único motivo: la selección manda sobre la clave incompleta, y el
    // caption se omite si la lista ya muestra cargando o vacío.
    final reason = !state.canExport
        ? 'Elegí una captura o un trabajo para exportar.'
        : state.encrypt && state.passphrase.trim().isEmpty
        ? 'Ingresá la clave o desmarcá Cifrar.'
        : null;
    final exportBlocked =
        !state.canExport ||
        state.busy ||
        (state.encrypt && state.passphrase.trim().isEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DdButton(
                key: const ValueKey<String>('sharing-source-handshake'),
                label: 'Capturas',
                dense: true,
                selected: byHandshake,
                onPressed: () =>
                    _cubit.selectSource(SharingExportSource.handshake),
              ),
            ),
            const SizedBox(width: DdSpacing.sm),
            Expanded(
              child: DdButton(
                key: const ValueKey<String>('sharing-source-hashcat'),
                label: 'Hashcat',
                dense: true,
                selected: !byHandshake,
                onPressed: () =>
                    _cubit.selectSource(SharingExportSource.hashcat),
              ),
            ),
          ],
        ),
        const SizedBox(height: DdSpacing.sm),
        if (count == 0)
          state.loading
              ? const DdProgress(label: 'Cargando…')
              : DdText(
                  byHandshake
                      ? 'No hay capturas para exportar.'
                      : 'No hay trabajos de hashcat para exportar.',
                  variant: DdTextVariant.body,
                  color: AppColors.textSecondary,
                )
        else ...[
          if (byHandshake)
            for (final handshake in state.handshakes.take(_maxListed))
              _ExportItem(
                key: ValueKey<String>('sharing-export-${handshake.id}'),
                label: handshake.targetLabel,
                detail: _handshakeDetail(handshake),
                selected: state.selectedExportId == handshake.id,
                onPressed: () => _cubit.selectExportItem(handshake.id),
              )
          else
            for (final job in state.jobs.take(_maxListed))
              _ExportItem(
                key: ValueKey<String>('sharing-export-${job.id}'),
                label: job.targetLabel.trim().isEmpty
                    ? 'Sin objetivo'
                    : job.targetLabel,
                detail:
                    '${job.status.label} · ${Format.dateTime(job.updatedAt)}',
                selected: state.selectedExportId == job.id,
                onPressed: () => _cubit.selectExportItem(job.id),
              ),
          if (count > _maxListed)
            Padding(
              padding: const EdgeInsets.only(top: DdSpacing.xs),
              child: DdText(
                'Mostrando $_maxListed de $count.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ),
        ],
        const SizedBox(height: DdSpacing.sm),
        DdCheckbox(
          key: const ValueKey<String>('sharing-include-captures'),
          label: 'Incluir captura cruda',
          value: state.includeCaptures,
          onChanged: (_) => _cubit.toggleIncludeCaptures(),
        ),
        DdCheckbox(
          key: const ValueKey<String>('sharing-encrypt'),
          label: 'Cifrar paquete',
          value: state.encrypt,
          onChanged: (_) => _cubit.toggleEncrypt(),
        ),
        if (state.encrypt) ...[
          const SizedBox(height: DdSpacing.sm),
          DdTextField(
            key: const ValueKey<String>('sharing-passphrase'),
            label: 'Clave del paquete',
            initialValue: state.passphrase,
            obscureText: !_showPassphrase,
            onChanged: _cubit.setPassphrase,
          ),
          DdCheckbox(
            key: const ValueKey<String>('sharing-show-passphrase'),
            label: 'Mostrar clave',
            value: _showPassphrase,
            onChanged: (value) => setState(() => _showPassphrase = value),
          ),
        ],
        const SizedBox(height: DdSpacing.sm),
        DdButton(
          key: const ValueKey<String>('sharing-export'),
          label: 'Exportar',
          onPressed: exportBlocked ? null : _cubit.exportSelected,
        ),
        if (reason != null && !state.loading && count > 0) ...[
          const SizedBox(height: DdSpacing.xs),
          DdText(
            reason,
            variant: DdTextVariant.caption,
            color: AppColors.warning,
            maxLines: 2,
          ),
        ],
        if (state.lastExport != null) ...[
          const SizedBox(height: DdSpacing.sm),
          _LastExportCard(bundle: state.lastExport!),
        ],
      ],
    );
  }

  static String _handshakeDetail(HandshakeRecord record) {
    final hashes = record.hashCount == 1
        ? '1 hash'
        : '${record.hashCount} hashes';
    return '${Format.dateTime(record.startedAt)} · $hashes';
  }

  // ── Importar ──────────────────────────────────────────────────────────────

  Widget _buildImport(SharingState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdTextField(
          key: const ValueKey<String>('sharing-import-passphrase'),
          label: 'Clave del paquete',
          initialValue: state.importPassphrase,
          obscureText: !_showImportPassphrase,
          onChanged: _cubit.setImportPassphrase,
        ),
        DdCheckbox(
          key: const ValueKey<String>('sharing-import-show-passphrase'),
          label: 'Mostrar clave',
          value: _showImportPassphrase,
          onChanged: (value) => setState(() => _showImportPassphrase = value),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdButton(
          key: const ValueKey<String>('sharing-refresh-incoming'),
          label: 'Actualizar bandeja',
          dense: true,
          onPressed: state.loading || state.busy
              ? null
              : _cubit.refreshIncoming,
        ),
        const SizedBox(height: DdSpacing.sm),
        if (state.incoming.isEmpty)
          state.loading
              ? const DdProgress(label: 'Cargando…')
              : const DdText(
                  'No hay paquetes. Subí uno por la API web o recibilo de un equipo.',
                  variant: DdTextVariant.body,
                  color: AppColors.textSecondary,
                )
        else ...[
          for (final file in state.incoming.take(_maxListed))
            _IncomingCard(
              key: ValueKey<String>('sharing-incoming-${file.path}'),
              file: file,
              busy: state.busy,
              onImport: () => _cubit.importPath(file.path),
            ),
          if (state.incoming.length > _maxListed)
            Padding(
              padding: const EdgeInsets.only(top: DdSpacing.xs),
              child: DdText(
                'Mostrando $_maxListed de ${state.incoming.length}.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ),
        ],
        if (state.lastImport != null)
          _LastImportCard(result: state.lastImport!),
      ],
    );
  }

  // ── Equipos ───────────────────────────────────────────────────────────────

  /// Alta de equipo. El cubit limpia el token solo cuando el alta prospera,
  /// así que tras el `await` el toggle de mostrarlo no debe seguir activo.
  Future<void> _submitPeer() async {
    await _cubit.addPeerFromForm();
    if (!mounted) return;
    final state = _cubit.state;
    if (state.error == null && state.peerToken.isEmpty && _showToken) {
      setState(() => _showToken = false);
    }
  }

  Widget _buildPeers(SharingState state) {
    final selected = state.selectedPeer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildAddPeerForm(state),
        const SizedBox(height: DdSpacing.sm),
        if (state.peers.isEmpty)
          state.loading
              ? const DdProgress(label: 'Cargando…')
              : const DdText(
                  'Todavía no hay equipos. Agregá uno con el enlace de pareo.',
                  variant: DdTextVariant.body,
                  color: AppColors.textSecondary,
                )
        else ...[
          for (final peer in state.peers.take(_maxPeers))
            Padding(
              padding: const EdgeInsets.only(bottom: DdSpacing.sm),
              child: _PeerCard(
                key: ValueKey<String>('sharing-peer-${peer.id}'),
                peer: peer,
                selected: state.selectedPeerId == peer.id,
                busy: state.busy,
                onPing: () => _cubit.pingPeer(peer.id),
                onBundles: () => _cubit.loadRemote(peer.id),
                onForget: () => _cubit.removePeer(peer.id),
              ),
            ),
          if (state.peers.length > _maxPeers)
            DdText(
              'Mostrando $_maxPeers de ${state.peers.length}.',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
        ],
        if (selected != null && state.remoteBundles.isNotEmpty)
          _RemoteBundlesCard(
            peer: selected,
            bundles: state.remoteBundles,
            busy: state.busy,
            onFetch: (bundleId) => _cubit.fetchRemote(bundleId),
          ),
        if (selected != null && state.bundles.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: DdSpacing.sm),
            child: _SendBundlePanel(
              peer: selected,
              bundles: state.bundles,
              busy: state.busy,
              onSend: (bundleId) => _cubit.sendBundle(selected.id, bundleId),
            ),
          ),
      ],
    );
  }

  Widget _buildAddPeerForm(SharingState state) {
    return DdExpansionPanel(
      key: const ValueKey<String>('sharing-add-peer'),
      title: 'Agregar equipo',
      icon: Icons.person_add_alt_1,
      initiallyExpanded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdTextField(
            key: const ValueKey<String>('sharing-pairing-uri'),
            label: 'URI de pareo',
            hint: 'drydevil://pair?...',
            initialValue: state.pairingUri,
            maxLines: 2,
            onChanged: _cubit.setPairingUri,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdTextField(
            key: const ValueKey<String>('sharing-peer-label'),
            label: 'Etiqueta',
            initialValue: state.peerLabel,
            onChanged: _cubit.setPeerLabel,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdTextField(
            key: const ValueKey<String>('sharing-peer-host'),
            label: 'Host o IP',
            initialValue: state.peerHost,
            onChanged: _cubit.setPeerHost,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdTextField(
            key: const ValueKey<String>('sharing-peer-port'),
            label: 'Puerto',
            initialValue: state.peerPort,
            keyboardType: TextInputType.number,
            onChanged: _cubit.setPeerPort,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdTextField(
            key: const ValueKey<String>('sharing-peer-token'),
            label: 'Token',
            initialValue: state.peerToken,
            obscureText: !_showToken,
            onChanged: _cubit.setPeerToken,
          ),
          DdCheckbox(
            key: const ValueKey<String>('sharing-peer-show-token'),
            label: 'Mostrar token',
            value: _showToken,
            onChanged: (value) => setState(() => _showToken = value),
          ),
          DdCheckbox(
            key: const ValueKey<String>('sharing-peer-tls'),
            label: 'TLS',
            value: state.peerTls,
            onChanged: (_) => _cubit.togglePeerTls(),
          ),
          const SizedBox(height: DdSpacing.sm),
          DdButton(
            key: const ValueKey<String>('sharing-add-peer-submit'),
            label: 'Agregar',
            dense: true,
            onPressed: state.busy ? null : _submitPeer,
          ),
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'Pegá el QR como texto o completá host, puerto y token. '
            'No se conecta solo.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }

  // ── Claves ────────────────────────────────────────────────────────────────

  Widget _buildResults(SharingState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdText(
          '${state.results.length} claves importadas',
          key: const ValueKey<String>('sharing-results-count'),
          variant: DdTextVariant.heading,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: DdSpacing.sm),
        if (state.results.isEmpty)
          state.loading
              ? const DdProgress(label: 'Cargando…')
              : const DdText(
                  'Todavía no importaste claves.',
                  variant: DdTextVariant.body,
                  color: AppColors.textSecondary,
                )
        else ...[
          for (final network in state.results.take(_maxListed))
            Padding(
              padding: const EdgeInsets.only(bottom: DdSpacing.sm),
              child: _ResultCard(
                key: ValueKey<String>('sharing-result-${network.hashKey}'),
                network: network,
                revealed: state.revealed.contains(network.hashKey),
                onToggle: () => state.revealed.contains(network.hashKey)
                    ? _cubit.hidePassword(network.hashKey)
                    : _cubit.revealPassword(network.hashKey),
              ),
            ),
          if (state.results.length > _maxListed)
            DdText(
              'Mostrando $_maxListed de ${state.results.length}.',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
        ],
      ],
    );
  }
}

/// Captura o trabajo seleccionable en la pestaña de exportación.
final class _ExportItem extends StatelessWidget {
  const _ExportItem({
    super.key,
    required this.label,
    required this.detail,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final String detail;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: DdSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdButton(
            label: label,
            dense: true,
            selected: selected,
            onPressed: onPressed,
          ),
          Padding(
            padding: const EdgeInsets.only(
              left: DdSpacing.sm,
              top: DdSpacing.xs / 2,
            ),
            child: DdText(
              detail,
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Resumen del último `.ddshare` exportado.
final class _LastExportCard extends StatelessWidget {
  const _LastExportCard({required this.bundle});

  final SharingBundle bundle;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      key: const ValueKey<String>('sharing-last-export'),
      title: 'Paquete exportado',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdInfoRow(
            label: 'Archivo',
            value: _fileName(bundle.path, '${bundle.bundleId}.ddshare'),
            mono: true,
          ),
          DdInfoRow(label: 'Tamaño', value: Format.bytes(bundle.sizeBytes)),
          DdInfoRow(label: 'Capturas', value: '${bundle.captureCount}'),
          DdInfoRow(label: 'Claves', value: '${bundle.resultCount}'),
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'Descargalo desde la API web o envialo desde Equipos.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}

/// `.ddshare` pendiente en la bandeja de entrada.
final class _IncomingCard extends StatelessWidget {
  const _IncomingCard({
    super.key,
    required this.file,
    required this.busy,
    required this.onImport,
  });

  final IncomingBundleFile file;
  final bool busy;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: DdSpacing.sm),
      child: DdPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DdText(
              file.name,
              variant: DdTextVariant.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            DdText(
              '${Format.bytes(file.sizeBytes)} · '
              '${Format.dateTime(file.modifiedAt)}',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: DdSpacing.xs),
            DdButton(
              label: 'Importar',
              dense: true,
              onPressed: busy ? null : onImport,
            ),
          ],
        ),
      ),
    );
  }
}

/// Resumen de la última importación.
final class _LastImportCard extends StatelessWidget {
  const _LastImportCard({required this.result});

  final ImportBundleSuccess result;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: DdSpacing.sm),
      child: DdPanel(
        key: const ValueKey<String>('sharing-last-import'),
        title: 'Última importación',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DdInfoRow(label: 'Capturas', value: '${result.captures}'),
            DdInfoRow(label: 'Claves', value: '${result.keys}'),
            DdInfoRow(label: 'Trabajos', value: '${result.jobs}'),
            DdInfoRow(label: 'Conflictos', value: '${result.conflicts}'),
            DdInfoRow(label: 'Omitidos', value: '${result.skipped}'),
          ],
        ),
      ),
    );
  }
}

/// Equipo recordado con sus acciones de contacto y libreta.
final class _PeerCard extends StatelessWidget {
  const _PeerCard({
    super.key,
    required this.peer,
    required this.selected,
    required this.busy,
    required this.onPing,
    required this.onBundles,
    required this.onForget,
  });

  final SharingPeer peer;
  final bool selected;
  final bool busy;
  final VoidCallback onPing;
  final VoidCallback onBundles;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DdText(
                  peer.displayLabel,
                  variant: DdTextVariant.heading,
                  color: selected ? AppColors.primary : null,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (peer.tls) ...[
                const SizedBox(width: DdSpacing.xs),
                const Icon(
                  Icons.lock_outline,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ],
            ],
          ),
          DdInfoRow(label: 'Dirección', value: _peerAddress(peer), mono: true),
          DdInfoRow(
            label: 'Último visto',
            value: Format.dateTime(peer.lastSeenAt),
          ),
          const SizedBox(height: DdSpacing.xs),
          Row(
            children: [
              Expanded(
                child: DdButton(
                  label: 'Probar',
                  dense: true,
                  onPressed: busy ? null : onPing,
                ),
              ),
              const SizedBox(width: DdSpacing.xs),
              Expanded(
                child: DdButton(
                  label: 'Paquetes',
                  dense: true,
                  selected: selected,
                  onPressed: busy ? null : onBundles,
                ),
              ),
              const SizedBox(width: DdSpacing.xs),
              Expanded(
                child: DdButton(
                  label: 'Olvidar',
                  dense: true,
                  danger: true,
                  onPressed: busy ? null : onForget,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Paquetes que anuncia el equipo seleccionado.
final class _RemoteBundlesCard extends StatelessWidget {
  const _RemoteBundlesCard({
    required this.peer,
    required this.bundles,
    required this.busy,
    required this.onFetch,
  });

  final SharingPeer peer;
  final List<RemoteArtifact> bundles;
  final bool busy;
  final ValueChanged<String> onFetch;

  static const int _maxBundles = 20;

  @override
  Widget build(BuildContext context) {
    final listed = bundles.take(_maxBundles).toList(growable: false);
    return DdPanel(
      key: const ValueKey<String>('sharing-remote-bundles'),
      title: 'Paquetes de ${peer.displayLabel}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < listed.length; index++) ...[
            if (index > 0) const SizedBox(height: DdSpacing.sm),
            DdText(
              listed[index].name,
              variant: DdTextVariant.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            DdText(
              '${Format.bytes(listed[index].size)} · '
              '${Format.dateTime(listed[index].createdAt)}',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: DdSpacing.xs),
            DdButton(
              label: 'Descargar e importar',
              dense: true,
              onPressed: busy ? null : () => onFetch(listed[index].id),
            ),
          ],
          if (bundles.length > _maxBundles)
            Padding(
              padding: const EdgeInsets.only(top: DdSpacing.xs),
              child: DdText(
                'Mostrando $_maxBundles de ${bundles.length}.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

/// Envío de un paquete local al equipo seleccionado.
final class _SendBundlePanel extends StatelessWidget {
  const _SendBundlePanel({
    required this.peer,
    required this.bundles,
    required this.busy,
    required this.onSend,
  });

  final SharingPeer peer;
  final List<SharingBundle> bundles;
  final bool busy;
  final ValueChanged<String> onSend;

  static const int _maxBundles = 10;

  @override
  Widget build(BuildContext context) {
    final listed = bundles.take(_maxBundles).toList(growable: false);
    return DdExpansionPanel(
      key: const ValueKey<String>('sharing-send-bundle'),
      title: 'Enviar paquete',
      subtitle: 'A ${peer.displayLabel}',
      icon: Icons.upload,
      initiallyExpanded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < listed.length; index++) ...[
            if (index > 0) const SizedBox(height: DdSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DdText(
                        _fileName(
                          listed[index].path,
                          '${listed[index].bundleId}.ddshare',
                        ),
                        variant: DdTextVariant.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      DdText(
                        '${Format.bytes(listed[index].sizeBytes)} · '
                        '${Format.dateTime(listed[index].createdAt)}',
                        variant: DdTextVariant.caption,
                        color: AppColors.textSecondary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: DdSpacing.sm),
                SizedBox(
                  width: 96,
                  child: DdButton(
                    label: 'Enviar',
                    dense: true,
                    onPressed: busy ? null : () => onSend(listed[index].id),
                  ),
                ),
              ],
            ),
          ],
          if (bundles.length > _maxBundles)
            Padding(
              padding: const EdgeInsets.only(top: DdSpacing.xs),
              child: DdText(
                'Mostrando $_maxBundles de ${bundles.length}.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

/// Clave recuperada con revelado bajo demanda.
final class _ResultCard extends StatelessWidget {
  const _ResultCard({
    super.key,
    required this.network,
    required this.revealed,
    required this.onToggle,
  });

  final CrackedNetwork network;
  final bool revealed;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final ssid = network.ssid?.trim() ?? '';
    final bssid = network.bssid?.trim() ?? '';
    final title = ssid.isNotEmpty
        ? ssid
        : bssid.isNotEmpty
        ? bssid
        : 'Red sin nombre';

    return DdPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            title,
            variant: DdTextVariant.heading,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (bssid.isNotEmpty && ssid.isNotEmpty)
            DdText(
              bssid,
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          DdInfoRow(label: 'Fecha', value: Format.dateTime(network.crackedAt)),
          DdInfoRow(
            label: 'Origen',
            value: _shortDevice(network.sourceDeviceId),
          ),
          if (revealed)
            DdInfoRow(
              label: 'Clave',
              value: network.password.isEmpty ? '—' : network.password,
              mono: true,
            )
          else
            const DdInfoRow(label: 'Clave', value: '••••••'),
          const SizedBox(height: DdSpacing.xs),
          DdButton(
            label: revealed ? 'Ocultar' : 'Mostrar',
            dense: true,
            onPressed: onToggle,
          ),
        ],
      ),
    );
  }
}

/// Nombre visible de un `.ddshare`: solo el archivo, nunca la ruta absoluta.
String _fileName(String? path, String fallback) {
  final normalized = path?.replaceAll('\\', '/').trim() ?? '';
  if (normalized.isEmpty) return fallback;
  final index = normalized.lastIndexOf('/');
  final name = index < 0 ? normalized : normalized.substring(index + 1);
  return name.isEmpty ? fallback : name;
}

String _peerAddress(SharingPeer peer) {
  final address = peer.address?.trim() ?? '';
  final port = peer.port;
  if (address.isEmpty) return port == null ? '—' : ':$port';
  return port == null ? address : '$address:$port';
}

String _shortDevice(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '—';
  return trimmed.length <= 12 ? trimmed : '${trimmed.substring(0, 12)}…';
}
