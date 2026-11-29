import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Lê um JSON do disco. Se o arquivo não decodifica, vira `<nome>.bad` (para
/// o próximo salvamento não apagar a única cópia) e devolve null.
Object? lerJsonOuIsola(File f) {
  if (!f.existsSync()) return null;
  try {
    return jsonDecode(f.readAsStringSync());
  } catch (e) {
    debugPrint('${f.path} ilegível, guardado como .bad: $e');
    try {
      f.renameSync('${f.path}.bad');
    } catch (_) {}
    return null;
  }
}

final _gravando = <String, Future<void>>{};

/// Grava [dados] em [f] de uma vez (`.tmp` + rename), uma gravação por
/// arquivo e na ordem das chamadas. Duas juntas no mesmo `.tmp` corrompiam o
/// arquivo e a segunda estourava no rename (50 de 50 no teste). O JSON sai na
/// hora da chamada: o que fica gravado é o estado daquele momento.
Future<void> gravarJson(File f, Object? dados) {
  final texto = jsonEncode(dados);
  final antes = _gravando[f.path] ?? Future<void>.value();
  // Uma gravação que falhou não trava as seguintes (quem chamou já recebeu o erro).
  return _gravando[f.path] = antes.catchError((_) {}).then((_) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(texto, flush: true);
    await tmp.rename(f.path);
  });
}
