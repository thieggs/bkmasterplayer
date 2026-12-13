import 'dart:convert';
import 'dart:typed_data';

import '../data/settings.dart';
import 'screen_render.dart';

/// Arquivo de personalização da tela com knob (.bktela.json): o relógio e a tela de
/// música desenhados por elementos, até 4 imagens e ajustes (formato no README do
/// firmware, github.com/thieggs/tela-ender3-bkmasterplayer). O app guarda os arquivos e
/// manda o escolhido para a tela, que só guarda o atual (economiza a memória dela).
const screenSkinMaxBytes = 6000; // o que cabe na memória da tela (ESP8266)
const screenSkinExtension = '.bktela.json';
const screenEditorUrl = 'https://thieggs.github.io/tela-ender3-bkmasterplayer/editor/';
const screenSkinExamples = ['faixa', 'mostrador', 'estrelas', 'player-grande', 'noite'];

enum ScreenSkinError { notSkin, tooBig, badImage }

class ScreenSkin {
  const ScreenSkin(this.json);

  final Map<String, dynamic> json;

  String get name => json['nome'] is String ? (json['nome'] as String).trim() : '';

  /// Os ajustes que o arquivo liga ao ser escolhido (a predefinição).
  Map<String, int> get prefs => {
    for (final MapEntry(:key, :value) in (json['aj'] is Map ? json['aj'] as Map : const {}).entries)
      if (key is String && value is int && value >= 0) key: value,
  };

  bool get hasClock => json['relogio'] is List;
  bool get hasPlayer => json['player'] is List;
  int get imageCount => json['img'] is List ? (json['img'] as List).length : 0;
  int get bytes => utf8.encode(encode()).length;
  String encode() => jsonEncode(json);
}

/// Lê e confere um arquivo. O que a tela ignora (elemento desconhecido, campo errado)
/// passa: ela pula; o que a impediria de usar o arquivo, não.
(ScreenSkin?, ScreenSkinError?) parseScreenSkin(String raw) {
  Object? j;
  try {
    j = jsonDecode(raw);
  } on FormatException {
    return (null, ScreenSkinError.notSkin);
  }
  if (j is! Map<String, dynamic> || j['bk'] != 1) return (null, ScreenSkinError.notSkin);
  final skin = ScreenSkin(j);
  if (skin.bytes > screenSkinMaxBytes) return (null, ScreenSkinError.tooBig);
  final img = j['img'];
  if (img != null && (img is! List || img.length > 4 || skinImages(j).contains(null))) {
    return (null, ScreenSkinError.badImage);
  }
  return (skin, null);
}

/// O arquivo escolhido (null = o desenho padrão da tela).
ScreenSkin? activeScreenSkin(AppSettings s) {
  final i = s.screenSkin;
  if (i == null || i < 0 || i >= s.screenSkins.length) return null;
  return parseScreenSkin(s.screenSkins[i]).$1;
}

/// O que vai para a tela: só o que ela desenha (os ajustes vão no estado, em `aj`).
String screenSkinMessage(ScreenSkin? s) => jsonEncode({
  't': 'skin',
  'v': s == null
      ? null
      : {
          for (final k in const ['img', 'relogio', 'player'])
            if (s.json[k] is List) k: s.json[k],
        },
});

/// Os ajustes do arquivo que a tela conhece ([menu] = as opções que ela mandou, chave →
/// quantos valores); sem menu ainda, todos.
Map<String, int> skinPrefsFor(ScreenSkin s, Map<String, int>? menu) => {
  for (final MapEntry(:key, :value) in s.prefs.entries)
    if (menu == null || value < (menu[key] ?? 0)) key: value,
};

/// Foto em RGBA ([w]×[h]) → imagem de 1 bit da tela (XBM: bit 0 = pixel da esquerda). O
/// escuro acende; [dither] espalha o erro (Floyd–Steinberg), bom para fotos.
Uint8List imageToScreenBits(
  Uint8List rgba,
  int w,
  int h, {
  int threshold = 128,
  bool dither = false,
  bool invert = false,
}) {
  final lum = Float64List(w * h);
  for (var i = 0; i < w * h; i++) {
    lum[i] = rgba[i * 4 + 3] < 128 ? 255 : 0.299 * rgba[i * 4] + 0.587 * rgba[i * 4 + 1] + 0.114 * rgba[i * 4 + 2];
  }
  final perRow = (w + 7) >> 3, bits = Uint8List(perRow * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = y * w + x, dark = lum[i] < threshold;
      if (dither) {
        final err = lum[i] - (dark ? 0 : 255);
        if (x + 1 < w) lum[i + 1] += err * 7 / 16;
        if (y + 1 < h) {
          if (x > 0) lum[i + w - 1] += err * 3 / 16;
          lum[i + w] += err * 5 / 16;
          if (x + 1 < w) lum[i + w + 1] += err / 16;
        }
      }
      if (dark != invert) bits[y * perRow + (x >> 3)] |= 1 << (x & 7);
    }
  }
  return bits;
}

/// Os elementos que o editor oferece: campos (na ordem do formulário) e como chegam.
const screenElementFields = <String, List<String>>{
  'texto': ['t', 'f', 'x', 'y', 'w', 'al'],
  'letra': ['x', 'y', 'w', 'h'],
  'barra': ['x', 'y', 'w', 'h', 'de', 'borda'],
  'disco': ['x', 'y', 'r'],
  'baterias': ['x', 'y'],
  'ponteiros': ['x', 'y', 'r'],
  'marcas': ['x', 'y', 'r'],
  'linha': ['x', 'y', 'x2', 'y2'],
  'caixa': ['x', 'y', 'w', 'h', 'cheia'],
  'circulo': ['x', 'y', 'r', 'cheio'],
  'imagem': ['x', 'y', 'i'],
};
const screenElementStart = <String, Map<String, Object>>{
  'texto': {'t': '{HH}:{MM}', 'f': '6x10', 'x': 4, 'y': 20},
  'letra': {'x': 0, 'y': 21, 'w': 128, 'h': 36},
  'barra': {'x': 4, 'y': 58, 'w': 120, 'h': 4},
  'disco': {'x': 6, 'y': 58, 'r': 3},
  'baterias': {'x': 128, 'y': 63},
  'ponteiros': {'x': 32, 'y': 32, 'r': 30},
  'marcas': {'x': 32, 'y': 32, 'r': 30},
  'linha': {'x': 0, 'y': 12, 'x2': 127, 'y2': 12},
  'caixa': {'x': 0, 'y': 0, 'w': 128, 'h': 13},
  'circulo': {'x': 64, 'y': 32, 'r': 10},
  'imagem': {'x': 0, 'y': 0, 'i': 0},
};

/// Campos de escolha: os valores possíveis (o primeiro é o padrão, quando falta).
const screenFieldChoices = <String, List<Object>>{
  'f': skinFonts,
  'al': ['e', 'c', 'd'],
  'de': ['musica', 'seg', 'vol'],
  'borda': [1, 0],
  'cheia': [0, 1],
  'cheio': [0, 1],
  'cor': [1, 0, 2],
  'se': ['', 'tocando', 'pausado', 'par', 'impar'],
};

/// O valor de [k] quando o elemento [o] não tem (o mesmo da tela).
Object screenFieldDefault(Map o, String k) => switch (k) {
  'y' when o['e'] == 'texto' => 10,
  'x' when o['e'] == 'baterias' => 128,
  'r' => 3,
  't' => '',
  'f' => '6x10',
  _ => screenFieldChoices[k]?.first ?? 0,
};
