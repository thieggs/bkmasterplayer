import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player_musica/connect/screen_disc.dart';
import 'package:player_musica/core/providers.dart';
import 'package:player_musica/data/ui_prefs.dart';
import 'package:player_musica/domain/models.dart';
import 'package:player_musica/player/player_controller.dart';
import 'package:player_musica/ui/player/vinyl_disc.dart';

class _Player extends PlayerController {
  _Player(this.playing);
  final bool playing;
  final calls = <String>[];
  double topSpeed = 0;

  @override
  PlayerState build() => PlayerState(
    queue: const [QueueItem('q1', Song(id: 's1', title: 'Música', artist: 'Artista', duration: Duration(minutes: 3)))],
    index: 0,
    playing: playing,
    position: const Duration(seconds: 42),
    duration: const Duration(minutes: 3),
  );

  @override
  void vinyl(double? speed, {double maxSpeed = 0}) {
    if (speed == null) calls.add('solta');
    if (speed != null && speed > topSpeed) topSpeed = speed;
  }

  @override
  void prepareVinyl(double memorySeconds) => calls.add('memória');
  @override
  void seek(Duration to) => calls.add('seek ${to.inMilliseconds}');
  @override
  void play() => calls.add('play');
}

class _Prefs extends UiPrefsNotifier {
  @override
  UiPrefs build() => const UiPrefs();
}

(ProviderContainer, _Player) _sobe({required bool playing}) {
  final player = _Player(playing);
  final c = ProviderContainer(overrides: [
    playerProvider.overrideWith(() => player),
    uiPrefsProvider.overrideWith(_Prefs.new),
  ]);
  addTearDown(c.dispose);
  c.read(playerProvider);
  return (c, player);
}

void main() {
  test('girar rápido acelera a agulha; parado, o disco desliza e a música segue de onde ele parou', () async {
    final (c, p) = _sobe(playing: true);
    final disc = c.read(screenDiscProvider);
    disc.open();
    expect(p.calls, ['memória']);
    disc.turn(10, 100); // meia volta (0,9 s de música) em 0,1 s
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(p.topSpeed, greaterThan(3.5)); // 9× suavizado
    expect(c.read(vinylScrubProvider), greaterThan(const Duration(seconds: 42)));
    await Future<void>.delayed(const Duration(seconds: 2)); // soltou: desliza até 1× e assenta
    expect(p.calls.length, 4, reason: '${p.calls}');
    final at = int.parse(p.calls[1].split(' ')[1]);
    expect(at, greaterThan(42000 + 900));
    expect(p.calls.sublist(2), ['solta', 'play']);
    expect(c.read(vinylScrubProvider), isNull);
  });

  test('pausado: sem agulha, a música só vai até onde o knob levou', () async {
    final (c, p) = _sobe(playing: false);
    final disc = c.read(screenDiscProvider);
    disc.turn(20, 100); // uma volta = 1,8 s
    disc.turn(-5, 100);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(p.calls, ['seek ${42000 + 1800 - 450}']);
    expect(p.topSpeed, 0);
  });
}
