import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../core/providers.dart';
import '../domain/models.dart';
import '../domain/music_provider.dart';
import 'offline_store.dart';
import 'subsonic/subsonic_client.dart';
import '../src/rust/api/recommend.dart' as rust;

/// Jeitos de medir "parecida". A conta de cada um mora no motor
/// (`engine/recommend.rs`); aqui fica só o nome que o app guarda.
///
/// Todos são contados no aparelho, com os vetores do AudioMuse — menos
/// [RecommendStyle.server], que é "pergunte ao servidor". Quem faz esse desvio
/// é `data/similar.dart`; sem ele as sete opções davam no mesmo.
enum RecommendStyle {
  sound('sound'),
  mood('mood'),
  genre('genre'),
  era('era'),
  lyrics('lyrics'),
  mix('mix'),
  server('server');

  const RecommendStyle(this.id);
  final String id;

  static RecommendStyle parse(String? id) =>
      RecommendStyle.values.firstWhere((s) => s.id == id, orElse: () => RecommendStyle.sound);
}

/// O que quem busca parecidas precisa saber de quem conta no aparelho.
///
/// [RecommendNotifier] é a implementação de verdade. Existir como interface é o
/// que deixa `findSimilar` ser testado sem subir o motor nem os providers.
abstract interface class LocalSimilar {
  /// Tem os vetores carregados? Sem eles não há o que contar.
  bool get ready;

  /// O método escolhido nos ajustes.
  RecommendStyle get style;

  Future<List<Song>> similar(Song seed, {RecommendStyle? style, int count, List<Song>? pool});

  /// Esta música tem vetor? Sem ele não dá para contar a partir dela.
  Future<bool> knows(String songId);
}

/// De onde o aleatório smart tira as músicas (ver `player/smart_session.dart`).
///
/// [RecommendNotifier] responde com os vetores do AudioMuse guardados no
/// aparelho; sem eles, `data/smart_source.dart` responde pelo servidor do jeito
/// que der. Existir como interface é o que deixa a sessão ser testada sem
/// motor nem servidor.
abstract interface class SmartSource {
  /// As parecidas com cada ímã ([anchors]), longe do que a pessoa pulou
  /// ([avoid]) e fora de [exclude] (ids): (música, qual ímã — a posição em
  /// [anchors] —, nota). As de cada ímã vêm da melhor para a pior.
  ///
  /// Nas três: [never] são as marcadas com o botão "−" (fecham a região em
  /// volta sozinhas) e [keep], as marcadas com "+" (seguram essa região).
  Future<List<(Song, int, double)>> smartNeighbors(
    List<Song> anchors, {
    required List<Song> avoid,
    List<Song> never = const [],
    List<Song> keep = const [],
    required RecommendStyle style,
    required int perAnchor,
    required Set<String> exclude,
  });

  /// [count] amostras sorteadas, fora de [exclude] e do que é para evitar;
  /// com [spread], cada uma de um canto diferente da biblioteca e longe de
  /// [known]. [liked] são os ímãs: pulos perto deles não fecham a região.
  Future<List<Song>> smartExplore(
    int count, {
    required List<Song> known,
    required List<Song> avoid,
    List<Song> never = const [],
    required List<Song> liked,
    List<Song> keep = const [],
    required Set<String> exclude,
    required bool spread,
    required int seed,
  });

  /// Destas, quais caíram no que é para evitar (ids), com os ímãs [liked].
  Future<Set<String>> smartAvoided(List<Song> songs, List<Song> avoid, List<Song> liked,
      {List<Song> never = const [], List<Song> keep = const []});
}

class RecommendState {
  const RecommendState({this.songs = 0, this.version, this.downloading = false, this.progress = 0, this.error});

  /// Quantas músicas o arquivo carregado conhece (0 = não há).
  final int songs;
  final String? version;
  final bool downloading;

  /// 0 a 1 enquanto baixa (-1 quando não se sabe o tamanho).
  final double progress;
  final String? error;

  bool get ready => songs > 0;

  RecommendState copyWith({int? songs, String? version, bool? downloading, double? progress, String? error, bool clearError = false}) =>
      RecommendState(
        songs: songs ?? this.songs,
        version: version ?? this.version,
        downloading: downloading ?? this.downloading,
        progress: progress ?? this.progress,
        error: clearError ? null : (error ?? this.error),
      );
}

/// Recomendação no próprio aparelho, com os vetores que o AudioMuse gerou.
///
/// O servidor faz a parte cara (uma rede neural por música) e entrega um
/// arquivo; aqui só se compara, o que leva poucos milissegundos. Vale offline
/// e, mesmo com internet, gasta menos bateria que acordar o rádio para
/// perguntar ao servidor.
class RecommendNotifier extends Notifier<RecommendState> implements LocalSimilar, SmartSource {
  static const _file = 'vetores.bkvec';
  static const _versionKey = 'vetores.versao';

  @override
  RecommendState build() {
    // Ligar a opção baixa; desligar apaga e solta a memória.
    final on = ref.watch(settingsProvider.select((s) => s.recommendOffline));
    // A sessão entrou (ou trocou de conta): confere se há vetores novos.
    ref.watch(sessionProvider.select((s) => s.value?.provider.accountId));
    // Músicas de outra conta não valem nesta.
    _songCache.clear();
    // Depois do build: `sync` lê o estado logo de cara, e dentro do build ele
    // ainda não existe ("uninitialized provider"). Com a opção ligada ao abrir
    // o app, os vetores nunca carregavam e todo método caía no servidor — os
    // sete davam as mesmas músicas.
    Future.microtask(on ? sync : forget);
    return const RecommendState();
  }

  File get _path => File(p.join(ref.read(supportDirProvider).path, _file));

  /// Dá para recomendar aqui mesmo? (De fora não se lê o estado direto.)
  @override
  bool get ready => state.ready;

  /// O método escolhido nos ajustes. Quem busca parecidas precisa dele para
  /// saber se a conta é feita aqui ou se o servidor responde — ver
  /// `data/similar.dart`.
  @override
  RecommendStyle get style => RecommendStyle.parse(ref.read(settingsProvider).recommendStyle);

  /// Baixa (ou atualiza) o arquivo e deixa pronto para consultar.
  ///
  /// O servidor devolve 304 quando nada mudou, então chamar isto de novo é
  /// barato.
  Future<void> sync({bool force = false}) async {
    if (state.downloading) return;
    final arquivo = _path;

    // Já tem o arquivo: usa agora, e só então vê se mudou. Antes do login:
    // ao abrir o app a sessão ainda está entrando, e pedir o provedor de
    // música aqui dava erro e largava tudo — nem o arquivo já baixado
    // carregava.
    if (!state.ready && await arquivo.exists()) {
      await _load(arquivo);
    }
    final server = ref.read(settingsProvider).analysisServer;
    final MusicProvider provider;
    try {
      provider = ref.read(musicProvider);
    } catch (_) {
      return; // sem login ainda: o build roda de novo quando a sessão entrar
    }
    final uri = server == null ? null : provider.analyzerUri(server, '/api/vectors');
    if (uri == null) return;

    final prefs = ref.read(prefsProvider);
    final atual = prefs.getString(_versionKey);
    state = state.copyWith(downloading: true, progress: 0, clearError: true);
    final tmp = File('${arquivo.path}.baixando');
    try {
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(minutes: 5)));
      final res = await dio.downloadUri(
        uri,
        tmp.path,
        options: Options(
          headers: {if (!force && atual != null && await arquivo.exists()) 'If-None-Match': atual},
          validateStatus: (c) => c == 200 || c == 304,
        ),
        onReceiveProgress: (r, t) => state = state.copyWith(progress: t > 0 ? r / t : -1),
      );
      if (res.statusCode == 304) {
        state = state.copyWith(downloading: false, progress: 0);
        if (!state.ready) await _load(arquivo);
        return;
      }
      await tmp.rename(arquivo.path);
      final versao = res.headers.value('etag');
      if (versao != null) await prefs.setString(_versionKey, versao);
      state = state.copyWith(downloading: false, progress: 0, version: versao);
      await _load(arquivo);
    } catch (e) {
      if (await tmp.exists()) await tmp.delete();
      debugPrint('vetores: $e');
      state = state.copyWith(downloading: false, progress: 0, error: '$e');
    }
  }

  Future<void> _load(File f) async {
    try {
      final n = await rust.recommendLoad(path: f.path);
      state = state.copyWith(songs: n, clearError: true);
    } catch (e) {
      debugPrint('vetores: não deu para ler: $e');
      // Arquivo pela metade ou de outra versão: apaga para baixar de novo.
      if (await f.exists()) await f.delete();
      state = state.copyWith(songs: 0, error: '$e');
    }
  }

  /// Apaga o arquivo e solta a memória.
  Future<void> forget() async {
    try {
      await rust.recommendUnload();
    } catch (_) {
      // Motor ainda não iniciou (testes de tela).
    }
    try {
      final f = _path;
      if (await f.exists()) await f.delete();
      await ref.read(prefsProvider).remove(_versionKey);
    } catch (_) {
      // Sem as pastas do app: não há o que apagar.
    }
    state = const RecommendState();
  }

  /// Esta música tem vetor? Sem ele não dá para recomendar a partir dela.
  @override
  Future<bool> knows(String songId) async => state.ready && await rust.recommendKnows(id: songId);

  /// Última vez que uma música sem vetor fez pedir o arquivo de novo.
  DateTime? _missSync;

  /// Música sem vetor: o servidor provavelmente já tem um arquivo mais novo
  /// (ele exporta de hora em hora, e a biblioteca muda o dia inteiro com a
  /// troca pelo hi-fi). Antes o arquivo só era conferido ao abrir o app, e no
  /// celular, que fica dias aberto, a rádio dessas músicas não seguia o método
  /// escolhido. No máximo a cada dez minutos; sem mudança o servidor responde
  /// 304 e não baixa nada.
  void _seedUnknown() {
    final agora = DateTime.now();
    if (_missSync != null && agora.difference(_missSync!) < const Duration(minutes: 10)) return;
    _missSync = agora;
    unawaited(sync());
  }

  /// As mais parecidas com [seed], do jeito escolhido nos ajustes.
  ///
  /// [pool] limita o que pode ser sugerido — offline, só o que está baixado,
  /// porque sugerir o que não toca não serve de nada. Sem [pool], vale a
  /// biblioteca toda e as músicas vêm do servidor pelos ids.
  @override
  Future<List<Song>> similar(Song seed, {RecommendStyle? style, int count = 50, List<Song>? pool}) async {
    if (!state.ready) return const [];
    final s = style ?? RecommendStyle.parse(ref.read(settingsProvider).recommendStyle);
    final porId = {for (final x in pool ?? const <Song>[]) x.id: x};
    final hits = await rust.recommendSimilar(
      seed: seed.id,
      style: s.id,
      limit: count,
      allowed: porId.keys.toList(),
    );
    final ids = [for (final h in hits) h.id];
    if (ids.isEmpty) {
      if (!await rust.recommendKnows(id: seed.id)) _seedUnknown();
      return const [];
    }
    if (pool != null) return [for (final id in ids) ?porId[id]];
    // Do cache: a rádio pede a mesma âncora cada vez mais fundo (20, 40, …).
    final r = await _byIds(ids);
    if (r != null && r.isNotEmpty) return [for (final id in ids) ?r[id]];
    // Sem servidor (offline): sugere entre as que estão baixadas, que são as
    // únicas que dá para tocar agora.
    final baixadas = downloaded();
    final off = baixadas.isEmpty ? const <Song>[] : await similar(seed, style: s, count: count, pool: baixadas);
    // Vazio aqui não é "música desconhecida": a rádio precisa saber a diferença.
    if (r == null && off.isEmpty) throw SubsonicException('sem rede');
    return off;
  }

  // ---- Aleatório smart (ver `player/smart_session.dart`) ----

  /// Músicas já buscadas no servidor: as vizinhas dos mesmos ímãs voltam a
  /// cada rodada, e pedir uma por uma de novo gastava a rede à toa.
  final _songCache = <String, Song>{};

  /// As músicas destes ids, do cache ou do servidor. Null = o servidor não
  /// respondeu (offline).
  Future<Map<String, Song>?> _byIds(List<String> ids) async {
    final faltam = [for (final id in ids) if (!_songCache.containsKey(id)) id];
    if (faltam.isNotEmpty) {
      try {
        for (final s in await ref.read(musicProvider).songsByIds(faltam)) {
          _songCache[s.id] = s;
        }
      } catch (e) {
        debugPrint('vetores: não deu para buscar as músicas: $e');
        return null;
      }
      while (_songCache.length > 1500) {
        _songCache.remove(_songCache.keys.first);
      }
    }
    return {for (final id in ids) id: ?_songCache[id]};
  }

  /// Pergunta ao motor com a biblioteca toda; sem servidor para buscar as
  /// músicas, de novo só entre as baixadas, que são as que tocam agora.
  Future<(List<T>, Map<String, Song>)> _ask<T>(
      Future<List<T>> Function(List<String> allowed) motor, String Function(T) id) async {
    final todas = await motor(const []);
    final achadas = await _byIds([for (final x in todas) id(x)]);
    if (achadas != null) return (todas, achadas);
    final baixadas = {for (final s in downloaded()) s.id: s};
    if (baixadas.isEmpty) return (<T>[], const <String, Song>{});
    return (await motor(baixadas.keys.toList()), baixadas);
  }

  @override
  Future<List<(Song, int, double)>> smartNeighbors(
    List<Song> anchors, {
    required List<Song> avoid,
    List<Song> never = const [],
    List<Song> keep = const [],
    required RecommendStyle style,
    required int perAnchor,
    required Set<String> exclude,
  }) async {
    if (!state.ready || anchors.isEmpty) return const [];
    final (hits, songs) = await _ask(
      (allowed) => rust.recommendSmart(
        anchors: [for (final s in anchors) s.id],
        avoid: [for (final s in avoid) s.id],
        never: [for (final s in never) s.id],
        keep: [for (final s in keep) s.id],
        style: style.id,
        perAnchor: perAnchor,
        exclude: exclude.toList(),
        allowed: allowed,
      ),
      (h) => h.id,
    );
    return [for (final h in hits) if (songs[h.id] case final s?) (s, h.anchor, h.score)];
  }

  @override
  Future<List<Song>> smartExplore(
    int count, {
    required List<Song> known,
    required List<Song> avoid,
    List<Song> never = const [],
    required List<Song> liked,
    List<Song> keep = const [],
    required Set<String> exclude,
    required bool spread,
    required int seed,
  }) async {
    if (!state.ready) return const [];
    final (ids, songs) = await _ask(
      (allowed) => rust.recommendExplore(
        count: count,
        known: [for (final s in known) s.id],
        avoid: [for (final s in avoid) s.id],
        never: [for (final s in never) s.id],
        liked: [for (final s in liked) s.id],
        keep: [for (final s in keep) s.id],
        exclude: exclude.toList(),
        allowed: allowed,
        spread: spread,
        seed: seed,
      ),
      (id) => id,
    );
    return [for (final id in ids) ?songs[id]];
  }

  @override
  Future<Set<String>> smartAvoided(List<Song> songs, List<Song> avoid, List<Song> liked,
      {List<Song> never = const [], List<Song> keep = const []}) async {
    if (!state.ready || songs.isEmpty || (avoid.isEmpty && never.isEmpty)) return const {};
    final r = await rust.recommendAvoided(
      ids: [for (final s in songs) s.id],
      avoid: [for (final s in avoid) s.id],
      never: [for (final s in never) s.id],
      liked: [for (final s in liked) s.id],
      keep: [for (final s in keep) s.id],
    );
    return r.toSet();
  }

  /// Músicas que o aparelho tem guardadas para ouvir offline.
  List<Song> downloaded() {
    final porId = <String, Song>{};
    for (final c in ref.read(offlineProvider)) {
      for (final s in c.songs) {
        porId[s.id] = s;
      }
    }
    return porId.values.toList();
  }
}

final recommendProvider = NotifierProvider<RecommendNotifier, RecommendState>(RecommendNotifier.new);
