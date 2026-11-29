import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player_musica/core/providers.dart';
import 'package:player_musica/data/accounts.dart';
import 'package:player_musica/data/subsonic/subsonic_client.dart';
import 'package:player_musica/data/subsonic/subsonic_provider.dart';
import 'package:player_musica/domain/models.dart';
import 'package:player_musica/player/player_controller.dart';
import 'package:player_musica/src/rust/api/engine.dart' as engine;
import 'package:player_musica/src/rust/frb_generated.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Aleatório x fila: o que se faz na fila embaralhada tem de valer também
/// quando o aleatório desliga e a ordem original volta.

const _conta = ServerAccount(id: 'fila-teste', name: 'Teste', baseUrl: 'http://127.0.0.1:9', username: 'fila-teste');

class _Sessao extends SessionNotifier {
  @override
  Future<Session?> build() async => Session(
        account: _conta,
        provider: SubsonicProvider(
          accountId: _conta.id,
          client: SubsonicClient(
            baseUrl: _conta.baseUrl,
            auth: const SubsonicAuth.token(username: 'fila-teste', token: 't', salt: 's', connectKey: 'chave-do-teste'),
          ),
        ),
      );
}

Song _s(String id) => Song(id: id, title: id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final lib = File('rust/target/release/libplayer_engine.so');
  // Só roda onde o motor foi compilado (local/notebook); no job `conferir` do CI fica pulado.
  final skip = !Platform.isLinux || !lib.existsSync() ? 'compile o motor em release' : null;

  setUpAll(() async {
    if (skip != null) return;
    await RustLib.init(externalLibrary: ExternalLibrary.open(lib.absolute.path));
    final cache = await Directory.systemTemp.createTemp('fila_motor');
    await engine.playerInit(
      config: engine.PlayerConfig(
        cacheDir: cache.path,
        cacheLimitMb: 16,
        appId: 'fila_teste',
        appName: 'Fila teste',
        mediaControls: false,
        analysisModel: 'small',
      ),
    );
  });

  /// Fila a b c d e, parada em "a", sem tocar nada.
  Future<ProviderContainer> sobe({bool aleatorio = true}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final dir = await Directory.systemTemp.createTemp('fila_');
    final c = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(prefs),
      supportDirProvider.overrideWithValue(dir),
      cacheDirProvider.overrideWithValue(dir),
      sessionProvider.overrideWith(_Sessao.new),
    ]);
    addTearDown(() async {
      c.dispose();
      await dir.delete(recursive: true);
    });
    await c.read(sessionProvider.future);
    c.listen(playerProvider, (_, _) {});
    final p = c.read(playerProvider.notifier);
    await p.restored;
    p.adoptQueue([for (final i in ['a', 'b', 'c', 'd', 'e']) _s(i)], index: 0, play: false);
    if (aleatorio) p.toggleShuffle();
    return c;
  }

  List<String> ids(ProviderContainer c) => c.read(playerProvider).queue.map((q) => q.song.id).toList();

  test('limpar a fila com aleatório e desligá-lo não traz as músicas de volta', () async {
    final c = await sobe();
    final p = c.read(playerProvider.notifier);
    p.clearUpcoming();
    expect(ids(c), ['a']);
    p.toggleShuffle();
    expect(c.read(playerProvider).shuffle, isFalse);
    expect(ids(c), ['a']);
  }, skip: skip);

  test('"tocar a seguir" com aleatório entra logo depois da atual ao desligá-lo', () async {
    final c = await sobe();
    final p = c.read(playerProvider.notifier);
    p.playNext([_s('x')]);
    p.toggleShuffle();
    expect(ids(c), ['a', 'x', 'b', 'c', 'd', 'e']);
  }, skip: skip);

  test('pedido da Jam (jamInsert) com aleatório entra logo depois da atual ao desligá-lo', () async {
    final c = await sobe();
    final p = c.read(playerProvider.notifier);
    p.jamInsert([_s('x')]);
    p.toggleShuffle();
    expect(ids(c), ['a', 'x', 'b', 'c', 'd', 'e']);
  }, skip: skip);
}
