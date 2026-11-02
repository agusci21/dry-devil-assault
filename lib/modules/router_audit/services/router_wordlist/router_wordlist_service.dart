import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_resources.dart';
import 'package:dry_devil/integrations/router_admin/i_router_wordlist_downloader.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/router_audit/entities/router_wordlist_preset.dart';

/// Lista, descarga y lee diccionarios del mismo catálogo que hashcat.
final class RouterWordlistService {
  RouterWordlistService({
    required IHashcatResources resources,
    required IRouterWordlistDownloader downloader,
    required IHashcatFiles files,
  }) : _resources = resources,
       _downloader = downloader,
       _files = files;

  final IHashcatResources _resources;
  final IRouterWordlistDownloader _downloader;
  final IHashcatFiles _files;

  static const int maxReadBytes = 2 * 1024 * 1024;
  static const int maxCandidates = 400;

  Future<Result<List<HashcatWordlist>>> list() async {
    try {
      return Success(await _resources.listWordlists());
    } catch (error) {
      return Failure(
        CouldNotExecute('wordlist_list_failed', details: '$error'),
      );
    }
  }

  Future<Result<HashcatWordlist>> download(RouterWordlistPreset preset) async {
    try {
      final path = await _downloader.download(id: preset.id, url: preset.url);
      final listed = await _resources.listWordlists();
      for (final wordlist in listed) {
        if (wordlist.path == path) return Success(wordlist);
      }
      return const Failure(NotFound('wordlist_download_missing'));
    } catch (error) {
      return Failure(
        CouldNotExecute('wordlist_download_failed', details: '$error'),
      );
    }
  }

  Future<Result<List<String>>> read(HashcatWordlist wordlist) async {
    final size = wordlist.sizeBytes;
    if (size != null && size > maxReadBytes) {
      return const Failure(InvalidOperation('wordlist_too_large'));
    }
    try {
      final text = await _files.readText(wordlist.path);
      if (text.length > maxReadBytes) {
        return const Failure(InvalidOperation('wordlist_too_large'));
      }
      final lines = <String>[];
      final seen = <String>{};
      for (final raw in text.split('\n')) {
        final value = raw.trim();
        if (value.isEmpty || value.startsWith('#')) continue;
        if (!seen.add(value)) continue;
        lines.add(value);
        if (lines.length >= maxCandidates) break;
      }
      if (lines.isEmpty) return const Failure(NotFound('wordlist_empty'));
      return Success(List<String>.unmodifiable(lines));
    } catch (error) {
      return Failure(
        CouldNotExecute('wordlist_read_failed', details: '$error'),
      );
    }
  }
}
