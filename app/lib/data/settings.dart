import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ReplayGainMode { off, track, album, auto }

enum LoopMode { off, all, one }

enum MixStyleSetting { auto, bassSwap, blend, filter, echo, cut }

enum AnalysisModelSetting { auto, small, full }

/// Qualidades da conversão (kbps, MP3; 0 = original). Só MP3: toda instalação
/// do Navidrome converte para ele.
const qualityChoices = [0, 320, 256, 192, 128];

/// Configurações do app (persistidas como JSON). A customização visual
/// completa (tokens de tema e layout) cresce aqui na Fase 4.
@immutable
class AppSettings {
  const AppSettings({
    this.crossfadeSeconds = 0,
    this.replayGainMode = ReplayGainMode.auto,
    this.replayGainPreampDb = 0,
    this.notifications = true,
    this.outputDeviceId,
    this.cacheLimitMb = 4096,
    this.downloadParallel = 3,
    this.transcodeFormat,
    this.maxBitRate = 0,
    this.mobileMaxBitRate = 320,
    this.downloadMaxBitRate = 320,
    this.downloadWifiOnly = false,
    this.volume = 1.0,
    this.locale,
    this.automixEnabled = true,
    this.automixStyle = MixStyleSetting.auto,
    this.automixMaxTempo = 8,
    this.automixBars = 16,
    this.automixMaxSeconds = 40,
    this.automixUnclearSeconds = 8,
    this.automixHarmonic = true,
    this.automixRampBars = 16,
    this.automixTrimSilence = true,
    this.automixRespectAlbums = true,
    this.analysisModel = AnalysisModelSetting.auto,
    this.preAnalyze = true,
    this.analysisServer,
    this.syncQueue = true,
    this.eqEnabled = false,
    this.eqPreamp = 0,
    this.eqGains = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.eqPreset = 'flat',
    this.trayIcon = true,
    this.closeToTray = false,
    this.recommendStyle = 'sound',
    this.radioArtists = 'vary',
    this.smartSamples = 4,
    this.smartStart = 'varied',
    this.smartExplore = 'mid',
    this.smartMemory = 'normal',
    this.recommendOffline = false,
    this.pauseOnVolumeZero = false,
    this.pauseOnUnplug = true,
    this.keepAliveWhenPaused = true,
    this.connectEnabled = true,
    this.deviceName,
    this.carScreen,
    this.screenPrefs = const {},
    this.screenMenu,
    this.screenSkins = const [],
    this.screenSkin,
    this.localFolders = const [],
    this.lastFmApiKey,
    this.lastFmForRadio = true,
    this.jamNearbyAlerts = true,
    this.onlineLyrics = true,
    this.onlineCovers = true,
    this.musixmatchKey,
    this.updateCheck = true,
    this.updateAutoDownload = true,
  });

  final int crossfadeSeconds;
  final ReplayGainMode replayGainMode;
  final double replayGainPreampDb;
  final bool notifications;
  final String? outputDeviceId;
  final int cacheLimitMb;

  /// Músicas baixadas ao mesmo tempo para ouvir offline (1 a 8).
  final int downloadParallel;
  final String? transcodeFormat;

  /// Qualidade nos dados móveis (kbps, MP3); 0 = a mesma do Wi-Fi. Entra em
  /// 320: com a biblioteca em FLAC, "a mesma do Wi-Fi" é 30 a 100 MB por
  /// música no plano de dados.
  final int mobileMaxBitRate;

  /// Qualidade dos downloads offline (kbps, MP3); 0 = o arquivo original. De
  /// fábrica 320: em FLAC a biblioteca ocupa mais que o triplo.
  final int downloadMaxBitRate;

  /// Downloads offline esperam o Wi-Fi (não gastam o plano de dados).
  final bool downloadWifiOnly;
  final int maxBitRate;
  final double volume;
  final String? locale;

  // AutoMix (transição de DJ)
  final bool automixEnabled;
  final MixStyleSetting automixStyle;
  final double automixMaxTempo;
  final int automixBars;
  final double automixMaxSeconds;
  final double automixUnclearSeconds;
  final bool automixHarmonic;
  final int automixRampBars;
  final bool automixTrimSilence;
  final bool automixRespectAlbums;
  final AnalysisModelSetting analysisModel;
  final bool preAnalyze;

  /// Servidor de análise (BK Analyzer, ex.: http://192.168.1.10:4540): as
  /// análises do AutoMix vêm prontas de lá; sem ele (null), o aparelho analisa.
  final String? analysisServer;

  /// Salva a fila no servidor (continuar em outro aparelho).
  final bool syncQueue;

  // Equalizador
  final bool eqEnabled;
  final double eqPreamp;
  final List<double> eqGains;
  final String eqPreset;

  // Desktop
  final bool trayIcon;
  final bool closeToTray;

  /// Como medir "parecida": sound, mood, genre, era, lyrics, mix, server.
  final String recommendStyle;

  /// Artista repetido na rádio: vary (variar: nada do mesmo nas últimas 5),
  /// spread (só não duas seguidas) ou free (à vontade). A música nunca repete.
  final String radioArtists;

  /// Aleatório smart: quantas músicas ele puxa por rodada (2 a 10). Menos =
  /// aprende mais rápido.
  final int smartSamples;

  /// Como começa sem música escolhida: varied (cada amostra de um canto da
  /// biblioteca) ou pure (sorteio puro).
  final String smartStart;

  /// Quanto explora fora do que a pessoa já aprovou: low, mid, high.
  final String smartExplore;

  /// Quão rápido esquece: short, normal, long.
  final String smartMemory;

  /// Guardar os vetores do AudioMuse no aparelho (uns 21 MB) para recomendar
  /// sem internet. Entra desligado: é download grande para os dados móveis.
  final bool recommendOffline;

  /// Volume no mínimo pausa; subir o volume volta a tocar.
  final bool pauseOnVolumeZero;

  /// Tirar o fone pausa.
  final bool pauseOnUnplug;

  /// Android: segue em primeiro plano mesmo pausado, para o sistema não
  /// matar o app enquanto ele está parado.
  final bool keepAliveWhenPaused;

  /// Aparece para os outros aparelhos da mesma conta (BKmasterplayer Connect) e
  /// aceita ser controlado por eles.
  final bool connectEnabled;

  /// Nome mostrado aos outros aparelhos (null = nome do sistema).
  final String? deviceName;

  /// Endereço Bluetooth da tela do carro (ESP32) escolhida; null = nenhuma.
  final String? carScreen;

  /// Escolhas da tela com knob, por chave (ver screen_prefs.dart): vão no estado `lite`.
  final Map<String, int> screenPrefs;

  /// Lista de opções que a tela mandou (JSON); null = nenhuma tela ligou ainda.
  final String? screenMenu;

  /// Arquivos de personalização da tela (.bktela.json, ver screen_skin.dart), em texto.
  final List<String> screenSkins;

  /// O arquivo de [screenSkins] em uso; null = o desenho padrão da tela.
  final int? screenSkin;

  /// Pastas das músicas do aparelho (modo sem servidor).
  final List<String> localFolders;

  /// Chave da API do Last.fm (músicas parecidas sem AudioMuse).
  final String? lastFmApiKey;

  /// Usar o Last.fm na rádio e no mix quando o servidor não tem análise sônica.
  final bool lastFmForRadio;

  /// Avisar quando passar perto de uma Jam (scan Bluetooth em segundo plano, Android).
  final bool jamNearbyAlerts;

  /// Buscar na internet as letras que faltam (LRCLIB, Musixmatch, lyrics.ovh).
  final bool onlineLyrics;

  /// Buscar na internet as capas que faltam nas músicas do aparelho.
  final bool onlineCovers;

  /// Chave da API oficial do Musixmatch (opcional).
  final String? musixmatchKey;

  /// Ao abrir, pergunta ao GitHub se saiu versão nova.
  final bool updateCheck;

  /// Versão nova: já baixa em segundo plano (fora dos dados móveis) e só
  /// pergunta na hora de instalar.
  final bool updateAutoDownload;

  AppSettings copyWith({
    int? crossfadeSeconds,
    ReplayGainMode? replayGainMode,
    double? replayGainPreampDb,
    bool? notifications,
    String? outputDeviceId,
    bool clearOutputDevice = false,
    int? cacheLimitMb,
    int? downloadParallel,
    String? transcodeFormat,
    bool clearTranscode = false,
    int? maxBitRate,
    int? mobileMaxBitRate,
    int? downloadMaxBitRate,
    bool? downloadWifiOnly,
    double? volume,
    String? locale,
    bool clearLocale = false,
    bool? automixEnabled,
    MixStyleSetting? automixStyle,
    double? automixMaxTempo,
    int? automixBars,
    double? automixMaxSeconds,
    double? automixUnclearSeconds,
    bool? automixHarmonic,
    int? automixRampBars,
    bool? automixTrimSilence,
    bool? automixRespectAlbums,
    AnalysisModelSetting? analysisModel,
    bool? preAnalyze,
    String? analysisServer,
    bool clearAnalysisServer = false,
    bool? syncQueue,
    bool? eqEnabled,
    double? eqPreamp,
    List<double>? eqGains,
    String? eqPreset,
    bool? trayIcon,
    bool? closeToTray,
    String? recommendStyle,
    String? radioArtists,
    int? smartSamples,
    String? smartStart,
    String? smartExplore,
    String? smartMemory,
    bool? recommendOffline,
    bool? pauseOnVolumeZero,
    bool? pauseOnUnplug,
    bool? keepAliveWhenPaused,
    bool? connectEnabled,
    String? deviceName,
    bool clearDeviceName = false,
    String? carScreen,
    bool clearCarScreen = false,
    Map<String, int>? screenPrefs,
    String? screenMenu,
    List<String>? screenSkins,
    int? screenSkin,
    bool clearScreenSkin = false,
    List<String>? localFolders,
    String? lastFmApiKey,
    bool clearLastFm = false,
    bool? lastFmForRadio,
    bool? jamNearbyAlerts,
    bool? onlineLyrics,
    bool? onlineCovers,
    String? musixmatchKey,
    bool clearMusixmatch = false,
    bool? updateCheck,
    bool? updateAutoDownload,
  }) =>
      AppSettings(
        crossfadeSeconds: crossfadeSeconds ?? this.crossfadeSeconds,
        replayGainMode: replayGainMode ?? this.replayGainMode,
        replayGainPreampDb: replayGainPreampDb ?? this.replayGainPreampDb,
        notifications: notifications ?? this.notifications,
        outputDeviceId: clearOutputDevice ? null : (outputDeviceId ?? this.outputDeviceId),
        cacheLimitMb: cacheLimitMb ?? this.cacheLimitMb,
        downloadParallel: (downloadParallel ?? this.downloadParallel).clamp(1, 8),
        transcodeFormat: clearTranscode ? null : (transcodeFormat ?? this.transcodeFormat),
        maxBitRate: maxBitRate ?? this.maxBitRate,
        mobileMaxBitRate: mobileMaxBitRate ?? this.mobileMaxBitRate,
        downloadMaxBitRate: downloadMaxBitRate ?? this.downloadMaxBitRate,
        downloadWifiOnly: downloadWifiOnly ?? this.downloadWifiOnly,
        volume: volume ?? this.volume,
        locale: clearLocale ? null : (locale ?? this.locale),
        automixEnabled: automixEnabled ?? this.automixEnabled,
        automixStyle: automixStyle ?? this.automixStyle,
        automixMaxTempo: automixMaxTempo ?? this.automixMaxTempo,
        automixBars: automixBars ?? this.automixBars,
        automixMaxSeconds: automixMaxSeconds ?? this.automixMaxSeconds,
        automixUnclearSeconds: automixUnclearSeconds ?? this.automixUnclearSeconds,
        automixHarmonic: automixHarmonic ?? this.automixHarmonic,
        automixRampBars: automixRampBars ?? this.automixRampBars,
        automixTrimSilence: automixTrimSilence ?? this.automixTrimSilence,
        automixRespectAlbums: automixRespectAlbums ?? this.automixRespectAlbums,
        analysisModel: analysisModel ?? this.analysisModel,
        preAnalyze: preAnalyze ?? this.preAnalyze,
        analysisServer: clearAnalysisServer ? null : (analysisServer ?? this.analysisServer),
        syncQueue: syncQueue ?? this.syncQueue,
        eqEnabled: eqEnabled ?? this.eqEnabled,
        eqPreamp: eqPreamp ?? this.eqPreamp,
        eqGains: eqGains ?? this.eqGains,
        eqPreset: eqPreset ?? this.eqPreset,
        trayIcon: trayIcon ?? this.trayIcon,
        closeToTray: closeToTray ?? this.closeToTray,
        recommendStyle: recommendStyle ?? this.recommendStyle,
        radioArtists: radioArtists ?? this.radioArtists,
        smartSamples: smartSamples ?? this.smartSamples,
        smartStart: smartStart ?? this.smartStart,
        smartExplore: smartExplore ?? this.smartExplore,
        smartMemory: smartMemory ?? this.smartMemory,
        recommendOffline: recommendOffline ?? this.recommendOffline,
        pauseOnVolumeZero: pauseOnVolumeZero ?? this.pauseOnVolumeZero,
        pauseOnUnplug: pauseOnUnplug ?? this.pauseOnUnplug,
        keepAliveWhenPaused: keepAliveWhenPaused ?? this.keepAliveWhenPaused,
        connectEnabled: connectEnabled ?? this.connectEnabled,
        deviceName: clearDeviceName ? null : (deviceName ?? this.deviceName),
        carScreen: clearCarScreen ? null : (carScreen ?? this.carScreen),
        screenPrefs: screenPrefs ?? this.screenPrefs,
        screenMenu: screenMenu ?? this.screenMenu,
        screenSkins: screenSkins ?? this.screenSkins,
        screenSkin: clearScreenSkin ? null : (screenSkin ?? this.screenSkin),
        localFolders: localFolders ?? this.localFolders,
        lastFmApiKey: clearLastFm ? null : (lastFmApiKey ?? this.lastFmApiKey),
        lastFmForRadio: lastFmForRadio ?? this.lastFmForRadio,
        jamNearbyAlerts: jamNearbyAlerts ?? this.jamNearbyAlerts,
        onlineLyrics: onlineLyrics ?? this.onlineLyrics,
        onlineCovers: onlineCovers ?? this.onlineCovers,
        musixmatchKey: clearMusixmatch ? null : (musixmatchKey ?? this.musixmatchKey),
        updateCheck: updateCheck ?? this.updateCheck,
        updateAutoDownload: updateAutoDownload ?? this.updateAutoDownload,
      );

  Map<String, dynamic> toJson() => {
        'crossfadeSeconds': crossfadeSeconds,
        'replayGainMode': replayGainMode.name,
        'replayGainPreampDb': replayGainPreampDb,
        'notifications': notifications,
        'outputDeviceId': outputDeviceId,
        'cacheLimitMb': cacheLimitMb,
        'downloadParallel': downloadParallel,
        'transcodeFormat': transcodeFormat,
        'maxBitRate': maxBitRate,
        'mobileMaxBitRate': mobileMaxBitRate,
        'downloadMaxBitRate': downloadMaxBitRate,
        'downloadWifiOnly': downloadWifiOnly,
        'volume': volume,
        'locale': locale,
        'automixEnabled': automixEnabled,
        'automixStyle': automixStyle.name,
        'automixMaxTempo': automixMaxTempo,
        'automixBars': automixBars,
        'automixMaxSeconds': automixMaxSeconds,
        'automixUnclearSeconds': automixUnclearSeconds,
        'automixHarmonic': automixHarmonic,
        'automixRampBars': automixRampBars,
        'automixTrimSilence': automixTrimSilence,
        'automixRespectAlbums': automixRespectAlbums,
        'analysisModel': analysisModel.name,
        'preAnalyze': preAnalyze,
        'analysisServer': analysisServer,
        'syncQueue': syncQueue,
        'eqEnabled': eqEnabled,
        'eqPreamp': eqPreamp,
        'eqGains': eqGains,
        'eqPreset': eqPreset,
        'trayIcon': trayIcon,
        'closeToTray': closeToTray,
        'recommendStyle': recommendStyle,
        'radioArtists': radioArtists,
        'smartSamples': smartSamples,
        'smartStart': smartStart,
        'smartExplore': smartExplore,
        'smartMemory': smartMemory,
        'recommendOffline': recommendOffline,
        'pauseOnVolumeZero': pauseOnVolumeZero,
        'pauseOnUnplug': pauseOnUnplug,
        'keepAliveWhenPaused': keepAliveWhenPaused,
        'connectEnabled': connectEnabled,
        'deviceName': deviceName,
        'carScreen': carScreen,
        'screenPrefs': screenPrefs,
        'screenMenu': screenMenu,
        'screenSkins': screenSkins,
        'screenSkin': screenSkin,
        'localFolders': localFolders,
        'lastFmApiKey': lastFmApiKey,
        'lastFmForRadio': lastFmForRadio,
        'jamNearbyAlerts': jamNearbyAlerts,
        'onlineLyrics': onlineLyrics,
        'onlineCovers': onlineCovers,
        'musixmatchKey': musixmatchKey,
        'updateCheck': updateCheck,
        'updateAutoDownload': updateAutoDownload,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    const d = AppSettings();
    T pick<T>(String k, T def) => j[k] is T ? j[k] as T : def;
    return AppSettings(
      crossfadeSeconds: pick('crossfadeSeconds', d.crossfadeSeconds),
      replayGainMode: ReplayGainMode.values.asNameMap()[j['replayGainMode']] ?? d.replayGainMode,
      replayGainPreampDb: (j['replayGainPreampDb'] as num?)?.toDouble() ?? d.replayGainPreampDb,
      notifications: pick('notifications', d.notifications),
      outputDeviceId: j['outputDeviceId'] as String?,
      cacheLimitMb: pick('cacheLimitMb', d.cacheLimitMb),
      downloadParallel: pick('downloadParallel', d.downloadParallel).clamp(1, 8),
      // Só MP3 (versões antigas ofereciam Opus, quando o motor ainda não o lia).
      transcodeFormat: j['transcodeFormat'] is String ? 'mp3' : null,
      maxBitRate: pick('maxBitRate', d.maxBitRate),
      // Ajuste salvo antes da qualidade de download existir: "a mesma do Wi-Fi"
      // era o padrão, e com a biblioteca em FLAC isso estoura o plano. Passa
      // uma vez para 320; dali em diante vale o que a pessoa escolher.
      mobileMaxBitRate: !j.containsKey('downloadMaxBitRate') && pick('mobileMaxBitRate', 0) == 0
          ? d.mobileMaxBitRate
          : pick('mobileMaxBitRate', d.mobileMaxBitRate),
      downloadMaxBitRate: pick('downloadMaxBitRate', d.downloadMaxBitRate),
      downloadWifiOnly: pick('downloadWifiOnly', d.downloadWifiOnly),
      volume: (j['volume'] as num?)?.toDouble() ?? d.volume,
      locale: j['locale'] as String?,
      automixEnabled: pick('automixEnabled', d.automixEnabled),
      automixStyle: MixStyleSetting.values.asNameMap()[j['automixStyle']] ?? d.automixStyle,
      automixMaxTempo: (j['automixMaxTempo'] as num?)?.toDouble() ?? d.automixMaxTempo,
      automixBars: pick('automixBars', d.automixBars),
      automixMaxSeconds: (j['automixMaxSeconds'] as num?)?.toDouble() ?? d.automixMaxSeconds,
      automixUnclearSeconds: (j['automixUnclearSeconds'] as num?)?.toDouble() ?? d.automixUnclearSeconds,
      automixHarmonic: pick('automixHarmonic', d.automixHarmonic),
      automixRampBars: pick('automixRampBars', d.automixRampBars),
      automixTrimSilence: pick('automixTrimSilence', d.automixTrimSilence),
      automixRespectAlbums: pick('automixRespectAlbums', d.automixRespectAlbums),
      analysisModel: AnalysisModelSetting.values.asNameMap()[j['analysisModel']] ?? d.analysisModel,
      preAnalyze: pick('preAnalyze', d.preAnalyze),
      analysisServer: j['analysisServer'] as String?,
      syncQueue: pick('syncQueue', d.syncQueue),
      eqEnabled: pick('eqEnabled', d.eqEnabled),
      eqPreamp: (j['eqPreamp'] as num?)?.toDouble() ?? d.eqPreamp,
      eqGains: (j['eqGains'] as List?)?.map((e) => (e as num).toDouble()).toList() ?? d.eqGains,
      eqPreset: j['eqPreset'] as String? ?? d.eqPreset,
      trayIcon: pick('trayIcon', d.trayIcon),
      closeToTray: pick('closeToTray', d.closeToTray),
      recommendStyle: pick('recommendStyle', d.recommendStyle),
      radioArtists: pick('radioArtists', d.radioArtists),
      smartSamples: pick('smartSamples', d.smartSamples).clamp(2, 10),
      smartStart: pick('smartStart', d.smartStart),
      smartExplore: pick('smartExplore', d.smartExplore),
      smartMemory: pick('smartMemory', d.smartMemory),
      recommendOffline: pick('recommendOffline', d.recommendOffline),
      pauseOnVolumeZero: pick('pauseOnVolumeZero', d.pauseOnVolumeZero),
      pauseOnUnplug: pick('pauseOnUnplug', d.pauseOnUnplug),
      keepAliveWhenPaused: pick('keepAliveWhenPaused', d.keepAliveWhenPaused),
      connectEnabled: pick('connectEnabled', d.connectEnabled),
      deviceName: j['deviceName'] as String?,
      carScreen: j['carScreen'] as String?,
      screenPrefs: {
        for (final e in ((j['screenPrefs'] as Map?) ?? const {}).entries)
          if (e.key is String && e.value is int) e.key as String: e.value as int,
      },
      screenMenu: j['screenMenu'] as String?,
      screenSkins: (j['screenSkins'] as List?)?.whereType<String>().toList() ?? const [],
      screenSkin: j['screenSkin'] as int?,
      localFolders: (j['localFolders'] as List?)?.whereType<String>().toList() ?? d.localFolders,
      lastFmApiKey: j['lastFmApiKey'] as String?,
      lastFmForRadio: pick('lastFmForRadio', d.lastFmForRadio),
      jamNearbyAlerts: pick('jamNearbyAlerts', d.jamNearbyAlerts),
      onlineLyrics: pick('onlineLyrics', d.onlineLyrics),
      onlineCovers: pick('onlineCovers', d.onlineCovers),
      musixmatchKey: j['musixmatchKey'] as String?,
      updateCheck: pick('updateCheck', d.updateCheck),
      updateAutoDownload: pick('updateAutoDownload', d.updateAutoDownload),
    );
  }

  static const _key = 'settings';

  static AppSettings load(SharedPreferences prefs) {
    final raw = prefs.getString(_key);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> save(SharedPreferences prefs) => prefs.setString(_key, jsonEncode(toJson()));
}
