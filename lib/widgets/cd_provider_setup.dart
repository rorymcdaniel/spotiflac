import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/providers/extension_provider.dart';
import 'package:mornye/providers/local_library_provider.dart';
import 'package:mornye/providers/repo_provider.dart';
import 'package:mornye/providers/settings_provider.dart';
import 'package:mornye/screens/repo_tab.dart';
import 'package:mornye/services/platform_bridge.dart';
import 'package:mornye/utils/desktop_folders.dart';
import 'package:mornye/widgets/app_alert_dialog.dart';

Future<void> showCdProviderSetup(BuildContext context) => showAppDialog<void>(
  context: context,
  builder: (_) => const CdProviderSetup(),
);

class CdProviderSetup extends ConsumerStatefulWidget {
  const CdProviderSetup({super.key});
  @override
  ConsumerState<CdProviderSetup> createState() => _CdProviderSetupState();
}

class _CdProviderSetupState extends ConsumerState<CdProviderSetup> {
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  bool _custom = false;
  bool _localNetwork = false;
  bool _busy = false;
  String? _message;
  String? _downloads;
  String? _discovery;

  @override
  void dispose() {
    _server.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final strings = context.l10n;
    try {
      await task();
    } on FormatException {
      _message = strings.cdUnverified;
    } catch (_) {
      _message = strings.cdRetry;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recommend() async {
    final strings = context.l10n;
    final ok = await ref
        .read(repoProvider.notifier)
        .installCdProvider('spotify-web');
    if (!ok) {
      _discovery = strings.cdConflict;
      return;
    }
    if (!mounted) return;
    setState(() => _discovery = strings.cdInstalled);
    // These are independent probes. A working search says nothing about Home.
    const albumId = '1weenld61qoidwYuZ1GESA';
    final album = PlatformBridge.getProviderMetadata(
      'spotify-web',
      'album',
      albumId,
    );
    final results = await Future.wait([
      _probe(
        () async => (await PlatformBridge.customSearchWithExtension(
          'spotify-web',
          'Kind of Blue',
          options: {'limit': 3},
        )).isNotEmpty,
      ),
      _probe(
        () async =>
            (await PlatformBridge.getExtensionHomeFeed(
              'spotify-web',
            ))?.isNotEmpty ==
            true,
      ),
      _probe(
        () async => ((await album)['track_list'] as List?)?.isNotEmpty == true,
      ),
      _probe(() async {
        final info = (await album)['album_info'] as Map?;
        return (info?['cover_url'] as String?)?.startsWith('https://') == true;
      }),
      _probe(() async {
        final link = await PlatformBridge.handleURLWithExtension(
          'https://open.spotify.com/album/$albumId',
        );
        return link?['extension_id'] == 'spotify-web' &&
            link?['type'] == 'album';
      }),
    ]);
    final labels = [
      strings.cdSearch,
      strings.navHome,
      strings.trackMetadata,
      strings.cdArtwork,
      strings.aboutLinks,
    ];
    _discovery = [
      for (final (i, ready) in results.indexed)
        '${labels[i]} · ${ready ? strings.cdReady : strings.cdUnavailable}',
    ].join('\n');
  }

  Future<bool> _probe(Future<bool> Function() call) async {
    try {
      return await call().timeout(const Duration(seconds: 18));
    } catch (_) {
      return false;
    }
  }

  Future<void> _connect() async {
    final strings = context.l10n;
    final server = Uri.tryParse(_server.text.trim());
    if (server == null ||
        server.scheme != 'https' ||
        server.host.isEmpty ||
        server.userInfo.isNotEmpty ||
        server.hasQuery ||
        server.hasFragment ||
        _user.text.trim().isEmpty ||
        _password.text.isEmpty) {
      _downloads = strings.cdNeedServer;
      return;
    }
    final ext = ref.read(extensionProvider.notifier);
    final settings = ref.read(settingsProvider.notifier);
    final before = ref.read(settingsProvider);
    final repo = ref.read(repoProvider.notifier);
    final credentials = {
      'server_url': server.toString(),
      'username': _user.text.trim(),
      'password': _password.text,
      'api_key': '',
    };
    _password.clear();
    final installed = ref
        .read(extensionProvider)
        .extensions
        .any((e) => e.id == 'jellyfin');
    if (!await repo.installCdProvider('jellyfin')) {
      _downloads = strings.cdConflict;
      return;
    }
    if (!mounted) {
      if (!installed) await ext.removeExtension('jellyfin');
      return;
    }
    final previous = await PlatformBridge.getExtensionSettings('jellyfin');
    if (_localNetwork) {
      settings.setAllowLocalNetwork(true);
      await PlatformBridge.setAllowPrivateNetwork(true);
    }
    final connected = await _probe(() async {
      if (!await ext.setExtensionSettings('jellyfin', credentials)) {
        return false;
      }
      return (await PlatformBridge.invokeExtensionAction(
            'jellyfin',
            'testConnection',
          ))['success'] ==
          true;
    });
    if (!connected) {
      if (_localNetwork && !before.allowLocalNetwork) {
        settings.setAllowLocalNetwork(false);
      }
      if (installed) {
        await ext.setExtensionSettings('jellyfin', previous);
      } else {
        await ext.removeExtension('jellyfin');
      }
      _downloads = strings.cdSignInFailed;
      return;
    }
    if (!mounted) return;
    final current = ref.read(settingsProvider);
    if (current.defaultService.isEmpty ||
        current.defaultService == 'jellyfin') {
      settings.setDefaultService('jellyfin');
      if (!installed || before.defaultService.isEmpty) {
        settings.setAudioQuality('ORIGINAL');
      }
      if (current.downloadFallbackExtensionIds == null) {
        settings.setAutoFallback(false);
        settings.setDownloadFallbackExtensionIds([]);
      }
    }
    _downloads = strings.cdConnected;
  }

  Future<void> _scan() async {
    final title = context.l10n.cdScan;
    final folder = await pickDesktopDirectoryPath(
      dialogTitle: title,
      initialDirectory: await resolveDesktopMusicDirectory(),
    );
    if (!mounted || folder == null) return;
    final library = ref.read(localLibraryProvider.notifier);
    final source = await library.addSource(path: folder, displayName: folder);
    if (!mounted) return;
    ref.read(settingsProvider.notifier).setLocalLibraryEnabled(true);
    await library.startSourceScan(source.id);
    _message = folder;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final installed = ref.watch(extensionProvider).extensions;
    final spotify = installed.where((e) => e.id == 'spotify-web').firstOrNull;
    final downloads = ref.watch(settingsProvider).defaultService;
    final usable = installed.any(
      (e) => e.id == downloads && e.enabled && e.hasDownloadProvider,
    );
    return AlertDialog(
      title: Text(l.cdSetup),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.cdDisclosure),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : () => _run(_recommend),
                child: Text(spotify == null ? l.cdRecommend : l.cdRepair),
              ),
              if (_busy) const LinearProgressIndicator(),
              const SizedBox(height: 12),
              Text(
                _discovery ??
                    (spotify == null
                        ? l.cdNoSearch
                        : spotify.enabled
                        ? l.cdInstalled
                        : l.cdConflict),
              ),
              Text(l.cdLocalReady),
              Text(
                _downloads ??
                    (!usable ? l.cdNoDownloads : '${l.cdSource} · $downloads'),
              ),
              if (_message != null)
                Text(
                  _message!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const Divider(),
              OutlinedButton.icon(
                icon: const Icon(Icons.folder_open),
                onPressed: _busy ? null : () => _run(_scan),
                label: Text(l.cdScan),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() => _custom = !_custom),
                child: Text(l.cdCustomize),
              ),
              if (_custom) ...[
                Text(l.cdServerDisclosure),
                TextField(
                  controller: _server,
                  decoration: InputDecoration(labelText: l.cdServer),
                ),
                TextField(
                  controller: _user,
                  decoration: InputDecoration(labelText: l.cdUser),
                ),
                TextField(
                  controller: _password,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: l.cdPassword),
                ),
                CheckboxListTile(
                  value: _localNetwork,
                  title: Text(l.cdLan),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _localNetwork = v ?? false),
                ),
                FilledButton(
                  onPressed: _busy ? null : () => _run(_connect),
                  child: Text(l.cdConnect),
                ),
                if (_downloads != null) Text(_downloads!),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const RepoTab(),
                          ),
                        ),
                  child: Text(l.cdOther),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            spotify == null && downloads.isEmpty ? l.cdLocal : l.dialogDone,
          ),
        ),
      ],
    );
  }
}
