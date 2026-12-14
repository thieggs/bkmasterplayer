import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/providers.dart';
import '../data/smart_marks.dart';
import '../domain/models.dart';
import '../player/player_controller.dart';
import 'connect_service.dart';
import 'screen_prefs.dart';
import 'screen_skin.dart';

/// Tela do carro: um ESP32 com a tela da Ender 3, ligado a este celular por
/// Bluetooth LE (lado nativo em TelaBluetooth.kt; firmware em
/// github.com/thieggs/tela-ender3-bkmasterplayer). Recebe o estado do Connect
/// `lite` com a bateria do celular e manda os comandos do knob. Só Android.
enum CarScreenStatus { none, waiting, connected }

const _m = MethodChannel('bkplayer/tela');

/// Um stream só: o EventChannel tem um ouvinte do lado nativo.
final Stream<Map<String, dynamic>> _events = const EventChannel(
  'bkplayer/tela/events',
).receiveBroadcastStream().map((e) => Map<String, dynamic>.from(e as Map));

Future<T?> _call<T>(String method, [Object? arg]) async {
  try {
    return await _m.invokeMethod<T>(method, arg);
  } catch (_) {
    return null;
  }
}

class CarScreenNotifier extends Notifier<CarScreenStatus> {
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _batteryTimer;
  Timer? _vzTimer;
  DateTime _vzUntil = DateTime(0);
  int _battery = -1;
  ProviderSubscription<AsyncValue<Lyrics?>>? _lyricsSub;
  String? _lyricsFor;
  AsyncValue<Lyrics?>? _lyrics;
  final _throttle = LiteThrottle();

  @override
  CarScreenStatus build() {
    final addr = Platform.isAndroid ? ref.watch(settingsProvider.select((s) => s.carScreen)) : null;
    ref.onDispose(_stop);
    if (addr == null) return CarScreenStatus.none;
    _sub = _events.listen(_onEvent);
    ref.listen(playerProvider, (_, s) => _push(s));
    ref.listen(settingsProvider.select((s) => s.screenPrefs), (_, _) => _push(ref.read(playerProvider)));
    ref.listen(smartMarksProvider, (_, _) => _push(ref.read(playerProvider)));
    ref.listen(settingsProvider.select((s) => screenSkinMessage(activeScreenSkin(s))), (_, _) => _sendSkin());
    unawaited(_call<void>('connect', addr));
    return CarScreenStatus.waiting;
  }

  void _stop() {
    _sub?.cancel();
    _sub = null;
    _batteryTimer?.cancel();
    _vzTimer?.cancel();
    _vzTimer = null;
    _lyricsSub?.close();
    _lyricsSub = null;
    _lyricsFor = null;
    if (Platform.isAndroid) unawaited(_call<void>('disconnect'));
  }

  void _onEvent(Map<String, dynamic> e) {
    switch (e['e']) {
      case 'up':
        state = CarScreenStatus.connected;
        _throttle.reset();
        _batteryTimer?.cancel();
        _batteryTimer = Timer.periodic(const Duration(minutes: 1), (_) => _readBattery());
        unawaited(_readBattery());
        _push(ref.read(playerProvider));
        _sendSkin();
      case 'down':
        state = CarScreenStatus.waiting;
        _batteryTimer?.cancel();
        _vzTimer?.cancel();
        _vzTimer = null;
      case 'line':
        _onLine(e['s'] as String? ?? '');
    }
  }

  Future<void> _readBattery() async {
    final b = await _call<int>('battery') ?? -1;
    if (!ref.mounted || b == _battery) return;
    _battery = b;
    _push(ref.read(playerProvider));
  }

  void _onLine(String line) {
    final c = carScreenCommand(line);
    if (c == null) return;
    final p = ref.read(playerProvider.notifier);
    switch (c.$1) {
      case 'oi': // a tela ligou sem estado: manda de novo
        _throttle.reset();
        _push(ref.read(playerProvider));
        _sendSkin();
      case 'toggle':
        p.toggle();
      case 'next':
        p.next();
      case 'previous':
        p.previous();
      case 'vol':
        p.setVolume(c.$2! as double);
      case 'seek':
        p.seek(Duration(milliseconds: c.$2! as int));
      case 'menu' || 'ajustes' || 'marca' || 'disco':
        onScreenCommand(ref, c.$2! as Map);
      case 'vz': // a tela mostra as barras do "Sem letra" (ver spectrumFor)
        _vzUntil = DateTime.now().add(spectrumFor);
        _vzTimer ??= Timer.periodic(spectrumEvery, (_) => _pushSpectrum());
    }
  }

  /// Fila própria no lado nativo, atrás do estado e do arquivo: só o último vale.
  void _pushSpectrum() {
    if (!ref.mounted || state != CarScreenStatus.connected || DateTime.now().isAfter(_vzUntil)) {
      _vzTimer?.cancel();
      _vzTimer = null;
      return;
    }
    final line = liteSpectrum(ref.read(playerProvider), ref.read(screenSpectrumProvider));
    if (line != null) unawaited(_call<void>('vz', line));
  }

  void _push(PlayerState s) {
    if (!ref.mounted || state != CarScreenStatus.connected) return;
    _watchLyrics(s);
    final song = s.current?.song;
    final prefs = ref.read(settingsProvider).screenPrefs;
    final m = liteState(withScrub(ref, s), song != null && song.id == _lyricsFor ? _lyrics : null,
        prefs: prefs, marks: ref.read(smartMarksProvider));
    if (_battery >= 0) m['bat'] = _battery;
    if (_throttle.due(m, DateTime.now())) unawaited(_call<void>('send', jsonEncode(m)));
  }

  /// O arquivo de personalização (a tela só guarda o atual). Fila própria no lado nativo:
  /// o próximo estado não o substitui.
  void _sendSkin() {
    if (!ref.mounted || state != CarScreenStatus.connected) return;
    unawaited(_call<void>('skin', screenSkinMessage(activeScreenSkin(ref.read(settingsProvider)))));
  }

  /// Letra da música atual, só com a tela ligada.
  void _watchLyrics(PlayerState s) {
    final song = s.current?.song;
    if (song?.id == _lyricsFor) return;
    _lyricsSub?.close();
    _lyricsSub = null;
    _lyricsFor = song?.id;
    _lyrics = null;
    if (song == null) return;
    _lyricsSub = ref.listen(lyricsProvider(song), (_, l) {
      _lyrics = l;
      if (!l.isLoading) _push(ref.read(playerProvider));
    }, fireImmediately: true);
  }
}

final carScreenProvider = NotifierProvider<CarScreenNotifier, CarScreenStatus>(CarScreenNotifier.new);

/// Linha da tela do carro → comando. Só os do knob e os de Personalizar a tela
/// (`menu` e `ajustes`, com a mensagem inteira): a tela não passa pelo login do
/// Connect, então não pode, por exemplo, trocar a fila.
(String, Object?)? carScreenCommand(String line) {
  Object? j;
  try {
    j = jsonDecode(line);
  } catch (_) {
    return null;
  }
  if (j is! Map) return null;
  if (j['t'] == 'oi') return ('oi', null);
  if (j['t'] != 'cmd') return null;
  final c = j['c'];
  if (c == 'vol') {
    final v = j['v'];
    return v is num ? ('vol', v.toDouble().clamp(0.0, 1.0)) : null;
  }
  if (c == 'seek') {
    final ms = j['ms'];
    return ms is num && ms >= 0 ? ('seek', ms.toInt()) : null;
  }
  if (c == 'menu' || c == 'ajustes' || c == 'marca' || c == 'disco') return (c as String, j);
  return c is String && const {'toggle', 'next', 'previous', 'vz'}.contains(c) ? (c, null) : null;
}

/// Quando mandar o estado à tela do carro. O player avisa a posição 4 vezes por
/// segundo, e a tela anda o relógio sozinha: só manda quando muda outra coisa
/// (música, pausa, linha da letra, bateria…), quando a posição pula, ou a cada
/// 15 s para acertar o relógio. A `hora` muda todo segundo e não conta.
class LiteThrottle {
  String? _key;
  int _pos = 0;
  bool _playing = false;
  DateTime _at = DateTime.fromMillisecondsSinceEpoch(0);

  void reset() => _key = null;

  bool due(Map<String, dynamic> m, DateTime now) {
    final key = jsonEncode({...m}..remove('pos')..remove('hora'));
    final pos = m['pos'] as int;
    final elapsed = now.difference(_at).inMilliseconds;
    final expected = _playing ? _pos + elapsed : _pos;
    if (key == _key && (pos - expected).abs() < 1000 && elapsed < 15000) return false;
    _key = key;
    _pos = pos;
    _playing = m['pl'] == true;
    _at = now;
    return true;
  }
}

/// Telas achadas pela busca (endereço e nome).
Stream<(String, String)> get carScreensFound => _events
    .where((e) => e['e'] == 'found')
    .map((e) => (e['addr'] as String, e['name'] as String? ?? 'Tela BK'));

/// Pede as permissões e começa a procurar. false: sem permissão ou Bluetooth desligado.
Future<bool> startCarScreenScan() async {
  var sdk = 33;
  try {
    sdk = await const MethodChannel('bkplayer/system').invokeMethod<int>('sdkInt') ?? 33;
  } catch (_) {}
  final r = await [
    if (sdk >= 31) ...[Permission.bluetoothScan, Permission.bluetoothConnect],
    // Sem a flag neverForLocation no manifesto, o Android esconde os
    // resultados da busca sem a localização.
    Permission.locationWhenInUse,
  ].request();
  if (!r.values.every((s) => s.isGranted)) return false;
  try {
    await _m.invokeMethod<void>('scan');
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> stopCarScreenScan() => _call<void>('stopScan');
