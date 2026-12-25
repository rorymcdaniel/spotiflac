import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/providers/extension_provider.dart';
import 'package:mornye/providers/repo_provider.dart';
import 'package:mornye/providers/settings_provider.dart';
import 'package:mornye/widgets/cd_provider_setup.dart';

import 'support/fixed_settings.dart';

class _Store extends RepoNotifier {
  final requests = <String>[];
  final pending = Completer<bool>();
  @override
  Future<bool> installCdProvider(String id) {
    requests.add(id);
    return pending.future;
  }
}

class _Extensions extends ExtensionNotifier {
  @override
  ExtensionState build() => const ExtensionState(isInitialized: true);
}

void main() {
  Future<_Store> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(960, 1100);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final store = _Store();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => FixedSettingsNotifier()),
          extensionProvider.overrideWith(_Extensions.new),
          repoProvider.overrideWith(() => store),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showCdProviderSetup(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Recommended setup'), findsOneWidget);
    expect(tester.takeException(), isNull);
    return store;
  }

  testWidgets(
    'narrow desktop at 200% allows offline dismissal and later opt-in',
    (tester) async {
      final store = await open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(CdProviderSetup), findsNothing);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use local files only'));
      await tester.pumpAndSettle();
      expect(find.byType(CdProviderSetup), findsNothing);
      expect(store.requests, isEmpty);
    },
  );

  testWidgets('repeated approvals serialize and interrupted setup can close', (
    tester,
  ) async {
    final store = await open(tester);
    await tester.ensureVisible(find.text('Recommended setup'));
    await tester.tap(find.text('Recommended setup'));
    await tester.tap(find.text('Recommended setup'));
    await tester.pump();
    expect(store.requests, ['spotify-web']);
    await tester.tap(find.text('Use local files only'));
    await tester.pump(const Duration(seconds: 1));
    store.pending.complete(false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('no server or credentials does not install a download provider', (
    tester,
  ) async {
    final store = await open(tester);
    for (final label in ['Customize', 'Connect your server']) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(
      find.text('Enter your HTTPS server, username and password.'),
      findsWidgets,
    );
    expect(store.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
