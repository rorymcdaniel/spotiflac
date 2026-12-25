import 'dart:io';
import 'package:flutter/services.dart';
import 'package:mornye/utils/file_access.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/widgets/app_alert_dialog.dart';
import 'package:mornye/services/audio_cd_burner.dart';
import 'package:mornye/services/ffmpeg_desktop.dart';

export 'package:mornye/services/audio_cd_burner.dart'
    show AudioCdBurner, AudioCdTrack;

Future<void> showAudioCdDialog(
  BuildContext context, {
  String? albumName,
  List<AudioCdTrack> tracks = const [],
}) async {
  final checked = await Future.wait(
    tracks.map((track) async {
      final path = track.path;
      if (path != null &&
          !isCueVirtualPath(path) &&
          await FileSystemEntity.isFile(path)) {
        return track;
      }
      return AudioCdTrack(
        track.title,
        null,
        seconds: track.seconds,
        disc: track.disc,
      );
    }),
  );
  if (!context.mounted) return;
  await showAppDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AudioCdDialog(albumName: albumName, tracks: checked),
  );
}

class CreateMixtapeButton extends StatelessWidget {
  const CreateMixtapeButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: () => showAudioCdDialog(context),
    icon: const Icon(Icons.album_outlined),
    tooltip: context.l10n.cdCreateMixtape,
  );
}

class AudioCdDialog extends StatefulWidget {
  const AudioCdDialog({
    super.key,
    this.albumName,
    this.tracks = const [],
    this.burner = const AudioCdBurner(),
  });

  final String? albumName;
  final List<AudioCdTrack> tracks;
  final AudioCdBurner burner;

  @override
  State<AudioCdDialog> createState() => _AudioCdDialogState();
}

class _AudioCdDialogState extends State<AudioCdDialog> {
  late final _tracks = widget.tracks.toList();
  late final _discs = _tracks.map((t) => t.disc).toSet().toList()..sort();
  late int _disc = _discs.firstOrNull ?? 1;
  List<CdRecorder> _recorders = [];
  CdRecorder? _recorder;
  bool _finding = true;
  bool _adding = false;
  bool _done = false;
  String? _progress;
  String? _error;

  bool get _album => widget.albumName != null;
  List<AudioCdTrack> get _program =>
      _album ? _tracks.where((t) => t.disc == _disc).toList() : _tracks;

  @override
  void initState() {
    super.initState();
    _findRecorders();
  }

  Future<void> _findRecorders() async {
    setState(() {
      _finding = true;
      _error = null;
    });
    try {
      final drives = await widget.burner.recorders();
      if (!mounted) return;
      setState(() {
        _recorders = drives;
        _recorder = drives.contains(_recorder) ? _recorder : drives.firstOrNull;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _recorders = [];
          _recorder = null;
          _error = e is CdBurnException ? e.message : context.friendlyError(e);
        });
      }
    } finally {
      if (mounted) setState(() => _finding = false);
    }
  }

  Future<void> _addFiles() async {
    if (_adding) return;
    final l10n = context.l10n;
    setState(() {
      _adding = true;
      _error = null;
    });
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'flac',
          'wav',
          'mp3',
          'm4a',
          'm4b',
          'aac',
          'ogg',
          'opus',
          'aif',
          'aiff',
          'alac',
          'wv',
          'ape',
          'wma',
          'dsf',
          'dff',
        ],
      );
      if (!mounted || picked.isEmpty) return;
      if (_tracks.length + picked.length > AudioCdBurner.maxTracks) {
        setState(() => _error = context.l10n.cdTrackLimit);
        return;
      }
      final additions = <AudioCdTrack>[];
      for (final file in picked) {
        if (!mounted) return;
        final path = file.path;
        if (path == null) {
          throw CdBurnException(l10n.cdLocalFileRequired);
        }
        // Duration is a preview. The decoded length is checked before writing.
        int? seconds;
        try {
          final info = await DesktopFFmpegRunner.shared.probe(path);
          seconds = double.tryParse(info?.getDuration() ?? '')?.round();
        } on FFmpegUnavailableException {
          // The writer only needs ffmpeg. Leave the preview duration unknown.
        }
        additions.add(
          AudioCdTrack(
            p.basenameWithoutExtension(file.name),
            path,
            seconds: seconds,
          ),
        );
      }
      if (mounted) setState(() => _tracks.addAll(additions));
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is CdBurnException
              ? e.message
              : context.friendlyError(e),
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _burn() async {
    final drive = _recorder;
    if (drive == null || _progress != null || _done || AudioCdBurner.burning) {
      return;
    }
    final tracks = _program.toList();
    final l10n = context.l10n;
    setState(() {
      _error = null;
      _progress = l10n.cdPreparing(1, tracks.length);
    });
    var protected = false;
    try {
      if (Platform.isWindows && widget.burner.runtimeType == AudioCdBurner) {
        await const MethodChannel(
          'com.zarz.mornye/window',
        ).invokeMethod<void>('beginCd');
        protected = true;
      }
      await widget.burner.burn(
        tracks,
        drive,
        onPrepare: (i) {
          if (mounted) {
            setState(() => _progress = l10n.cdPreparing(i + 1, tracks.length));
          }
        },
        onWrite: () {
          if (mounted) setState(() => _progress = l10n.cdWriting);
        },
      );
      if (mounted) setState(() => _done = true);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is CdBurnException
              ? e.message
              : context.friendlyError(e),
        );
      }
    } finally {
      if (protected) {
        await const MethodChannel(
          'com.zarz.mornye/window',
        ).invokeMethod<void>('endCd');
      }
      if (mounted) setState(() => _progress = null);
    }
  }

  String _time(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  void _move(int from, int to) {
    setState(() => _tracks.insert(to, _tracks.removeAt(from)));
  }

  Widget _trackRow(AudioCdTrack t, int i, bool locked) {
    final l10n = context.l10n;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Text('${i + 1}'),
      title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: t.path == null ? Text(l10n.cdLocalFileRequired) : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (t.seconds case final seconds? when seconds > 0)
            Text(_time(seconds)),
          if (!_album) ...[
            IconButton(
              tooltip: l10n.queueMoveUp,
              icon: const Icon(Icons.arrow_upward),
              onPressed: locked || i == 0 ? null : () => _move(i, i - 1),
            ),
            IconButton(
              tooltip: l10n.queueMoveDown,
              icon: const Icon(Icons.arrow_downward),
              onPressed: locked || i == _tracks.length - 1
                  ? null
                  : () => _move(i, i + 1),
            ),
            IconButton(
              tooltip: l10n.dialogRemove,
              icon: const Icon(Icons.close),
              onPressed: locked
                  ? null
                  : () => setState(() {
                      _tracks.removeAt(i);
                      _error = null;
                    }),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final tracks = _program;
    final locked = _progress != null || _adding || _done;
    final duration =
        tracks.isNotEmpty && tracks.every((t) => (t.seconds ?? 0) > 0)
        ? _time(tracks.fold(0, (sum, t) => sum + t.seconds!))
        : null;
    final valid =
        tracks.isNotEmpty &&
        tracks.length <= AudioCdBurner.maxTracks &&
        tracks.every((t) => t.path != null);
    return PopScope(
      canPop: _progress == null,
      child: AlertDialog(
        title: Text(_album ? l10n.cdBurnAlbum : l10n.cdCreateMixtape),
        content: SizedBox(
          width: 520,
          height: 400,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_album)
                Text(
                  widget.albumName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              if (_album && _discs.length > 1)
                DropdownButton<int>(
                  value: _disc,
                  items: [
                    for (final disc in _discs)
                      DropdownMenuItem(
                        value: disc,
                        child: Text(l10n.downloadedAlbumDiscHeader(disc)),
                      ),
                  ],
                  onChanged: _progress != null
                      ? null
                      : (disc) => setState(() {
                          _disc = disc!;
                          _done = false;
                          _error = null;
                        }),
                ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [l10n.tracksCount(tracks.length), ?duration].join(' · '),
                    ),
                  ),
                  if (!_album)
                    TextButton.icon(
                      onPressed: locked ? null : _addFiles,
                      icon: const Icon(Icons.add),
                      label: Text(l10n.cdAddFiles),
                    ),
                ],
              ),
              const Divider(height: 1),
              Expanded(
                child: tracks.isEmpty
                    ? Center(child: Text(l10n.cdChooseTracks))
                    : ListView.builder(
                        itemCount: tracks.length,
                        itemBuilder: (_, i) => _trackRow(tracks[i], i, locked),
                      ),
              ),
              const Divider(),
              Row(
                children: [
                  Expanded(
                    child: _recorders.isEmpty
                        ? Text(
                            _finding
                                ? l10n.cdFindingRecorders
                                : l10n.cdNoRecorder,
                          )
                        : DropdownButton<CdRecorder>(
                            isExpanded: true,
                            value: _recorder,
                            items: [
                              for (final drive in _recorders)
                                DropdownMenuItem(
                                  value: drive,
                                  child: Text(drive.label),
                                ),
                            ],
                            onChanged: locked || _finding
                                ? null
                                : (drive) => setState(() => _recorder = drive),
                          ),
                  ),
                  IconButton(
                    tooltip: l10n.desktopMenuRefresh,
                    icon: const Icon(Icons.refresh),
                    onPressed: locked || _finding ? null : _findRecorders,
                  ),
                ],
              ),
              if (_progress != null || _adding) const LinearProgressIndicator(),
              if (_error != null || tracks.length > AudioCdBurner.maxTracks)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 72),
                  child: SingleChildScrollView(
                    child: Text(
                      _error ?? l10n.cdTrackLimit,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                )
              else
                Text(
                  _progress ?? (_done ? l10n.cdComplete : l10n.cdInsertBlank),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _progress == null ? () => Navigator.pop(context) : null,
            child: Text(_done ? l10n.dialogDone : l10n.dialogCancel),
          ),
          if (!_done)
            FilledButton(
              onPressed: valid && !locked && !_finding && _recorder != null
                  ? _burn
                  : null,
              child: Text(l10n.cdBurn),
            ),
        ],
      ),
    );
  }
}
