import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../data/ui_prefs.dart';
import '../player/player_controller.dart';
import '../ui/player/vinyl_disc.dart';

/// Toca-discos da tela com knob: o knob gira o disco do player, como o dedo no
/// disco de vinil da tela tocando agora ([VinylDisc]), com os mesmos ajustes.
/// Girar é a mão no disco: a velocidade do knob vira a da agulha, com o tom
/// junto. O knob não sente a mão parada, então parar de girar é soltar: o disco
/// desliza até a velocidade normal e a música segue de onde ele parou.
/// Sem o som da agulha (ajuste desligado, pausado ou tocando em outro aparelho),
/// a música só vai até onde o disco parou.
class ScreenDisc {
  ScreenDisc(this.ref);
  final Ref ref;

  /// Tecs numa volta do knob (o da Ender 3 tem 20): uma volta do knob, uma do disco.
  static const ticksPerTurn = 20;

  /// Sem tec novo por isto, o disco é solto.
  static const releaseAfter = Duration(milliseconds: 300);
  static const _every = Duration(milliseconds: 20);

  Timer? _pump;
  final _clock = Stopwatch()..start();
  bool _busy = false;
  bool _needle = false;
  bool _wasPlaying = false;
  bool _gliding = false;
  Duration _to = Duration.zero;
  Duration _movedAt = Duration.zero;
  Duration _tickAt = Duration.zero;
  double _speed = 0;
  double _glideFrom = 0;
  double _glideSpan = 0;
  Duration _glideStart = Duration.zero;

  UiPrefs get _prefs => ref.read(uiPrefsProvider);
  PlayerController get _p => ref.read(playerProvider.notifier);

  /// A tela abriu o toca-discos: o motor começa a guardar o que toca (o passado
  /// que dá para voltar girando tem que existir antes da mão chegar).
  void open() {
    if (_prefs.vinylScratchAudio) _p.prepareVinyl(_prefs.vinylMemory);
  }

  /// A tela saiu do toca-discos: solta o disco onde estiver.
  void close() {
    if (_busy) _land();
  }

  /// [ticks] tecs do knob (positivo = para frente) em [ms], medidos na tela.
  void turn(int ticks, int ms) {
    final s = ref.read(playerProvider);
    if (s.current == null || ticks == 0) return;
    if (!_busy) {
      _busy = true;
      _wasPlaying = s.playing;
      _to = s.position;
      _needle = _prefs.vinylScratchAudio && _wasPlaying && !_p.isRemote;
      _speed = 0; // a mão pega o disco parado
      _tickAt = _clock.elapsed;
      _pump = Timer.periodic(_every, (_) => _tick());
    }
    _gliding = false; // pegou de novo o disco que deslizava
    _movedAt = _clock.elapsed;
    final turns = ticks / ticksPerTurn;
    if (!_needle) {
      _move(turns);
      return;
    }
    // A agulha anda na velocidade do knob (integrada no _tick), não aos saltos dos tecs.
    final moved = turns * _prefs.vinylSecondsPerTurn;
    _speed = _speed * 0.55 + moved / (ms.clamp(20, 300) / 1000) * 0.45;
  }

  void _tick() {
    final now = _clock.elapsed;
    final dt = (now - _tickAt).inMicroseconds / 1e6;
    _tickAt = now;
    if (!_needle) {
      if (now - _movedAt > releaseAfter) _land();
      return;
    }
    if (_gliding) {
      final t = (now - _glideStart).inMicroseconds / 1e6 / _glideSpan;
      _speed = _glideFrom + (1.0 - _glideFrom) * vinylGlideCurve(_prefs.vinylGlideCurve, t);
      final ponta = _move(_speed * dt / _prefs.vinylSecondsPerTurn) && _speed != 0;
      _push();
      if (t >= 1 || ponta) _land();
      return;
    }
    if (now - _movedAt > releaseAfter) {
      final span = vinylGlideSpan(_prefs.vinylGlide, _speed);
      if (span <= 0.01) return _land();
      _gliding = true;
      _glideFrom = _speed;
      _glideSpan = span;
      _glideStart = now;
      return;
    }
    _move(_speed * dt / _prefs.vinylSecondsPerTurn);
    _push();
  }

  /// Anda [turns] voltas; true se encostou numa ponta da música.
  bool _move(double turns) {
    final turned = vinylSeek(
      from: _to,
      total: ref.read(playerProvider).duration,
      turns: turns,
      secondsPerTurn: _prefs.vinylSecondsPerTurn,
    );
    final ponta = turned.at == _to;
    _to = turned.at;
    ref.read(vinylScrubProvider.notifier).set(_to);
    return ponta;
  }

  void _push() => _p.vinyl(_speed, maxSpeed: _prefs.vinylMaxSpeed);

  /// A reprodução normal assume no ponto onde o disco parou (igual ao [VinylDisc]).
  void _land() {
    _pump?.cancel();
    _pump = null;
    _busy = false;
    _gliding = false;
    _p.seek(_to);
    if (_needle) {
      _p.vinyl(null);
      _needle = false;
    }
    if (_wasPlaying) _p.play();
    ref.read(vinylScrubProvider.notifier).set(null);
  }

  void dispose() {
    if (_busy) _land();
  }
}

final screenDiscProvider = Provider<ScreenDisc>((ref) {
  final d = ScreenDisc(ref);
  ref.onDispose(d.dispose);
  return d;
});
