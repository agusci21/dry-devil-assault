// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/i_handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/i_nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_output.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

/// History feed shown by the remote screen.
enum HistoryTab { nmap, handshake }

/// Records per page. Kept small so the touch list stays usable on the LCD.
const int _pageSize = 8;

/// Maximum hosts/networks rendered inside a detail section.
const int _maxDetailItems = 10;

/// Maximum command length rendered in the detail section.
const int _maxCommandLength = 300;

/// Mutable server-side state of the remote history screen.
final class HistoryUiState {
  HistoryTab tab = HistoryTab.nmap;
  List<NmapScanRecord> scans = const [];
  List<HandshakeRecord> handshakes = const [];
  int page = 0;
  bool loading = false;
  String? error;
  HistoryTab? detailTab;
  String? detailId;
}

/// Server-driven read-only history: saved scans and handshake captures.
final class HistoryUiScreen implements IUiScreenDefinition {
  HistoryUiScreen({
    required INmapHistoryService nmapHistory,
    required IHandshakeHistoryService handshakeHistory,
  }) : _nmapHistory = nmapHistory,
       _handshakeHistory = handshakeHistory;

  final INmapHistoryService _nmapHistory;
  final IHandshakeHistoryService _handshakeHistory;

  @override
  String get id => 'history';

  @override
  String get title => 'Historial';

  @override
  Object createState() => HistoryUiState();

  @override
  Future<void> initialize(Object state) async {
    if (state is! HistoryUiState) return;
    await _reload(state);
  }

  @override
  bool isBusy(Object state) => false;

  @override
  UiScreen build(Object rawState) {
    final state = rawState as HistoryUiState;
    return UiScreen(
      id: id,
      title: title,
      revision: 0,
      root: UiNode(
        type: 'screen',
        children: [
          _header(state),
          _tabActions(state),
          UiNode(
            type: 'actions',
            children: [
              _button(
                'history.refresh',
                'Actualizar',
                event: 'history.refresh',
              ),
            ],
          ),
          _counter(state),
          if (state.loading)
            const UiNode(
              id: 'history.loading',
              type: 'progress',
              props: {'label': 'Cargando historial', 'indeterminate': true},
            ),
          if (state.error != null)
            UiNode(
              id: 'history.error',
              type: 'alert',
              props: {'severity': 'error', 'message': state.error},
            ),
          ..._body(state),
        ],
      ),
    );
  }

  @override
  Future<UiReduceResult> reduce(
    Object rawState,
    UiEvent event,
    UiScreenContext context,
  ) async {
    if (rawState is! HistoryUiState) {
      return UiReduceResult(
        state: rawState,
        error: const InvalidOperation('invalid_event'),
      );
    }
    final state = rawState;
    switch (event.event) {
      case 'history.tab':
        return _selectTab(state, event);
      case 'history.refresh':
        await _reload(state);
        return UiReduceResult(state: state, screen: build(state));
      case 'history.open':
        return _openDetail(state, event);
      case 'history.back':
        _clearDetail(state);
        return UiReduceResult(state: state, screen: build(state));
      case 'history.prev':
        return _movePage(state, -1);
      case 'history.next':
        return _movePage(state, 1);
      default:
        return _invalid(state);
    }
  }

  Future<void> _reload(HistoryUiState state) async {
    state
      ..loading = true
      ..error = null;

    // Start both reads before awaiting so a slow box does not serialise them.
    final scansFuture = _loadScans();
    final handshakesFuture = _loadHandshakes();
    final scans = await scansFuture;
    final handshakes = await handshakesFuture;

    if (scans.records != null) state.scans = scans.records!;
    if (handshakes.records != null) state.handshakes = handshakes.records!;

    final errors = <String>[
      if (scans.error != null) scans.error!,
      if (handshakes.error != null) handshakes.error!,
    ];
    state
      ..error = errors.isEmpty ? null : errors.join('\n')
      ..loading = false;
    _clampPage(state);
    _dropMissingDetail(state);
  }

  Future<_HistoryLoad<NmapScanRecord>> _loadScans() async {
    try {
      final output = await _nmapHistory.load(const GetNmapHistoryInput());
      return switch (output) {
        GetNmapHistorySuccess(:final records) => (
          records: records,
          error: null,
        ),
        GetNmapHistoryFailed(:final error) => (
          records: null,
          error: 'Historial de escaneos: ${error.message}',
        ),
      };
    } catch (_) {
      return (
        records: null,
        error: 'Historial de escaneos: no se pudo cargar.',
      );
    }
  }

  Future<_HistoryLoad<HandshakeRecord>> _loadHandshakes() async {
    try {
      final output = await _handshakeHistory.load(
        const GetHandshakeHistoryInput(),
      );
      return switch (output) {
        GetHandshakeHistorySuccess(:final records) => (
          records: records,
          error: null,
        ),
        GetHandshakeHistoryFailed(:final error) => (
          records: null,
          error: 'Historial de handshakes: ${error.message}',
        ),
      };
    } catch (_) {
      return (
        records: null,
        error: 'Historial de handshakes: no se pudo cargar.',
      );
    }
  }

  UiReduceResult _selectTab(HistoryUiState state, UiEvent event) {
    final rawValue = event.value;
    final tab =
        (rawValue is String ? _tabByName(rawValue) : null) ??
        _tabByNode(event.node);
    if (tab == null) return _invalid(state);
    if (state.tab != tab) {
      state
        ..tab = tab
        ..page = 0;
      _clearDetail(state);
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _openDetail(HistoryUiState state, UiEvent event) {
    final value = event.value;
    if (value is! String || value.isEmpty) return _invalid(state);
    final exists = switch (state.tab) {
      HistoryTab.nmap => state.scans.any((record) => record.id == value),
      HistoryTab.handshake => state.handshakes.any(
        (record) => record.id == value,
      ),
    };
    if (!exists) return _invalid(state);
    state
      ..detailTab = state.tab
      ..detailId = value;
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _movePage(HistoryUiState state, int delta) {
    final target = state.page + delta;
    final last = _lastPage(state);
    if (target < 0 || target > last) {
      return UiReduceResult(state: state, screen: build(state));
    }
    state.page = target;
    _clearDetail(state);
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _invalid(HistoryUiState state) {
    return UiReduceResult(
      state: state,
      error: const InvalidOperation('invalid_event'),
    );
  }

  UiNode _header(HistoryUiState state) {
    return UiNode(
      type: 'header',
      props: {
        'title': title,
        'subtitle': state.tab == HistoryTab.nmap
            ? 'Escaneos guardados'
            : 'Handshakes guardados',
      },
    );
  }

  UiNode _tabActions(HistoryUiState state) {
    return UiNode(
      type: 'actions',
      children: [
        _tabButton(
          'history.tab.nmap',
          'Escaneos',
          active: state.tab == HistoryTab.nmap,
        ),
        _tabButton(
          'history.tab.handshake',
          'Handshakes',
          active: state.tab == HistoryTab.handshake,
        ),
      ],
    );
  }

  UiNode _tabButton(String nodeId, String label, {required bool active}) {
    return UiNode(
      id: nodeId,
      type: 'button',
      props: {
        'label': active ? '$label (activo)' : label,
        'style': active ? 'primary' : 'secondary',
        'enabled': true,
      },
      action: const UiAction(type: 'event', event: 'history.tab'),
    );
  }

  UiNode _counter(HistoryUiState state) {
    final total = _total(state);
    final text = total == 0
        ? 'Sin registros'
        : '$total registros · página ${state.page + 1} de '
              '${_lastPage(state) + 1}';
    return UiNode(id: 'history.count', type: 'text', props: {'text': text});
  }

  List<UiNode> _body(HistoryUiState state) {
    final detail = _detail(state);
    if (detail != null) return [detail];
    return [_listSection(state)];
  }

  UiNode _listSection(HistoryUiState state) {
    final total = _total(state);
    final title = state.tab == HistoryTab.nmap
        ? 'Escaneos guardados'
        : 'Handshakes guardados';

    if (total == 0) {
      return UiNode(
        type: 'section',
        props: {'title': title},
        children: [
          UiNode(
            id: 'history.empty',
            type: 'text',
            props: {
              'text': state.tab == HistoryTab.nmap
                  ? 'No hay escaneos guardados todavía.'
                  : 'No hay handshakes guardados todavía.',
            },
          ),
        ],
      );
    }

    final items = state.tab == HistoryTab.nmap
        ? [
            for (final record in _pageSlice(state.scans, state.page))
              _scanItem(state, record),
          ]
        : [
            for (final record in _pageSlice(state.handshakes, state.page))
              _handshakeItem(state, record),
          ];

    return UiNode(
      type: 'section',
      props: {'title': title},
      children: [
        UiNode(id: 'history.list', type: 'list', props: {'items': items}),
        _pagination(state),
      ],
    );
  }

  Map<String, Object?> _scanItem(HistoryUiState state, NmapScanRecord record) {
    final subtitle = [
      _nmapOutcomeLabel(record.outcome),
      _formatDuration(record.duration),
      '${record.hostCount} hosts',
      '${record.openPortCount} puertos',
    ].join(' · ');
    return {
      'title':
          '${_truncate(record.network, 80)} · '
          '${_shortDate(record.startedAt)}',
      'subtitle': subtitle,
      'value': record.id,
      'selected':
          state.detailTab == HistoryTab.nmap && state.detailId == record.id,
      'action': {'type': 'event', 'event': 'history.open'},
    };
  }

  Map<String, Object?> _handshakeItem(
    HistoryUiState state,
    HandshakeRecord record,
  ) {
    final subtitle = [
      handshakeOutcomeLabel(record.outcome),
      _formatDuration(record.duration),
      '${record.hashCount} hashes',
    ].join(' · ');
    return {
      'title':
          '${_truncate(record.targetLabel, 80)} · '
          '${_shortDate(record.startedAt)}',
      'subtitle': subtitle,
      'value': record.id,
      'selected':
          state.detailTab == HistoryTab.handshake &&
          state.detailId == record.id,
      'action': {'type': 'event', 'event': 'history.open'},
    };
  }

  UiNode _pagination(HistoryUiState state) {
    final last = _lastPage(state);
    return UiNode(
      type: 'actions',
      children: [
        _button(
          'history.prev',
          'Anterior',
          event: 'history.prev',
          enabled: state.page > 0,
        ),
        _button(
          'history.next',
          'Siguiente',
          event: 'history.next',
          enabled: state.page < last,
        ),
      ],
    );
  }

  UiNode? _detail(HistoryUiState state) {
    final id = state.detailId;
    if (id == null || state.detailTab != state.tab) return null;
    switch (state.tab) {
      case HistoryTab.nmap:
        final record = _findScan(state, id);
        return record == null ? null : _scanDetail(record);
      case HistoryTab.handshake:
        final record = _findHandshake(state, id);
        return record == null ? null : _handshakeDetail(record);
    }
  }

  UiNode _scanDetail(NmapScanRecord record) {
    final hosts = record.report?.visibleHosts ?? const <NmapHost>[];
    final shown = hosts.length > _maxDetailItems
        ? _maxDetailItems
        : hosts.length;
    return UiNode(
      id: 'history.detail',
      type: 'section',
      props: {'title': 'Detalle del escaneo'},
      children: [
        _info('history.detail.targets', 'Red u objetivo', record.network),
        _info(
          'history.detail.command',
          'Comando',
          _commandText(record.command),
          mono: true,
        ),
        _info(
          'history.detail.outcome',
          'Resultado',
          _nmapOutcomeLabel(record.outcome),
        ),
        _info('history.detail.started', 'Inicio', _shortDate(record.startedAt)),
        _info('history.detail.finished', 'Fin', _shortDate(record.finishedAt)),
        _info(
          'history.detail.duration',
          'Duración',
          _formatDuration(record.duration),
        ),
        _info('history.detail.hosts', 'Hosts visibles', '${record.hostCount}'),
        _info(
          'history.detail.open-ports',
          'Puertos abiertos',
          '${record.openPortCount}',
        ),
        _info(
          'history.detail.exit-code',
          'Código de salida',
          record.exitCode?.toString() ?? '—',
        ),
        for (var index = 0; index < shown; index++)
          _info(
            'history.detail.host.$index',
            hosts[index].address,
            _hostLabel(hosts[index]),
          ),
        _backButton(),
      ],
    );
  }

  UiNode _handshakeDetail(HandshakeRecord record) {
    final networkCount = record.networks.length > _maxDetailItems
        ? _maxDetailItems
        : record.networks.length;
    return UiNode(
      id: 'history.detail',
      type: 'section',
      props: {'title': 'Detalle del handshake'},
      children: [
        _info('history.detail.target', 'Destino', record.targetLabel),
        _info('history.detail.interface', 'Interfaz', record.interfaceName),
        _info(
          'history.detail.outcome',
          'Resultado',
          handshakeOutcomeLabel(record.outcome),
        ),
        _info('history.detail.started', 'Inicio', _shortDate(record.startedAt)),
        _info('history.detail.finished', 'Fin', _shortDate(record.finishedAt)),
        _info(
          'history.detail.duration',
          'Duración',
          _formatDuration(record.duration),
        ),
        _info(
          'history.detail.channel',
          'Canal',
          record.channel?.toString() ?? '—',
        ),
        _info(
          'history.detail.hashes',
          'Hashes',
          '${record.hashCount} (EAPOL ${record.eapolCount}, '
              'PMKID ${record.pmkidCount})',
        ),
        _info(
          'history.detail.aps',
          'APs / clientes',
          '${record.accessPointCount} / ${record.clientCount}',
        ),
        if (record.hashPath != null)
          _info(
            'history.detail.hash-path',
            'Archivo de hashes',
            record.hashPath!,
            mono: true,
          ),
        for (var index = 0; index < networkCount; index++)
          _info(
            'history.detail.network.$index',
            record.networks[index].ssid,
            '${record.networks[index].bssid} · '
                '${record.networks[index].hashCount} hashes',
          ),
        if (record.error != null)
          UiNode(
            id: 'history.detail.error',
            type: 'alert',
            props: {'severity': 'error', 'message': record.error},
          ),
        _backButton(),
      ],
    );
  }

  UiNode _backButton() {
    return const UiNode(
      id: 'history.back',
      type: 'button',
      props: {
        'label': 'Volver a la lista',
        'style': 'secondary',
        'enabled': true,
      },
      action: UiAction(type: 'event', event: 'history.back'),
    );
  }

  UiNode _button(
    String id,
    String label, {
    required String event,
    String style = 'secondary',
    bool enabled = true,
  }) {
    return UiNode(
      id: id,
      type: 'button',
      props: {'label': label, 'style': style, 'enabled': enabled},
      action: UiAction(type: 'event', event: event),
    );
  }

  UiNode _info(String id, String label, String value, {bool mono = false}) {
    return UiNode(
      id: id,
      type: 'info',
      props: {'label': label, 'value': value, 'mono': mono},
    );
  }

  NmapScanRecord? _findScan(HistoryUiState state, String id) {
    for (final record in state.scans) {
      if (record.id == id) return record;
    }
    return null;
  }

  HandshakeRecord? _findHandshake(HistoryUiState state, String id) {
    for (final record in state.handshakes) {
      if (record.id == id) return record;
    }
    return null;
  }

  void _clearDetail(HistoryUiState state) {
    state
      ..detailTab = null
      ..detailId = null;
  }

  void _dropMissingDetail(HistoryUiState state) {
    final id = state.detailId;
    final tab = state.detailTab;
    if (id == null || tab == null) return;
    final exists = switch (tab) {
      HistoryTab.nmap => state.scans.any((record) => record.id == id),
      HistoryTab.handshake => state.handshakes.any((record) => record.id == id),
    };
    if (!exists) _clearDetail(state);
  }

  void _clampPage(HistoryUiState state) {
    final last = _lastPage(state);
    if (state.page < 0) state.page = 0;
    if (state.page > last) state.page = last;
  }

  int _total(HistoryUiState state) {
    return state.tab == HistoryTab.nmap
        ? state.scans.length
        : state.handshakes.length;
  }

  int _lastPage(HistoryUiState state) {
    final total = _total(state);
    return total == 0 ? 0 : (total - 1) ~/ _pageSize;
  }

  List<T> _pageSlice<T>(List<T> records, int page) {
    final start = page * _pageSize;
    if (start >= records.length) return <T>[];
    final end = start + _pageSize;
    return records.sublist(start, end < records.length ? end : records.length);
  }

  HistoryTab? _tabByName(String value) {
    for (final tab in HistoryTab.values) {
      if (tab.name == value) return tab;
    }
    return null;
  }

  HistoryTab? _tabByNode(String? node) {
    return switch (node) {
      'history.tab.nmap' => HistoryTab.nmap,
      'history.tab.handshake' => HistoryTab.handshake,
      _ => null,
    };
  }
}

/// Result of loading one feed while keeping the other one available.
typedef _HistoryLoad<T> = ({List<T>? records, String? error});

String _nmapOutcomeLabel(NmapScanOutcome outcome) => switch (outcome) {
  NmapScanOutcome.completed => 'Completado',
  NmapScanOutcome.failed => 'Falló',
  NmapScanOutcome.cancelled => 'Cancelado',
  NmapScanOutcome.timedOut => 'Sin actividad',
};

String _hostStatusLabel(NmapHostStatus status) => switch (status) {
  NmapHostStatus.up => 'activo',
  NmapHostStatus.down => 'inactivo',
  NmapHostStatus.unknown => 'desconocido',
};

String _hostLabel(NmapHost host) {
  final parts = <String>[
    if (host.hostnames.isNotEmpty) host.hostnames.first,
    _hostStatusLabel(host.status),
  ];
  return parts.join(' · ');
}

String _shortDate(DateTime value) {
  final local = value.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day/$month $hour:$minute';
}

String _formatDuration(Duration duration) {
  final seconds = duration.inSeconds;
  if (seconds < 60) return '${seconds}s';
  final minutes = seconds ~/ 60;
  final restSeconds = seconds % 60;
  if (minutes < 60) {
    return '${minutes}m ${restSeconds.toString().padLeft(2, '0')}s';
  }
  final hours = minutes ~/ 60;
  final restMinutes = minutes % 60;
  return '${hours}h ${restMinutes.toString().padLeft(2, '0')}m';
}

String _commandText(String command) {
  final normalized = command.trim().replaceAll(RegExp(r'\s+'), ' ');
  return _truncate(normalized, _maxCommandLength);
}

String _truncate(String value, int max) {
  final normalized = value.trim();
  if (normalized.length <= max) return normalized;
  return '${normalized.substring(0, max - 1)}…';
}
