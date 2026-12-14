import 'package:flutter_test/flutter_test.dart';
import 'package:player_musica/connect/car_screen.dart';

void main() {
  group('comandos da tela do carro', () {
    test('aceita só os do knob', () {
      expect(carScreenCommand('{"t":"cmd","c":"toggle"}'), ('toggle', null));
      expect(carScreenCommand('{"t":"cmd","c":"next"}'), ('next', null));
      expect(carScreenCommand('{"t":"cmd","c":"previous"}'), ('previous', null));
      expect(carScreenCommand('{"t":"oi"}'), ('oi', null));
      expect(carScreenCommand('{"t":"cmd","c":"vz"}'), ('vz', null)); // pede o espectro
      expect(carScreenCommand('{"t":"cmd","c":"disco","d":3,"ms":50}')?.$1, 'disco'); // toca-discos
    });

    test('volume fica entre 0 e 1', () {
      expect(carScreenCommand('{"t":"cmd","c":"vol","v":0.42}'), ('vol', 0.42));
      expect(carScreenCommand('{"t":"cmd","c":"vol","v":3}'), ('vol', 1.0));
      expect(carScreenCommand('{"t":"cmd","c":"vol","v":-1}'), ('vol', 0.0));
      expect(carScreenCommand('{"t":"cmd","c":"vol"}'), isNull);
    });

    test('recusa o resto: a tela não passa pelo login do Connect', () {
      expect(carScreenCommand('{"t":"cmd","c":"transfer","songs":[]}'), isNull);
      expect(carScreenCommand('{"t":"cmd","c":"playSongs"}'), isNull);
      expect(carScreenCommand('{"t":"state"}'), isNull);
      expect(carScreenCommand('lixo{'), isNull);
      expect(carScreenCommand('[1,2]'), isNull);
    });
  });

  group('quando mandar o estado', () {
    final t0 = DateTime(2026, 12, 13, 10);
    Map<String, dynamic> msg(int pos, {bool pl = true, String ly = 'a'}) => {'t': 'state', 'pl': pl, 'pos': pos, 'ly': ly};

    test('a posição e a hora andando sozinhas não mandam de novo', () {
      final th = LiteThrottle();
      expect(th.due(msg(1000)..['hora'] = 100, t0), isTrue);
      expect(th.due(msg(1250)..['hora'] = 101, t0.add(const Duration(milliseconds: 250))), isFalse);
      expect(th.due(msg(5000), t0.add(const Duration(seconds: 4))), isFalse);
    });

    test('manda quando muda a letra, a pausa ou a posição pula', () {
      final th = LiteThrottle();
      th.due(msg(1000), t0);
      expect(th.due(msg(1250, ly: 'b'), t0.add(const Duration(milliseconds: 250))), isTrue);
      expect(th.due(msg(1300, ly: 'b', pl: false), t0.add(const Duration(milliseconds: 300))), isTrue);
      // Pausada, a posição parada não manda; o pulo (seek) manda.
      expect(th.due(msg(1300, ly: 'b', pl: false), t0.add(const Duration(seconds: 5))), isFalse);
      expect(th.due(msg(60000, ly: 'b', pl: false), t0.add(const Duration(seconds: 6))), isTrue);
    });

    test('a cada 15 s manda para acertar o relógio, e reset manda na hora', () {
      final th = LiteThrottle();
      th.due(msg(0), t0);
      expect(th.due(msg(15000), t0.add(const Duration(seconds: 15))), isTrue);
      th.reset();
      expect(th.due(msg(15100), t0.add(const Duration(milliseconds: 15100))), isTrue);
    });
  });
}
