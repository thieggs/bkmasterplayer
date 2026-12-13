import 'package:flutter_test/flutter_test.dart';
import 'package:player_musica/connect/connect_service.dart';
import 'package:player_musica/domain/models.dart';
import 'package:player_musica/player/player_controller.dart';

/// Letra para a tela do knob: a linha certa, as seguintes e quando trocar.
void main() {
  const letra = Lyrics(synced: true, offset: Duration(milliseconds: 500), lines: [
    LyricLine(start: Duration(seconds: 10), text: 'um'),
    LyricLine(start: Duration(seconds: 20), text: 'dois'),
    LyricLine(start: Duration(seconds: 30), text: 'tres'),
  ]);

  test('antes da primeira linha: nada cantado, a primeira vem a seguir', () {
    expect(lyricsAt(letra, const Duration(seconds: 5)), {'lyr': 'sync', 'ly': '', 'ly2': 'um', 'ly3': 'dois', 't2': 9500});
  });

  test('no meio: a linha cantada e quando a próxima começa (com o ajuste da letra)', () {
    // 19,5 s + 0,5 s de ajuste = 20 s: já é "dois".
    expect(lyricsAt(letra, const Duration(milliseconds: 19500)), {'lyr': 'sync', 'ly': 'dois', 'ly2': 'tres', 'ly3': '', 't2': 29500});
    expect(lyricsAt(letra, const Duration(milliseconds: 19499))['ly'], 'um');
  });

  test('na última linha não há próxima', () {
    expect(lyricsAt(letra, const Duration(seconds: 40)), {'lyr': 'sync', 'ly': 'tres', 'ly2': '', 'ly3': ''});
  });

  test('sem letra ou sem tempo', () {
    expect(lyricsAt(null, Duration.zero), {'lyr': 'none'});
    expect(lyricsAt(const Lyrics(synced: false, lines: [LyricLine(text: 'x')]), Duration.zero), {'lyr': 'plain'});
  });

  test('espectro só com som tocando aqui', () {
    String levels() => '0123456789abcdef';
    expect(liteSpectrum(const PlayerState(playing: true), levels), '{"t":"vz","v":"0123456789abcdef"}');
    expect(liteSpectrum(const PlayerState(), levels), isNull); // pausado
    expect(liteSpectrum(const PlayerState(playing: true, remoteDevice: 'Celular'), levels), isNull);
  });
}
