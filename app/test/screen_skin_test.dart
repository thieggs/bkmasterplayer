import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:player_musica/connect/screen_render.dart';
import 'package:player_musica/connect/screen_skin.dart';
import 'package:player_musica/data/settings.dart';

void main() {
  test('confere o arquivo', () {
    expect(parseScreenSkin('nada').$2, ScreenSkinError.notSkin);
    expect(parseScreenSkin('{"nome":"x"}').$2, ScreenSkinError.notSkin);
    expect(
      parseScreenSkin(
        jsonEncode({
          'bk': 1,
          'relogio': [
            {'e': 'texto', 't': 'a' * 6000},
          ],
        }),
      ).$2,
      ScreenSkinError.tooBig,
    );
    expect(parseScreenSkin('{"bk":1,"img":[{"w":8,"h":1,"b":"!!"}]}').$2, ScreenSkinError.badImage);
    expect(
      parseScreenSkin('{"bk":1,"img":[{"w":8,"h":1,"b":"AQ=="}],"relogio":[{"e":"novo"}]}').$1,
      isNotNull,
    ); // a tela pula o que não conhece
    for (final f in Directory('assets/tela/exemplos').listSync()) {
      expect(parseScreenSkin(File(f.path).readAsStringSync()).$1, isNotNull, reason: f.path);
    }
  });

  test('para a tela vai só o desenho; o ajuste vai no estado', () {
    final s = parseScreenSkin('{"bk":1,"nome":"Noite","aj":{"cores":1,"tema":9,"x":"a"},"relogio":[]}').$1!;
    expect(jsonDecode(screenSkinMessage(s)), {
      't': 'skin',
      'v': {'relogio': []},
    });
    expect(jsonDecode(screenSkinMessage(null)), {'t': 'skin', 'v': null});
    expect(s.prefs, {'cores': 1, 'tema': 9});
    expect(skinPrefsFor(s, {'cores': 2, 'tema': 4}), {'cores': 1}); // tema 9 não existe nessa tela
    expect(skinPrefsFor(s, null), {'cores': 1, 'tema': 9});
  });

  test('o arquivo em uso, guardado nos ajustes', () {
    const skin = '{"bk":1,"nome":"A","player":[]}';
    final s = AppSettings.fromJson(
      jsonDecode(jsonEncode(const AppSettings().copyWith(screenSkins: [skin], screenSkin: 0).toJson()))
          as Map<String, dynamic>,
    );
    expect(s.screenSkins, [skin]);
    expect(activeScreenSkin(s)?.name, 'A');
    expect(activeScreenSkin(s.copyWith(clearScreenSkin: true)), isNull);
    expect(activeScreenSkin(s.copyWith(screenSkin: 5)), isNull);
  });

  test('foto vira 1 bit: o escuro acende', () {
    // 9×1: preto, branco, cinza escuro, transparente… o 9º pixel cai no 2º byte.
    final rgba = Uint8List.fromList([
      0, 0, 0, 255, 255, 255, 255, 255, 60, 60, 60, 255, 0, 0, 0, 0, //
      0, 0, 0, 255, 0, 0, 0, 255, 0, 0, 0, 255, 0, 0, 0, 255, 0, 0, 0, 255,
    ]);
    final bits = imageToScreenBits(rgba, 9, 1);
    expect(bits, [0xF5, 0x01]);
    expect(imageToScreenBits(rgba, 9, 1, invert: true), [0x0A, 0x00]);
    final im = skinImages({
      'img': [
        {'w': 9, 'h': 1, 'b': encodeSkinImage(bits)},
      ],
    }).single!;
    expect((im.w, im.h), (9, 1));
    expect(im.bits, bits);
  });
}
