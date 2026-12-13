import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:player_musica/connect/car_screen.dart';
import 'package:player_musica/connect/connect_service.dart';
import 'package:player_musica/connect/screen_prefs.dart';
import 'package:player_musica/data/smart_marks.dart';
import 'package:player_musica/domain/models.dart';
import 'package:player_musica/player/player_controller.dart';

// Como o firmware da tela manda (mandaMenu em tela_knob.ino), encurtado.
const _menu = '''
[{"n":"Cliques","i":[{"k":"c1","n":"1 clique","p":0,"v":["Pausar","Próxima","Anterior","Mudo","Relógio","Nada"]}]},
 {"n":"Relógio","i":[{"k":"tema","n":"Tema","p":0,"v":["Digital","Moderno","Analógico","Segundos"]},
                     {"k":"rel","n":"Aparece após","p":0,"v":["10 s","30 s","1 min","5 min","nunca"]}]}]''';

void main() {
  group('lista de opções da tela', () {
    test('lê a do firmware', () {
      final g = parseScreenMenu(jsonDecode(_menu))!;
      expect(g.map((x) => x.name), ['Cliques', 'Relógio']);
      expect(g[1].options[0].key, 'tema');
      expect(g[1].options[0].values[2], 'Analógico');
      expect(g[0].options[0].byDefault, 0);
    });

    test('recusa o que não tem a forma certa', () {
      Object? com(Map<String, Object?> item) => [
        {
          'n': 'G',
          'i': [item],
        },
      ];
      const ok = {
        'k': 'a',
        'n': 'A',
        'p': 0,
        'v': ['x', 'y'],
      };
      expect(parseScreenMenu(com(ok)), isNotNull);
      expect(parseScreenMenu(com({...ok, 'k': 'Maiúscula'})), isNull);
      expect(parseScreenMenu(com({...ok, 'p': 2})), isNull); // padrão fora da lista
      expect(
        parseScreenMenu(
          com({
            ...ok,
            'v': ['só um'],
          }),
        ),
        isNull,
      );
      expect(
        parseScreenMenu(
          com({
            ...ok,
            'v': ['x', 3],
          }),
        ),
        isNull,
      );
      expect(parseScreenMenu([]), isNull);
      expect(parseScreenMenu('lixo'), isNull);
    });
  });

  test('escolhas da tela: número pequeno por chave', () {
    expect(parseScreenPrefs({'c1': 3, 'tema': 2}), {'c1': 3, 'tema': 2});
    expect(parseScreenPrefs({'c1': -1}), isNull);
    expect(parseScreenPrefs({'c1': 'x'}), isNull);
    expect(parseScreenPrefs({'a b': 1}), isNull);
    expect(parseScreenPrefs([1]), isNull);
  });

  test('a tela do carro passa menu e ajustes com a mensagem', () {
    final c = carScreenCommand('{"t":"cmd","c":"ajustes","v":{"tema":1}}')!;
    expect(c.$1, 'ajustes');
    expect((c.$2! as Map)['v'], {'tema': 1});
    expect(carScreenCommand('{"t":"cmd","c":"menu","g":[]}')!.$1, 'menu');
  });

  test('a tela do carro adianta e marca o smart (menu rápido e toca-discos)', () {
    expect(carScreenCommand('{"t":"cmd","c":"seek","ms":61000}'), ('seek', 61000));
    expect(carScreenCommand('{"t":"cmd","c":"seek","ms":-5}'), isNull);
    expect(carScreenCommand('{"t":"cmd","c":"seek"}'), isNull);
    final c = carScreenCommand('{"t":"cmd","c":"marca","more":true}')!;
    expect(c.$1, 'marca');
    expect((c.$2! as Map)['more'], isTrue);
  });

  test('o estado lite leva as escolhas só quando há alguma', () {
    expect(liteState(const PlayerState(), null).containsKey('aj'), isFalse);
    expect(liteState(const PlayerState(), null, prefs: {'tema': 2})['aj'], {'tema': 2});
  });

  test('o estado lite diz se a música tem o + ou o − do smart', () {
    const song = Song(id: 's1', title: 'Teste');
    const tocando = PlayerState(queue: [QueueItem('q1', song)], index: 0);
    expect(liteState(tocando, null).containsKey('mk'), isFalse);
    expect(liteState(tocando, null, marks: const SmartMarks())['mk'], 0);
    expect(liteState(tocando, null, marks: const SmartMarks(more: [song]))['mk'], 1);
    expect(liteState(tocando, null, marks: const SmartMarks(never: [song]))['mk'], -1);
    expect(liteState(const PlayerState(), null, marks: const SmartMarks()).containsKey('mk'), isFalse);
  });
}
