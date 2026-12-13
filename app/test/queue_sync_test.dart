import 'package:flutter_test/flutter_test.dart';
import 'package:player_musica/player/player_controller.dart';

/// "Continuar de onde parou em outro aparelho" (29/11/2026): ao abrir, a fila
/// do servidor só passa por cima da daqui se veio de outro aparelho depois.
void main() {
  final tocouAqui = DateTime.utc(2026, 11, 29, 12);
  final depois = tocouAqui.add(const Duration(minutes: 10));
  final antes = tocouAqui.subtract(const Duration(minutes: 10));

  test('sem fila aqui, vale a do servidor', () {
    expect(useServerQueue(server: 'x', playedHere: tocouAqui), isTrue);
  });

  test('outro aparelho tocou outra música depois: vale a do servidor', () {
    expect(useServerQueue(local: 'a', server: 'x', serverChanged: depois, playedHere: tocouAqui), isTrue);
  });

  test('mesma música atual: é a fila que este aparelho subiu, fica a daqui', () {
    expect(useServerQueue(local: 'a', server: 'a', serverChanged: depois, playedHere: tocouAqui), isFalse);
  });

  test('a do servidor é mais velha (o app fechou antes de subir): fica a daqui', () {
    expect(useServerQueue(local: 'a', server: 'x', serverChanged: antes, playedHere: tocouAqui), isFalse);
    expect(useServerQueue(local: 'a', server: 'x', playedHere: tocouAqui), isFalse);
  });
}
