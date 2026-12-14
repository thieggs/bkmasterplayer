import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/providers.dart';
import '../data/settings.dart';
import '../data/smart_marks.dart';
import '../data/smart_saved.dart';
import '../domain/models.dart';
import '../player/player_controller.dart';
import '../src/rust/api/engine.dart' show playerSpectrum;
import '../ui/player/vinyl_disc.dart' show vinylScrubProvider;
import 'connect_auth.dart';
import 'screen_prefs.dart';
import 'screen_skin.dart';

/// BKmasterplayer Connect: escolher em qual aparelho tocar e controlá-lo (estilo
/// Spotify Connect), entre aparelhos logados na mesma conta.
///
/// - Descoberta: cada aparelho se anuncia na rede local por UDP a cada 15 s e
///   responde a buscas. O anúncio leva só id, nome, plataforma, porta e um hash
///   do usuário (para ignorar aparelhos de outras contas).
/// - Controle: WebSocket (TCP). Só entra quem prova ter a chave do Connect da
///   mesma conta (desafio e resposta, ver connect_auth.dart); o token do
///   servidor nunca vai para outro aparelho. Daí recebe o estado do player e
///   manda comandos.
/// - Fora da rede local (ex.: pelo Tailscale), dá para adicionar pelo endereço.
const connectTcpPort = 47800;
const connectUdpPort = 47801;
const _deviceTtl = Duration(seconds: 50);

class ConnectDevice {
  const ConnectDevice({
    required this.id,
    required this.name,
    required this.platform,
    required this.host,
    required this.port,
    required this.seen,
    this.manual = false,
  });

  final String id;
  final String name;

  /// linux, windows, macos, android, ios.
  final String platform;
  final String host;
  final int port;
  final DateTime seen;

  /// Adicionado pelo endereço (fica na lista mesmo fora de alcance).
  final bool manual;

  bool get online => DateTime.now().difference(seen) < _deviceTtl;

  String get address => '$host:$port';

  ConnectDevice copyWith({String? name, String? platform, String? host, int? port, DateTime? seen, bool? manual}) =>
      ConnectDevice(
        id: id,
        name: name ?? this.name,
        platform: platform ?? this.platform,
        host: host ?? this.host,
        port: port ?? this.port,
        seen: seen ?? this.seen,
        manual: manual ?? this.manual,
      );
}

/// O que um aparelho está tocando (para a lista).
class DeviceStatus {
  const DeviceStatus({required this.playing, this.title, this.artist, this.needsLogin = false});
  final bool playing;
  final String? title;
  final String? artist;

  /// O aparelho entrou na conta antes do Connect protegido: precisa entrar de novo.
  final bool needsLogin;
  bool get hasTrack => title != null;
}

/// O outro aparelho não provou ter a chave do Connect da conta (senha
/// diferente, entrou antes do Connect protegido, ou não é quem diz ser).
class ConnectAuthException implements Exception {
  const ConnectAuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Este aparelho.
class ConnectInfo {
  const ConnectInfo({required this.id, required this.name, required this.platform});
  final String id;
  final String name;
  final String platform;
}

String _systemName = '';

/// Nome do aparelho no sistema ("Galaxy M35 5G", "pc-da-sala").
Future<String> systemDeviceName() async {
  if (_systemName.isNotEmpty) return _systemName;
  if (Platform.isAndroid) {
    // O canal é registrado pela activity, que pode ainda não ter se ligado ao motor.
    for (var i = 0; i < 5 && _systemName.isEmpty; i++) {
      try {
        _systemName = await const MethodChannel('bkplayer/system').invokeMethod<String>('deviceName') ?? '';
      } catch (_) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    if (_systemName.isEmpty) _systemName = 'Android';
  } else {
    _systemName = Platform.localHostname;
  }
  return _systemName;
}

String _userHash(String username) =>
    sha256.convert(utf8.encode('bkplayer-connect|${username.trim().toLowerCase()}')).toString().substring(0, 16);

String _deviceId(SharedPreferences prefs) {
  var id = prefs.getString('connectDeviceId');
  if (id == null) {
    final rnd = Random.secure();
    id = List.generate(16, (_) => rnd.nextInt(16).toRadixString(16)).join();
    prefs.setString('connectDeviceId', id);
  }
  return id;
}

/// Jam pela rede local: o dono registra estas rotas no servidor do Connect
/// enquanto a Jam está aberta (ver lib/jam).
abstract class JamLanRoutes {
  String get jamId;
  String get jamName;
  void handleSocket(WebSocket ws, String remoteIp);
  Future<void> handleUpload(HttpRequest req);
}

/// Jam anunciada por outro aparelho na rede local (de qualquer conta).
class LanJamOffer {
  const LanJamOffer({required this.deviceId, required this.jamId, required this.name, required this.host, required this.port, required this.seen});

  /// Festa que a pessoa digitou o endereço, em vez de achar sozinha.
  ///
  /// Para entrar basta host e porta; o resto do anúncio só serve para mostrar
  /// na lista. É por isso que dá para entrar em rede onde a descoberta não
  /// passa — no iPhone, onde a Apple barra o broadcast, e em Wi-Fi de hotel
  /// ou empresa, que costuma filtrar.
  factory LanJamOffer.byAddress(String host, int port) => LanJamOffer(
        deviceId: 'manual:$host:$port',
        jamId: 'manual',
        name: host,
        host: host,
        port: port,
        seen: DateTime.now(),
      );

  final String deviceId;
  final String jamId;
  final String name;
  final String host;
  final int port;
  final DateTime seen;

  bool get manual => jamId == 'manual';
}

/// Endereço que o dono mostra para quem vai digitar à mão: o IP desta máquina
/// na rede local, com a porta da Jam.
Future<List<String>> jamAddressesFor(int port) async {
  final saida = <String>[];
  try {
    for (final nic in await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false)) {
      for (final a in nic.addresses) {
        if (!a.isLoopback) saida.add('${a.address}:$port');
      }
    }
  } catch (_) {}
  return saida;
}

String deviceIdFor(SharedPreferences prefs) => _deviceId(prefs);

/// Lado de quem é controlado: desafia quem conectou a provar que tem a chave
/// da conta. Devolve a assinatura do socket (um WebSocket só se ouve uma vez) e
/// a prova deste aparelho, que vai no "hello"; null se não provou (o socket
/// fica para quem chamou fechar).
Future<(StreamSubscription<dynamic>, String)?> acceptConnectHandshake(WebSocket ws, String key) async {
  final mine = connectNonce();
  final reply = Completer<Map<String, dynamic>?>();
  final sub = ws.listen((d) {
    if (reply.isCompleted || d is! String) return;
    try {
      reply.complete(Map<String, dynamic>.from(jsonDecode(d) as Map));
    } catch (_) {
      reply.complete(null);
    }
  }, onDone: () {
    if (!reply.isCompleted) reply.complete(null);
  });
  ws.add(jsonEncode({'t': 'challenge', 'n': mine}));
  final m = await reply.future.timeout(const Duration(seconds: 10), onTimeout: () => null);
  final theirs = m?['n'], h = m?['h'];
  if (m?['t'] != 'auth' || theirs is! String || theirs.length < 16 || h is! String || !sameDigest(h, connectProof(key, 'client', [mine, theirs]))) {
    await sub.cancel();
    return null;
  }
  return (sub, connectProof(key, 'server', [theirs, mine]));
}

/// Conexão de controle com outro aparelho (lado de quem controla).
class ConnectLink {
  ConnectLink._(this.device, this._ws, this._key) {
    _ws.listen(
      (data) {
        if (data is! String) return;
        Map<String, dynamic> m;
        try {
          final j = jsonDecode(data);
          if (j is! Map) return;
          m = Map<String, dynamic>.from(j);
        } catch (_) {
          return;
        }
        if (!_ready.isCompleted) return _handshake(m);
        _messages.add(m);
      },
      onDone: _closed,
      onError: (_) => _closed(),
      cancelOnError: true,
    );
  }

  final ConnectDevice device;
  final WebSocket _ws;
  final String _key;
  final _mine = connectNonce();
  final _ready = Completer<void>();
  // Guarda as mensagens até alguém ouvir: a fila e o estado chegam logo que
  // conecta, antes de o player assinar.
  final _messages = StreamController<Map<String, dynamic>>();

  /// Estado e fila do outro aparelho; fecha quando a conexão cai.
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  void _closed() {
    if (!_ready.isCompleted) _ready.completeError(const ConnectAuthException('o aparelho fechou a conexão'));
    _messages.close();
  }

  /// Desafio do outro lado → nossa prova; depois, o "hello" com a prova dele.
  void _handshake(Map<String, dynamic> m) {
    switch (m) {
      case {'t': 'challenge', 'n': final String theirs}:
        _theirs = theirs;
        _ws.add(jsonEncode({'t': 'auth', 'n': _mine, 'h': connectProof(_key, 'client', [theirs, _mine])}));
      case {'t': 'hello', 'h': final String h} when _theirs != null && sameDigest(h, connectProof(_key, 'server', [_mine, _theirs!])):
        _ready.complete();
        _messages.add(m);
      case {'t': 'error', 'e': 'relogin'}:
        _ready.completeError(const ConnectAuthException('o outro aparelho precisa entrar de novo na conta'));
      default:
        _ready.completeError(const ConnectAuthException('o aparelho não provou ser da sua conta'));
    }
  }

  String? _theirs;

  static Future<ConnectLink> open(ConnectDevice d, {required String key, required ConnectInfo me}) async {
    final uri = Uri(scheme: 'ws', host: d.host, port: d.port, path: '/connect', queryParameters: {'cid': me.id, 'cn': me.name});
    final ws = await WebSocket.connect(uri.toString()).timeout(const Duration(seconds: 6));
    ws.pingInterval = const Duration(seconds: 8);
    final link = ConnectLink._(d, ws, key);
    try {
      await link._ready.future.timeout(const Duration(seconds: 8));
    } catch (_) {
      await link.close();
      rethrow;
    }
    return link;
  }

  void cmd(String c, [Map<String, dynamic> args = const {}]) {
    if (_ws.readyState == WebSocket.open) _ws.add(jsonEncode({'t': 'cmd', 'c': c, ...args}));
  }

  Future<void> close() async {
    try {
      await _ws.close();
    } catch (_) {}
  }
}

/// Letra para a tela do knob (Connect `lite`): a linha cantada em [pos], as duas
/// seguintes e quando a próxima começa (`t2`, ms no tempo da música), para a
/// tela trocar sozinha na hora certa. Mesma regra da tela de letra do app.
Map<String, dynamic> lyricsAt(Lyrics? l, Duration pos) {
  if (l == null || l.lines.isEmpty) return {'lyr': 'none'};
  if (!l.synced) return {'lyr': 'plain'};
  final at = pos + l.offset;
  var i = -1;
  for (var j = 0; j < l.lines.length; j++) {
    if ((l.lines[j].start ?? Duration.zero) <= at) i = j;
  }
  String line(int k) => k >= 0 && k < l.lines.length ? l.lines[k].text : '';
  final next = i + 1 < l.lines.length ? l.lines[i + 1].start : null;
  return {
    'lyr': 'sync',
    'ly': line(i),
    'ly2': line(i + 1),
    'ly3': line(i + 2),
    if (next != null) 't2': (next - l.offset).inMilliseconds,
  };
}

/// Estado para uma tela `lite` (Connect ou tela do carro): só o que ela desenha.
/// [lyrics] é a letra da música atual (null ou carregando: `lyr` = `wait`).
/// `hora`: hora local em segundos desde 1970, para o relógio da tela parada.
/// `aj`: as escolhas de Personalizar a tela (ver screen_prefs.dart).
/// `mk`: a música tem o + (1) ou o − (-1) do aleatório smart, para o menu rápido da tela.
Map<String, dynamic> liteState(PlayerState s, AsyncValue<Lyrics?>? lyrics,
    {Map<String, int> prefs = const {}, SmartMarks? marks}) {
  final song = s.current?.song;
  final now = DateTime.now();
  return {
    't': 'state',
    'hora': now.millisecondsSinceEpoch ~/ 1000 + now.timeZoneOffset.inSeconds,
    'pl': s.playing,
    'pos': s.position.inMilliseconds,
    'dur': s.duration.inMilliseconds,
    'vol': s.volume,
    'ti': song?.title ?? '',
    'ar': song?.displayArtist ?? '',
    ...(lyrics == null || lyrics.isLoading ? const {'lyr': 'wait'} : lyricsAt(lyrics.value, s.position)),
    if (prefs.isNotEmpty) 'aj': prefs,
    if (song != null && marks != null) 'mk': marks.isMore(song.id) ? 1 : (marks.isNever(song.id) ? -1 : 0),
  };
}

/// Barras do "Sem letra" na tela do knob: enquanto mostra as barras, a tela pede o
/// espectro (cmd `vz`) a cada segundo, e o app manda a cada [spectrumEvery] por
/// [spectrumFor] depois do pedido. Pedido, e não sempre: com o menu aberto a tela não
/// lê a USB, e o que chega a mais corta as linhas.
const spectrumFor = Duration(milliseconds: 1500);
const spectrumEvery = Duration(milliseconds: 100);

/// Com o disco de vinil na mão (no app ou no toca-discos da tela), a posição é a da
/// agulha: o motor só volta a contar a dele quando o disco é solto.
PlayerState withScrub(Ref ref, PlayerState s) {
  final at = ref.read(vinylScrubProvider);
  return at == null ? s : s.copyWith(position: at);
}

/// De onde vem o espectro: o motor (os testes trocam).
final screenSpectrumProvider = Provider<String Function()>((_) => playerSpectrum);

/// A mensagem `vz` (16 faixas, "0" a "f"), ou null sem som tocando aqui: tocando em
/// outro aparelho, não há o que medir (a tela volta às barras de enfeite).
String? liteSpectrum(PlayerState s, String Function() levels) =>
    s.playing && s.remoteDevice == null ? jsonEncode({'t': 'vz', 'v': levels()}) : null;

class _Controller {
  _Controller(this.ws, this.name, {this.lite = false});
  final WebSocket ws;
  final String name;

  /// Tela pequena (ex.: ESP8266): estado enxuto com título e letra, sem a fila.
  final bool lite;

  /// Até quando mandar o espectro (cmd `vz` da tela).
  DateTime vzUntil = DateTime(0);
  void send(Map<String, dynamic> m) {
    if (ws.readyState == WebSocket.open) ws.add(jsonEncode(m));
  }
}

/// Aparelhos da mesma conta encontrados (e o servidor que deixa este ser controlado).
class ConnectNotifier extends Notifier<List<ConnectDevice>> {
  RawDatagramSocket? _udp; // porta fixa: anúncios e buscas por broadcast
  RawDatagramSocket? _udpQuery; // porta própria: respostas às nossas buscas
  HttpServer? _http;
  Timer? _timer;
  Timer? _vzTimer;
  int _gen = 0;
  String _uh = '';
  String _username = '';
  ConnectInfo? _me;
  final _controllers = <_Controller>{};
  // Letra da música atual, só enquanto há uma tela `lite` ligada.
  ProviderSubscription<AsyncValue<Lyrics?>>? _lyricsSub;
  String? _lyricsFor;
  AsyncValue<Lyrics?> _lyrics = const AsyncLoading();
  final _failures = <String, List<DateTime>>{};
  final _statusNonces = NonceGuard();
  List<InternetAddress>? _broadcasts;
  DateTime _broadcastsAt = DateTime.fromMillisecondsSinceEpoch(0);

  static const _kManual = 'connectManualDevices';

  /// Connect (tocar/controlar entre aparelhos da conta) ligado. Sem ele (ou
  /// sem servidor) só a Jam usa a rede.
  bool _connectAllowed = false;

  /// Rotas da Jam aberta neste aparelho (null = sem Jam).
  JamLanRoutes? jamRoutes;

  /// Jams anunciadas na rede local por outros aparelhos.
  final jamOffers = ValueNotifier<List<LanJamOffer>>(const []);

  /// Este aparelho (disponível depois que o Connect liga).
  ConnectInfo? get me => _me;

  @override
  List<ConnectDevice> build() {
    final session = ref.watch(sessionProvider).value;
    final enabled = ref.watch(settingsProvider.select((s) => s.connectEnabled));
    final customName = ref.watch(settingsProvider.select((s) => s.deviceName));
    final gen = ++_gen;
    ref.onDispose(_stop);
    // Sem login: só a Jam usa a rede (convidado sem conta).
    _connectAllowed = session != null && enabled && !session.isLocal;
    _username = session?.account.username ?? '';
    _uh = _userHash(_username);
    ref.listen(playerProvider, _pushState);
    // Os ajustes e as marcas do smart (o "mk") mudam sem o player mudar.
    ref.listen(settingsProvider.select((s) => s.screenPrefs), (_, _) {
      _pushState(null, ref.read(playerProvider), liteOnly: true);
    });
    ref.listen(smartMarksProvider, (_, _) => _pushState(null, ref.read(playerProvider), liteOnly: true));
    ref.listen(settingsProvider.select((s) => screenSkinMessage(activeScreenSkin(s))), (_, line) => _pushSkin(line));
    Future.microtask(() => _start(gen, customName));
    return _connectAllowed ? _manualDevices() : const [];
  }

  Future<void> _start(int gen, String? customName) async {
    final name = (customName == null || customName.trim().isEmpty) ? await systemDeviceName() : customName.trim();
    if (gen != _gen) return;
    _me = ConnectInfo(id: _deviceId(ref.read(prefsProvider)), name: name, platform: Platform.operatingSystem);
    try {
      HttpServer http;
      try {
        http = await HttpServer.bind(InternetAddress.anyIPv4, connectTcpPort);
      } on SocketException {
        // Outra instância no mesmo computador: qualquer porta livre (vai no anúncio).
        http = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      }
      RawDatagramSocket udp;
      try {
        udp = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          connectUdpPort,
          reuseAddress: true,
          reusePort: true,
        );
      } catch (_) {
        udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, connectUdpPort, reuseAddress: true);
      }
      final query = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      if (gen != _gen) {
        await http.close(force: true);
        udp.close();
        query.close();
        return;
      }
      _http = http;
      _udp = udp..broadcastEnabled = true;
      _udpQuery = query..broadcastEnabled = true;
      http.listen(_onRequest, onError: (_) {});
      udp.listen((e) => _onDatagram(udp, e), onError: (_) {});
      query.listen((e) => _onDatagram(query, e), onError: (_) {});
      await _announce();
      await refresh();
      _timer = Timer.periodic(const Duration(seconds: 15), (_) {
        _announce();
        _pollManual();
        _prune();
      });
    } catch (e) {
      debugPrint('Connect indisponível: $e');
    }
  }

  void _stop() {
    _gen++;
    _timer?.cancel();
    _timer = null;
    _vzTimer?.cancel();
    _vzTimer = null;
    final udp = _udp;
    if (udp != null && _me != null) {
      _sendBroadcast(udp, {'t': 'b'});
    }
    udp?.close();
    _udpQuery?.close();
    _http?.close(force: true);
    _udp = null;
    _udpQuery = null;
    _http = null;
    for (final c in _controllers) {
      c.ws.close();
    }
    _controllers.clear();
    // A assinatura da letra morre junto com o build; a próxima tela assina de novo.
    _lyricsSub = null;
    _lyricsFor = null;
  }

  // ---- Descoberta ----

  Map<String, dynamic> _announcement() => {
    'bk': 1,
    't': 'a',
    'id': _me!.id,
    'n': _me!.name,
    'p': _me!.platform,
    'port': _http?.port ?? connectTcpPort,
    'uh': _uh,
  };

  Future<List<InternetAddress>> _broadcastAddresses() async {
    if (_broadcasts != null && DateTime.now().difference(_broadcastsAt) < const Duration(minutes: 1)) {
      return _broadcasts!;
    }
    final out = <InternetAddress>[InternetAddress('255.255.255.255')];
    try {
      for (final nic in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (final a in nic.addresses) {
          final b = a.rawAddress;
          if (a.isLoopback || a.isLinkLocal || b.length != 4) continue;
          // Sem a máscara no Dart: supõe /24, o comum em casa.
          out.add(InternetAddress.fromRawAddress(Uint8List.fromList([b[0], b[1], b[2], 255])));
        }
      }
    } catch (_) {}
    _broadcastsAt = DateTime.now();
    return _broadcasts = out;
  }

  Future<void> _sendBroadcast(RawDatagramSocket socket, Map<String, dynamic> extra) async {
    final me = _me;
    if (me == null) return;
    final data = utf8.encode(jsonEncode({..._announcement(), ...extra}));
    for (final addr in await _broadcastAddresses()) {
      try {
        socket.send(data, addr, connectUdpPort);
      } catch (_) {}
    }
  }

  Future<void> _announce() async {
    final udp = _udp;
    if (udp != null && _connectAllowed) await _sendBroadcast(udp, {});
    await announceJam();
  }

  /// Porta em que a Festa atende (a mesma do anúncio por UDP).
  int get jamPort => _http?.port ?? connectTcpPort;

  Map<String, dynamic>? _jamAnnouncement() {
    final j = jamRoutes;
    final me = _me;
    if (j == null || me == null) return null;
    return {'bk': 1, 't': 'j', 'id': me.id, 'jid': j.jamId, 'n': j.jamName, 'port': _http?.port ?? connectTcpPort};
  }

  /// Anuncia a Jam aberta agora (o dono chama ao abrir e de tempos em tempos).
  Future<void> announceJam() async {
    final udp = _udp;
    final a = _jamAnnouncement();
    if (udp == null || a == null) return;
    final data = utf8.encode(jsonEncode(a));
    for (final addr in await _broadcastAddresses()) {
      try {
        udp.send(data, addr, connectUdpPort);
      } catch (_) {}
    }
  }

  void _upsertJam(Map<String, dynamic> m, String host) {
    final id = m['id'], jid = m['jid'], port = m['port'];
    if (id is! String || jid is! String || port is! int) return;
    final offer = LanJamOffer(
      deviceId: id,
      jamId: jid,
      name: m['n'] is String ? m['n'] as String : '?',
      host: host,
      port: port,
      seen: DateTime.now(),
    );
    jamOffers.value = [...jamOffers.value.where((o) => o.deviceId != id), offer];
  }

  /// Procura aparelhos agora (abre a lista) e confere os adicionados pelo endereço.
  Future<void> refresh() async {
    final q = _udpQuery;
    if (q != null) await _sendBroadcast(q, {'t': 'q'});
    await _pollManual();
  }

  void _onDatagram(RawDatagramSocket socket, RawSocketEvent e) {
    if (e != RawSocketEvent.read) return;
    final dg = socket.receive();
    final me = _me;
    if (dg == null || me == null) return;
    Map<String, dynamic> m;
    try {
      final j = jsonDecode(utf8.decode(dg.data));
      if (j is! Map || j['bk'] != 1) return;
      m = Map<String, dynamic>.from(j);
    } catch (_) {
      return;
    }
    if (m['id'] == me.id) return;
    // Jam: anúncios e buscas valem para qualquer conta.
    if (m['t'] == 'j') {
      _upsertJam(m, dg.address.address);
      return;
    }
    if (m['t'] == 'q') {
      final jam = _jamAnnouncement();
      if (jam != null) {
        try {
          _udp?.send(utf8.encode(jsonEncode(jam)), dg.address, dg.port);
        } catch (_) {}
      }
    }
    if (m['uh'] != _uh || !_connectAllowed) return;
    switch (m['t']) {
      case 'q':
        // Resposta direta a quem perguntou (na porta de onde veio a busca).
        try {
          _udp?.send(utf8.encode(jsonEncode(_announcement())), dg.address, dg.port);
        } catch (_) {}
        _upsert(m, dg.address.address);
      case 'a':
        _upsert(m, dg.address.address);
      case 'b':
        state = [
          for (final d in state)
            if (d.id != m['id']) d else if (d.manual) d.copyWith(seen: DateTime.fromMillisecondsSinceEpoch(0)),
        ];
    }
  }

  void _upsert(Map<String, dynamic> m, String host) {
    final id = m['id'];
    final port = m['port'];
    if (id is! String || port is! int) return;
    final name = m['n'] is String ? m['n'] as String : '?';
    final platform = m['p'] is String ? m['p'] as String : '';
    final now = DateTime.now();
    final i = state.indexWhere((d) => d.id == id);
    if (i < 0) {
      state = [...state, ConnectDevice(id: id, name: name, platform: platform, host: host, port: port, seen: now)];
    } else {
      final list = List.of(state);
      list[i] = list[i].copyWith(name: name, platform: platform, host: host, port: port, seen: now);
      state = list;
    }
  }

  void _prune() {
    final now = DateTime.now();
    final jams = jamOffers.value.where((o) => now.difference(o.seen) < const Duration(seconds: 25)).toList();
    if (jams.length != jamOffers.value.length) jamOffers.value = jams;
    final keep = state.where((d) => d.manual || now.difference(d.seen) < _deviceTtl).toList();
    if (keep.length != state.length) state = keep;
  }

  // ---- Aparelhos adicionados pelo endereço (ex.: Tailscale) ----

  List<ConnectDevice> _manualDevices() {
    final raw = ref.read(prefsProvider).getStringList(_kManual) ?? const [];
    final out = <ConnectDevice>[];
    for (final e in raw) {
      try {
        final j = Map<String, dynamic>.from(jsonDecode(e) as Map);
        out.add(
          ConnectDevice(
            id: j['id'] as String,
            name: j['n'] as String? ?? '?',
            platform: j['p'] as String? ?? '',
            host: j['h'] as String,
            port: j['port'] as int,
            seen: DateTime.fromMillisecondsSinceEpoch(0),
            manual: true,
          ),
        );
      } catch (_) {}
    }
    return out;
  }

  Future<void> _saveManual() => ref.read(prefsProvider).setStringList(_kManual, [
    for (final d in state.where((d) => d.manual))
      jsonEncode({'id': d.id, 'n': d.name, 'p': d.platform, 'h': d.host, 'port': d.port}),
  ]);

  static (String, int)? _parseAddress(String text) {
    var t = text.trim();
    t = t.replaceFirst(RegExp(r'^[a-z]+://'), '');
    t = t.split('/').first;
    if (t.isEmpty) return null;
    final i = t.lastIndexOf(':');
    if (i > 0 && !t.substring(0, i).contains(':')) {
      final port = int.tryParse(t.substring(i + 1));
      if (port == null) return null;
      return (t.substring(0, i), port);
    }
    return (t, connectTcpPort);
  }

  static Future<Map<String, dynamic>?> _info(String host, int port) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final req = await client.getUrl(Uri(scheme: 'http', host: host, port: port, path: '/info'));
      final res = await req.close().timeout(const Duration(seconds: 3));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(await utf8.decodeStream(res));
      return j is Map && j['bk'] == 1 ? Map<String, dynamic>.from(j) : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Adiciona pelo endereço (host ou host:porta). Devolve o aparelho, ou null
  /// se não achou um BKmasterplayer da mesma conta lá.
  Future<ConnectDevice?> addManual(String text) async {
    final parsed = _parseAddress(text);
    if (parsed == null) return null;
    final (host, port) = parsed;
    final info = await _info(host, port);
    if (info == null || info['uh'] != _uh || info['id'] is! String || info['id'] == _me?.id) return null;
    final d = ConnectDevice(
      id: info['id'] as String,
      name: info['n'] is String ? info['n'] as String : host,
      platform: info['p'] is String ? info['p'] as String : '',
      host: host,
      port: port,
      seen: DateTime.now(),
      manual: true,
    );
    state = [...state.where((x) => x.id != d.id), d];
    await _saveManual();
    return d;
  }

  Future<void> removeManual(String id) async {
    state = state.where((d) => d.id != id).toList();
    await _saveManual();
  }

  Future<void> _pollManual() async {
    for (final d in state.where((d) => d.manual).toList()) {
      final info = await _info(d.host, d.port);
      if (info != null && info['id'] == d.id) {
        final i = state.indexWhere((x) => x.id == d.id);
        if (i >= 0) {
          final list = List.of(state);
          list[i] = list[i].copyWith(name: info['n'] is String ? info['n'] as String : null, seen: DateTime.now());
          state = list;
        }
      }
    }
  }

  /// Chave do Connect desta conta (null = entrou antes do Connect protegido).
  String? get connectKey => ref.read(sessionProvider).value?.provider.connectKey;

  /// O que [d] está tocando (null = não respondeu). O pedido leva só uma prova
  /// com hora e desafio novos (nunca o token do servidor).
  Future<DeviceStatus?> status(ConnectDevice d) async {
    final key = connectKey;
    if (key == null) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final ts = '${DateTime.now().millisecondsSinceEpoch ~/ 1000}';
      final n = connectNonce();
      final uri = Uri(
        scheme: 'http',
        host: d.host,
        port: d.port,
        path: '/status',
        queryParameters: {'ts': ts, 'n': n, 'h': connectProof(key, 'status', [ts, n])},
      );
      final res = await (await client.getUrl(uri)).close().timeout(const Duration(seconds: 4));
      if (res.statusCode == 403) {
        final j = jsonDecode(await utf8.decodeStream(res));
        return j is Map && j['error'] == 'relogin' ? const DeviceStatus(playing: false, needsLogin: true) : null;
      }
      if (res.statusCode != 200) return null;
      final j = jsonDecode(await utf8.decodeStream(res));
      if (j is! Map) return null;
      return DeviceStatus(playing: j['playing'] == true, title: j['title'] as String?, artist: j['artist'] as String?);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  // ---- Servidor: outros aparelhos controlando este ----

  bool _blocked(String ip) {
    final now = DateTime.now();
    final list = _failures[ip]?..removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
    return (list?.length ?? 0) >= 8;
  }

  Future<void> _json(HttpRequest req, Object body, [int status = 200]) async {
    req.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await req.response.close();
  }

  Future<void> _onRequest(HttpRequest req) async {
    try {
      final path = req.uri.path;
      if (_me == null) return _json(req, {'error': 'starting'}, 503);
      if (path == '/info') return _json(req, _announcement());
      // Jam: sem login do servidor; quem entra é aprovado pelo dono.
      if (path == '/jam' && WebSocketTransformer.isUpgradeRequest(req)) {
        final routes = jamRoutes;
        if (routes == null) return _json(req, {'error': 'no jam'}, 404);
        final ip = req.connectionInfo?.remoteAddress.address ?? '?';
        routes.handleSocket(await WebSocketTransformer.upgrade(req), ip);
        return;
      }
      if (path == '/jam/upload') {
        final routes = jamRoutes;
        if (routes == null) return _json(req, {'error': 'no jam'}, 404);
        return routes.handleUpload(req);
      }
      if (!_connectAllowed) return _json(req, {'error': 'connect off'}, 403);
      final ip = req.connectionInfo?.remoteAddress.address ?? '?';
      if (_blocked(ip)) return _json(req, {'error': 'too many attempts'}, 429);
      final key = connectKey;
      if (path == '/status') {
        if (key == null) return _json(req, {'error': 'relogin'}, 403);
        final q = req.uri.queryParameters;
        final ts = int.tryParse(q['ts'] ?? ''), n = q['n'], h = q['h'];
        // Prova primeiro: só pedido de quem tem a chave ocupa a lista de desafios vistos.
        if (ts == null || n == null || h == null || !sameDigest(h, connectProof(key, 'status', ['$ts', n])) || !_statusNonces.fresh(n, ts)) {
          (_failures[ip] ??= []).add(DateTime.now());
          return _json(req, {'error': 'unauthorized'}, 401);
        }
        // Controlando outro aparelho (ou ouvindo uma Festa), o som não sai
        // daqui: não conta como "tocando", senão quem escolhe este aparelho
        // só passa a controlá-lo em vez de mandar a música.
        if (ref.read(playerProvider.notifier).isRemote) return _json(req, {'playing': false});
        final s = ref.read(playerProvider);
        final song = s.current?.song;
        return _json(req, {'playing': s.playing, 'title': song?.title, 'artist': song?.displayArtist});
      }
      if (path == '/connect' && WebSocketTransformer.isUpgradeRequest(req)) {
        final ws = await WebSocketTransformer.upgrade(req);
        ws.pingInterval = const Duration(seconds: 8);
        await _handshake(ws, key, ip, req.uri.queryParameters['cn'] ?? '?', lite: req.uri.queryParameters['lite'] == '1');
        return;
      }
      return _json(req, {'error': 'not found'}, 404);
    } catch (e) {
      debugPrint('Connect: $e');
      try {
        await _json(req, {'error': 'internal'}, 500);
      } catch (_) {}
    }
  }

  Future<void> _handshake(WebSocket ws, String? key, String ip, String name, {bool lite = false}) async {
    if (key == null) {
      ws.add(jsonEncode({'t': 'error', 'e': 'relogin'}));
      await ws.close();
      return;
    }
    final ok = await acceptConnectHandshake(ws, key);
    if (ok == null) {
      (_failures[ip] ??= []).add(DateTime.now());
      await ws.close();
      return;
    }
    _attach(ws, ok.$1, name, ok.$2, lite: lite);
  }

  void _attach(WebSocket ws, StreamSubscription<dynamic> sub, String name, String proof, {bool lite = false}) {
    final me = _me!;
    // Se este aparelho controlava outro, volta a ser quem toca antes de
    // mandar o estado (ver PlayerController.becameTarget). Uma tela `lite` só
    // mostra e controla o que já toca: não puxa a música para cá.
    if (!lite) ref.read(playerProvider.notifier).becameTarget();
    final c = _Controller(ws, name, lite: lite);
    _controllers.add(c);
    final s = ref.read(playerProvider);
    c.send({'t': 'hello', 'id': me.id, 'n': me.name, 'p': me.platform, 'h': proof});
    if (lite) {
      _watchLyrics(s);
      c.send(_liteMessage(s));
      // A tela só guarda o arquivo atual: manda a cada vez que ela liga.
      c.ws.add(screenSkinMessage(activeScreenSkin(ref.read(settingsProvider))));
    } else {
      c.send(_queueMessage(s));
      c.send(_stateMessage(s));
    }
    sub
      ..onData((d) => _onCommand(d, c))
      ..onDone(() => _controllers.remove(c))
      ..onError((_) {
        _controllers.remove(c);
        sub.cancel();
      });
  }

  Map<String, dynamic> _queueMessage(PlayerState s) => {
    't': 'queue',
    'items': [
      for (final q in s.queue) {'u': q.uid, 's': q.song.toJson()},
    ],
  };

  Map<String, dynamic> _stateMessage(PlayerState s) {
    final cur = s.current;
    final ins = cur == null ? null : s.insights[cur.uid];
    final mix = s.mix;
    return {
      't': 'state',
      'i': s.index,
      'pl': s.playing,
      'bf': s.buffering,
      'pos': s.position.inMilliseconds,
      'dur': s.duration.inMilliseconds,
      'vol': s.volume,
      'rep': s.repeat.name,
      'sh': s.shuffle,
      'rad': s.radio,
      'sm': s.smart,
      if (mix != null)
        'mix': {'s': mix.summary, 'st': mix.style, 'ms': max(0, mix.until.difference(DateTime.now()).inMilliseconds)},
      if (s.plannedMix != null) 'pm': s.plannedMix,
      'ps': s.plannedSynced,
      if (ins != null) 'ins': {'bpm': ins.bpm, 'key': ins.key, 'cam': ins.camelot, 'rel': ins.reliable},
    };
  }

  Map<String, dynamic> _liteMessage(PlayerState s) {
    final song = s.current?.song;
    final prefs = ref.read(settingsProvider).screenPrefs;
    return liteState(withScrub(ref, s), song != null && _lyricsFor == song.id ? _lyrics : null,
        prefs: prefs, marks: ref.read(smartMarksProvider));
  }

  /// Mantém a letra da música atual carregada enquanto houver tela `lite`.
  void _watchLyrics(PlayerState s) {
    final song = _controllers.any((c) => c.lite) ? s.current?.song : null;
    if (song?.id == _lyricsFor) return;
    _lyricsSub?.close();
    _lyricsSub = null;
    _lyricsFor = song?.id;
    _lyrics = const AsyncLoading();
    if (song == null) return;
    _lyricsSub = ref.listen(lyricsProvider(song), (_, l) {
      _lyrics = l;
      if (!l.isLoading) _pushState(null, ref.read(playerProvider), liteOnly: true);
    }, fireImmediately: true);
  }

  void _pushState(PlayerState? prev, PlayerState next, {bool liteOnly = false}) {
    if (_controllers.isEmpty) return;
    _watchLyrics(next);
    final queueChanged = !identical(prev?.queue, next.queue);
    String? queue, st, lite;
    for (final c in _controllers.toList()) {
      if (c.ws.readyState != WebSocket.open) continue;
      if (c.lite) {
        c.ws.add(lite ??= jsonEncode(_liteMessage(next)));
        continue;
      }
      if (liteOnly) continue;
      if (queueChanged) c.ws.add(queue ??= jsonEncode(_queueMessage(next)));
      c.ws.add(st ??= jsonEncode(_stateMessage(next)));
    }
  }

  /// O arquivo de personalização escolhido (ou null) para as telas `lite` ligadas.
  void _pushSkin(String line) {
    for (final c in _controllers) {
      if (c.lite && c.ws.readyState == WebSocket.open) c.ws.add(line);
    }
  }

  /// O espectro para as telas que pediram; sem nenhuma, o timer para.
  void _pushSpectrum() {
    final now = DateTime.now();
    final want = [
      for (final c in _controllers)
        if (c.lite && c.vzUntil.isAfter(now) && c.ws.readyState == WebSocket.open) c,
    ];
    if (want.isEmpty) {
      _vzTimer?.cancel();
      _vzTimer = null;
      return;
    }
    final line = liteSpectrum(ref.read(playerProvider), ref.read(screenSpectrumProvider));
    if (line == null) return;
    for (final c in want) {
      c.ws.add(line);
    }
  }

  void _onCommand(dynamic data, _Controller from) {
    if (data is! String) return;
    Map<String, dynamic> m;
    try {
      final j = jsonDecode(data);
      if (j is! Map || j['t'] != 'cmd') return;
      m = Map<String, dynamic>.from(j);
    } catch (_) {
      return;
    }
    if (m['c'] == 'vz') {
      if (!from.lite) return;
      from.vzUntil = DateTime.now().add(spectrumFor);
      _vzTimer ??= Timer.periodic(spectrumEvery, (_) => _pushSpectrum());
      return;
    }
    if (onScreenCommand(ref, m)) return; // tela com knob: menu e ajustes
    final p = ref.read(playerProvider.notifier);
    List<Song> songs() => [
      for (final e in (m['songs'] as List? ?? const []))
        if (e is Map) Song.fromJson(Map<String, dynamic>.from(e)),
    ];
    int n(String k) => (m[k] as num?)?.toInt() ?? 0;
    switch (m['c']) {
      case 'toggle':
        p.toggle();
      case 'play':
        p.play();
      case 'pause':
        p.pause();
      case 'stop':
        p.stop();
      case 'next':
        p.next();
      case 'previous':
        p.previous();
      case 'seek':
        p.seek(Duration(milliseconds: n('ms')));
      case 'vol':
        p.setVolume((m['v'] as num?)?.toDouble() ?? 1);
      case 'jump':
        p.jumpTo(n('i'));
      case 'remove':
        p.removeAt(n('i'));
      case 'move':
        p.move(n('from'), n('to'));
      case 'clearUpcoming':
        p.clearUpcoming();
      case 'shuffle':
        p.toggleShuffle();
      case 'repeat':
        p.cycleRepeat();
      case 'radio':
        p.setRadio(m['on'] == true);
      case 'smart':
        p.setSmart(m['on'] == true);
      case 'smartStart':
        final seed = m['seed'];
        p.startSmart(seed: seed is Map ? Song.fromJson(Map<String, dynamic>.from(seed)) : null);
      case 'smartStartSaved':
        final saved = SavedSmart.fromJson(m['saved']);
        if (saved != null) p.startSmartSaved(saved);
      case 'smartMark':
        final song = m['song'];
        if (song is Map) {
          p.setSmartMark(Song.fromJson(Map<String, dynamic>.from(song)), more: m['more'] == true, on: m['on'] == true);
        }
      case 'playSongs':
        p.playSongs(songs(), start: n('start'), shuffle: m['shuffle'] == true);
      case 'enqueue':
        p.enqueue(songs());
      case 'playNext':
        p.playNext(songs());
      case 'transfer':
        unawaited(p.receiveTransfer(
          songs(),
          index: n('index'),
          position: Duration(milliseconds: n('pos')),
          play: m['play'] == true,
          shuffle: m['shuffle'] == true,
          repeat: LoopMode.values.asNameMap()[m['repeat']] ?? LoopMode.off,
          radio: m['radio'] == true,
          smart: m['smart'] == true,
        ));
    }
  }
}

final connectProvider = NotifierProvider<ConnectNotifier, List<ConnectDevice>>(ConnectNotifier.new);
