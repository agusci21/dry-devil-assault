import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_sharing_results_store.dart';
import 'package:dry_devil/modules/sharing/domain/sharing_conflict_policy.dart';
import 'package:dry_devil/modules/sharing/entities/cracked_network.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_results/i_sharing_results_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_results/query/sharing_result_queries.dart';

/// `ISharingResultsRepository` sobre [ISharingResultsStore].
///
/// La caja se indexa por `hashKey` y la fusión es un upsert: reimportar el
/// mismo lote nunca duplica documentos. Los contadores y los logs nunca
/// incluyen contraseñas ni `rawHash`.
final class SharingResultsRepository implements ISharingResultsRepository {
  SharingResultsRepository({
    required ISharingResultsStore store,
    SharingConflictPolicy policy = const SharingConflictPolicy(),
    IAppLogger? logger,
  }) : _store = store,
       _policy = policy,
       _logger = logger ?? const NoopAppLogger();

  final ISharingResultsStore _store;
  final SharingConflictPolicy _policy;
  final IAppLogger _logger;

  @override
  Future<Result<MergeResultsSummary>> merge(MergeResultsCommand command) async {
    try {
      final existing = await _readByKey();
      var saved = 0;
      var replaced = 0;
      var conflicts = 0;
      var skipped = 0;
      final pending = <String, CrackedNetwork>{};

      for (final incoming in command.results) {
        if (!_isValid(incoming)) {
          skipped++;
          continue;
        }
        final current = existing[incoming.hashKey];
        final decision = _policy.decide(existing: current, incoming: incoming);
        switch (decision) {
          case SharingConflictDecision.keep:
            skipped++;
          case SharingConflictDecision.replace:
            final merged = _preserveMetadata(incoming, current);
            pending[merged.hashKey] = merged;
            existing[merged.hashKey] = merged;
            if (current == null) {
              saved++;
            } else {
              replaced++;
            }
          case SharingConflictDecision.conflict:
            conflicts++;
        }
      }

      for (final result in pending.values) {
        await _store.write(result.hashKey, result.toMap());
      }

      final summary = MergeResultsSummary(
        saved: saved,
        replaced: replaced,
        conflicts: conflicts,
        skipped: skipped,
      );
      _logger.info(
        'sharing.results_merged',
        'Resultados de intercambio fusionados.',
        data: <String, Object?>{
          'saved': saved,
          'replaced': replaced,
          'conflicts': conflicts,
          'skipped': skipped,
        },
      );
      return Success(summary);
    } catch (error) {
      return _failure(
        'sharing.results_merge_failed',
        CouldNotExecute('sharing_results_merge_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<List<CrackedNetwork>>> findAll(
    FindAllResultsQuery query,
  ) async {
    try {
      final limit = query.limit;
      if (limit != null && limit <= 0) {
        return const Success<List<CrackedNetwork>>(<CrackedNetwork>[]);
      }
      final results = _sorted(await _readByKey());
      final bounded = limit == null ? results : results.take(limit).toList();
      return Success(bounded);
    } catch (error) {
      return _failure(
        'sharing.results_load_failed',
        CouldNotExecute('sharing_results_load_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<List<CrackedNetwork>>> findByHashKeys(
    FindResultsByHashKeysQuery query,
  ) async {
    try {
      final keys = <String>{
        for (final key in query.hashKeys)
          if (key.trim().isNotEmpty) key.trim(),
      };
      if (keys.isEmpty) {
        return const Success<List<CrackedNetwork>>(<CrackedNetwork>[]);
      }
      final all = await _readByKey();
      final results = _sorted(<String, CrackedNetwork>{
        for (final key in keys)
          if (all[key] != null) key: all[key]!,
      });
      return Success(results);
    } catch (error) {
      return _failure(
        'sharing.results_lookup_failed',
        CouldNotExecute('sharing_results_lookup_failed', details: '$error'),
      );
    }
  }

  Future<Map<String, CrackedNetwork>> _readByKey() async {
    final documents = await _store.readAll();
    final results = <String, CrackedNetwork>{};
    var corrupt = 0;
    for (final document in documents) {
      final result = CrackedNetwork.fromMap(document);
      if (result == null || result.hashKey.trim().isEmpty) {
        corrupt++;
        continue;
      }
      results[result.hashKey] = result;
    }
    if (corrupt > 0) {
      _logger.warning(
        'sharing.result_corrupt_ignored',
        'Documentos de resultados corruptos ignorados.',
        data: <String, Object?>{'corrupt': corrupt},
      );
    }
    return results;
  }

  /// Un resultado sin `hashKey` o sin `rawHash` no se puede deduplicar.
  bool _isValid(CrackedNetwork result) {
    return result.hashKey.trim().isNotEmpty && result.rawHash.trim().isNotEmpty;
  }

  /// Al reemplazar, conserva los metadatos de UI que el paquete no transporta.
  CrackedNetwork _preserveMetadata(
    CrackedNetwork incoming,
    CrackedNetwork? existing,
  ) {
    if (existing == null) return incoming;
    final ssid = _firstNonBlank(incoming.ssid, existing.ssid);
    final bssid = _firstNonBlank(incoming.bssid, existing.bssid);
    if (ssid == incoming.ssid && bssid == incoming.bssid) return incoming;
    return CrackedNetwork(
      hashKey: incoming.hashKey,
      rawHash: incoming.rawHash,
      password: incoming.password,
      crackedAt: incoming.crackedAt,
      sourceDeviceId: incoming.sourceDeviceId,
      sourceJobId: incoming.sourceJobId,
      ssid: ssid,
      bssid: bssid,
    );
  }

  String? _firstNonBlank(String? first, String? second) {
    if (first != null && first.trim().isNotEmpty) return first;
    if (second != null && second.trim().isNotEmpty) return second;
    return null;
  }

  List<CrackedNetwork> _sorted(Map<String, CrackedNetwork> results) {
    final list = results.values.toList();
    list.sort((a, b) {
      final byDate = b.crackedAt.compareTo(a.crackedAt);
      return byDate != 0 ? byDate : a.hashKey.compareTo(b.hashKey);
    });
    return list;
  }

  Failure<T> _failure<T>(String event, AppError error) {
    _logger.error(
      event,
      error.message,
      data: <String, Object?>{'code': error.code},
    );
    return Failure<T>(error);
  }
}
