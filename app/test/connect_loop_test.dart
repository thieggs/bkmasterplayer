import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player_musica/connect/connect_auth.dart';
import 'package:player_musica/connect/connect_service.dart';
import 'package:player_musica/core/providers.dart';
import 'package:player_musica/data/accounts.dart';
import 'package:player_musica/data/subsonic/subsonic_client.dart';
import 'package:player_musica/data/subsonic/subsonic_provider.dart';
import 'package:player_musica/domain/models.dart';
import 'package:player_musica/player/player_controller.dart';
import 'package:player_musica/src/rust/api/engine.dart' as engine;
import 'package:player_musica/src/rust/frb_generated.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Connect de ponta a ponta: dois players de verdade (com o motor) no mesmo
/// processo, falando pelo WebSocket do Connect no localhost.
///
/// O bug: tocava no celular, mandou para o PC, e do PC mandou de volta para o
/// celular — o celular continuava controlando o PC enquanto o PC passava a
/// controlá-lo. Cada um espelhava o estado do outro e o devolvia, sem fim.

/// Conta só de teste: o hash dela não bate com o de nenhum aparelho de
/// verdade na rede, que ignora os anúncios.
const _conta = ServerAccount(id: 'connect-teste', name: 'Teste', baseUrl: 'http://127.0.0.1:9', username: 'connect-teste');

class _Sessao extends SessionNotifier {
  @override
  Future<Session?> build() async => Session(
        account: _conta,
        provider: SubsonicProvider(
          accountId: _conta.id,
          client: SubsonicClient(
            baseUrl: _conta.baseUrl,
            auth: const SubsonicAuth.token(username: 'connect-teste', token: 't', salt: 's', connectKey: 'chave-do-teste'),
          ),
        ),
      );
}

class _Aparelho {
  _Aparelho(this.nome, this.container);
  final String nome;
  final ProviderContainer container;
  var mudancas = 0;

  PlayerController get player => container.read(playerProvider.notifier);
  PlayerState get estado => container.read(playerProvider);
  ConnectNotifier get connect => container.read(connectProvider.notifier);

  /// Como a lista de aparelhos o mostra para os outros.
  late ConnectDevice comoAparelho;
}

Future<_Aparelho> _sobe(String nome, SharedPreferences prefs, {Lyrics? letra}) async {
  final dir = await Directory.systemTemp.createTemp('connect_$nome');
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    supportDirProvider.overrideWithValue(dir),
    cacheDirProvider.overrideWithValue(dir),
    sessionProvider.overrideWith(_Sessao.new),
    // Sem rede: a letra não sai do servidor de teste nem da internet.
    lyricsProvider.overrideWith((ref, song) async => letra),
  ]);
  addTearDown(() async {
    c.dispose();
    await dir.delete(recursive: true);
  });
  final a = _Aparelho(nome, c);
  await c.read(sessionProvider.future);
  c.listen(playerProvider, (_, _) => a.mudancas++);
  c.listen(connectProvider, (_, _) {});
  await c.read(playerProvider.notifier).restored;
  // Espera o servidor do Connect deste subir. Se o app de verdade estiver
  // aberto, a porta fixa é dele: confere pelo id que quem responde é este.
  final id = deviceIdFor(prefs);
  for (var i = 0; i < 100; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (a.connect.me == null) continue;
    try {
      final client = HttpClient();
      final res = await (await client.getUrl(Uri.parse('http://127.0.0.1:${a.connect.jamPort}/info'))).close();
      final j = jsonDecode(await utf8.decodeStream(res));
      client.close(force: true);
      if (j is Map && j['id'] == id && j['port'] == a.connect.jamPort) break;
    } catch (_) {}
  }
  a.comoAparelho = ConnectDevice(
    id: nome,
    name: nome,
    platform: 'linux',
    host: '127.0.0.1',
    port: a.connect.jamPort,
    seen: DateTime.now(),
  );
  return a;
}

/// O que a lista de aparelhos faz ao tocar num deles.
Future<void> _escolhe(_Aparelho de, _Aparelho para) async {
  final busy = (await de.connect.status(para.comoAparelho))?.playing ?? false;
  await de.player.connectTo(para.comoAparelho, me: de.connect.me, transfer: !busy && de.estado.current != null);
}

Future<void> _espera(bool Function() pronto, String o) async {
  for (var i = 0; i < 100 && !pronto(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  expect(pronto(), isTrue, reason: o);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // O ambiente de teste troca o HttpClient por um que responde 400 a tudo; o
  // Connect precisa da rede de verdade (localhost).
  HttpOverrides.global = null;
  final lib = File('rust/target/release/libplayer_engine.so');
  final skip = !Platform.isLinux || !lib.existsSync() ? 'compile o motor em release' : null;

  setUpAll(() async {
    if (skip != null) return;
    await RustLib.init(externalLibrary: ExternalLibrary.open(lib.absolute.path));
    final cache = await Directory.systemTemp.createTemp('connect_motor');
    await engine.playerInit(
      config: engine.PlayerConfig(
        cacheDir: cache.path,
        cacheLimitMb: 16,
        appId: 'connect_teste',
        appName: 'Connect teste',
        mediaControls: false,
        analysisModel: 'small',
      ),
    );
  });

  const musicas = [
    Song(id: 'm1', title: 'Primeira', duration: Duration(minutes: 3)),
    Song(id: 'm2', title: 'Segunda', duration: Duration(minutes: 3)),
    Song(id: 'm3', title: 'Terceira', duration: Duration(minutes: 3)),
  ];

  test('celular → PC → celular: a música volta e ninguém fica em laço', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final celular = await _sobe('celular', prefs);
    final pc = await _sobe('pc', prefs);

    // Tocando no celular (pausado: sem servidor de verdade, não há o que baixar).
    celular.player.adoptQueue(musicas, index: 1, position: const Duration(seconds: 42), play: false);

    // Celular → PC.
    await _escolhe(celular, pc);
    await _espera(() => pc.estado.current?.song.id == 'm2' && celular.estado.current?.song.id == 'm2', 'a fila chegou no PC');
    expect(celular.estado.remoteDeviceId, 'pc');
    expect(pc.player.isRemote, isFalse);

    // PC → celular.
    await _escolhe(pc, celular);
    await _espera(() => !celular.player.isRemote && pc.estado.remoteDeviceId == 'celular', 'o celular voltou a tocar');

    // Daqui em diante nada muda: num laço, o estado vai e volta sem parar.
    celular.mudancas = 0;
    pc.mudancas = 0;
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(celular.mudancas + pc.mudancas, lessThan(10), reason: 'estado indo e voltando entre os dois');

    expect(celular.estado.current?.song.id, 'm2');
    expect(celular.estado.queue.map((q) => q.song.id), ['m1', 'm2', 'm3']);
    expect(celular.estado.position, const Duration(seconds: 42));
    // O PC mostra o que toca no celular.
    expect(pc.estado.current?.song.id, 'm2');

    // E um comando do PC chega ao celular uma vez só, sem voltar.
    pc.player.next();
    await _espera(() => celular.estado.current?.song.id == 'm3', 'o "próxima" do PC chegou');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(celular.estado.current?.song.id, 'm3');
    expect(pc.estado.current?.song.id, 'm3');
  }, skip: skip, timeout: const Timeout(Duration(seconds: 60)));

  test('tela lite (ESP8266): título e letra sem a fila, e o knob controla', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final pc = await _sobe('pc', prefs,
        letra: const Lyrics(synced: true, lines: [
          LyricLine(start: Duration(seconds: 40), text: 'antes'),
          LyricLine(start: Duration(seconds: 45), text: 'depois'),
        ]));
    pc.player.adoptQueue(musicas, index: 1, position: const Duration(seconds: 42), play: false);

    // Do jeito que o firmware conecta.
    final ws = await WebSocket.connect('ws://127.0.0.1:${pc.connect.jamPort}/connect?cid=tela&cn=Tela&lite=1');
    addTearDown(ws.close);
    final msgs = StreamIterator(ws.map((d) => Map<String, dynamic>.from(jsonDecode(d as String) as Map)));
    Future<Map<String, dynamic>> proxima() async {
      expect(await msgs.moveNext().timeout(const Duration(seconds: 5)), isTrue);
      return msgs.current;
    }

    final desafio = await proxima();
    expect(desafio['t'], 'challenge');
    final deles = desafio['n'] as String;
    const meu = '0123456789abcdef0123456789abcdef';
    ws.add(jsonEncode({'t': 'auth', 'n': meu, 'h': connectProof('chave-do-teste', 'client', [deles, meu])}));
    final hello = await proxima();
    expect(hello['t'], 'hello');
    expect(hello['h'], connectProof('chave-do-teste', 'server', [meu, deles]));

    // Estados e o arquivo de personalização (nada de fila), até a letra carregar.
    Map<String, dynamic> st;
    var arquivos = 0;
    do {
      st = await proxima();
      if (st['t'] == 'skin') {
        expect(st['v'], isNull); // nenhum escolhido: o desenho padrão da tela
        arquivos++;
        continue;
      }
      expect(st['t'], 'state');
    } while (st['lyr'] != 'sync');
    expect(arquivos, 1);
    expect(st['ti'], 'Segunda');
    expect(st['pos'], 42000);
    expect([st['ly'], st['ly2'], st['t2']], ['antes', 'depois', 45000]);

    ws.add(jsonEncode({'t': 'cmd', 'c': 'next'}));
    await _espera(() => pc.estado.current?.song.id == 'm3', 'o "próxima" da tela chegou');
  }, skip: skip, timeout: const Timeout(Duration(seconds: 60)));
}
