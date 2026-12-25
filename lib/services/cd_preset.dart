import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:mornye/constants/app_info.dart';

/// Preset 1. A repository pin alone cannot authenticate a moving download URL.
/// Manifest digests cover the complete permissions, entry point, runtime
/// requirements and settings schema, including fields unknown to this host.
class CdPreset {
  static const revision = '8070d641823881d863079b107b4b21914ec2c723';
  static const _origin =
      'https://raw.githubusercontent.com/mornyeapp/Mornye-Extension';
  static const registry = '$_origin/$revision/registry.json';
  static const _catalogHash =
      'dc5b96f8fe7b5f9d2653f2a117892d8bf7b7a2bc1bb11f731fe59c458a183da6';
  static const packages = {
    'spotify-web': (
      version: '1.10.9',
      hash: 'ba3ee09a3cb8cf5093c25195d4dc87f08f3f532fc8e9ea64aa5fa2e8ea51b1cb',
      manifest:
          '2370cb9456b400f7b388fad737fa4673f293c4e3311451da43630d8c315a50d0',
    ),
    'jellyfin': (
      version: '1.1.1',
      hash: '9e039387b730a6a613753525bf025dd824713a04d08a48ea35b7fbc6438927b6',
      manifest:
          '762e2f4c5a9a24d87c94319b314aee90265e1136fab53948e8eebe44db988dbe',
    ),
  };

  static Uri packageUri(String id, Map<String, dynamic> entry) {
    final spec = packages[id];
    final url = entry['download_url'];
    if (spec == null ||
        entry['id'] != id ||
        entry['version'] != spec.version ||
        entry['sha256'] != spec.hash ||
        url is! String ||
        !url.startsWith('$_origin/main/extensions/') ||
        !RegExp(r'^[a-zA-Z0-9_-]+\.sflx$').hasMatch(url.split('/').last)) {
      throw const FormatException('Unreviewed registry entry');
    }
    return Uri.parse(url.replaceFirst('/main/', '/$revision/'));
  }

  static void verify(String id, List<int> bytes) {
    final spec = packages[id];
    if (spec == null || sha256.convert(bytes).toString() != spec.hash) {
      throw const FormatException('Unreviewed package');
    }
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    final raw = archive.findFile('manifest.json')!.content;
    final manifest = jsonDecode(utf8.decode(raw)) as Map;
    if (sha256.convert(raw).toString() != spec.manifest ||
        manifest['name'] != id ||
        manifest['version'] != spec.version ||
        (manifest['searchBehavior'] as Map)['enabled'] != true ||
        (manifest['urlHandler'] as Map)['enabled'] != true ||
        (manifest['capabilities'] as Map)['homeFeed'] != true ||
        (manifest['type'] as List).contains('download_provider') !=
            (id == 'jellyfin') ||
        AppInfo.version != '5.6.0') {
      throw const FormatException('Incompatible manifest');
    }
    // The normal host still enforces its version and runtime feature checks.
  }

  static Future<List<int>> _get(Uri uri) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      late HttpClientResponse response;
      for (var attempt = 0; ; attempt++) {
        final request = await client.getUrl(uri);
        request.followRedirects = false;
        response = await request.close();
        final code = response.statusCode;
        if (code == 200) break;
        if (attempt == 2 ||
            !const {408, 429, 500, 502, 503, 504}.contains(code)) {
          throw HttpException(
            'HTTP $code for reviewed ${uri.pathSegments.last}',
          );
        }
        await response.drain<void>();
        await Future<void>.delayed(Duration(seconds: 1 << attempt));
      }
      final bytes = <int>[];
      await for (final chunk in response) {
        if (bytes.length + chunk.length > 1024 * 1024) {
          throw const FormatException('Unexpected package size');
        }
        bytes.addAll(chunk);
      }
      return bytes;
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> install(
    String id,
    Future<bool> Function(String) load, {
    Future<List<int>> Function(Uri) fetch = _get,
  }) async {
    const timeout = Duration(seconds: 25);
    final catalog = await fetch(Uri.parse(registry)).timeout(timeout);
    if (sha256.convert(catalog).toString() != _catalogHash) {
      throw const FormatException('Changed registry');
    }
    final entries =
        (jsonDecode(utf8.decode(catalog)) as Map)['extensions'] as List;
    final entry = entries.whereType<Map<String, dynamic>>().singleWhere(
      (e) => e['id'] == id,
    );
    final url = packageUri(id, entry);
    final bytes = await fetch(url).timeout(timeout);
    verify(id, bytes);
    final dir = await Directory.systemTemp.createTemp('cd-preset-');
    try {
      final file = await File(
        '${dir.path}/${url.pathSegments.last}',
      ).writeAsBytes(bytes, flush: true);
      if (!await load(file.path)) throw StateError('Installation failed');
    } finally {
      await dir.delete(recursive: true);
    }
  }
}
