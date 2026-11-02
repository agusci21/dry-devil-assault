import 'dart:async';
import 'dart:io';

import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';
import 'package:dry_devil/integrations/router_admin/i_router_wordlist_downloader.dart';

/// Descarga diccionarios de SecLists al directorio de wordlists de hashcat.
final class RouterWordlistDownloader implements IRouterWordlistDownloader {
  RouterWordlistDownloader({
    required IHashcatFiles files,
    this.timeout = const Duration(seconds: 20),
    this.maxBytes = 5 * 1024 * 1024,
  }) : _files = files;

  final IHashcatFiles _files;
  final Duration timeout;
  final int maxBytes;

  static const Set<String> _allowedHosts = {'raw.githubusercontent.com'};

  @override
  Future<String> download({required String id, required String url}) async {
    final uri = Uri.parse(url);
    if (uri.scheme != 'https' || !_allowedHosts.contains(uri.host)) {
      throw const FormatException('wordlist_url_not_allowed');
    }
    final safeId = id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final resources = await _files.resourcesRoot();
    final directory = Directory('${resources.path}/wordlists');
    await directory.create(recursive: true);
    final target = File('${directory.path}/router_$safeId.txt');

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.userAgentHeader, 'DryDevil/1.0');
      final response = await request.close().timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('wordlist_http_${response.statusCode}');
      }
      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
        if (bytes.length > maxBytes) {
          throw const FormatException('wordlist_too_large');
        }
      }
      if (bytes.isEmpty) throw const FormatException('wordlist_empty');
      final decoded = String.fromCharCodes(bytes);
      if (!decoded.contains('\n')) {
        throw const FormatException('wordlist_invalid');
      }
      await target.writeAsBytes(bytes, flush: true);
      return target.path;
    } finally {
      client.close(force: true);
    }
  }
}
