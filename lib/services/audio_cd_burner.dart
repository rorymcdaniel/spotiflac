import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:mornye/services/ffmpeg_desktop.dart';
import 'package:mornye/utils/desktop_platform.dart';
import 'package:mornye/utils/file_access.dart';
import 'package:mornye/utils/logger.dart';
import 'package:xml/xml.dart';

final _log = AppLogger('AudioCD');

class AudioCdTrack {
  const AudioCdTrack(this.title, this.path, {this.seconds, int? disc})
    : disc = disc == null || disc < 1 ? 1 : disc;

  final String title;
  final String? path;
  final int? seconds;
  final int disc;
}

typedef CdRecorder = ({String id, String label});

class CdBurnException implements Exception {
  const CdBurnException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AudioCdBurner {
  const AudioCdBurner();

  static bool get supported =>
      isDesktopPlatform && (Platform.isWindows || Platform.isMacOS);

  static const maxTracks = 99;
  static const _sectorBytes = 2352;
  static const _maxSectors = 80 * 60 * 75;
  static const _drutil = '/usr/bin/drutil';
  static const _macAudioLayout = ['-audio', '-pregap', '0'];

  String get _windowsWriter =>
      p.join(p.dirname(Platform.resolvedExecutable), 'spotiflac_cd.exe');

  Future<String> _run(String tool, List<String> arguments) async {
    final result = await Process.run(
      tool,
      arguments,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) {
      final message = [result.stderr, result.stdout].join('\n').trim();
      throw CdBurnException(
        message.isEmpty ? 'Disc recorder error (${result.exitCode}).' : message,
      );
    }
    return (result.stdout as String).trimRight();
  }

  static bool _burning = false;
  static bool get burning => _burning;

  Future<List<CdRecorder>> recorders() async {
    if (Platform.isWindows) {
      if (!await File(_windowsWriter).exists()) {
        throw const CdBurnException(
          'CD writer is missing. Reinstall SpotiFLAC CD.',
        );
      }
      final output = await _run(_windowsWriter, ['list']);
      return [
        for (final line in const LineSplitter().convert(output))
          if (line.split('\t') case [final id, final label])
            (id: id, label: label),
      ];
    }
    if (!Platform.isMacOS) throw UnsupportedError('Audio CD recording');
    return [for (final entry in await _macDevices()) entry.recorder];
  }

  Future<List<({CdRecorder recorder, XmlElement? media})>> _macDevices() async {
    final status = XmlDocument.parse(await _run(_drutil, ['status', '-xml']));
    final devices = <({CdRecorder recorder, XmlElement? media})>[];
    for (final (index, entry)
        in status.findAllElements('statusfordevice').indexed) {
      final device = entry.getElement('device');
      if (device == null) continue;
      // drutil accepts a 1-based drive number. Its XML makes index optional.
      final id = device.getAttribute('index') ?? '${index + 1}';
      final vendor = device.getElement('vendor')?.getAttribute('name')?.trim();
      final product = device
          .getElement('product')
          ?.getAttribute('name')
          ?.trim();
      final recorder = (
        id: id,
        label: '$id · ${[?vendor, ?product].join(' ')}',
      );
      devices.add((
        recorder: recorder,
        media: entry.findAllElements('mediaInfo').firstOrNull,
      ));
    }
    return devices;
  }

  Future<void> _checkMacDisc(CdRecorder recorder, Directory scratch) async {
    final devices = await _macDevices();
    final media = devices
        .where((d) => d.recorder == recorder)
        .firstOrNull
        ?.media;
    if (media?.getElement('blank') == null ||
        media?.getElement('mediaClass')?.getAttribute('value') != 'CD') {
      throw const CdBurnException(
        'Insert a blank CD-R or CD-RW in the selected recorder.',
      );
    }
    // Use Apple's layout size, including pregaps, and the inserted disc's
    // minutes/seconds/frames. The recorder also checks capacity at burn time.
    final free = media?.getElement('freeSpace')?.getAttribute('msf') ?? '';
    final msf = RegExp(r'^(\d+):(\d+)[.:](\d+)$').firstMatch(free.trim());
    if (msf == null) return;
    final capacity =
        (int.parse(msf[1]!) * 60 + int.parse(msf[2]!)) * 75 +
        int.parse(msf[3]!);
    final size = await _run(_drutil, [
      'size',
      ..._macAudioLayout,
      '-nodrive',
      scratch.path,
    ]);
    final blocks = RegExp(r'Blocks needed:\s*(\d+)').firstMatch(size);
    if (blocks != null && int.parse(blocks[1]!) > capacity) {
      throw const CdBurnException('The tracks exceed the capacity of this CD.');
    }
  }

  /// Decode the entire program before allowing either writer to touch the CD.
  /// The filenames encode playback order for drutil's alphabetical audio layout.
  Future<void> burn(
    List<AudioCdTrack> tracks,
    CdRecorder recorder, {
    required void Function(int index) onPrepare,
    required void Function() onWrite,
  }) async {
    if (tracks.isEmpty || tracks.length > maxTracks) {
      throw const CdBurnException('Choose between 1 and 99 tracks per CD.');
    }
    if (_burning) {
      throw const CdBurnException('A CD is already being prepared or written.');
    }
    _burning = true;
    try {
      await _burn(tracks, recorder, onPrepare, onWrite);
    } finally {
      _burning = false;
    }
  }

  Future<void> _burn(
    List<AudioCdTrack> tracks,
    CdRecorder recorder,
    void Function(int) onPrepare,
    void Function() onWrite,
  ) async {
    final scratch = await Directory.systemTemp.createTemp('spotiflac-cd-');
    try {
      final files = await prepare(
        tracks,
        scratch,
        raw: Platform.isWindows,
        onPrepare: onPrepare,
      );
      if (Platform.isWindows) {
        onWrite();
        await _run(_windowsWriter, [
          'burn',
          recorder.id,
          scratch.path,
          ...files,
        ]);
      } else if (Platform.isMacOS) {
        await _checkMacDisc(recorder, scratch);
        onWrite();
        await _run(_drutil, [
          '-drive',
          recorder.id,
          'burn',
          ..._macAudioLayout,
          '-noerase',
          '-noappendable',
          scratch.path,
        ]);
      } else {
        throw UnsupportedError('Audio CD recording');
      }
    } finally {
      try {
        await scratch.delete(recursive: true);
      } on FileSystemException catch (e) {
        _log.w('Could not remove temporary audio: $e');
      }
    }
  }

  Future<List<String>> prepare(
    List<AudioCdTrack> tracks,
    Directory scratch, {
    required bool raw,
    required void Function(int index) onPrepare,
  }) async {
    if (tracks.isEmpty || tracks.length > maxTracks) {
      throw const CdBurnException('Choose between 1 and 99 tracks per CD.');
    }
    var sectors = 0;
    final files = <String>[];
    for (var i = 0; i < tracks.length; i++) {
      final track = tracks[i];
      onPrepare(i);
      if (isCueVirtualPath(track.path)) {
        throw const CdBurnException(cueVirtualTrackRequiresSplitMessage);
      }
      final source = track.path;
      if (source == null || !await FileSystemEntity.isFile(source)) {
        throw CdBurnException(
          'A local audio file is required for “${track.title}”.',
        );
      }
      final name =
          '${(i + 1).toString().padLeft(2, '0')}.${raw ? 'pcm' : 'wav'}';
      final output = File(p.join(scratch.path, name));
      Future<int> decode({bool padShortTrack = false}) async {
        final filters = [
          'aresample=44100',
          if (padShortTrack) 'apad=whole_len=176400',
          'asetnsamples=n=588:p=1',
        ];
        final result = await DesktopFFmpegRunner.shared.run([
          '-v', 'error', '-xerror', '-abort_on', 'empty_output',
          '-i', File(source).absolute.path,
          '-map', '0:a:0', '-map_metadata', '-1', '-map_chapters', '-1',
          '-ac', '2', '-ar', '44100', '-c:a', 'pcm_s16le',
          '-af', filters.join(','),
          // Limit temporary storage while still detecting an oversized program.
          '-t', '${((_maxSectors - sectors) ~/ 75) + 1}',
          '-fflags', '+bitexact', '-f', raw ? 's16le' : 'wav',
          if (padShortTrack) '-y',
          output.path,
        ]);
        if (!result.success) {
          throw CdBurnException(
            'Could not prepare “${track.title}”. ${result.output.trim()}',
          );
        }
        // The bit-exact PCM WAV header is smaller than one sector. Both
        // containers have 588 stereo samples per complete audio sector.
        return await output.length() ~/ _sectorBytes;
      }

      var trackSectors = await decode();
      if (trackSectors == 0) {
        throw CdBurnException('No audio in “${track.title}”.');
      }
      // Pad only after decoding real audio. Padding an empty stream directly
      // would turn a broken download into a four-second silent track.
      if (trackSectors < 300) trackSectors = await decode(padShortTrack: true);
      if (trackSectors < 300 ||
          (raw && await output.length() % _sectorBytes != 0)) {
        throw const CdBurnException(
          'Incomplete track. Check free space and try again.',
        );
      }
      sectors += trackSectors;
      if (sectors > _maxSectors) {
        throw const CdBurnException(
          'The tracks exceed 80 minutes. Use fewer tracks per CD.',
        );
      }
      files.add(name);
    }
    return files;
  }
}
