import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:player_musica/connect/screen_render.dart';

/// O editor do app desenha igual à tela: os quadros de test/fixtures/tela foram feitos pelo
/// firmware (skin.h + U8g2, testes/teste_skin.sh no repositório da tela) e cada pixel confere.
void main() {
  final fonts = decodeScreenFonts(File('assets/tela/fontes.json').readAsStringSync());
  final samples = [
    for (final a in jsonDecode(File('test/fixtures/tela/amostra.json').readAsStringSync()) as List)
      (
        a['hora'][6] as int,
        ScreenState(
          time: DateTime(a['hora'][0], a['hora'][1], a['hora'][2], a['hora'][3], a['hora'][4], a['hora'][5]),
          ms: a['ms'],
          playing: a['tocando'],
          title: a['titulo'],
          artist: a['artista'],
          line: a['frase'],
          pos: a['pos'],
          dur: a['dur'],
          vol: (a['vol'] as num).toDouble(),
          batScreen: a['batTela'],
          batPhone: a['batCel'],
          lyr: a['lyr'],
          showVolume: a['mostraVolume'],
          lyricsSize: a['letra'],
          msPerPx: a['msPorPx'],
          semLetra: a['semLetra'] ?? 0,
          vz: a['vz'] ?? '',
        ),
      ),
  ];

  test('marcadores', () {
    expect(samples.every((s) => s.$2.time.weekday % 7 == s.$1), isTrue);
    expect(
      skinText(
        '{HH}:{MM}:{SS} {H} {dia} {DIA} {d} de {mes} {dd}/{mm}/{aaaa} {pos} {dur} {rest} {vol} {bat} {cel} {x} {artista} {',
        samples[0].$2,
      ),
      '21:47:36 21 sáb sábado 12 de dez 12/12/2026 1:23 5:55 -4:32 80 80 55 {x} Queen {',
    );
  });

  test('cada quadro igual ao da tela', () {
    // Na mesma ordem do teste do firmware: o U8g2 guarda o recuo da última letra medida.
    final files = [
      ...(Directory('assets/tela/exemplos').listSync().map((f) => f.path).toList()..sort()),
      'test/fixtures/tela/casos.bktela.json',
    ];
    final t = ScreenCanvas(fonts);
    var frames = 0;
    for (final path in files) {
      final skin = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
      final images = skinImages(skin);
      expect(images.every((i) => i != null), isTrue, reason: path);
      final name = path.split('/').last.split('.').first;
      for (final which in ['relogio', 'player']) {
        if (skin[which] is! List) continue;
        for (var i = 0; i < samples.length; i++) {
          t.clear();
          drawSkin(t, skin[which], samples[i].$2, images);
          final want = File('test/fixtures/tela/$name.$which.$i.hex').readAsStringSync().trim();
          expect(screenHex(t), want, reason: '$name.$which.$i');
          frames++;
        }
      }
    }
    expect(frames, 42);
  });
}
