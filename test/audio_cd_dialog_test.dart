import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/services/audio_cd_burner.dart';
import 'package:mornye/widgets/audio_cd_dialog.dart';

class _Recorder extends AudioCdBurner {
  List<CdRecorder> drives = [(id: '1', label: 'USB recorder')];
  final burns = <List<String>>[];
  Completer<void> finished = Completer<void>();

  @override
  Future<List<CdRecorder>> recorders() async => drives;

  @override
  Future<void> burn(
    List<AudioCdTrack> tracks,
    CdRecorder recorder, {
    required void Function(int) onPrepare,
    required void Function() onWrite,
  }) async {
    expect(recorder, drives.single);
    burns.add(tracks.map((t) => t.title).toList());
    onPrepare(0);
    onWrite();
    await finished.future;
  }
}

void main() {
  const tracks = [
    AudioCdTrack('Intro', 'intro.flac', seconds: 5, disc: 0),
    AudioCdTrack('Middle', 'middle.flac', seconds: 60),
    AudioCdTrack('Encore', 'encore.flac', seconds: 8, disc: 2),
  ];

  Future<void> open(
    WidgetTester tester,
    _Recorder recorder, {
    String? album,
    List<AudioCdTrack> initial = tracks,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AudioCdDialog(
          burner: recorder,
          tracks: initial,
          albumName: album,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('album keeps disc order and waits for finalization', (
    tester,
  ) async {
    final writer = _Recorder();
    await open(tester, writer, album: 'Live');
    expect(find.text('Encore'), findsNothing);
    expect(find.byTooltip('Move up'), findsNothing);
    await tester.tap(find.text('Burn CD'));
    await tester.pump();
    expect(writer.burns.single, ['Intro', 'Middle']);
    expect(find.text('Writing and finalizing the audio CD…'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(
      tester
          .widget<PopScope>(
            find.byWidgetPredicate((widget) => widget is PopScope),
          )
          .canPop,
      isFalse,
    );
    expect(find.text('Audio CD burned successfully.'), findsNothing);
    writer.finished.complete();
    await tester.pumpAndSettle();
    expect(find.text('Audio CD burned successfully.'), findsOneWidget);
    await tester.tap(find.text('Disc 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disc 2').last);
    await tester.pumpAndSettle();
    expect(find.text('Burn CD'), findsOneWidget);
    await tester.tap(find.text('Burn CD'));
    await tester.pumpAndSettle();
    expect(writer.burns.last, ['Encore']);
  });

  testWidgets(
    'mixtape order and removal survive a recorder failure and retry',
    (tester) async {
      final writer = _Recorder();
      await open(tester, writer);
      await tester.tap(find.byTooltip('Move up').at(2));
      await tester.pump();
      await tester.tap(find.byTooltip('Remove').last);
      await tester.pump();
      await tester.tap(find.text('Burn CD'));
      await tester.pump();
      writer.finished.completeError(
        const CdBurnException('Insert a blank CD.'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Insert a blank CD.'), findsOneWidget);
      writer.drives = [];
      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      writer.drives = [(id: '2', label: 'Replacement recorder')];
      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();
      writer.finished = Completer<void>()..complete();
      await tester.tap(find.text('Burn CD'));
      await tester.pumpAndSettle();
      expect(writer.burns, [
        ['Intro', 'Encore'],
        ['Intro', 'Encore'],
      ]);
    },
  );

  testWidgets('missing files and a disconnected recorder disable burning', (
    tester,
  ) async {
    final writer = _Recorder()..drives = [];
    await open(
      tester,
      writer,
      album: 'Incomplete',
      initial: [const AudioCdTrack('Missing', null)],
    );
    expect(find.text('Connect a CD recorder, then refresh.'), findsOneWidget);
    writer.drives = [(id: '1', label: 'USB recorder')];
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('USB recorder'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(
      find.text('Download this track or locate its audio file first.'),
      findsOneWidget,
    );
  });
}
