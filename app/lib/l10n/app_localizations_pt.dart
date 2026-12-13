// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get appTitle => 'BKmasterplayer 🎵';

  @override
  String get about => 'Sobre';

  @override
  String get aboutText =>
      'Player open source para servidores OpenSubsonic (Navidrome), com AudioMuse-AI e AutoMix. Licença MIT.';

  @override
  String get addedToPlaylist => 'Adicionado à playlist';

  @override
  String get addToPlaylist => 'Adicionar à playlist';

  @override
  String get shareLink => 'Compartilhar link';

  @override
  String shareLinkCopied(String link) {
    return 'Link copiado: $link';
  }

  @override
  String get shareUnavailable =>
      'Não deu para criar o link. No Navidrome, o compartilhamento precisa estar ligado (ND_ENABLESHARING=true).';

  @override
  String get addToQueue => 'Adicionar à fila';

  @override
  String get album => 'Álbum';

  @override
  String get albums => 'Álbuns';

  @override
  String get artist => 'Artista';

  @override
  String get artistRadio => 'Rádio do artista';

  @override
  String get artists => 'Artistas';

  @override
  String get audioMuse => 'AudioMuse-AI (análise sônica)';

  @override
  String get audioMuseActive =>
      'Ativo: rádio sônica e caminho sônico disponíveis nos menus';

  @override
  String get audioMuseInactive =>
      'Não detectado. Instale o plugin AudioMuse-AI no Navidrome (0.62+) para liberar a rádio sônica.';

  @override
  String get buildingMix => 'Montando o mix…';

  @override
  String get cache => 'Cache de músicas';

  @override
  String get cancel => 'Cancelar';

  @override
  String get clear => 'Limpar';

  @override
  String get compilation => 'Coletânea';

  @override
  String get connect => 'Conectar';

  @override
  String get crossfade => 'Crossfade';

  @override
  String get crossfadeHint =>
      'Faixas seguidas do mesmo álbum sempre tocam sem pausa e sem crossfade.';

  @override
  String get crossfadeOff => 'Desligado (sem pausa entre faixas)';

  @override
  String get delete => 'Excluir';

  @override
  String get desktop => 'Computador';

  @override
  String get discover => 'Descobrir';

  @override
  String get dynamicColor => 'Cores da capa';

  @override
  String get favorite => 'Favoritar';

  @override
  String get favorites => 'Favoritas';

  @override
  String get filter => 'Filtrar';

  @override
  String get genres => 'Gêneros';

  @override
  String get goToAlbum => 'Ir para o álbum';

  @override
  String get goToArtist => 'Ir para o artista';

  @override
  String get home => 'Início';

  @override
  String get instantMix => 'Mix instantâneo';

  @override
  String get loginHint =>
      'Funciona com Navidrome, Gonic, Ampache, Airsonic e outros servidores compatíveis com Subsonic. A senha não é guardada: só um token.';

  @override
  String get loginSubtitle => 'Conecte ao seu servidor de música';

  @override
  String get logout => 'Sair';

  @override
  String get lyrics => 'Letra';

  @override
  String get mostPlayed => 'Mais tocados';

  @override
  String get newPlaylist => 'Nova playlist';

  @override
  String get next => 'Próxima';

  @override
  String get noLyrics => 'Sem letra para esta música';

  @override
  String get noResults => 'Nada encontrado';

  @override
  String get noSimilarSongs => 'Nenhuma música parecida encontrada';

  @override
  String get nothingHere => 'Nada por aqui ainda';

  @override
  String get nothingPlaying => 'Nada tocando';

  @override
  String get offline => 'Servidor offline — tentar de novo';

  @override
  String get ok => 'OK';

  @override
  String get outputDevice => 'Saída de áudio';

  @override
  String get password => 'Senha';

  @override
  String get pause => 'Pausar';

  @override
  String get play => 'Tocar';

  @override
  String get playback => 'Reprodução';

  @override
  String get playlist => 'Playlist';

  @override
  String get playlistName => 'Nome da playlist';

  @override
  String get playlists => 'Playlists';

  @override
  String get playNext => 'Tocar a seguir';

  @override
  String get playNow => 'Tocar agora';

  @override
  String get preamp => 'Pré-amplificação';

  @override
  String get previous => 'Anterior';

  @override
  String get qualityOriginal => 'Original (sem conversão)';

  @override
  String get queue => 'Fila';

  @override
  String get queueEmpty => 'A fila está vazia';

  @override
  String get random => 'Aleatório';

  @override
  String get recentlyAdded => 'Adicionados recentemente';

  @override
  String get recentlyPlayed => 'Tocados recentemente';

  @override
  String get removeFromPlaylist => 'Remover da playlist';

  @override
  String get rename => 'Renomear';

  @override
  String get repeat => 'Repetir';

  @override
  String get replayGain => 'Normalização de volume (ReplayGain)';

  @override
  String get required => 'Obrigatório';

  @override
  String get retry => 'Tentar de novo';

  @override
  String get notConnected => 'Ainda não conectado ao servidor';

  @override
  String get couldNotLoad => 'Não deu para carregar agora';

  @override
  String get rgAlbum => 'Por álbum';

  @override
  String get rgAuto => 'Automático';

  @override
  String get rgOff => 'Desligado';

  @override
  String get rgTrack => 'Por faixa';

  @override
  String get search => 'Buscar';

  @override
  String get searchEmptyHint => 'Busque por artistas, álbuns e músicas';

  @override
  String get recentSearches => 'Buscas recentes';

  @override
  String get clearRecentSearches => 'Limpar';

  @override
  String get removeRecentSearch => 'Tirar das recentes';

  @override
  String get searchHint => 'Buscar…';

  @override
  String get seeAll => 'Ver tudo';

  @override
  String get server => 'Servidor';

  @override
  String get serverUrl => 'Endereço do servidor';

  @override
  String get settings => 'Configurações';

  @override
  String get shuffle => 'Aleatório';

  @override
  String get shuffleLibrary => 'Aleatório na biblioteca';

  @override
  String get similarArtists => 'Artistas parecidos';

  @override
  String get songs => 'Músicas';

  @override
  String get library => 'Biblioteca';

  @override
  String get sonicPath => 'Caminho sônico até…';

  @override
  String get sonicPathPickTarget => 'Escolha a música de destino';

  @override
  String get sonicRadio => 'Rádio sônica (AudioMuse)';

  @override
  String get sortByArtist => 'Artista (A–Z)';

  @override
  String get sortByName => 'Nome (A–Z)';

  @override
  String get sortByYear => 'Ano';

  @override
  String get streaming => 'Streaming';

  @override
  String get streamQuality => 'Qualidade do streaming';

  @override
  String get mobileQuality => 'Qualidade nos dados móveis';

  @override
  String get mobileQualityHint => 'Economiza o plano quando não há Wi-Fi';

  @override
  String get sameAsWifi => 'A mesma do Wi-Fi';

  @override
  String get systemDefault => 'Padrão do sistema';

  @override
  String get theme => 'Tema';

  @override
  String get themeDark => 'Escuro';

  @override
  String get themeLight => 'Claro';

  @override
  String get themeSystem => 'Sistema';

  @override
  String get topRated => 'Mais bem avaliados';

  @override
  String get topSongs => 'Mais tocadas';

  @override
  String get trackNotifications => 'Notificar troca de música';

  @override
  String get trackNotificationsHint =>
      'Mostra uma notificação com a capa. Trocas seguidas atualizam a mesma notificação (não empilha).';

  @override
  String get uiScale => 'Tamanho da interface';

  @override
  String get unfavorite => 'Desfavoritar';

  @override
  String get username => 'Usuário';

  @override
  String get wrongCredentials => 'Usuário ou senha incorretos';

  @override
  String albumCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count álbuns',
      one: '1 álbum',
      zero: 'Nenhum álbum',
    );
    return '$_temp0';
  }

  @override
  String songCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count músicas',
      one: '1 música',
      zero: 'Nenhuma música',
    );
    return '$_temp0';
  }

  @override
  String disc(int number) {
    return 'Disco $number';
  }

  @override
  String seconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count segundos',
      one: '1 segundo',
    );
    return '$_temp0';
  }

  @override
  String queueSummary(int count, String duration) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count músicas a seguir',
      one: '1 música a seguir',
    );
    return '$_temp0 • $duration';
  }

  @override
  String cacheUsage(String used, int limit) {
    return '$used MB usados de $limit MB';
  }

  @override
  String deletePlaylistQuestion(String name) {
    return 'Excluir a playlist \"$name\"?';
  }

  @override
  String get outputDeviceFailed =>
      'Não foi possível usar esse dispositivo; continuando no anterior.';

  @override
  String get automix => 'AutoMix (transição de DJ)';

  @override
  String get automixEnable => 'Ativar AutoMix';

  @override
  String get automixEnableHint =>
      'Analisa as músicas (batida, compasso, tom) e faz transições sincronizadas como um DJ. Sem batida clara, faz uma transição suave.';

  @override
  String get automixStyle => 'Estilo da transição';

  @override
  String get mixAuto => 'Automático (recomendado)';

  @override
  String get mixBassSwap => 'Troca de grave';

  @override
  String get mixBlend => 'Mistura suave';

  @override
  String get mixFilter => 'Filtro';

  @override
  String get mixEcho => 'Eco';

  @override
  String get mixCut => 'Corte no compasso';

  @override
  String get automixBars => 'Duração preferida (compassos)';

  @override
  String get automixBarsHint =>
      'Quanto as duas músicas tocam juntas quando a estrutura permite.';

  @override
  String get automixMaxSeconds => 'Duração máxima da transição';

  @override
  String get automixUnclear => 'Transição quando a música não é clara';

  @override
  String get automixUnclearHint =>
      'Quanto da música usar na transição quando não há batida confiável ou intro/outro definidas.';

  @override
  String get automixMaxTempo => 'Mudança máxima de velocidade';

  @override
  String get automixMaxTempoHint =>
      'Até quanto a próxima música pode acelerar/desacelerar para as batidas casarem (sem mudar o tom).';

  @override
  String get automixRamp => 'Volta ao tempo original (compassos)';

  @override
  String get automixRampKeep => 'mantém';

  @override
  String get automixRampHint =>
      'Depois da transição, a música volta devagar à velocidade original.';

  @override
  String get automixHarmonic => 'Mixagem harmônica';

  @override
  String get automixHarmonicHint =>
      'Quando os tons não combinam (roda Camelot), faz uma transição curta com filtro.';

  @override
  String get automixTrim => 'Cortar silêncio no começo e no fim';

  @override
  String get automixAlbums => 'Respeitar álbuns';

  @override
  String get automixAlbumsHint =>
      'Em álbuns contínuos (ao vivo, mixados, conceituais), faixas seguidas emendam sem pausa, sem mixar. Álbuns com silêncio entre as faixas são mixados normalmente.';

  @override
  String get automixPreAnalyze => 'Pré-analisar a fila';

  @override
  String get automixPreAnalyzeHint =>
      'Analisa as próximas músicas com antecedência, em segundo plano e com prioridade baixa.';

  @override
  String get analysisServer => 'Servidor de análise';

  @override
  String get analysisServerOff => 'Desligado: o aparelho analisa as músicas';

  @override
  String get analysisServerHint =>
      'Com o BK Analyzer rodando num computador, as análises do AutoMix vêm prontas de lá (modelo completo, mais músicas sincronizam) e o aparelho só decide a transição. Sem o servidor por perto, o aparelho analisa como antes.';

  @override
  String get analysisServerSet => 'Configurar';

  @override
  String get analysisServerAddress => 'Endereço do servidor de análise';

  @override
  String get analysisServerExample =>
      'ex.: http://192.168.1.10:4540, ou o link do portal (Tailscale)';

  @override
  String get analysisServerPanel => 'Abrir painel';

  @override
  String get analysisServerTest => 'Testar';

  @override
  String get analysisServerChange => 'Trocar endereço';

  @override
  String get dlManagerTitle => 'Baixando';

  @override
  String get dlPaused => 'Downloads pausados';

  @override
  String dlAllDone(int count) {
    return '$count músicas baixadas';
  }

  @override
  String dlProgress(int done, int total) {
    return '$done de $total músicas';
  }

  @override
  String dlBytes(String done, String total) {
    return '$done de $total';
  }

  @override
  String dlEta(String time) {
    return 'faltam ~$time';
  }

  @override
  String dlFailedCount(int count) {
    return '$count falharam';
  }

  @override
  String get dlPause => 'Pausar';

  @override
  String get dlResume => 'Continuar';

  @override
  String get dlParallel => 'Ao mesmo tempo';

  @override
  String get dlFewer => 'Menos';

  @override
  String get dlMore => 'Mais';

  @override
  String dlRetryFailed(int count) {
    return 'Tentar de novo ($count)';
  }

  @override
  String get dlClear => 'Limpar concluídas';

  @override
  String dlMoreQueued(int count) {
    return 'e mais $count na fila';
  }

  @override
  String get dlFailed => 'falhou';

  @override
  String get dlQueued => 'na fila';

  @override
  String get dlParallelSetting => 'Downloads ao mesmo tempo';

  @override
  String get dlParallelHint =>
      'Quantas músicas baixam juntas para ouvir offline. Mais é mais rápido numa conexão boa; menos deixa a rede livre para tocar.';

  @override
  String get dlWifiOnly => 'Baixar só no Wi-Fi';

  @override
  String get dlWifiOnlyHint => 'Nos dados móveis, os downloads esperam o Wi-Fi';

  @override
  String get dlQuality => 'Qualidade dos downloads';

  @override
  String get dlQualityHint =>
      'Vale para o que for baixado daqui em diante; o original em FLAC ocupa bem mais espaço';

  @override
  String get dlWaitingWifi => 'Esperando o Wi-Fi';

  @override
  String analysisServerOk(String done, String total, int workers) {
    return 'Conectado · $done de $total músicas analisadas · trabalhadores ligados: $workers';
  }

  @override
  String get analysisServerLoginFail =>
      'O servidor de análise não aceitou o login desta conta (ele usa outro Navidrome?)';

  @override
  String get analysisServerViaPortal =>
      'Pelo portal: funciona fora de casa, e o endereço se atualiza sozinho quando o túnel muda.';

  @override
  String get analysisServerPortalFound =>
      'Portal encontrado: a análise do AutoMix passa a ir por ele';

  @override
  String get analysisServerUnreachable => 'Sem resposta do servidor de análise';

  @override
  String get analysisServerNotBk => 'Esse endereço não é de um BK Analyzer';

  @override
  String get automixDefaults => 'Restaurar padrões do AutoMix';

  @override
  String get analysisModel => 'Modelo de análise';

  @override
  String get modelAuto => 'Automático';

  @override
  String get modelSmall => 'Pequeno';

  @override
  String get modelFull => 'Completo';

  @override
  String get noAvx2 => 'sem AVX2';

  @override
  String modelDeviceInfo(
    int cores,
    String simd,
    String recommended,
    String active,
  ) {
    return 'Este aparelho: $cores núcleos, $simd. Recomendado: $recommended. Em uso: $active.';
  }

  @override
  String get modelHint =>
      'O pequeno (10 MB) é rápido e vem com o app. O completo (83 MB) é mais preciso e indicado para PCs fortes.';

  @override
  String get downloadFullModel => 'Baixar modelo completo (83 MB)';

  @override
  String get modelDownloaded => 'Modelo completo baixado e ativado';

  @override
  String get modelDownloadFailed => 'Falha ao baixar o modelo';

  @override
  String get mixing => 'Mixando';

  @override
  String get nextMix => 'Próxima transição';

  @override
  String get crossfadeAutomixNote =>
      'Com o AutoMix ligado, o crossfade só vale quando ele está desativado.';

  @override
  String get radioOn =>
      'Rádio infinita ligada: a fila continua com músicas parecidas';

  @override
  String get radioOff =>
      'Ligar rádio infinita (completa a fila com músicas parecidas)';

  @override
  String get syncQueue => 'Sincronizar a fila com o servidor';

  @override
  String get syncQueueHint =>
      'Salva a fila no servidor para continuar de onde parou em outro aparelho.';

  @override
  String get equalizer => 'Equalizador';

  @override
  String get eqFlat => 'Plano';

  @override
  String get eqBass => 'Graves';

  @override
  String get eqTreble => 'Agudos';

  @override
  String get eqVocal => 'Vocal';

  @override
  String get eqElectronic => 'Eletrônica';

  @override
  String get eqClassical => 'Clássica';

  @override
  String get eqLoudness => 'Volume baixo';

  @override
  String get eqHeadphones => 'Fone de ouvido';

  @override
  String get eqCustom => 'Personalizado';

  @override
  String get eqHint =>
      'Se aumentar muitas bandas, reduza a pré-amplificação para evitar distorção.';

  @override
  String get openEqualizer => 'Abrir equalizador';

  @override
  String get on => 'Ligado';

  @override
  String get off => 'Desligado';

  @override
  String get customize => 'Personalizar';

  @override
  String get amoled => 'Preto puro (AMOLED)';

  @override
  String get amoledHint => 'Fundo totalmente preto no tema escuro';

  @override
  String get cornerRadius => 'Arredondamento dos cantos';

  @override
  String get density => 'Densidade';

  @override
  String get densityCompact => 'Compacta';

  @override
  String get densityStandard => 'Padrão';

  @override
  String get densityComfortable => 'Confortável';

  @override
  String get nowPlaying => 'Tocando agora';

  @override
  String get coverShape => 'Formato das capas';

  @override
  String get shapeSquare => 'Quadrada';

  @override
  String get shapeRounded => 'Arredondada';

  @override
  String get shapeCircle => 'Redonda';

  @override
  String get nowPlayingLayout => 'Layout da tela tocando agora';

  @override
  String get layoutSide => 'Capa + fila/letra';

  @override
  String get layoutLyrics => 'Capa + letra';

  @override
  String get layoutMinimal => 'Minimalista';

  @override
  String get layoutVinyl => 'Vinil';

  @override
  String get vinylScratch => 'Girar o disco para procurar';

  @override
  String get vinylScratchHint =>
      'Gire a capa com o dedo, como um vinil, para adiantar e voltar a música. Ela volta a tocar de onde a agulha ficou ao soltar.';

  @override
  String get vinylScratchAudio => 'Som do disco girando';

  @override
  String get vinylScratchAudioHint =>
      'O som acompanha o giro, com o tom subindo e descendo, e toca de trás para frente quando você gira ao contrário. Desligado, a música só emudece enquanto você procura.';

  @override
  String get vinylSecondsPerTurn => 'Música por volta do disco';

  @override
  String get vinylSecondsPerTurnHint =>
      'Quanto a música anda a cada volta inteira do disco. O padrão, 1,8 s, é a volta de um LP de 33⅓ RPM: girando no ritmo de um disco de verdade, o som sai no tom certo. Mais segundos procuram mais rápido; menos, mais fino.';

  @override
  String vinylTurnSeconds(double n) {
    final intl.NumberFormat nNumberFormat =
        intl.NumberFormat.decimalPatternDigits(
          locale: localeName,
          decimalDigits: 1,
        );
    final String nString = nNumberFormat.format(n);

    return '$nString s';
  }

  @override
  String get vinylGlide => 'Rolamento do disco';

  @override
  String get vinylGlideHint =>
      'Quanto um arremesso forte (4×) desliza depois que você solta. O que isto fixa é a desaceleração, não o tempo: jogando o dobro mais rápido ele roda o dobro, e um empurrãozinho para quase na hora — rolamento duro desliza pouco, rolamento liso roda à beça. O ponto de chegada passa a depender do giro, não de onde você soltou. Em zero, o disco para na hora.';

  @override
  String get vinylGlideOff => 'Para na hora';

  @override
  String get vinylCurve => 'Curva da desaceleração';

  @override
  String get curveVinyl => 'Vinil (freia e vai encostando)';

  @override
  String get curveLinear => 'Rolamento (constante)';

  @override
  String get curveBrake => 'Freio no fim';

  @override
  String get vinylMemory => 'Quanto dá para voltar girando';

  @override
  String get vinylMemoryWholeSong => 'A música inteira';

  @override
  String minutesShort(int n) {
    return '$n min';
  }

  @override
  String get vinylSpeedLimit => 'Até onde a agulha aguenta';

  @override
  String get vinylNoLimit => 'Sem limite';

  @override
  String get vinylNoLimitHint =>
      'A agulha nunca levanta: o giro inteiro sai no som, por mais rápido que seja. O que segura passa a ser só o que já foi decodificado.';

  @override
  String get backgroundBlur => 'Fundo desfocado da capa';

  @override
  String get layout => 'Layout';

  @override
  String get sidebar => 'Barra lateral';

  @override
  String get sidebarExpanded => 'Expandida';

  @override
  String get sidebarRail => 'Só ícones';

  @override
  String get cardSize => 'Tamanho dos cartões';

  @override
  String get sizeSmall => 'Pequeno';

  @override
  String get sizeMedium => 'Médio';

  @override
  String get sizeLarge => 'Grande';

  @override
  String get startPage => 'Página inicial';

  @override
  String get showQueueOnStart => 'Abrir com a fila visível';

  @override
  String get playerBarButtons =>
      'Botões da barra do player (arraste para ordenar)';

  @override
  String get homeSections => 'Seções do Início (arraste para ordenar)';

  @override
  String get behavior => 'Comportamento';

  @override
  String get songTap => 'Ao clicar numa música';

  @override
  String get tapPlayFromHere => 'Tocar a lista a partir dela';

  @override
  String get tapPlayOne => 'Tocar só ela';

  @override
  String get shortcuts => 'Atalhos de teclado';

  @override
  String get shortcutsList =>
      'Espaço: tocar/pausar • Ctrl+→/←: próxima/anterior • Shift+→/←: ±10 s • Ctrl+F: buscar';

  @override
  String get exportProfile => 'Exportar perfil';

  @override
  String get exportProfileHint =>
      'Copia tema e layout como JSON (para guardar ou compartilhar)';

  @override
  String get profileCopied => 'Perfil copiado para a área de transferência';

  @override
  String get importProfile => 'Importar perfil';

  @override
  String get importProfileHint => 'Cola um perfil JSON copiado antes';

  @override
  String get profileImported => 'Perfil aplicado';

  @override
  String get profileInvalid =>
      'A área de transferência não tem um perfil válido';

  @override
  String get volume => 'Volume';

  @override
  String get trayIcon => 'Ícone na bandeja do sistema';

  @override
  String get closeToTray => 'Fechar para a bandeja';

  @override
  String get closeToTrayHint =>
      'Fechar a janela deixa a música tocando; sair pelo menu da bandeja.';

  @override
  String get miniPlayer => 'Mini player';

  @override
  String get expand => 'Expandir';

  @override
  String get downloadOffline => 'Baixar para ouvir offline';

  @override
  String get availableOffline => 'Disponível offline (toque para remover)';

  @override
  String downloadingCount(int done, int total) {
    return 'Baixando $done de $total';
  }

  @override
  String get removeOfflineQuestion => 'Remover das músicas baixadas?';

  @override
  String get downloads => 'Baixadas';

  @override
  String get downloadsHint =>
      'Álbuns e playlists baixados tocam mesmo sem internet ou com o servidor desligado.';

  @override
  String get mixSynced => 'sincronizada';

  @override
  String get mixSimple => 'simples';

  @override
  String get automixOnWaiting => 'AutoMix ligado — analisando a próxima música';

  @override
  String get filterSongs => 'Filtrar por música, artista ou álbum';

  @override
  String get devices => 'Aparelhos';

  @override
  String get localAddress => 'Endereço na rede de casa (opcional)';

  @override
  String get localAddressHint =>
      'Usado quando estiver na mesma rede do servidor: mais rápido. Fora de casa, vale o endereço principal.';

  @override
  String get localAddressNone => 'Não configurado';

  @override
  String get localAddressInUse => 'em uso agora';

  @override
  String get localAddressAway => 'fora de alcance agora (usando o principal)';

  @override
  String get portal => 'Portal';

  @override
  String get portalHint =>
      'Um endereço fixo que diz onde o servidor está agora. Quando o endereço do servidor muda, o app descobre o novo sozinho.';

  @override
  String get portalFingerprint => 'Impressão digital';

  @override
  String get portalFingerprintHint =>
      'Confira com quem te passou o link. É o que garante que o servidor é o dele, e não o de outra pessoa.';

  @override
  String get commands => 'Comandos';

  @override
  String get commandsHint =>
      'Regras do tipo \"quando acontecer isto, faça aquilo\". O app só volta a tocar o que ele mesmo pausou: se você pausou na mão, ele não sai tocando sozinho.';

  @override
  String get commandsWhen => 'Quando acontecer';

  @override
  String get pauseOnVolumeZero => 'Volume no mínimo pausa';

  @override
  String get pauseOnVolumeZeroHintMobile =>
      'Abaixar o volume do aparelho até o fim pausa; subir volta a tocar.';

  @override
  String get pauseOnVolumeZeroHintDesktop =>
      'Zerar o volume do app pausa; subir volta a tocar.';

  @override
  String get pauseOnUnplug => 'Tirar o fone pausa';

  @override
  String get pauseOnUnplugHint =>
      'Sem isso a música continuaria no alto-falante.';

  @override
  String get commandsKeepOpen => 'Para o app não fechar sozinho';

  @override
  String get keepAliveWhenPaused => 'Manter o app vivo quando pausado';

  @override
  String get keepAliveWhenPausedHint =>
      'Desligado, o Android pode fechar o app enquanto ele está pausado, e você volta e perde a fila. Ligado, a notificação fica na barra. Vale ao abrir o app de novo.';

  @override
  String get batteryUnrestricted => 'Bateria sem restrição';

  @override
  String get batteryUnrestrictedOk =>
      'Liberado: o sistema não vai fechar o app em segundo plano.';

  @override
  String get batteryUnrestrictedBad =>
      'O sistema pode fechar o app em segundo plano para poupar bateria.';

  @override
  String get batteryUnrestrictedFix => 'Liberar';

  @override
  String get closeToTrayWarn =>
      'Fechar a janela encerra o app e a música para. Ligue \"fechar para a bandeja\" em Computador para ele só sumir da tela.';

  @override
  String get trayGoneWarn =>
      'Cuidado: com o ícone da bandeja desligado e \"fechar para a bandeja\" ligado, o app some sem deixar como reabrir.';

  @override
  String get generatePlaylist => 'Gerar playlist';

  @override
  String get generateHint =>
      'Escolha como a playlist deve ser montada. Quem escolhe as músicas é a análise do AudioMuse.';

  @override
  String get genSeed => 'Música de partida';

  @override
  String get genSeedNone => 'Nenhuma — a biblioteca toda';

  @override
  String get genGuide => 'Guiar por';

  @override
  String get genGenre => 'Gênero';

  @override
  String get genAny => 'Qualquer';

  @override
  String get genEra => 'Época';

  @override
  String get genByMinutes => 'Por tempo';

  @override
  String get genByCount => 'Por número';

  @override
  String get genOnlyStarred => 'Só favoritas';

  @override
  String get genOnlyDownloaded => 'Só baixadas';

  @override
  String get genOnlyDownloadedHint =>
      'Funciona sem internet, com o que já está no aparelho.';

  @override
  String get genDo => 'Gerar';

  @override
  String get genAgain => 'Gerar de novo';

  @override
  String get genSave => 'Salvar como playlist';

  @override
  String genMinutes(int n) {
    return '$n min';
  }

  @override
  String genSongs(int n) {
    return '$n músicas';
  }

  @override
  String genResult(int n, int d) {
    return '$n músicas · $d min';
  }

  @override
  String get recommend => 'Recomendações';

  @override
  String get recommendHint =>
      'Quais músicas a análise do AudioMuse escolhe para o rádio, o mix instantâneo e a fila infinita. Não confunda com o AutoMix, que só costura uma música na outra.';

  @override
  String get radioSheetTitle => 'Rádio';

  @override
  String get radioSheetHint =>
      'Toque no jeito de escolher as próximas. Menos \"Deixar o servidor escolher\", todos são contados aqui no aparelho.';

  @override
  String get radioSheetOnline =>
      'Sem a análise no aparelho, só \"Deixar o servidor escolher\" muda algo — os outros caem nele.';

  @override
  String get recommendStyleSound => 'Parecida no som';

  @override
  String get recommendStyleSoundHint => 'O timbre e o arranjo. É o padrão.';

  @override
  String get recommendStyleMood => 'Mesmo clima';

  @override
  String get recommendStyleMoodHint =>
      'Dançante, agressiva, feliz, festa, relaxada, triste.';

  @override
  String get recommendStyleGenre => 'Mesmo estilo musical';

  @override
  String get recommendStyleGenreHint =>
      'Os gêneros que a análise reconheceu na música.';

  @override
  String get recommendStyleEra => 'Mesma época';

  @override
  String get recommendStyleEraHint => 'Anos próximos, com o som desempatando.';

  @override
  String get recommendStyleLyrics => 'Mesmo assunto';

  @override
  String get recommendStyleLyricsHint => 'Pelo que a letra fala.';

  @override
  String get recommendStyleMix => 'Combina pra emendar';

  @override
  String get recommendStyleMixHint =>
      'Andamento próximo e tom que casa, como os DJs fazem.';

  @override
  String get recommendStyleServer => 'Deixar o servidor escolher';

  @override
  String get recommendStyleServerHint =>
      'A resposta do próprio AudioMuse no servidor. Sem ele, o aparelho imita a conta dele: três quartos letra, um quarto som.';

  @override
  String get recommendOffline => 'Guardar no aparelho (funciona sem internet)';

  @override
  String get recommendOfflineHint =>
      'Baixa uma vez o resultado da análise do AudioMuse. Depois as parecidas saem na hora, sem internet, e gastando menos bateria do que perguntar ao servidor.';

  @override
  String recommendReady(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String nString = nNumberFormat.format(n);

    return '$nString músicas prontas no aparelho';
  }

  @override
  String get recommendDownloading => 'Baixando…';

  @override
  String get recommendNoServer =>
      'Configure o servidor de análise em Conta e servidor para poder baixar.';

  @override
  String get recommendUpdate => 'Procurar atualização';

  @override
  String get recommendStyleNeedsVectors =>
      'Precisa da análise guardada no aparelho';

  @override
  String get recommendFallback =>
      'Quem responde é o servidor: os métodos contados no aparelho precisam da análise guardada aqui.';

  @override
  String radioStyleWontApply(String style) {
    return '“$style” precisa da análise guardada no aparelho. Por enquanto quem responde é o servidor.';
  }

  @override
  String get radioArtists => 'Artista repetido na rádio';

  @override
  String get radioArtistsVary => 'Variar artistas';

  @override
  String get radioArtistsVaryHint =>
      'Nada do mesmo artista nas últimas 5, no máximo 4 a cada 30';

  @override
  String get radioArtistsSpread => 'Só não colar';

  @override
  String get radioArtistsSpreadHint =>
      'Pode repetir, só não duas seguidas do mesmo artista';

  @override
  String get radioArtistsFree => 'À vontade';

  @override
  String get radioArtistsFreeHint =>
      'O artista repete quanto for; só a música não repete';

  @override
  String get recommendTurnOn => 'Guardar no aparelho';

  @override
  String get localAddressOk => 'O endereço de casa respondeu e já está em uso';

  @override
  String get localAddressNotNow =>
      'Não respondeu agora; será usado quando você estiver em casa';

  @override
  String get save => 'Salvar';

  @override
  String get remove => 'Remover';

  @override
  String get playOn => 'Tocar em';

  @override
  String get thisDevice => 'Este aparelho';

  @override
  String devicePlaying(String title) {
    return 'Tocando: $title';
  }

  @override
  String devicePaused(String title) {
    return 'Pausado: $title';
  }

  @override
  String get deviceIdle => 'Parado';

  @override
  String get sleepTimer => 'Timer para dormir';

  @override
  String get sleepTimerHint =>
      'A música para sozinha; o volume abaixa aos poucos antes.';

  @override
  String sleepTimerActive(String time) {
    return 'Para em $time';
  }

  @override
  String get sleepTimerEndOfTrackActive => 'Para no fim desta música';

  @override
  String get sleepTimerEndOfTrack => 'No fim desta música';

  @override
  String sleepTimerMinutes(int minutes) {
    return '$minutes minutos';
  }

  @override
  String get sleepTimerAdd10 => 'Mais 10 minutos';

  @override
  String get sleepTimerOff => 'Desligar o timer';

  @override
  String get sleepTimerDone => 'Timer para dormir: música pausada';

  @override
  String get deviceOffline => 'Fora de alcance';

  @override
  String get deviceControlling => 'Controlando daqui';

  @override
  String playingOn(String device) {
    return 'Tocando em $device';
  }

  @override
  String get noDevicesFound =>
      'Nenhum outro aparelho encontrado. Abra o BKmasterplayer no outro aparelho, com a mesma conta e na mesma rede.';

  @override
  String get addDeviceByAddress => 'Adicionar pelo endereço';

  @override
  String get addDeviceHint => 'IP do aparelho (ex.: o do Tailscale, 100.x.y.z)';

  @override
  String get deviceNotFound =>
      'Nenhum BKmasterplayer desta conta respondeu nesse endereço';

  @override
  String connectFailed(String device) {
    return 'Não foi possível conectar a $device';
  }

  @override
  String connectAuthFailed(String device) {
    return '$device não provou ser da sua conta. Entre de novo na conta nos dois aparelhos.';
  }

  @override
  String get connectNeedsLogin =>
      'Toque para ativar o Connect protegido neste aparelho (pede a senha da conta uma vez). Desde essa versão, a senha do servidor não passa mais de um aparelho para outro.';

  @override
  String get deviceNeedsLogin => 'Precisa entrar de novo na conta';

  @override
  String get connectEnableTitle => 'Ativar o Connect protegido';

  @override
  String connectPasswordHint(String user) {
    return 'Senha da conta $user. Ela não sai do aparelho: vira uma chave que só os aparelhos da sua conta têm. Faça o mesmo nos outros aparelhos.';
  }

  @override
  String get connectEnabledNow => 'Connect protegido ativado neste aparelho';

  @override
  String get connectWrongPassword => 'A senha não confere com a da conta';

  @override
  String get connectSection => 'Outros aparelhos (Connect)';

  @override
  String get connectEnable => 'Tocar e controlar entre aparelhos';

  @override
  String get connectEnableHint =>
      'Este aparelho aparece para os outros com a mesma conta e pode ser controlado por eles, como no Spotify Connect.';

  @override
  String get deviceName => 'Nome deste aparelho';

  @override
  String get or => 'ou';

  @override
  String get useLocalMusic => 'Usar só as músicas do aparelho';

  @override
  String get useLocalMusicHint =>
      'Sem servidor: toca os arquivos de uma pasta deste aparelho. Dá para configurar as pastas depois, nos Ajustes.';

  @override
  String get musicFolder => 'Pasta das músicas';

  @override
  String get musicFolderHint =>
      'O BKmasterplayer lê as músicas desta pasta e das subpastas.';

  @override
  String get chooseOtherFolder => 'Escolher outra';

  @override
  String get useThisFolder => 'Usar esta pasta';

  @override
  String get musicPermissionDenied =>
      'Sem permissão para ler as músicas do aparelho. Libere em Configurações do Android → Apps → BKmasterplayer → Permissões.';

  @override
  String get noLocalSongs => 'Nenhuma música encontrada nessa pasta.';

  @override
  String scanningMusic(int count) {
    return 'Lendo as músicas… $count arquivos';
  }

  @override
  String localSongCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count músicas',
      one: '1 música',
      zero: 'Nenhuma música',
    );
    return '$_temp0';
  }

  @override
  String get addFolder => 'Adicionar pasta';

  @override
  String get rescanLibrary => 'Atualizar a biblioteca';

  @override
  String get lastFmKey => 'Chave da API do Last.fm';

  @override
  String get lastFmKeyHint =>
      'Não configurada: rádio e mix sem AudioMuse usam só o servidor';

  @override
  String get lastFmKeySet => 'Configurada';

  @override
  String get lastFmKeyHelp =>
      'Grátis: crie em last.fm/api/account/create e copie a \"API key\".';

  @override
  String get lastFmKeyOk => 'Chave do Last.fm funcionando';

  @override
  String get lastFmKeyBad =>
      'O Last.fm recusou essa chave (confira se copiou a API key certa)';

  @override
  String get lastFmForRadio => 'Usar o Last.fm para músicas parecidas';

  @override
  String get lastFmForRadioHint =>
      'No mix instantâneo e na rádio, quando o servidor não tem o AudioMuse e nas músicas do aparelho.';

  @override
  String jamRequestTitle(String name) {
    return '$name quer entrar na sua Festa';
  }

  @override
  String jamRequestBody(String via) {
    return 'Pedido $via. Quem entra pode adicionar músicas e controlar o que toca.';
  }

  @override
  String get viaWifi => 'pelo Wi-Fi';

  @override
  String get viaBluetooth => 'por Bluetooth';

  @override
  String get jamAlwaysAccept => 'Aceitar sempre esta pessoa';

  @override
  String get accept => 'Aceitar';

  @override
  String get reject => 'Recusar';

  @override
  String get startJam => 'Começar uma Festa';

  @override
  String get startJamHint =>
      'Quem estiver perto com o BKmasterplayer pode pedir para entrar, adicionar músicas e controlar. Você aprova cada pessoa.';

  @override
  String jamWaiting(String name) {
    return 'Pedindo para entrar na Festa de $name… Espere a pessoa aceitar.';
  }

  @override
  String get jamRejected => 'O pedido não foi aceito.';

  @override
  String get jamEnded => 'A Festa acabou.';

  @override
  String get jamCopyAddress => 'Copiar';

  @override
  String get jamAddressCopied => 'Copiado';

  @override
  String get jamClose => 'Fechar';

  @override
  String get jamQrHint =>
      'Aponte a câmera do celular para este código — ele abre o app e entra na Festa.';

  @override
  String get jamShowQr => 'Mostrar QR';

  @override
  String get jamJoinByQr =>
      'Por QR: aponte a câmera do celular para o código que aparece no aparelho de quem abriu a Festa. Não precisa de leitor nem de permissão.';

  @override
  String get jamJoinByAddress => 'Entrar por endereço';

  @override
  String get jamJoinByAddressHint =>
      'Quando a Festa não aparece sozinha — no iPhone, ou em Wi-Fi que filtra. Peça o endereço a quem abriu.';

  @override
  String get jamMyAddress => 'Seu endereço, para quem digitar à mão';

  @override
  String get jamAddressBad => 'Não entendi esse endereço.';

  @override
  String get jamsNearby => 'Festas por perto';

  @override
  String get jamSearching =>
      'Procurando… Peça para quem está tocando abrir uma Festa no BKmasterplayer.';

  @override
  String get jamBluetoothUnavailable =>
      'Este celular não tem o Google Play Services. Para ir por Bluetooth, ligue a chave \"Bluetooth sem Google Play Services\" (nos dois celulares), ou fiquem no mesmo Wi-Fi.';

  @override
  String get jamBluetoothFailed =>
      'Não deu para procurar por Bluetooth. Ligue o Bluetooth e a localização, deixe o app usar \"Dispositivos próximos\" e \"Localização\" e toque em atualizar.';

  @override
  String get jamOpenPermissions => 'Abrir permissões do app';

  @override
  String get jamPlainBt => 'Bluetooth sem Google Play Services';

  @override
  String get jamPlainBtHint =>
      'Para celular sem Play Services (LineageOS, Huawei…). Os dois celulares precisam ligar esta chave. É mais lento que o Wi-Fi.';

  @override
  String get jamPlainBtFailed =>
      'Não deu para procurar por Bluetooth. Ligue o Bluetooth e a localização e toque em atualizar.';

  @override
  String get jamBtOff => 'Ligue o Bluetooth do celular primeiro.';

  @override
  String get jamPlainBtHostFailed =>
      'Não deu para abrir a Festa por Bluetooth neste celular.';

  @override
  String get jamPairedPick => 'Não apareceu? Escolher um celular pareado';

  @override
  String get jamPairedTitle => 'Celulares pareados';

  @override
  String get jamPairedHint =>
      'Pareie os dois celulares nas configurações de Bluetooth do sistema. Quem abriu a Festa precisa estar com a chave do Bluetooth ligada.';

  @override
  String get jamPairedNone => 'Nenhum celular pareado ainda.';

  @override
  String jamOf(String name) {
    return 'Festa de $name';
  }

  @override
  String get join => 'Entrar';

  @override
  String get jamOpen => 'Sua Festa está aberta';

  @override
  String jamOpenHint(String name) {
    return 'Aparece como \"$name\" para quem está perto.';
  }

  @override
  String get jamLeave => 'Sair';

  @override
  String jamBarHosting(int n) {
    return 'Festa aberta · $n na sala';
  }

  @override
  String jamBarGuest(String nome) {
    return 'Na Festa de $nome';
  }

  @override
  String get endJam => 'Encerrar';

  @override
  String jamPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pessoas na Festa',
      one: '1 pessoa na Festa',
      zero: 'Ninguém na Festa',
    );
    return '$_temp0';
  }

  @override
  String get jamNobodyYet =>
      'Quando alguém pedir para entrar, você vai ver o pedido aqui e num aviso.';

  @override
  String get leaveJam => 'Sair';

  @override
  String get jamMine => 'Minhas';

  @override
  String get jamQueueTitle => 'Fila da Festa';

  @override
  String get jamQueueEmpty => 'Nada na fila ainda: adicione uma música.';

  @override
  String addedBy(String name) {
    return 'por $name';
  }

  @override
  String get jamSearchHost => 'Buscar nas músicas da Festa';

  @override
  String jamAdded(String title) {
    return '\"$title\" entrou na fila';
  }

  @override
  String get jamSendFile => 'Mandar um arquivo do aparelho';

  @override
  String get jamSendFileHint =>
      'Escolha uma música deste aparelho para tocar na Festa.';

  @override
  String get jamSearchMine => 'Buscar nas suas músicas para mandar';

  @override
  String jamSending(String title) {
    return 'Mandando \"$title\"…';
  }

  @override
  String get jamSent => 'Na fila da Festa';

  @override
  String get jamSendFailed => 'Não deu para mandar';

  @override
  String get jamAddToParty => 'Adicionar à Festa';

  @override
  String get jamTabParty => 'Da Festa';

  @override
  String get jamWaitingSend => 'Na fila para enviar';

  @override
  String get jamOpenPlayer => 'Abrir o player';

  @override
  String get jamJoinedHint =>
      'Use o player como sempre: o que você tocar ou puser na fila, de qualquer tela, vai para a Festa.';

  @override
  String jamSentToParty(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count músicas indo para a Festa',
      one: '1 música indo para a Festa',
    );
    return '$_temp0';
  }

  @override
  String get jamMenuHint => 'Tocar junto com quem está perto';

  @override
  String get jamAllowlist => 'Aceitos automaticamente na Festa';

  @override
  String get jamAllowlistEmpty => 'Ninguém: todo pedido espera você aceitar.';

  @override
  String get jamAllowlistHint =>
      'Estas pessoas entram na sua Festa sem pedir. Toque no X para tirar.';

  @override
  String get jamNearbyAlerts => 'Avisar quando houver uma Festa por perto';

  @override
  String get jamNearbyAlertsHint =>
      'Usa o Bluetooth em modo econômico, mesmo com o app fechado.';

  @override
  String get joinJamNoAccount => 'Entrar numa Festa por perto (sem conta)';

  @override
  String get downloadAll => 'Baixar todas as músicas do servidor';

  @override
  String get downloadAllHint =>
      'Para ouvir tudo sem internet. Ocupa bastante espaço.';

  @override
  String readingLibrary(int count) {
    return 'Lendo a biblioteca… $count músicas';
  }

  @override
  String downloadAllConfirm(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count músicas',
      one: '1 música',
    );
    return 'Baixar $_temp0 (cerca de $size)? Elas ficam neste aparelho e tocam sem internet; dá para tirar depois em Downloads.';
  }

  @override
  String get downloadAllMobileData =>
      'Você está nos dados móveis: é melhor baixar no Wi-Fi.';

  @override
  String get downloadAllUpToDate => 'Já está tudo baixado nesta qualidade.';

  @override
  String downloadAllReplace(String quality) {
    return 'O que já baixou em $quality sai do aparelho, e tudo baixa de novo nesta qualidade.';
  }

  @override
  String get wholeLibrary => 'Biblioteca inteira';

  @override
  String get downloadNew => 'Baixar as novas';

  @override
  String get download => 'Baixar';

  @override
  String get onlineMeta => 'Letras e capas da internet';

  @override
  String get onlineLyrics => 'Buscar letras que faltam';

  @override
  String get onlineLyricsHint =>
      'Quando o servidor ou o arquivo não tem a letra: LRCLIB (com letras sincronizadas) e, com a sua chave, Musixmatch. A fonte aparece embaixo da letra.';

  @override
  String get musixmatchKey => 'Chave da API do Musixmatch';

  @override
  String get musixmatchKeyHint => 'Opcional: sem ela, as letras vêm do LRCLIB.';

  @override
  String get musixmatchKeyHelp =>
      'Da conta de desenvolvedor em developer.musixmatch.com. Letra inteira exige um plano comercial da Musixmatch; o app mostra o aviso de direitos e faz o registro de exibição que os termos pedem. No plano gratuito (só parte da letra), o app usa as outras fontes.';

  @override
  String get onlineCovers => 'Buscar capas que faltam';

  @override
  String get onlineCoversHint =>
      'Nas músicas do aparelho sem capa: procura o álbum no Cover Art Archive (MusicBrainz) e no Deezer.';

  @override
  String get djModeFrom => 'Modo DJ a partir desta música';

  @override
  String get djModeOn =>
      'Modo DJ ligado: o AudioMuse e o AutoMix escolhem a próxima pelo melhor encaixe (toque para desligar)';

  @override
  String get djModeOff =>
      'Modo DJ: deixar o AudioMuse e o AutoMix escolherem as próximas';

  @override
  String get settingsAccount => 'Conta e servidor';

  @override
  String get settingsLook => 'Personalização gráfica';

  @override
  String get settingsLookHint =>
      'Temas, cores, fontes, fundo e estrutura das telas';

  @override
  String get settingsStorage => 'Downloads e cache';

  @override
  String get settingsSources => 'Letras, capas e Last.fm';

  @override
  String get settingsDevices => 'Aparelhos e Festa';

  @override
  String get language => 'Idioma';

  @override
  String get languageSystem => 'Do sistema';

  @override
  String get licenses => 'Licenças de código aberto';

  @override
  String appVersion(String version) {
    return 'Versão $version';
  }

  @override
  String get diagnostics => 'Diagnóstico';

  @override
  String get diagnosticsSubtitle =>
      'Erros registrados e o relatório para mandar junto com um problema';

  @override
  String get diagnosticsHint =>
      'O app registra os erros que acontecem. Ao pedir ajuda com um problema, mande o relatório: ele não leva sua senha, tokens, o endereço do servidor nem o seu usuário.';

  @override
  String diagnosticsErrors(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count erros nesta sessão',
      one: '1 erro nesta sessão',
      zero: 'Nenhum erro nesta sessão',
    );
    return '$_temp0';
  }

  @override
  String get diagnosticsCopy => 'Copiar relatório';

  @override
  String get diagnosticsSave => 'Salvar relatório';

  @override
  String get diagnosticsClear => 'Limpar registro';

  @override
  String get diagnosticsCopied => 'Relatório copiado';

  @override
  String get diagnosticsCleared => 'Registro limpo';

  @override
  String get diagnosticsEmpty => 'Nada registrado ainda.';

  @override
  String get startupFailed => 'O motor de áudio não iniciou';

  @override
  String get startupFailedHint =>
      'Feche e abra o app de novo. Se continuar, copie o relatório abaixo e mande junto com o problema.';

  @override
  String get fontCredits =>
      'Fontes dos temas: Nunito, Space Grotesk, JetBrains Mono, Playfair Display e Bebas Neue (SIL Open Font License).';

  @override
  String get openDownloads => 'Abrir os downloads';

  @override
  String get openDownloadsHint =>
      'Álbuns, playlists e a biblioteca inteira para ouvir sem internet';

  @override
  String get lookColors => 'Cores';

  @override
  String get lookFonts => 'Fontes';

  @override
  String get lookShapes => 'Formas e tamanhos';

  @override
  String get lookBackground => 'Fundo';

  @override
  String get lookStructure => 'Estrutura das telas';

  @override
  String get lookMotion => 'Animações';

  @override
  String get lookEditHint => 'Tudo muda na hora; o próprio app é a prévia.';

  @override
  String get original => 'original';

  @override
  String get colorSource => 'Cor do app';

  @override
  String get colorFromCover => 'Da capa que toca (original)';

  @override
  String get colorFixed => 'Cor fixa';

  @override
  String get baseColor => 'Cor base';

  @override
  String get baseColorHint =>
      'Com a cor da capa, é a usada quando nada está tocando.';

  @override
  String get pickColor => 'Escolher cor…';

  @override
  String get colorHex => 'Código';

  @override
  String get hue => 'Matiz';

  @override
  String get saturation => 'Saturação';

  @override
  String get brightness => 'Brilho';

  @override
  String get useThis => 'Usar';

  @override
  String get paletteStyle => 'Estilo da paleta';

  @override
  String get variantTonalSpot => 'Tonal (original)';

  @override
  String get variantFidelity => 'Fiel à cor';

  @override
  String get variantMonochrome => 'Monocromática';

  @override
  String get variantNeutral => 'Neutra';

  @override
  String get variantVibrant => 'Vibrante';

  @override
  String get variantExpressive => 'Expressiva';

  @override
  String get variantContent => 'Conteúdo';

  @override
  String get variantRainbow => 'Arco-íris';

  @override
  String get variantFruitSalad => 'Salada de frutas';

  @override
  String get contrast => 'Contraste';

  @override
  String get contrastSoft => 'Suave';

  @override
  String get contrastStandard => 'Padrão';

  @override
  String get contrastMax => 'Máximo';

  @override
  String get manualColors => 'Cores à mão';

  @override
  String get manualColorsHint =>
      'Trocam a cor calculada. O × volta ao automático.';

  @override
  String get colorPrimary => 'Principal';

  @override
  String get colorSecondary => 'Secundária';

  @override
  String get colorTertiary => 'Terciária';

  @override
  String get colorBackground => 'Fundo';

  @override
  String get colorText => 'Texto';

  @override
  String get automatic => 'Automática';

  @override
  String get fontTitles => 'Títulos';

  @override
  String get fontBody => 'Texto';

  @override
  String get fontSystem => 'Do sistema (original)';

  @override
  String get fontSample => 'A música certa, na hora certa';

  @override
  String get buttons => 'Botões';

  @override
  String get buttonFilled => 'Cheio (original)';

  @override
  String get buttonTonal => 'Suave';

  @override
  String get buttonOutlined => 'Contorno';

  @override
  String get cards => 'Cartões';

  @override
  String get cardFlat => 'Liso (original)';

  @override
  String get cardElevated => 'Com sombra';

  @override
  String get cardOutlined => 'Contorno';

  @override
  String get preview => 'Prévia';

  @override
  String get backgroundStyle => 'Fundo das telas';

  @override
  String get bgSolid => 'Liso (original)';

  @override
  String get bgGradient => 'Gradiente';

  @override
  String get bgCover => 'Capa desfocada';

  @override
  String get bgImage => 'Imagem';

  @override
  String get chooseImage => 'Escolher imagem…';

  @override
  String get imageTooBig => 'Imagem grande demais (máximo 12 MB)';

  @override
  String get backgroundDim => 'Cor do tema por cima';

  @override
  String get backgroundDimHint => 'Mais alto deixa o texto mais legível.';

  @override
  String get sidebarTabs => 'Abas da barra lateral';

  @override
  String get sidebarTabsHint =>
      'Computador e tablet. Arraste para mudar a ordem.';

  @override
  String get mobileTabs => 'Abas do celular';

  @override
  String get mobileTabsHint =>
      'De 2 a 4, além de Ajustes (sempre no fim). Arraste para mudar a ordem.';

  @override
  String get mobileTabsLimit =>
      'O celular comporta de 2 a 4 abas, além de Ajustes';

  @override
  String get navLabels => 'Nome das abas';

  @override
  String get labelsAuto => 'Automático (original)';

  @override
  String get labelsAll => 'Sempre';

  @override
  String get labelsSelected => 'Só a aberta';

  @override
  String get labelsNone => 'Nunca';

  @override
  String get playerStyle => 'Barra do player';

  @override
  String get playerDocked => 'Grudada (original)';

  @override
  String get playerFloating => 'Flutuante';

  @override
  String get transitions => 'Troca de telas';

  @override
  String get transDefault => 'Padrão (original)';

  @override
  String get transFade => 'Esmaecer';

  @override
  String get transSlide => 'Deslizar';

  @override
  String get transNone => 'Sem animação';

  @override
  String get animSpeed => 'Animações';

  @override
  String get animNormal => 'Normais (original)';

  @override
  String get animFast => 'Rápidas';

  @override
  String get animOff => 'Desligadas';

  @override
  String get themes => 'Temas';

  @override
  String get themesHint =>
      'Toque para aplicar; segure (ou ⋮) para mais opções.';

  @override
  String get themeOriginal => 'BKmasterplayer (original)';

  @override
  String get themeVinyl => 'Vinil';

  @override
  String get themePaper => 'Papel';

  @override
  String get themeContrast => 'Alto contraste';

  @override
  String get themeAuto => 'Automático';

  @override
  String get saveAsTheme => 'Salvar o visual atual como tema';

  @override
  String get themeName => 'Nome do tema';

  @override
  String get myTheme => 'Meu tema';

  @override
  String themeSaved(String name) {
    return 'Tema \"$name\" salvo';
  }

  @override
  String get applyTheme => 'Aplicar';

  @override
  String get duplicate => 'Duplicar';

  @override
  String copyOf(String name) {
    return '$name (cópia)';
  }

  @override
  String get saveChangesHere => 'Salvar as mudanças neste tema';

  @override
  String get exportThemeFile => 'Exportar arquivo';

  @override
  String get importTheme => 'Importar tema (arquivo)';

  @override
  String themeImported(String name) {
    return 'Tema \"$name\" importado e aplicado';
  }

  @override
  String get backupFiles => 'Backup e arquivos';

  @override
  String get exportBackup => 'Exportar backup completo';

  @override
  String get exportBackupHint =>
      'Todos os seus temas e o visual atual num arquivo';

  @override
  String get restoreBackup => 'Restaurar backup (arquivo)';

  @override
  String get restoreBackupConfirm =>
      'Trocar seus temas e o visual atual pelos do backup? O estado de agora fica guardado nos backups automáticos.';

  @override
  String get restore => 'Restaurar';

  @override
  String get backupRestored => 'Backup restaurado';

  @override
  String get autoBackups => 'Backups automáticos';

  @override
  String get autoBackupsHint =>
      'Feitos antes de cada troca grande (os 10 últimos)';

  @override
  String get noAutoBackups =>
      'Nenhum ainda: aparecem quando você troca de tema com mudanças não salvas, importa ou restaura.';

  @override
  String get fileSaved => 'Arquivo salvo';

  @override
  String get invalidThemeFile =>
      'Arquivo inválido: não é um tema ou backup do BKmasterplayer';

  @override
  String get textProfiles => 'Como texto (área de transferência)';

  @override
  String deleteThemeConfirm(String name) {
    return 'Excluir o tema \"$name\"?';
  }

  @override
  String get backToOriginal => 'Voltar à aparência original';

  @override
  String get backToOriginalHint =>
      'O tema BKmasterplayer, como o app vem (o visual de agora fica nos backups automáticos se não estiver salvo).';

  @override
  String get party => 'Festa';

  @override
  String lyricsSource(String source) {
    return 'Letra: $source';
  }

  @override
  String get lastFmCredit => 'Dados do Last.fm';

  @override
  String get lastFmCreditHint =>
      'Músicas e artistas parecidos, mais tocadas e biografias vêm do Last.fm. Toque para abrir o site.';

  @override
  String get openOnLastFm => 'Ver no Last.fm';

  @override
  String get automixTapStatus => 'Toque para ver o estado do AutoMix';

  @override
  String get mixNowPlaying => 'Tocando agora';

  @override
  String get mixUpNext => 'Próxima';

  @override
  String get mixNoNext => 'Sem próxima música na fila';

  @override
  String get mixAnalyzing => 'Analisando…';

  @override
  String get beatReliable => 'batida confiável';

  @override
  String get beatUnreliable => 'batida não confiável';

  @override
  String get automixWaitingAnalysis =>
      'Esperando as análises das duas músicas para planejar a transição.';

  @override
  String get automixOffStatus =>
      'Desligado: as músicas trocam do jeito normal (crossfade ou sem pausa).';

  @override
  String get automixSettingsLink => 'Ajustes do AutoMix';

  @override
  String get automixUnreliableHelp =>
      'Para sincronizar, as batidas precisam cair numa grade fixa (±10 ms) em boa parte do trecho. Música tocada ao vivo, com andamento que varia, costuma não passar; aí a transição fica simples.';

  @override
  String get updates => 'Atualizações';

  @override
  String get updateCheckOnOpen => 'Procurar versão nova ao abrir';

  @override
  String get updateCheckOnOpenHint =>
      'Pergunta ao GitHub qual é a última versão; nada seu é enviado.';

  @override
  String get updateAutoDownload => 'Baixar sozinho';

  @override
  String get updateAutoDownloadHint =>
      'Baixa em segundo plano (nunca nos dados móveis) e só pergunta na hora de instalar.';

  @override
  String get updateCheckNow => 'Procurar agora';

  @override
  String get updateChecking => 'Procurando…';

  @override
  String get updateUpToDate => 'Você está na versão mais nova.';

  @override
  String updateAvailable(String version) {
    return 'Versão $version disponível';
  }

  @override
  String updateDownloading(int percent) {
    return 'Baixando… $percent%';
  }

  @override
  String updateReady(String version) {
    return 'Versão $version baixada, pronta para instalar';
  }

  @override
  String get updateInstalling => 'Instalando…';

  @override
  String updateFailed(String error) {
    return 'Não deu para atualizar: $error';
  }

  @override
  String get updateNow => 'Atualizar';

  @override
  String get updateInstall => 'Instalar';

  @override
  String get updateLater => 'Depois';

  @override
  String get updateSkip => 'Pular esta versão';

  @override
  String get updateOpenPage => 'Abrir no GitHub';

  @override
  String get updateManualHint =>
      'Este jeito de instalar não se troca sozinho: baixe a versão nova pela página do GitHub.';

  @override
  String get updateIosHint =>
      'No iPhone a versão nova chega pelo SideStore, sem computador: abra ele em My Apps e toque em Update. O botão abaixo adiciona a fonte do BKmasterplayer, se ainda não estiver lá. Na primeira vez, instale o app por essa fonte: só assim ele aparece nas atualizações.';

  @override
  String get updateOpenSideStore => 'Abrir no SideStore';

  @override
  String get updateRestartHint =>
      'O app fecha e abre de novo, já na versão nova.';

  @override
  String get updateAndroidHint =>
      'O Android vai pedir para confirmar a instalação. Na primeira vez, ele pede também para permitir instalar apps deste aplicativo.';

  @override
  String get smartShuffle => 'Aleatório smart';

  @override
  String get smartShuffleFrom => 'Aleatório smart a partir desta';

  @override
  String get smartShuffleHint =>
      'Aprende com você: música ouvida inteira puxa mais do estilo, pulo rápido afasta';

  @override
  String get smartStarting => 'Montando o aleatório smart…';

  @override
  String get smartNothing => 'Não achei músicas para o aleatório smart';

  @override
  String get smartOn =>
      'Aleatório smart ligado: aprende com o que você ouve inteiro e com o que pula (toque para desligar)';

  @override
  String get smartOff => 'Aleatório smart desligado';

  @override
  String smartLessOfThis(String title) {
    return '👎 Menos disso: $title';
  }

  @override
  String get smartUndo => 'Desfazer';

  @override
  String get smartLearned => 'O que ele aprendeu';

  @override
  String get smartLiked => 'Puxando para';

  @override
  String get smartAvoiding => 'Evitando';

  @override
  String get smartNothingYet =>
      'Ainda aprendendo: deixe tocar até o fim o que você gostar e pule logo o que não.';

  @override
  String get smartForget => 'Esquecer';

  @override
  String get smartForgetAll => 'Esquecer tudo';

  @override
  String smartExploreStatus(int n) {
    return 'Explorando 1 música a cada $n';
  }

  @override
  String get smartSearching =>
      'Muitos pulos seguidos: procurando outros estilos';

  @override
  String get smartNeedsVectors =>
      'Sem a análise guardada no aparelho, ele só tira a própria música pulada. Ligue em Configurações → Recomendações.';

  @override
  String smartSamples(int n) {
    return 'Amostras por rodada: $n';
  }

  @override
  String get smartSamplesHint =>
      'Quantas músicas ele puxa de cada vez. Menos = aprende mais rápido.';

  @override
  String get smartStartTitle => 'Começo';

  @override
  String get smartStartVaried => 'Variado';

  @override
  String get smartStartVariedHint =>
      'Sorteio, mas cada amostra de um canto diferente da biblioteca';

  @override
  String get smartStartPure => 'Puro';

  @override
  String get smartStartPureHint =>
      'Sorteio puro: as primeiras podem vir todas do mesmo estilo';

  @override
  String get smartExploreTitle => 'Exploração';

  @override
  String get smartExploreLow => 'Pouca';

  @override
  String get smartExploreMid => 'Média';

  @override
  String get smartExploreHigh => 'Muita';

  @override
  String smartExploreHint(int n) {
    return 'Uma música fora do que você já aprovou a cada $n';
  }

  @override
  String get smartMemoryTitle => 'Memória';

  @override
  String get smartMemoryShort => 'Curta';

  @override
  String get smartMemoryNormal => 'Média';

  @override
  String get smartMemoryLong => 'Longa';

  @override
  String smartMemoryHint(int n) {
    return 'Cada coisa que você faz perde metade do peso em $n músicas';
  }

  @override
  String get smartMoreButton => 'Mais disso, sempre';

  @override
  String get smartNeverButton => 'Nunca mais esse tipo';

  @override
  String smartMarkedMore(String title) {
    return '➕ Mais disso, sempre: $title';
  }

  @override
  String smartMarkedNever(String title) {
    return '⛔ Nunca mais esse tipo: $title';
  }

  @override
  String smartUnmarked(String title) {
    return 'Marca tirada: $title';
  }

  @override
  String get smartMoreSection => 'Sempre (+)';

  @override
  String get smartNeverSection => 'Nunca (−)';

  @override
  String get smartUnmark => 'Tirar a marca';

  @override
  String get smartMarksTitle => 'Suas marcas (+ e −)';

  @override
  String get smartMarksHint => 'Valem em todo aleatório smart, até você tirar';

  @override
  String get smartNoMarks =>
      'Nenhuma marca ainda. Com o aleatório smart ligado, o − (ao lado do aleatório) e o + (ao lado do repetir) marcam a música que está tocando.';

  @override
  String get smartSavedTab => 'Aleatórios smart';

  @override
  String get smartSave => 'Salvar este estilo';

  @override
  String get smartSaveTitle => 'Salvar o aleatório smart';

  @override
  String get smartSaveName => 'Nome';

  @override
  String get smartSaveHint =>
      'Guarda o que ele aprendeu até aqui: o que está puxando e o que está evitando. Para voltar, abra a aba Aleatórios smart — em qualquer aparelho da sua conta: ele fica guardado no servidor.';

  @override
  String get smartSaveNew => 'Salvar como novo';

  @override
  String smartSaveUpdate(String name) {
    return 'Atualizar \"$name\"';
  }

  @override
  String smartSavedDone(String name) {
    return 'Salvo em Aleatórios smart: $name';
  }

  @override
  String get smartSaveNothing =>
      'Ainda não aprendeu nada para salvar: deixe tocar até o fim o que você gostar.';

  @override
  String get smartSavedEmpty =>
      'Nenhum aleatório smart salvo ainda. Com ele tocando, toque em \"Salvar este estilo\" aqui em cima ou no painel \"O que ele aprendeu\" (🧠) da tela do player. Os salvos em outro aparelho da sua conta aparecem aqui; puxe a lista para baixo para atualizar.';

  @override
  String smartSavedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count músicas puxando',
      one: '1 música puxando',
    );
    return '$_temp0';
  }

  @override
  String smartSavedDeleted(String name) {
    return 'Excluído: $name';
  }

  @override
  String get smartSavedPlaying => 'Tocando agora';

  @override
  String get carScreen => 'Tela do carro';

  @override
  String get carScreenChoose => 'Escolher a tela do carro';

  @override
  String get carScreenChosen => 'Tela do carro escolhida';

  @override
  String get carScreenHint =>
      'Tela da Ender 3 com ESP32, por Bluetooth: mostra a música, a letra e as baterias, e o knob controla o player.';

  @override
  String get carScreenWaiting =>
      'Esperando a tela. Ela conecta sozinha quando ligar.';

  @override
  String get carScreenConnected => 'Conectada';

  @override
  String get carScreenForget => 'Esquecer a tela';

  @override
  String get carScreenSearching => 'Procurando… Ligue a tela perto do celular.';

  @override
  String get carScreenScanFailed =>
      'Não deu para procurar. Ligue o Bluetooth e a localização e libere as permissões do app.';

  @override
  String get screenCustomize => 'Personalizar a tela';

  @override
  String get screenCustomizeTile =>
      'Tela com knob (Ender 3 ou carro): cliques, relógio, letra, disquinho e mais';

  @override
  String get screenCustomizeHint =>
      'As opções vêm da própria tela e cada troca chega nela na hora. O menu do botão dela (segure 2 s) muda as mesmas.';

  @override
  String get screenCustomizeEmpty =>
      'Ligue a tela uma vez para ela mandar as opções.';

  @override
  String get screenDefaults => 'Voltar tudo ao padrão';

  @override
  String get screenSkins => 'Arquivos de personalização';

  @override
  String get screenSkinsHint =>
      'Desenhe o seu relógio e a sua tela de música, com imagens e ajustes prontos. A tela guarda só o arquivo em uso; os outros ficam aqui.';

  @override
  String get screenSkinDefault => 'Padrão';

  @override
  String get screenSkinDefaultHint => 'O desenho de fábrica da tela';

  @override
  String get screenSkinUntitled => 'Sem nome';

  @override
  String get screenSkinClock => 'relógio';

  @override
  String get screenSkinPlayer => 'tela de música';

  @override
  String screenSkinImages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count imagens',
      one: '1 imagem',
    );
    return '$_temp0';
  }

  @override
  String screenSkinPrefs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ajustes',
      one: '1 ajuste',
    );
    return '$_temp0';
  }

  @override
  String get screenSkinAdd => 'Adicionar arquivo';

  @override
  String get screenSkinPaste => 'Colar texto copiado';

  @override
  String get screenSkinExamples => 'Exemplos';

  @override
  String get screenSkinCreate => 'Criar no app';

  @override
  String get screenSkinSavePrefs => 'Salvar estes ajustes como arquivo';

  @override
  String get screenSkinPrefsName => 'Meus ajustes';

  @override
  String get screenSkinNewName => 'Minha tela';

  @override
  String get screenSkinWeb => 'Editor no navegador';

  @override
  String get screenSkinWebHint =>
      'Mais espaço para desenhar, no computador: baixe o arquivo e adicione aqui';

  @override
  String get screenSkinHow => 'Como fazer o seu';

  @override
  String get screenSkinHowText =>
      '1. Toque em Criar no app, ou use o editor no navegador (mais espaço, no computador).\n2. Monte o relógio e a tela de música com textos, formas, barras, ponteiros, a letra da música e imagens. A prévia mostra exatamente o que a tela vai mostrar.\n3. Nos textos, marcadores viram a hora, a data, a música, o tempo e o volume (a lista aparece no editor).\n4. Toque no arquivo para usar: ele chega na tela na hora. Padrão volta ao desenho de fábrica.\n5. Exporte para guardar ou mandar para alguém; Adicionar arquivo abre o .bktela.json de outra pessoa.';

  @override
  String get screenSkinEdit => 'Editar';

  @override
  String get screenSkinExport => 'Exportar';

  @override
  String get screenSkinDelete => 'Apagar';

  @override
  String screenSkinDeleteAsk(String name) {
    return 'Apagar \"$name\"?';
  }

  @override
  String screenSkinAdded(String name) {
    return '\"$name\" adicionado';
  }

  @override
  String get screenSkinErrNotSkin =>
      'Não é um arquivo de personalização da tela (.bktela.json)';

  @override
  String get screenSkinErrTooBig =>
      'Grande demais para a tela (até 6000 bytes)';

  @override
  String get screenSkinErrBadImage =>
      'Uma das imagens do arquivo está estragada';

  @override
  String get screenSkinUse => 'Usar na tela';

  @override
  String get screenSkinName => 'Nome';

  @override
  String get screenSkinUsesDefault => 'Esta tela usa o desenho padrão.';

  @override
  String get screenSkinMakeOwn => 'Fazer a minha';

  @override
  String get screenSkinBackToDefault => 'Voltar ao padrão';

  @override
  String get screenSkinAddElement => 'Adicionar elemento';

  @override
  String get screenSkinElementHint =>
      'Toque num elemento na prévia para escolher e arraste para mover. Os de baixo na lista ficam por cima.';

  @override
  String get screenSkinTextHint =>
      'y é a linha de base das letras. Com largura, o texto alinha dentro dela e rola se não couber.';

  @override
  String get screenSkinTokens => 'Marcadores do texto';

  @override
  String get screenSkinUp => 'Subir';

  @override
  String get screenSkinDown => 'Descer';

  @override
  String get screenSkinDuplicate => 'Duplicar';

  @override
  String get screenSkinImagesTitle => 'Imagens';

  @override
  String get screenSkinImagesHint =>
      'Até 4, de até 128×64. O escuro da imagem acende na tela.';

  @override
  String get screenSkinAddImage => 'Adicionar imagem';

  @override
  String screenSkinImageN(int n) {
    return 'Imagem $n';
  }

  @override
  String get screenSkinImageWidth => 'Largura';

  @override
  String get screenSkinThreshold => 'Claro / escuro';

  @override
  String get screenSkinDither => 'Pontilhado (fotos)';

  @override
  String get screenSkinInvert => 'Inverter';

  @override
  String get screenSkinPreset => 'Predefinição';

  @override
  String get screenSkinPresetHint =>
      'Ajustes que o arquivo liga quando você o escolhe; o resto fica como está.';

  @override
  String get screenSkinNoChange => 'não muda';

  @override
  String screenSkinSize(int bytes, int max) {
    return '$bytes de $max bytes';
  }

  @override
  String screenElement(String type) {
    String _temp0 = intl.Intl.selectLogic(type, {
      'texto': 'Texto',
      'letra': 'Letra da música',
      'barra': 'Barra',
      'disco': 'Disquinho',
      'baterias': 'Baterias',
      'ponteiros': 'Ponteiros',
      'marcas': 'Marcas do relógio',
      'linha': 'Linha',
      'caixa': 'Caixa',
      'circulo': 'Círculo',
      'imagem': 'Imagem',
      'other': '$type',
    });
    return '$_temp0';
  }

  @override
  String screenField(String field) {
    String _temp0 = intl.Intl.selectLogic(field, {
      't': 'Texto',
      'f': 'Fonte',
      'x': 'x',
      'y': 'y',
      'x2': 'x final',
      'y2': 'y final',
      'w': 'Largura',
      'h': 'Altura',
      'r': 'Raio',
      'al': 'Alinhar',
      'de': 'Mostra',
      'borda': 'Borda',
      'cheia': 'Cheia',
      'cheio': 'Cheio',
      'i': 'Imagem',
      'cor': 'Cor',
      'se': 'Aparece',
      'other': '$field',
    });
    return '$_temp0';
  }

  @override
  String screenFieldValue(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'e': 'esquerda',
      'c': 'centro',
      'd': 'direita',
      'musica': 'a música',
      'seg': 'os segundos',
      'vol': 'o volume',
      'sim': 'sim',
      'nao': 'não',
      'acende': 'acende',
      'apaga': 'apaga',
      'inverte': 'inverte',
      'sempre': 'sempre',
      'tocando': 'tocando',
      'pausado': 'pausado',
      'par': 'segundo par',
      'impar': 'segundo ímpar',
      'other': '$value',
    });
    return '$_temp0';
  }
}
