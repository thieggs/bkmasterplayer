import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../player/player_controller.dart';
import 'screen_disc.dart';

/// Personalizar a tela com knob (a da Ender 3 no PC ou a do carro; firmware em
/// github.com/thieggs/tela-ender3-bkmasterplayer). As escolhas moram aqui, não
/// na tela: ela manda a lista das opções dela quando conecta (`menu`), o app
/// guarda o número escolhido de cada uma e o manda em todo estado `lite`
/// (`aj`). O menu do botão da tela manda as escolhas feitas lá (`ajustes`).
/// O app não conhece as opções: uma tela nova traz as suas.
class ScreenOption {
  const ScreenOption(this.key, this.name, this.values, this.byDefault);
  final String key;
  final String name;
  final List<String> values;
  final int byDefault;
}

class ScreenGroup {
  const ScreenGroup(this.name, this.options);
  final String name;
  final List<ScreenOption> options;
}

final _key = RegExp(r'^[a-z0-9]{1,12}$');
bool _text(Object? s) => s is String && s.isNotEmpty && s.length <= 40;

/// A lista de opções que a tela mandou; null se não tem a forma esperada.
List<ScreenGroup>? parseScreenMenu(Object? g) {
  if (g is! List || g.isEmpty || g.length > 12) return null;
  final groups = <ScreenGroup>[];
  for (final jg in g) {
    if (jg is! Map || !_text(jg['n']) || jg['i'] is! List || (jg['i'] as List).length > 16) return null;
    final options = <ScreenOption>[];
    for (final ji in jg['i'] as List) {
      if (ji is! Map) return null;
      final k = ji['k'], v = ji['v'], p = ji['p'];
      if (k is! String || !_key.hasMatch(k) || !_text(ji['n'])) return null;
      if (v is! List || v.length < 2 || v.length > 16 || !v.every(_text)) return null;
      if (p is! int || p < 0 || p >= v.length) return null;
      options.add(ScreenOption(k, ji['n'] as String, v.cast<String>(), p));
    }
    groups.add(ScreenGroup(jg['n'] as String, options));
  }
  return groups;
}

/// Escolhas mandadas pela tela (`ajustes`); null se não têm a forma esperada.
Map<String, int>? parseScreenPrefs(Object? v) {
  if (v is! Map || v.length > 64) return null;
  final out = <String, int>{};
  for (final e in v.entries) {
    final k = e.key, n = e.value;
    if (k is! String || !_key.hasMatch(k) || n is! int || n < 0 || n > 63) return null;
    out[k] = n;
  }
  return out;
}

/// `cmd` de uma tela: `menu` e `ajustes` (guarda), `marca` (+ ou − do smart) ou `disco` (o
/// toca-discos: `on` abre e fecha, `d` tecs do knob em `ms`). false se era outro comando.
bool onScreenCommand(Ref ref, Map<dynamic, dynamic> m) {
  final settings = ref.read(settingsProvider.notifier);
  switch (m['c']) {
    case 'menu':
      if (parseScreenMenu(m['g']) == null) return true;
      final raw = jsonEncode(m['g']);
      if (raw != ref.read(settingsProvider).screenMenu) settings.update((s) => s.copyWith(screenMenu: raw));
      return true;
    case 'ajustes':
      final v = parseScreenPrefs(m['v']);
      if (v == null) return true;
      final now = ref.read(settingsProvider).screenPrefs;
      final merged = {...now, ...v};
      if (!mapEquals(merged, now)) settings.update((s) => s.copyWith(screenPrefs: merged));
      return true;
    case 'marca': // menu rápido da tela: + ou − do aleatório smart na que está tocando (de novo: tira)
      ref.read(playerProvider.notifier).smartMark(more: m['more'] == true);
      return true;
    case 'disco':
      final disc = ref.read(screenDiscProvider);
      final (on, d, ms) = (m['on'], m['d'], m['ms']);
      if (on == true) disc.open();
      if (on == false) disc.close();
      if (d is num && ms is num) disc.turn(d.toInt(), ms.toInt());
      return true;
  }
  return false;
}
