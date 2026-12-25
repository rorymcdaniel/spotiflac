import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mornye/models/ffmpeg_models.dart';
import 'package:mornye/services/audio_cd_burner.dart';
import 'package:mornye/services/ffmpeg_desktop.dart';

class _SizedEncoder extends Fake implements DesktopFFmpegRunner {
  _SizedEncoder({this.sectors = 80 * 60 * 75 + 1, this.full = false});
  final int sectors;
  final bool full;
  late File staged;
  @override
  Future<FFmpegResult> run(List<String> arguments) async {
    staged = File(arguments.last);
    if (full) {
      return FFmpegResult(
        success: false,
        returnCode: 1,
        output: 'No space left on device',
      );
    }
    final handle = await staged.open(mode: FileMode.write);
    try {
      // Seek to the end instead of encoding a full disc.
      await handle.setPosition(sectors * 2352 - 1);
      await handle.writeByte(0);
    } finally {
      await handle.close();
    }
    return FFmpegResult(success: true, returnCode: 0, output: '');
  }
}

void main() {
  const burner = AudioCdBurner();

  test(
    'invalid counts and unavailable sources never reach the writer',
    () async {
      for (final tracks in [
        <AudioCdTrack>[],
        List.filled(100, const AudioCdTrack('Song', 'source.flac')),
        [const AudioCdTrack('Missing', null)],
        [const AudioCdTrack('Virtual track', 'album.cue#track02')],
      ]) {
        await expectLater(
          burner.burn(
            tracks,
            (id: 'unused', label: ''),
            onPrepare: (_) {},
            onWrite: () => fail('Writer started'),
          ),
          throwsA(isA<CdBurnException>()),
        );
      }
    },
  );

  test(
    'rejects an oversized decode before writing and cleans up staging',
    () async {
      final source = await File(
        '${(await Directory.systemTemp.createTemp()).path}/short.flac',
      ).create();
      addTearDown(() => source.parent.delete(recursive: true));
      final encoder = _SizedEncoder();
      DesktopFFmpegRunner.debugShared = encoder;
      addTearDown(() => DesktopFFmpegRunner.debugShared = null);
      await expectLater(
        burner.burn(
          [AudioCdTrack('Incorrect duration tag', source.path, seconds: 2)],
          (id: 'unused', label: ''),
          onPrepare: (_) {},
          onWrite: () => fail('Oversized program reached writer'),
        ),
        throwsA(
          isA<CdBurnException>().having(
            (e) => e.message,
            'message',
            contains('80 minutes'),
          ),
        ),
      );
      expect(await encoder.staged.parent.exists(), isFalse);
      expect(await source.exists(), isTrue);
    },
  );

  test('accepts 99 tracks and exactly 80 minutes', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    addTearDown(() => DesktopFFmpegRunner.debugShared = null);
    final source = await File('${dir.path}/source').create();
    for (final (count, sectors) in [(99, 300), (1, 80 * 60 * 75)]) {
      DesktopFFmpegRunner.debugShared = _SizedEncoder(sectors: sectors);
      final names = await burner.prepare(
        List.filled(count, AudioCdTrack('Signal', source.path)),
        dir,
        raw: true,
        onPrepare: (_) {},
      );
      expect(names, hasLength(count));
      expect(names.last, '${count.toString().padLeft(2, '0')}.pcm');
    }
  });

  test(
    'disk full and a second burn cannot start a writer or leak a lock',
    () async {
      final source = await File(
        '${(await Directory.systemTemp.createTemp()).path}/input',
      ).create();
      addTearDown(() => source.parent.delete(recursive: true));
      final encoder = _SizedEncoder(full: true);
      DesktopFFmpegRunner.debugShared = encoder;
      addTearDown(() => DesktopFFmpegRunner.debugShared = null);
      Future<void> attempt() => burner.burn(
        [AudioCdTrack('Signal', source.path)],
        (id: 'unused', label: ''),
        onPrepare: (_) {},
        onWrite: () => fail('Write on incomplete disc'),
      );
      final first = attempt();
      expect(AudioCdBurner.burning, isTrue);
      await expectLater(
        attempt(),
        throwsA(
          isA<CdBurnException>().having(
            (e) => e.message,
            'reason',
            contains('already'),
          ),
        ),
      );
      await expectLater(
        first,
        throwsA(
          isA<CdBurnException>().having(
            (e) => e.message,
            'reason',
            contains('No space'),
          ),
        ),
      );
      expect(AudioCdBurner.burning, isFalse);
      expect(await encoder.staged.parent.exists(), isFalse);
    },
  );

  if (Platform.isWindows) {
    test(
      'missing writer is distinct from no recorder in flutter_tester',
      () async {
        await expectLater(
          burner.recorders(),
          throwsA(
            isA<CdBurnException>().having(
              (e) => e.message,
              'reason',
              contains('Reinstall'),
            ),
          ),
        );
      },
    );
  }

  test(
    'prepares ordered 16-bit stereo tracks and a layout drutil can size',
    () async {
      final tools = await DesktopFFmpegTools.shared;
      if (Platform.isWindows &&
          Platform.environment.containsKey('MORNYE_FFMPEG_DIR')) {
        for (final path in [tools.ffmpegPath, tools.ffprobePath]) {
          expect(
            File(path!).parent.path,
            Platform.environment['MORNYE_FFMPEG_DIR'],
          );
        }
      }
      if (tools.ffmpegPath == null || tools.ffprobePath == null) {
        markTestSkipped('Requires ffmpeg and ffprobe on PATH');
        return;
      }
      final dir = await Directory.systemTemp.createTemp('audio-cd-test-');
      addTearDown(() => dir.delete(recursive: true));
      // Names and source sample rates deliberately differ from CD order and format.
      final tracks = <AudioCdTrack>[];
      for (final (name, duration) in [
        ('Zulu & é', '0.1'),
        ('Alpha', '4.001'),
      ]) {
        final path = '${dir.path}/$name.flac';
        final result = await Process.run(tools.ffmpegPath!, [
          '-v',
          'error',
          '-f',
          'lavfi',
          '-i',
          'sine=frequency=440:sample_rate=48000:duration=$duration',
          path,
        ]);
        expect(result.exitCode, 0, reason: result.stderr.toString());
        tracks.add(AudioCdTrack(name, path));
      }

      for (final raw in [true, false]) {
        final staging = await Directory('${dir.path}/$raw').create();
        final indices = <int>[];
        final files = await burner.prepare(
          tracks,
          staging,
          raw: raw,
          onPrepare: indices.add,
        );
        final ext = raw ? 'pcm' : 'wav';
        expect(files, ['01.$ext', '02.$ext']);
        expect(indices, [0, 1]);
        final first = await File(
          '${staging.path}/${files.first}',
        ).readAsBytes();
        final second = await File(
          '${staging.path}/${files.last}',
        ).readAsBytes();
        final headerLength = raw ? 0 : 44;
        expect(first.length, headerLength + 300 * 2352);
        expect(second.length, headerLength + 301 * 2352);
        final samples = ByteData.sublistView(first, headerLength);
        expect(samples.getInt16(100, Endian.little), isNot(0));
        expect(
          samples.getInt16(100, Endian.little),
          samples.getInt16(102, Endian.little),
        );
        expect(samples.getInt16(705596, Endian.little), 0);
        if (!raw) {
          final info = await DesktopFFmpegRunner.shared.probe(
            '${staging.path}/${files.last}',
          );
          final stream = info!.getStreams().single.getAllProperties()!;
          expect(stream['codec_name'], 'pcm_s16le');
          expect(stream['channels'], 2);
          expect(stream['sample_rate'], '44100');
          if (Platform.isMacOS) {
            final size = await Process.run('/usr/bin/drutil', [
              'size',
              '-nodrive',
              '-audio',
              '-pregap',
              '0',
              staging.path,
            ]);
            expect(size.exitCode, 0, reason: size.stderr.toString());
            expect(size.stdout, contains('Blocks needed: 751'));
          }
        }
      }

      final corrupt = await File(
        '${dir.path}/corrupt.flac',
      ).writeAsString('broken');
      await expectLater(
        burner.burn(
          [tracks.first, AudioCdTrack('Broken', corrupt.path)],
          (id: 'unused', label: ''),
          onPrepare: (_) {},
          onWrite: () => fail('Corrupt program reached writer'),
        ),
        throwsA(isA<CdBurnException>()),
      );
      final empty = '${dir.path}/empty.wav';
      await Process.run(tools.ffmpegPath!, [
        '-v',
        'error',
        '-f',
        'lavfi',
        '-i',
        'anullsrc',
        '-t',
        '0',
        empty,
      ]);
      await expectLater(
        burner.burn(
          [AudioCdTrack('Empty', empty)],
          (id: 'unused', label: ''),
          onPrepare: (_) {},
          onWrite: () => fail('Empty source reached writer'),
        ),
        throwsA(isA<CdBurnException>()),
      );
    },
  );

  if (Platform.isMacOS) {
    test('reads the device inventory without writing media', () async {
      for (final drive in await burner.recorders()) {
        expect(int.parse(drive.id), greaterThan(0));
        expect(drive.label, isNotEmpty);
      }
    });
  }
}
