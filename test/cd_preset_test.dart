import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mornye/services/cd_preset.dart';

void main() {
  test(
    'reviewed downloads resolve registry filenames at an immutable revision',
    () {
      final entry = {
        'id': 'spotify-web',
        'version': '1.10.9',
        'sha256': CdPreset.packages['spotify-web']!.hash,
        'download_url':
            'https://raw.githubusercontent.com/mornyeapp/Mornye-Extension/main/extensions/package.sflx',
      };
      expect(
        CdPreset.packageUri('spotify-web', entry).path,
        endsWith('/${CdPreset.revision}/extensions/package.sflx'),
      );
      for (final change in [
        {'id': 'jellyfin'},
        {'version': '999'},
        {'sha256': ''},
        {'download_url': 'http://example.org/spotify-web.sflx'},
        {'download_url': 'https://example.org/spotify-web.sflx'},
      ]) {
        expect(
          () => CdPreset.packageUri('spotify-web', {...entry, ...change}),
          throwsFormatException,
        );
      }
      expect(
        () => CdPreset.packageUri('spotify-web', {...entry}..remove('sha256')),
        throwsFormatException,
      );
      expect(
        () => CdPreset.verify('spotify-web', [0, 1, 2]),
        throwsFormatException,
      );
    },
  );
  test('a failed fetch or changed catalog cannot reach the loader', () async {
    for (final failure in [
      const SocketException('DNS'),
      const HandshakeException('certificate'),
      const HttpException('status'),
      TimeoutException('interrupted'),
      null,
    ]) {
      await expectLater(
        CdPreset.install(
          'spotify-web',
          (_) async => fail('unexpected load'),
          fetch: (_) async {
            if (failure != null) throw failure;
            return [0];
          },
        ),
        throwsA(isA<Exception>()),
      );
    }
  });
}
