import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:spotiflac/models/ffmpeg_models.dart';
import 'package:spotiflac/services/audio_cd_burner.dart';
import 'package:spotiflac/services/ffmpeg_desktop.dart';

class _OversizeEncoder extends Fake implements DesktopFFmpegRunner {
  late File staged;
  @override
  Future<FFmpegResult> run(List<String> arguments) async {
    staged = File(arguments.last);
    final handle = await staged.open(mode: FileMode.write);
    try {
      // Sparse output stands in for an 80-minute program plus one sector.
      await handle.setPosition((80 * 60 * 75 + 1) * 2352 - 1);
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
      final encoder = _OversizeEncoder();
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

  test(
    'prepares ordered 16-bit stereo tracks and a layout drutil can size',
    () async {
      final tools = await DesktopFFmpegTools.shared;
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
