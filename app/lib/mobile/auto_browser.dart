import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:crypto/crypto.dart';

import '../data/smart_marks.dart';
import '../data/smart_saved.dart';
import '../domain/models.dart';
import '../domain/music_provider.dart';
import '../ui/widgets/cover_art.dart' show CoverImageProvider;

/// Navegação no carro (Android Auto hoje; a mesma árvore serve ao CarPlay).
///
/// IDs: abas `tab:*`; pastas `album:<id>`, `playlist:<id>`, `list:starred`,
/// `list:search`; música `<pasta>|<índice>` (toca a pasta a partir dela);
/// ações `do:*` (o handler de mídia decide o que fazer).
class AutoBrowser {
  AutoBrowser({
    required this.provider,
    required this.artDir,
    required this.pt,
    this.tabs,
    this.smartSaved,
    this.artAuthority = defaultArtAuthority,
  });

  static const defaultArtAuthority = 'io.github.playermusica.player_musica.art';

  // Dicas de layout do Android Auto (conferidas em androidx.media MediaConstants).
  static const contentStyleSupported = 'android.media.browse.CONTENT_STYLE_SUPPORTED';
  static const browsableHint = 'android.media.browse.CONTENT_STYLE_BROWSABLE_HINT';
  static const playableHint = 'android.media.browse.CONTENT_STYLE_PLAYABLE_HINT';
  static const singleItemHint = 'android.media.browse.CONTENT_STYLE_SINGLE_ITEM_HINT';
  static const groupTitleHint = 'android.media.browse.CONTENT_STYLE_GROUP_TITLE_HINT';
  static const searchSupported = 'android.media.browse.SEARCH_SUPPORTED';

  /// Formatos: linha comum, quadro grande com capa, e as versões "categoria",
  /// que dão margem ao ícone em vez de esticar uma capa que não existe.
  static const styleList = 1;
  static const styleGrid = 2;
  static const styleCategoryList = 3;
  static const styleCategoryGrid = 4;

  /// Abas que fazem sentido no carro, na ordem em que o app as oferece. O
  /// carro mostra poucas, então vale só o que dá para usar dirigindo: buscar
  /// tem tela própria, e gerar playlist pede teclado.
  static const carTabs = ['home', 'albums', 'artists', 'playlists', 'genres', 'favorites', 'songs'];

  /// Quantas abas o Android Auto mostra na raiz antes de esconder o resto.
  static const maxTabs = 4;

  /// Extras da raiz para o [AudioServiceConfig].
  static const rootExtras = <String, dynamic>{
    contentStyleSupported: true,
    browsableHint: 1,
    playableHint: 1,
    searchSupported: true,
  };

  /// Conta atual (null = sem login).
  final MusicProvider? Function() provider;

  /// Onde ficam as fontes das capas que o [BkArtProvider] do Android serve.
  final String artDir;

  /// As abas que o usuário escolheu no app (`UiPrefs.sidebarTabs`). É a
  /// personalização que dá para levar para o carro: o visual ali é do Google,
  /// mas o que aparece e em que ordem continua sendo escolha de quem usa.
  final List<String> Function()? tabs;

  /// Os aleatórios smart salvos (id, nome, artistas), na ordem de uso: viram
  /// uma pasta no Início do carro, cada um tocável (`do:smartSaved:<id>`).
  final List<(String, String, String?)> Function()? smartSaved;
  final bool pt;
  final String artAuthority;

  /// Músicas de cada pasta aberta, para tocar a partir de uma delas.
  final _lists = <String, List<Song>>{};

  String _t(String pt, String en) => this.pt ? pt : en;

  /// As abas do carro: Início sempre, depois as do app que cabem aqui.
  List<MediaItem> root() {
    final escolhidas = tabs?.call() ?? const [];
    final ordem = <String>['home', ...carTabs.where((t) => t != 'home' && escolhidas.contains(t))];
    // Ninguém escolheu nada que sirva no carro: o de fábrica.
    final usar = (ordem.length > 1 ? ordem : const ['home', 'albums', 'artists', 'playlists']).take(maxTabs);
    return [for (final t in usar) _tab(t)];
  }

  MediaItem _tab(String tab) => switch (tab) {
        'albums' => _folder('tab:albums', _t('Álbuns', 'Albums'), style: styleGrid),
        'artists' => _folder('tab:artists', _t('Artistas', 'Artists'), style: styleGrid),
        'playlists' => _folder('tab:playlists', 'Playlists'),
        'genres' => _folder('tab:genres', _t('Gêneros', 'Genres'), style: styleCategoryList),
        'favorites' => _folder('list:starred', _t('Favoritas', 'Favorites')),
        'songs' => _folder('tab:recent', _t('Recentes', 'Recent'), style: styleGrid),
        _ => _folder('tab:home', _t('Início', 'Home')),
      };

  /// Filhos de uma pasta. [current] é a música tocando (para as ações dela).
  Future<List<MediaItem>> children(String parent, {Song? current}) async {
    if (parent == AudioService.browsableRootId) return root();
    final p = provider();
    if (p == null) return const [];
    switch (parent) {
      case 'tab:home':
        // Os títulos de grupo separam a tela em blocos em vez de uma lista
        // corrida — no carro é a diferença entre achar e procurar.
        final tocar = _t('Tocar agora', 'Play now');
        final suas = _t('Suas músicas', 'Your music');
        final descobrir = _t('Descobrir', 'Discover');
        return [
          _action('do:shuffle', _t('Tocar aleatórias', 'Shuffle all'), group: tocar),
          _action('do:smart', _t('Aleatório smart', 'Smart shuffle'), group: tocar),
          if (current != null)
            _action('do:dj', _t('Modo DJ a partir desta', 'DJ mode from this song'), subtitle: current.title, group: tocar),
          if (current != null)
            _action('do:mix', _t('Mix da música atual', 'Mix from this song'), subtitle: current.title, group: tocar),
          _folder('list:starred', _t('Favoritas', 'Favorites'), style: styleCategoryList, group: suas),
          if (smartSaved?.call().isNotEmpty ?? false)
            _folder('tab:smartSaved', _t('Aleatórios smart', 'Smart shuffles'), style: styleCategoryList, group: suas),
          _folder('tab:recent', _t('Recentes', 'Recent'), style: styleCategoryList, group: suas),
          _folder('tab:frequent', _t('Mais tocados', 'Most played'), style: styleGrid, group: descobrir),
          _folder('tab:random', _t('Álbuns aleatórios', 'Random albums'), style: styleGrid, group: descobrir),
        ];
      case 'tab:smartSaved':
        return [
          for (final (id, nome, artistas) in smartSaved?.call() ?? const <(String, String, String?)>[])
            _action('do:smartSaved:$id', nome, subtitle: artistas),
        ];
      case 'tab:recent':
        return _albums(await p.albumList(AlbumListType.recent, size: 40));
      case 'tab:albums':
        return _albums(await p.albumList(AlbumListType.newest, size: 60));
      case 'tab:frequent':
        return _albums(await p.albumList(AlbumListType.frequent, size: 40));
      case 'tab:random':
        return _albums(await p.albumList(AlbumListType.random, size: 40));
      case 'tab:playlists':
        return [
          for (final pl in await p.playlists())
            if (!SavedSmart.isRemote(pl) && !SmartMarks.isRemote(pl))
              _folder('playlist:${pl.id}', pl.name,
                  subtitle: _t('${pl.songCount} músicas', '${pl.songCount} songs'), art: art(pl.coverArt)),
        ];
      case 'tab:artists':
        return [
          for (final a in await p.artists())
            _folder('artist:${a.id}', a.name,
                subtitle: a.albumCount == null ? null : _t('${a.albumCount} álbuns', '${a.albumCount} albums'),
                art: art(a.coverArt),
                style: styleGrid),
        ];
      case 'tab:genres':
        return [
          for (final g in await p.genres())
            _folder('genre:${g.name}', g.name,
                subtitle: _t('${g.songCount} músicas', '${g.songCount} songs'), style: styleCategoryList),
        ];
    }
    if (parent.startsWith('artist:')) {
      return _albums((await p.artist(parent.substring(7))).albums);
    }
    final songs = await _load(parent);
    return songs == null ? const [] : _songs(parent, songs);
  }

  /// Busca pela tela do carro: músicas (tocáveis) e álbuns (pastas).
  Future<List<MediaItem>> search(String query) async {
    final p = provider();
    if (p == null || query.trim().isEmpty) return const [];
    final r = await p.search(query, artistCount: 0, albumCount: 10, songCount: 30);
    _lists['list:search'] = r.songs;
    return [..._songs('list:search', r.songs), ..._albums(r.albums)];
  }

  /// Músicas a tocar para um ID `<pasta>|<índice>`, e de qual começar.
  Future<(List<Song>, int)?> resolve(String mediaId) async {
    final bar = mediaId.lastIndexOf('|');
    if (bar < 0) return null;
    final folder = mediaId.substring(0, bar);
    final i = int.tryParse(mediaId.substring(bar + 1));
    final songs = _lists[folder] ?? await _load(folder);
    if (i == null || songs == null || songs.isEmpty) return null;
    return (songs, i.clamp(0, songs.length - 1));
  }

  /// Pedido de voz ("tocar X no BKmasterplayer"). O Android manda o foco (música,
  /// álbum, artista) e os campos quando entende; senão, só o texto.
  Future<List<Song>> voice(String query, Map<String, dynamic>? extras) async {
    final p = provider();
    if (p == null) return const [];
    final q = query.trim();
    if (q.isEmpty) return p.randomSongs(size: 100);
    final focus = extras?['android.intent.extra.focus'] as String?;
    final artist = extras?['android.intent.extra.artist'] as String?;
    final album = extras?['android.intent.extra.album'] as String?;
    if (focus == 'vnd.android.cursor.item/artist' && (artist ?? q).isNotEmpty) {
      final top = await p.topSongs(artist ?? q, count: 50);
      if (top.isNotEmpty) return top;
    }
    if (focus == 'vnd.android.cursor.item/album' && (album ?? q).isNotEmpty) {
      final r = await p.search(album ?? q, artistCount: 0, albumCount: 5, songCount: 0);
      if (r.albums.isNotEmpty) return (await p.album(r.albums.first.id)).songs;
    }
    final r = await p.search(q, artistCount: 3, albumCount: 5, songCount: 50);
    if (r.songs.isNotEmpty) return r.songs;
    if (r.albums.isNotEmpty) return (await p.album(r.albums.first.id)).songs;
    if (r.artists.isNotEmpty) return p.topSongs(r.artists.first.name, count: 50);
    return const [];
  }

  Future<List<Song>?> _load(String folder) async {
    final p = provider();
    if (p == null) return null;
    final List<Song> songs;
    if (folder.startsWith('album:')) {
      songs = (await p.album(folder.substring(6))).songs;
    } else if (folder.startsWith('playlist:')) {
      songs = (await p.playlist(folder.substring(9))).songs;
    } else if (folder == 'list:starred') {
      songs = await p.starredSongs();
    } else if (folder.startsWith('genre:')) {
      songs = await p.songsByGenre(folder.substring(6));
    } else {
      return null;
    }
    _lists[folder] = songs;
    return songs;
  }

  List<MediaItem> _albums(List<Album> albums) => [
        for (final a in albums)
          _folder('album:${a.id}', a.name, subtitle: a.artist, art: art(a.coverArt)),
      ];

  List<MediaItem> _songs(String folder, List<Song> songs) => [
        for (final (i, s) in songs.indexed)
          MediaItem(
            id: '$folder|$i',
            title: s.title,
            artist: s.displayArtist,
            album: s.album,
            duration: s.duration,
            artUri: art(s.coverArt),
            playable: true,
          ),
      ];

  MediaItem _folder(String id, String title, {int style = styleList, String? subtitle, Uri? art, String? group}) => MediaItem(
        id: id,
        title: title,
        displaySubtitle: subtitle,
        artist: subtitle,
        artUri: art,
        playable: false,
        extras: {
          // Como ESTE item se desenha, e como se desenha o que tem dentro.
          singleItemHint: style,
          browsableHint: style == styleGrid || style == styleCategoryGrid ? styleGrid : styleList,
          playableHint: styleList,
          groupTitleHint: ?group,
        },
      );

  /// Ação (tocar aleatórias, DJ, mix): não tem capa, então vai como categoria —
  /// senão o carro reserva um quadrado grande e vazio do lado do texto.
  MediaItem _action(String id, String title, {String? subtitle, String? group}) => MediaItem(
        id: id,
        title: title,
        displaySubtitle: subtitle,
        playable: true,
        extras: {
          singleItemHint: styleCategoryList,
          groupTitleHint: ?group,
        },
      );

  /// Capa para o carro: o Android Auto só aceita `content://`, então a fonte
  /// (URL do servidor, com o token, ou arquivo do aparelho) fica num arquivo
  /// privado e o provedor de capas do app serve pela chave.
  Uri? art(String? coverArt, {int size = 300}) {
    final p = provider();
    if (coverArt == null || coverArt.isEmpty || p == null) return null;
    final src = coverArt.startsWith('/') ? coverArt : p.coverUri(coverArt, size: size)?.toString();
    if (src == null) return null;
    final key = sha1.convert(utf8.encode('${p.accountId}|$coverArt|$size')).toString().substring(0, 24);
    try {
      final f = File('$artDir/$key.src');
      if (!f.existsSync() || f.readAsStringSync() != src) {
        f.parent.createSync(recursive: true);
        f.writeAsStringSync(src);
      }
    } catch (_) {
      return null;
    }
    return Uri.parse('content://$artAuthority/c/$key');
  }

  /// Igual a [art], mas só devolve depois de a imagem estar no disco, onde o
  /// provedor de capas serve na hora. Quem abre a capa do que está tocando é
  /// o audio_service, segurando uma trava que a thread principal também usa:
  /// com o provedor baixando da rede ali dentro (até 20 s), a tela do app
  /// travava junto — ANR no M35. Sem conseguir baixar, fica sem capa.
  Future<Uri?> artReady(String? coverArt, {int size = 300}) async {
    final uri = art(coverArt, size: size);
    final p = provider();
    if (uri == null || p == null || coverArt == null || coverArt.startsWith('/')) return uri;
    final img = File('$artDir/${uri.pathSegments.last}.img');
    if (await img.exists()) return uri;
    final url = p.coverUri(coverArt, size: size);
    final cacheKey = p.coverCacheKey(coverArt, size: size);
    if (url == null || cacheKey == null) return null;
    try {
      // O cache de capas da tela costuma já ter esta: aí nem vai à rede.
      final cached = await CoverImageProvider.fetchFile(
          url: url.toString(), cacheKey: cacheKey, cacheDir: '${File(artDir).parent.path}/ui_covers');
      final tmp = File('${img.path}.$pid.part');
      await cached.copy(tmp.path);
      await tmp.rename(img.path);
      return uri;
    } catch (_) {
      return null;
    }
  }
}
