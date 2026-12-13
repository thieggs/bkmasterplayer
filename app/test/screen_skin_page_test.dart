import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:player_musica/connect/connect_service.dart';
import 'package:player_musica/core/providers.dart';
import 'package:player_musica/domain/models.dart';
import 'package:player_musica/l10n/l10n.dart';
import 'package:player_musica/player/player_controller.dart';
import 'package:player_musica/ui/pages/settings/screen_prefs_page.dart';
import 'package:player_musica/ui/pages/settings/screen_skin_editor_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Player extends PlayerController {
  @override
  PlayerState build() => const PlayerState(
    queue: [
      QueueItem('q1', Song(id: 's1', title: 'Música de teste', artist: 'Artista', duration: Duration(minutes: 3))),
    ],
    index: 0,
    playing: true,
    position: Duration(seconds: 42),
    duration: Duration(minutes: 3),
  );
}

class _NoConnect extends ConnectNotifier {
  @override
  List<ConnectDevice> build() => const [];
}

void main() {
  testWidgets('Personalizar a tela: escolhe um arquivo, edita e arrasta na prévia', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(await SharedPreferences.getInstance()),
        playerProvider.overrideWith(_Player.new),
        connectProvider.overrideWith(_NoConnect.new),
        lyricsProvider.overrideWith((ref, song) async => null),
      ],
    );
    addTearDown(container.dispose);
    final faixa = File('assets/tela/exemplos/faixa.bktela.json').readAsStringSync().trim();
    container.read(settingsProvider.notifier).update((x) => x.copyWith(screenSkins: [faixa]));
    final router = GoRouter(
      initialLocation: '/settings/screen',
      routes: [
        GoRoute(
          path: '/settings/screen',
          builder: (_, _) => const Scaffold(body: ScreenPrefsPage()),
        ),
        GoRoute(
          path: '/settings/screen/edit',
          builder: (_, s) => Scaffold(body: ScreenSkinEditorPage(index: int.parse(s.uri.queryParameters['i']!))),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('pt'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Padrão'), findsOneWidget);
    await tester.tap(find.text('Faixa'));
    await tester.pump();
    expect(container.read(settingsProvider).screenSkin, 0);

    router.go('/settings/screen/edit?i=0');
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100)); // as fontes carregam; a prévia anda sozinha
    }
    expect(find.text('Faixa'), findsWidgets); // título do editor (a lista pode estar saindo ainda)
    expect(find.text('Usar na tela'), findsOneWidget);

    // A hora grande (lisa32) fica perto de x 4..60, y 20..50: tocar nela escolhe o texto.
    final preview = find.byKey(const ValueKey('screen-preview'));
    final box = tester.getRect(preview);
    Offset at(double x, double y) => Offset(box.left + box.width * x / 128, box.top + box.height * y / 64);
    await tester.tapAt(at(20, 40));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<ListTile>(find.widgetWithText(ListTile, '{HH}:{MM}')).selected, isTrue);

    // Arrasta 10 px para a direita: o x guardado muda (o editor guarda sozinho).
    await tester.dragFrom(at(20, 40), Offset(box.width * 10 / 128 + 18, 0)); // + a folga do arrasto
    await tester.pump(const Duration(seconds: 1));
    final saved = jsonDecode(container.read(settingsProvider).screenSkins[0]) as Map;
    final hora = (saved['relogio'] as List).firstWhere((o) => o['t'] == '{HH}:{MM}') as Map;
    expect(hora['x'], greaterThan(4));

    await tester.pumpWidget(const SizedBox()); // fecha o editor (e os relógios dele)
    await tester.pump(const Duration(seconds: 1));
  });
}
