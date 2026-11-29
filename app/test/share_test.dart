import 'package:flutter_test/flutter_test.dart';
import 'package:player_musica/data/subsonic/subsonic_provider.dart';

void main() {
  test('link de compartilhar sai sempre no endereço principal da conta', () {
    const outside = 'https://musica.exemplo.net';
    String fix(String link, [String main = outside]) => shareLinkForOutside(Uri.parse(link), main: main).toString();

    // IP de casa, IP do docker/proxy ou outro host: tudo vira o endereço da conta.
    expect(fix('http://192.168.1.10:4533/share/Ab12'), 'https://musica.exemplo.net/share/Ab12');
    expect(fix('http://172.17.0.2:4533/share/Ab12'), 'https://musica.exemplo.net/share/Ab12');
    expect(fix('https://musica.exemplo.net/share/Ab12'), 'https://musica.exemplo.net/share/Ab12');
    // Porta da conta é mantida; a do servidor, não.
    expect(fix('http://127.0.0.1:4533/share/X', 'http://meu.ddns.net:8080/'), 'http://meu.ddns.net:8080/share/X');
    // Subpasta: a da conta vale, tenha o servidor a mesma ou não (proxy que corta o prefixo).
    expect(fix('http://192.168.1.10:4533/navidrome/share/X', 'https://exemplo.net/navidrome'),
        'https://exemplo.net/navidrome/share/X');
    expect(fix('http://127.0.0.1:4533/share/X', 'https://exemplo.net/navidrome/'), 'https://exemplo.net/navidrome/share/X');
  });
}
