import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../domain/models.dart';
import '../domain/music_provider.dart';
import 'smart_saved.dart';
import 'subsonic/subsonic_client.dart';

/// O que a pessoa marcou com os botões do aleatório smart: "+" (quero mais
/// disso) e "−" (nunca mais esse tipo de música).
///
/// Pedido do usuário (07/11/2026): as marcas valem para sempre, em toda
/// sessão do modo, até a pessoa tirar no painel "O que ele aprendeu". Por isso
/// ficam aqui, à parte da sessão — que recomeça do zero a cada aleatório smart
/// novo. Uma lista por conta: os ids das músicas são de cada servidor.
///
/// **No servidor** (para valer em todo aparelho da conta, 29/11/2026): uma
/// playlist privada para cada lista, reconhecida pelo comentário ([marker]
/// seguido de "more" ou "never") e escondida da aba Playlists.
@immutable
class SmartMarks {
  const SmartMarks({this.more = const [], this.never = const []});

  static const marker = 'bk-marks/1 ';

  static bool isRemote(Playlist pl) => pl.comment?.contains(marker) ?? false;

  /// Marcadas com "+", da mais nova para a mais antiga.
  final List<Song> more;

  /// Marcadas com "−", da mais nova para a mais antiga.
  final List<Song> never;

  bool isMore(String id) => more.any((s) => s.id == id);
  bool isNever(String id) => never.any((s) => s.id == id);

  Map<String, dynamic> toJson() => {
    'more': [for (final s in more) s.toJson()],
    'never': [for (final s in never) s.toJson()],
  };

  static SmartMarks fromJson(Object? j) {
    if (j is! Map) return const SmartMarks();
    List<Song> lista(Object? x) => [
      if (x is List)
        for (final s in x)
          if (s is Map) Song.fromJson(Map<String, dynamic>.from(s)),
    ];
    return SmartMarks(more: lista(j['more']), never: lista(j['never']));
  }
}

class SmartMarksNotifier extends Notifier<SmartMarks> {
  /// Teto de cada lista: com mais que isso a marca mais antiga sai.
  static const max = 300;

  /// Nome de cada playlist no servidor, para quem a vê no Navidrome.
  static const _names = {'more': 'Aleatório smart: mais disso', 'never': 'Aleatório smart: nunca'};

  String? _key;

  /// Marcas mexidas aqui que ainda não subiram: id → "more", "never" ou ""
  /// (tirou). Vão por cima do que está no servidor.
  final _pending = <String, String>{};

  /// Cada mudança daqui conta um: a volta que leu o servidor antes dela não
  /// grava por cima.
  int _gen = 0;

  /// Uma conversa com o servidor por vez.
  Future<void> _queue = Future.value();

  DateTime? _synced;

  @override
  SmartMarks build() {
    final account = ref.watch(sessionProvider.select((s) => s.value?.provider.accountId));
    _key = account == null ? null : 'smartMarks.$account';
    _pending.clear();
    if (_key == null) return const SmartMarks();
    final prefs = ref.watch(prefsProvider);
    var marks = const SmartMarks();
    final raw = prefs.getString(_key!);
    if (raw != null) {
      try {
        marks = SmartMarks.fromJson(jsonDecode(raw));
      } catch (e) {
        debugPrint('marcas do aleatório smart: $e');
      }
    }
    final pending = prefs.getString('$_key.pending');
    try {
      _pending.addAll(Map<String, String>.from(jsonDecode(pending!) as Map));
    } catch (_) {
      // Nunca sincronizou (marcas de antes da v1.8.4): todas sobem.
      _pending.addAll({for (final s in marks.never) s.id: 'never', for (final s in marks.more) s.id: 'more'});
    }
    // Ao abrir (e ao trocar de conta), traz as marcas dos outros aparelhos.
    _synced = null;
    Future(sync);
    return marks;
  }

  /// Traz as marcas dos outros aparelhos e manda as daqui (no máximo a cada
  /// 30 s, fora [force]; cada marca nova sobe na hora).
  Future<void> sync({bool force = false}) {
    final agora = DateTime.now();
    if (!force && _synced != null && agora.difference(_synced!) < const Duration(seconds: 30)) return _queue;
    _synced = agora;
    return _enqueue();
  }

  /// Enfileira uma volta com o servidor. Sem rede, fica para a próxima (o que
  /// mudou continua em [_pending]).
  Future<void> _enqueue() {
    final key = _key;
    return _queue = _queue.then((_) async {
      try {
        // Trocou de conta (ou o app fechou) enquanto esperava a vez.
        if (!ref.mounted || key != _key) return;
        final s = ref.read(sessionProvider).value;
        if (s == null || s.isLocal || s.offlineReason != null) return;
        await _syncNow(s.provider, s.account.username);
      } catch (e) {
        debugPrint('marcas do aleatório smart: sincronizar: $e');
      }
    });
  }

  Future<void> _syncNow(MusicProvider p, String user) async {
    // shortcut: duas playlists do mesmo tipo (dois aparelhos subindo juntos na
    // 1ª vez) — vale a mais nova; juntar as duas se isso acontecer de verdade.
    final pls = <String, Playlist>{};
    for (final pl in await p.playlists()) {
      final c = pl.comment ?? '', at = c.indexOf(SmartMarks.marker);
      if (at < 0 || !ownPlaylist(pl, user)) continue;
      final kind = c.substring(at + SmartMarks.marker.length).trim(), old = pls[kind];
      if (!_names.containsKey(kind)) continue;
      if (old == null || (pl.changed?.isAfter(old.changed ?? DateTime(0)) ?? false)) pls[kind] = pl;
    }
    Future<List<Song>> songs(String kind) async => pls[kind] == null ? const [] : (await p.playlist(pls[kind]!.id)).songs;
    final remote = SmartMarks(more: await songs('more'), never: await songs('never'));

    // O que foi mexido aqui vai na frente (como no aparelho); do servidor sai
    // o que foi mexido aqui.
    final gen = _gen, ops = Map.of(_pending);
    List<Song> merge(String kind, List<Song> local, List<Song> server) => [
      for (final s in local)
        if (ops[s.id] == kind) s,
      for (final s in server)
        if (!ops.containsKey(s.id)) s,
    ].take(max).toList();
    final merged = SmartMarks(more: merge('more', state.more, remote.more), never: merge('never', state.never, remote.never));

    for (final (kind, now, before) in [('more', merged.more, remote.more), ('never', merged.never, remote.never)]) {
      final ids = [for (final s in now) s.id], pl = pls[kind];
      if (listEquals(ids, [for (final s in before) s.id])) continue;
      try {
        if (pl != null) {
          // Lista vazia não esvazia a playlist no Navidrome: apaga.
          ids.isEmpty ? await p.deletePlaylist(pl.id) : await p.updatePlaylist(pl.id, songIds: ids);
          continue;
        }
      } on SubsonicException catch (e) {
        if (e.code != 70) rethrow; // 70 = não existe mais: cria outra
      }
      if (ids.isNotEmpty) {
        await createMarkedPlaylist(p, _names[kind]!, ids,
            'Salvo pelo BKmasterplayer. Não edite este comentário. ${SmartMarks.marker}$kind');
      }
    }
    _pending.removeWhere((id, op) => ops[id] == op);
    // Mudou algo aqui enquanto falava com o servidor: a volta seguinte (já na
    // fila) junta tudo.
    _store(gen == _gen ? merged : state);
  }

  /// Marca [song] com "+" (e tira o "−", se tinha).
  void more(Song song) => _change(song.id, 'more',
    SmartMarks(
      more: [song, ...state.more.where((s) => s.id != song.id)].take(max).toList(),
      never: [
        for (final s in state.never)
          if (s.id != song.id) s,
      ],
    ),
  );

  /// Marca [song] com "−" (e tira o "+", se tinha).
  void never(Song song) => _change(song.id, 'never',
    SmartMarks(
      more: [
        for (final s in state.more)
          if (s.id != song.id) s,
      ],
      never: [song, ...state.never.where((s) => s.id != song.id)].take(max).toList(),
    ),
  );

  /// Tira a marca de [id], seja qual for.
  void unmark(String id) => _change(id, '',
    SmartMarks(
      more: [
        for (final s in state.more)
          if (s.id != id) s,
      ],
      never: [
        for (final s in state.never)
          if (s.id != id) s,
      ],
    ),
  );

  void _change(String id, String op, SmartMarks m) {
    _gen++;
    _pending[id] = op;
    _store(m);
    _enqueue();
  }

  void _store(SmartMarks m) {
    state = m;
    final k = _key;
    if (k == null) return;
    final prefs = ref.read(prefsProvider);
    prefs.setString(k, jsonEncode(m.toJson()));
    prefs.setString('$k.pending', jsonEncode(_pending));
  }
}

final smartMarksProvider = NotifierProvider<SmartMarksNotifier, SmartMarks>(SmartMarksNotifier.new);
