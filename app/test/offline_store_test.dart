import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player_musica/core/json_file.dart';
import 'package:player_musica/core/providers.dart';
import 'package:player_musica/data/offline_store.dart';

/// Arquivo de downloads estragado: um item ruim não derruba a lista, e um
/// arquivo ilegível vira `.bad` em vez de ser apagado pelo próximo salvamento.

List<OfflineCollection> _le(Directory d) {
  final c = ProviderContainer(overrides: [supportDirProvider.overrideWithValue(d)]);
  addTearDown(c.dispose);
  return c.read(offlineProvider);
}

void main() {
  test('item ruim é pulado, os bons ficam', () {
    final d = Directory.systemTemp.createTempSync('off');
    addTearDown(() => d.deleteSync(recursive: true));
    Map<String, dynamic> ok(String id) => {'type': 'album', 'id': id, 'songs': []};
    File('${d.path}/offline.json').writeAsStringSync(jsonEncode([ok('a'), {'id': 1}, 'lixo', ok('b')]));
    expect(_le(d).map((c) => c.id), ['a', 'b']);
  });

  test('gravações juntas no mesmo arquivo saem uma por vez, na ordem', () async {
    final d = Directory.systemTemp.createTempSync('off');
    addTearDown(() => d.deleteSync(recursive: true));
    final f = File('${d.path}/offline.json');
    final grande = List.generate(20000, (i) => {'id': 'song$i', 'title': 'x' * 40});
    // Sem a fila, a menor gravada por cima da maior deixava o rabo da maior
    // (JSON quebrado) e a segunda estourava no rename.
    await Future.wait([gravarJson(f, grande), gravarJson(f, ['ultima'])]);
    expect(jsonDecode(f.readAsStringSync()), ['ultima']);
    expect(File('${f.path}.tmp').existsSync(), isFalse);
  });

  test('arquivo ilegível vira .bad', () {
    final d = Directory.systemTemp.createTempSync('off');
    addTearDown(() => d.deleteSync(recursive: true));
    File('${d.path}/offline.json').writeAsStringSync('{[ cortado');
    expect(_le(d), isEmpty);
    expect(File('${d.path}/offline.json').existsSync(), isFalse);
    expect(File('${d.path}/offline.json.bad').readAsStringSync(), '{[ cortado');
  });
}
