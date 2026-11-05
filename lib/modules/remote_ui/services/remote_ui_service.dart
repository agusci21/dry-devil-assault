// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_navigation.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_patch.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/i_remote_ui_service.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_registry.dart';

/// Owner of the authoritative server-driven UI state.
///
/// A single client owns the UI at a time. State survives `close` for five
/// minutes so a reconnecting client can resume; running work (an Nmap scan) is
/// never cancelled by a disconnect.
final class RemoteUiService implements IRemoteUiService {
  RemoteUiService({
    required UiScreenRegistry registry,
    List<UiModule> modules = remoteUiModules,
  }) : _registry = registry,
       _modules = modules;

  static const Duration _stateLease = Duration(minutes: 5);

  final UiScreenRegistry _registry;
  final List<UiModule> _modules;
  final StreamController<UiOutbound> _events =
      StreamController<UiOutbound>.broadcast();
  final Map<String, Object> _states = {};

  Future<void> _queue = Future<void>.value();
  String? _owner;
  String? _activeScreenId;
  int _revision = 0;
  Timer? _leaseTimer;

  @override
  Stream<UiOutbound> get events => _events.stream;

  @override
  List<Map<String, Object?>> get screenCatalog => [
    for (final module in _modules) {'id': module.id, 'title': module.label},
  ];

  @override
  Future<UiOutcome> open({required String sessionId, required String screen}) {
    return _serialize(() async {
      if (_owner != null && _owner != sessionId) {
        return const UiOutcome(error: CouldNotExecute('busy'));
      }
      final definition = _registry.find(screen);
      if (definition == null) {
        return const UiOutcome(error: InvalidOperation('unknown_screen'));
      }

      final state = _states.putIfAbsent(definition.id, definition.createState);
      await definition.initialize(state);
      _owner = sessionId;
      _activeScreenId = definition.id;
      _leaseTimer?.cancel();
      _leaseTimer = null;

      _revision++;
      final built = _decorate(definition.build(state)).withRevision(_revision);
      return UiOutcome(
        replies: [
          UiReply(type: 'ui.screen', payload: {'screen': built.toJson()}),
        ],
      );
    });
  }

  @override
  Future<UiOutcome> event({
    required String sessionId,
    required String screen,
    required UiEvent event,
    required int? revision,
    required String requestId,
  }) {
    return _serialize(() async {
      if (_owner != null && _owner != sessionId) {
        return const UiOutcome(error: CouldNotExecute('busy'));
      }
      if (_owner != sessionId) {
        return const UiOutcome(error: InvalidOperation('invalid_event'));
      }
      final screenId = _activeScreenId;
      if (screenId != screen) {
        return const UiOutcome(error: InvalidOperation('invalid_event'));
      }
      final definition = screenId == null ? null : _registry.find(screenId);
      final state = screenId == null ? null : _states[screenId];
      if (definition == null || state == null) {
        return const UiOutcome(error: InvalidOperation('invalid_event'));
      }

      if (revision != null && revision < _revision) {
        _revision++;
        return UiOutcome(
          replies: [
            UiReply(
              type: 'ui.screen',
              payload: {
                'screen': _decorate(definition.build(state))
                    .withRevision(_revision)
                    .toJson(),
              },
            ),
          ],
        );
      }
      if (revision != null && revision > _revision) {
        return const UiOutcome(error: InvalidOperation('invalid_event'));
      }

      final context = UiScreenContext(
        emitPatches: (patches) =>
            _emitPatches(definition.id, requestId, patches),
        emitScreen: (screen) => _emitScreen(definition.id, requestId, screen),
      );
      final result = await definition.reduce(state, event, context);
      final replies = <UiReply>[];

      final resultScreen = result.screen;
      if (resultScreen != null) {
        _revision++;
        replies.add(
          UiReply(
            type: 'ui.screen',
            payload: {
              'screen': _decorate(resultScreen)
                  .withRevision(_revision)
                  .toJson(),
            },
          ),
        );
      }
      if (result.patches.isNotEmpty) {
        _revision++;
        replies.add(
          UiReply(
            type: 'ui.patch',
            payload: {
              'screen': screenId,
              'revision': _revision,
              'ops': [for (final patch in result.patches) patch.toJson()],
            },
          ),
        );
      }

      return UiOutcome(replies: replies, error: result.error);
    });
  }

  @override
  void close(String sessionId) {
    if (_owner != sessionId) return;
    _owner = null;
    _activeScreenId = null;
    _leaseTimer?.cancel();
    _leaseTimer = Timer(_stateLease, _expireLease);
  }

  void _expireLease() {
    _leaseTimer = null;
    if (_owner != null) return;
    final busy = _states.entries.any(
      (entry) => _registry.find(entry.key)?.isBusy(entry.value) ?? false,
    );
    if (busy) {
      // A scan keeps running headless: keep the state until it finishes so a
      // reconnecting client can see the result instead of a blank wizard.
      _leaseTimer = Timer(_stateLease, _expireLease);
      return;
    }
    _states.clear();
    _activeScreenId = null;
    _revision = 0;
  }

  Future<UiOutcome> _serialize(FutureOr<UiOutcome> Function() task) {
    final completer = Completer<UiOutcome>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await task());
      } catch (error) {
        completer.complete(UiOutcome(error: UnexpectedError('$error')));
      }
    });
    return completer.future;
  }

  void _emitPatches(String screenId, String id, List<UiPatch> patches) {
    // The running work belongs to the screen state, not to the connection that
    // started it: after a reconnect the new owner must keep receiving the
    // console/progress patches.
    final owner = _owner;
    if (patches.isEmpty || owner == null || _activeScreenId != screenId) {
      return;
    }
    _revision++;
    _events.add(
      UiOutbound(
        sessionId: owner,
        id: id,
        type: 'ui.patch',
        payload: {
          'screen': screenId,
          'revision': _revision,
          'ops': [for (final patch in patches) patch.toJson()],
        },
      ),
    );
  }

  void _emitScreen(String screenId, String id, UiScreen screen) {
    final owner = _owner;
    if (owner == null || _activeScreenId != screenId) return;
    _revision++;
    final decorated = _decorate(screen).withRevision(_revision);
    _events.add(
      UiOutbound(
        sessionId: owner,
        id: id,
        type: 'ui.screen',
        payload: {'screen': decorated.toJson()},
      ),
    );
  }

  /// Attaches the server-driven lateral menu to a screen produced by a
  /// definition. Definitions never build `nav` themselves.
  UiScreen _decorate(UiScreen screen) {
    return screen.copyWith(
      nav: [
        for (final module in _modules)
          UiNavItem(
            id: module.id,
            label: module.label,
            icon: module.icon,
            selected: module.id == screen.id,
          ),
      ],
    );
  }
}
