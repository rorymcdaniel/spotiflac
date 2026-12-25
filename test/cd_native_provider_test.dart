import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mornye/models/settings.dart';
import 'package:mornye/models/track.dart';
import 'package:mornye/providers/extension_provider.dart';
import 'package:mornye/providers/repo_provider.dart';
import 'package:mornye/providers/settings_provider.dart';
import 'package:mornye/services/audio_cd_burner.dart';
import 'package:mornye/services/backend/ffi_backend_transport.dart';
import 'package:mornye/services/backend/rust_ffi_backend.dart';
import 'package:mornye/services/cd_preset.dart';
import 'package:mornye/services/download_request_payload.dart';
import 'package:mornye/services/ffmpeg_desktop.dart';
import 'package:mornye/services/history_database.dart';
import 'package:mornye/services/library_database.dart';
import 'package:mornye/services/platform_bridge.dart';
import 'package:mornye/services/track_file_resolver.dart';
import 'package:mornye/utils/desktop_platform.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Settings extends SettingsNotifier {
  _Settings(this.folder);
  final String folder;
  @override
  AppSettings build() => AppSettings(downloadDirectory: folder);
  @override
  Future<void> ensureLoaded() async {}
}

void main() {
  if (Platform.environment['CD_FIXTURE_SIGNAL'] == null) return;
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Windows sandbox installs verified providers and saves a real Jellyfin original',
    () async {
      final root = await Directory.systemTemp.createTemp('cd-native-');
      final tools = await DesktopFFmpegTools.shared;
      final output = await Directory('${root.path}/saved').create();
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(paths, (_) async => root.path);
      SharedPreferences.setMockInitialValues({});
      debugDesktopPlatformOverride = true;
      HttpOverrides.global = null;
      RustFfiBackend.debugShared = RustFfiBackend(
        openTransport: FfiBackendTransport.open,
        loadConfig: () async => DesktopBackendConfig(
          appSupportDir: root.path,
          documentsDir: root.path,
          tempDir: root.path,
          ffmpegPath: tools.ffmpegPath,
          ffprobePath: tools.ffprobePath,
        ),
      );
      final container = ProviderContainer(
        overrides: [
          settingsProvider.overrideWith(() => _Settings(output.path)),
        ],
      );
      addTearDown(container.dispose);
      final ext = container.read(extensionProvider.notifier);
      final random = Random.secure();
      await ext.initialize(
        (await Directory('${root.path}/extensions').create()).path,
        (await Directory('${root.path}/data').create()).path,
        masterKey: base64Encode(List.generate(32, (_) => random.nextInt(256))),
      );
      expect(container.read(extensionProvider).isInitialized, isTrue);
      final repo = container.read(repoProvider.notifier);
      await repo.initialize(root.path);
      for (final id in CdPreset.packages.keys) {
        expect(await repo.installCdProvider(id), isTrue, reason: id);
        expect(await repo.installCdProvider(id), isTrue);
        expect(
          (await RepoNotifier.savedExtensionSources())[id],
          CdPreset.registry,
        );
      }
      expect(container.read(extensionProvider).extensions, hasLength(2));
      expect(container.read(settingsProvider).searchProvider, 'spotify-web');
      expect(container.read(settingsProvider).homeFeedProvider, 'spotify-web');
      expect(await RepoNotifier.savedRegistryUrls(), [CdPreset.registry]);
      // Live metadata only. Never fetch Spotify audio. Outages are recorded
      // separately from failures of the controlled transfer below.
      Future<void> probe(String name, Future<bool> Function() check) async {
        var ok = false;
        try {
          ok = await check().timeout(const Duration(seconds: 35));
        } catch (_) {}
        debugPrint('LIVE Spotify $name: ${ok ? "passed" : "unavailable"}');
      }

      const albumId = '1weenld61qoidwYuZ1GESA';
      await probe(
        'search',
        () async => (await PlatformBridge.customSearchWithExtension(
          'spotify-web',
          'Kind of Blue',
        )).any((row) => row['name'] != null),
      );
      await probe(
        'URL',
        () async =>
            (await PlatformBridge.handleURLWithExtension(
              'https://open.spotify.com/album/$albumId',
            ))?.isNotEmpty ==
            true,
      );
      await probe('album and order', () async {
        final data = await PlatformBridge.getProviderMetadata(
          'spotify-web',
          'album',
          albumId,
        );
        debugPrint('Album fields: ${data.keys}');
        final tracks = data['track_list'] as List;
        if (tracks.isNotEmpty) {
          debugPrint('Track fields: ${(tracks.first as Map).keys}');
        }
        return tracks.isNotEmpty &&
            (tracks.first as Map)['track_number'] == 1 &&
            (tracks.first as Map)['disc_number'] == 1;
      });
      await probe(
        'Home',
        () async =>
            (await PlatformBridge.getExtensionHomeFeed(
              'spotify-web',
            ))?.isNotEmpty ==
            true,
      );
      await probe('artist', () async {
        final artist = await PlatformBridge.getProviderMetadata(
          'spotify-web',
          'artist',
          '0kbYTNQb4Pb1rPbbaF0pT4',
        );
        return (artist['artist_info'] as Map?)?['name'] != null;
      });
      await probe('playlist', () async {
        final playlist = await PlatformBridge.getProviderMetadata(
          'spotify-web',
          'playlist',
          '37i9dQZF1DXbITWG1ZJKYt',
        );
        return (playlist['track_list'] as List?)?.isNotEmpty == true;
      });
      await probe('cover URL', () async {
        final album = await PlatformBridge.getProviderMetadata(
          'spotify-web',
          'album',
          albumId,
        );
        return jsonEncode(album).contains('https://i.scdn.co/image/');
      });
      await probe(
        'related tracks',
        () async =>
            (await PlatformBridge.getExtensionRelatedTracks('spotify-web', [
              {
                'name': 'So What',
                'artists': 'Miles Davis',
                'album_name': 'Kind of Blue',
              },
            ], limit: 3)).isNotEmpty,
      );
      await PlatformBridge.setAllowPrivateNetwork(true);
      final login = {
        'server_url': 'http://127.0.0.1:8096',
        'username': 'fixture',
        'password': 'invalid',
        'api_key': '',
      };
      Future<bool> connect() async {
        await PlatformBridge.setExtensionSettings('jellyfin', login);
        final result = await PlatformBridge.invokeExtensionAction(
          'jellyfin',
          'testConnection',
        );
        if (result['success'] != true) {
          final message = '${result['error']}';
          final cause = RegExp(
            r'HTTP [0-9]{3}|private/local network|domain|not allowed|missing|invalid URL|server URL|HTTPS|scheme|required|unreachable|no response|no HTTP status|rejected|timeout|failed to connect|disabled|refused|forbidden|unauthorized',
            caseSensitive: false,
          );
          debugPrint(
            'Fixture response keys ${result.keys} categories ${cause.allMatches(message).map((m) => m[0]).join(', ')}',
          );
        }
        return result['success'] == true;
      }

      expect(await connect(), isFalse);
      login['password'] = Platform.environment['CD_FIXTURE_PASSWORD']!;
      expect(await connect(), isTrue);
      final hits = await PlatformBridge.customSearchWithExtension(
        'jellyfin',
        'Pulse',
      );
      final hit = hits.firstWhere((row) => row['name'] == 'Pulse');
      expect(hit['album_name'], 'Fixture');
      final id = hit['id'] as String;
      final backup = await ext.exportBackup(includeSecrets: true);
      expect(jsonEncode(backup).contains(login['password']!), isFalse);
      Future<Map<String, dynamic>> transfer(String nativeId, String quality) =>
          PlatformBridge.downloadByStrategy(
            payload: DownloadRequestPayload(
              trackName: 'Pulse',
              artistName: 'Lab',
              albumName: 'Fixture',
              outputDir: output.path,
              filenameFormat: '{track}',
              quality: quality,
              service: 'jellyfin',
              downloadProvider: 'jellyfin',
              source: 'jellyfin',
              providerTrackId: nativeId,
              spotifyId: 'jellyfin:$nativeId',
              itemId: 'fixture-$nativeId-$quality',
              embedLyrics: false,
              embedMetadata: false,
              trackNumber: 1,
              discNumber: 1,
              durationMs: 5000,
            ),
            useExtensions: true,
            useFallback: false,
          );
      final native = id.split(':').last;
      final refused = await transfer(native, 'LOSSLESS');
      expect(refused['success'], isFalse);
      expect(refused['error_type'], 'quality_unavailable');
      final absent = await transfer(
        '00000000000000000000000000000000',
        'ORIGINAL',
      );
      expect(absent['success'], isFalse);
      expect(
        await output.list(recursive: true).where((f) => f is File).isEmpty,
        isTrue,
      );
      debugPrint(
        'Missing item and incompatible lossless request left no output. Backup omitted password.',
      );
      final result = await transfer(native, 'ORIGINAL');
      expect(
        result['success'],
        isTrue,
        reason: result['error_type']?.toString(),
      );
      final saved = result['file_path'] as String;
      expect(saved.toLowerCase(), endsWith('.flac'));
      expect(File(saved).parent.absolute.path, output.absolute.path);
      final info = await DesktopFFmpegRunner.shared.probe(saved);
      expect(
        info!.getStreams().first.getAllProperties()!['codec_name'],
        'flac',
      );
      final original = Platform.environment['CD_FIXTURE_SIGNAL']!;
      Future<Digest> pcm(String path) async {
        final decoded = await Process.run(tools.ffmpegPath!, [
          '-v',
          'error',
          '-i',
          path,
          '-f',
          's16le',
          '-',
        ], stdoutEncoding: null);
        expect(decoded.exitCode, 0);
        return sha256.convert(decoded.stdout as List<int>);
      }

      final expected = await pcm(original);
      expect(await pcm(saved), expected);
      final db = HistoryDatabase.instance;
      await db.upsert({
        'id': id,
        'spotifyId': id,
        'trackName': 'Pulse',
        'albumName': 'Fixture',
        'artistName': 'Lab',
        'albumArtist': 'Lab',
        'service': 'jellyfin',
        'downloadedAt': DateTime.now().toIso8601String(),
        'filePath': saved,
        'trackNumber': 1,
        'discNumber': 1,
        'format': 'flac',
      });
      await db.close();
      await ext.setExtensionEnabled('spotify-web', false);
      expect(await repo.installCdProvider('spotify-web'), isFalse);
      expect(
        container
            .read(extensionProvider)
            .extensions
            .firstWhere((e) => e.id == 'spotify-web')
            .enabled,
        isFalse,
      );
      debugPrint('Repair respected an intentional disable.');
      await PlatformBridge.setAllowPrivateNetwork(false);
      final album = await db.getAlbumTracks('Fixture', 'Lab');
      expect(album.single['filePath'], saved);
      final pathsFound = await resolveTrackFiles(
        [
          Track(
            id: id,
            name: 'Pulse',
            artistName: 'Lab',
            albumName: 'Fixture',
            duration: 5,
          ),
        ],
        library: LibraryDatabase.instance,
        history: db,
        includeLocal: false,
      );
      expect(pathsFound.paths.single, saved);
      for (final path in [
        album.single['filePath'] as String,
        pathsFound.paths.single!,
      ]) {
        final stage = await root.createTemp('prepare-');
        final names = await const AudioCdBurner().prepare(
          [AudioCdTrack('Pulse', path)],
          stage,
          raw: true,
          onPrepare: (_) {},
        );
        final bytes = await File('${stage.path}/${names.single}').readAsBytes();
        expect(bytes.length, 375 * 2352);
        expect(sha256.convert(bytes), expected);
      }
      await db.close();
      await PlatformBridge.setAllowPrivateNetwork(true);
      final revoke = await Process.run('pwsh', [
        '-NoProfile',
        '-File',
        'scripts/revoke_fixture_session.ps1',
      ]);
      expect(revoke.exitCode, 0);
      final renewed = await PlatformBridge.customSearchWithExtension(
        'jellyfin',
        'Puls',
      );
      expect(renewed.any((e) => e['name'] == 'Pulse'), isTrue);
      debugPrint(
        'Recovered after the server revoked the synthetic client session.',
      );
      debugPrint(
        'Verified authorized original, metadata, library reopen, album and mixtape PCM',
      );
    },
    timeout: const Timeout(Duration(minutes: 9)),
  );
}
