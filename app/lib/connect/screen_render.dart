import 'dart:convert';
import 'dart:typed_data';

/// Desenha um arquivo de personalização da tela com knob igual à tela: tradução do
/// skin.h do firmware (github.com/thieggs/tela-ender3-bkmasterplayer) e dos desenhos do
/// U8g2, com as letras de assets/tela/fontes.json (os pixels das fontes da tela). O
/// teste (test/screen_render_test.dart) confere com quadros feitos pelo firmware.
const screenWidth = 128, screenHeight = 64;
const skinFonts = ['4x6', '5x7', '6x10', '7x13b', '7seg', 'lisa18', 'lisa24', 'lisa28', 'lisa32', 'lisa42'];

class ScreenGlyph {
  const ScreenGlyph(this.advance, this.width, this.offset, this.points);
  final int advance, width, offset;
  final List<int> points; // x, y, x, y… a partir do ponto de base
}

class ScreenFont {
  const ScreenFont(this.ascent, this.descent, this.height, this.glyphs);
  final int ascent, descent, height;
  final Map<int, ScreenGlyph> glyphs;
}

/// fontes.json → letras com a lista de pontos acesos.
Map<String, ScreenFont> parseScreenFonts(Map<String, dynamic> json) => {
  for (final MapEntry(key: name, value: f as Map) in json.entries)
    name: ScreenFont(f['asc'] as int, f['desc'] as int, f['alto'] as int, {
      for (final MapEntry(:key, :value) in (f['g'] as Map).entries) int.parse(key as String): _glyph(value as List),
    }),
};

ScreenGlyph _glyph(List v) {
  final points = <int>[];
  if (v.length > 7) {
    final [_, _, _, ox as int, oy as int, w as int, h as int, hex as String] = v;
    final perRow = (w + 3) ~/ 4;
    for (var j = 0; j < h; j++) {
      for (var i = 0; i < w; i++) {
        if ((int.parse(hex[j * perRow + (i >> 2)], radix: 16) >> (3 - (i & 3))) & 1 == 1) {
          points.addAll([ox + i, oy + j]);
        }
      }
    }
  }
  return ScreenGlyph(v[0] as int, v[1] as int, v[2] as int, points);
}

/// A tela (o U8g2 com fonte e imagem transparentes): 1 byte por pixel, linha a linha.
class ScreenCanvas {
  ScreenCanvas(this.fonts) {
    setFont('6x10');
  }

  final Map<String, ScreenFont> fonts;
  final px = Uint8List(screenWidth * screenHeight);
  int color = 1;
  int _gx = 0; // u8g2->glyph_x_offset: fica da última letra medida
  var _clip = const [0, 0, screenWidth, screenHeight];
  late ScreenFont font;

  void clear() => px.fillRange(0, px.length, 0);
  void setFont(String name) => font = fonts[name] ?? fonts['6x10']!;
  void setClipWindow(int x0, int y0, int x1, int y1) => _clip = [
    x0 & 0xffff,
    y0 & 0xffff,
    (x1 & 0xffff) < screenWidth ? x1 & 0xffff : screenWidth,
    (y1 & 0xffff) < screenHeight ? y1 & 0xffff : screenHeight,
  ];
  void setMaxClipWindow() => _clip = const [0, 0, screenWidth, screenHeight];

  // As coordenadas do U8g2 são de 16 bits sem sinal: negativo dá a volta (e some).
  void pixel(int x, int y) {
    x &= 0xffff;
    y &= 0xffff;
    if (x < _clip[0] || x >= _clip[2] || y < _clip[1] || y >= _clip[3]) return;
    final i = y * screenWidth + x;
    px[i] = color == 2 ? px[i] ^ 1 : color;
  }

  /// u8g2_IsIntersection: a caixa [x0, x1) × [y0, y1) toca a janela? (com a volta dos 16 bits)
  bool _crosses(int x0, int y0, int x1, int y1) {
    bool tree(int a0, int a1, int v0, int v1) {
      v0 &= 0xffff;
      v1 &= 0xffff;
      return v0 < a1 ? v1 > a0 || v0 > v1 : v1 > a0 && v0 > v1;
    }

    return tree(_clip[1], _clip[3], y0, y1) && tree(_clip[0], _clip[2], x0, x1);
  }

  void hLine(int x, int y, int w) {
    for (var i = 0; i < w; i++) {
      pixel(x + i, y);
    }
  }

  void vLine(int x, int y, int h) {
    for (var i = 0; i < h; i++) {
      pixel(x, y + i);
    }
  }

  void box(int x, int y, int w, int h) {
    if (!_crosses(x, y, x + w, y + h)) return;
    for (var j = 0; j < h; j++) {
      hLine(x, y + j, w);
    }
  }

  void frame(int x, int y, int w, int h) {
    final x0 = x;
    if (!_crosses(x, y, x + w, y + h)) return;
    hLine(x, y, w);
    if (h >= 2) {
      h -= 2;
      y++;
      if (h > 0) {
        vLine(x, y, h);
        vLine(x + w - 1, y, h);
        y += h;
      }
      hLine(x0, y, w);
    }
  }

  void line(int x1, int y1, int x2, int y2) {
    var dx = (x2 - x1).abs(), dy = (y2 - y1).abs(), swap = false;
    int t;
    if (dy > dx) {
      swap = true;
      (dx, dy) = (dy, dx);
      (x1, y1) = (y1, x1);
      (x2, y2) = (y2, x2);
    }
    if (x1 > x2) {
      t = x1;
      x1 = x2;
      x2 = t;
      t = y1;
      y1 = y2;
      y2 = t;
    }
    var err = dx >> 1, y = y1;
    final step = y2 > y1 ? 1 : -1;
    for (var x = x1; x <= x2; x++) {
      swap ? pixel(y, x) : pixel(x, y);
      err -= dy;
      if (err < 0) {
        y += step;
        err += dx;
      }
    }
  }

  void _round(int r, void Function(int x, int y) section) {
    var f = 1 - r, ddx = 1, ddy = -2 * r, x = 0, y = r;
    section(x, y);
    while (x < y) {
      if (f >= 0) {
        y--;
        ddy += 2;
        f += ddy;
      }
      x++;
      ddx += 2;
      f += ddx;
      section(x, y);
    }
  }

  void circle(int x0, int y0, int r) {
    if (!_crosses(x0 - r, y0 - r, x0 + r + 1, y0 + r + 1)) return;
    _round(r, (x, y) {
      pixel(x0 + x, y0 - y);
      pixel(x0 + y, y0 - x);
      pixel(x0 - x, y0 - y);
      pixel(x0 - y, y0 - x);
      pixel(x0 + x, y0 + y);
      pixel(x0 + y, y0 + x);
      pixel(x0 - x, y0 + y);
      pixel(x0 - y, y0 + x);
    });
  }

  void disc(int x0, int y0, int r) {
    if (!_crosses(x0 - r, y0 - r, x0 + r + 1, y0 + r + 1)) return;
    _round(r, (x, y) {
      vLine(x0 + x, y0 - y, y + 1);
      vLine(x0 + y, y0 - x, x + 1);
      vLine(x0 - x, y0 - y, y + 1);
      vLine(x0 - y, y0 - x, x + 1);
      vLine(x0 + x, y0, y + 1);
      vLine(x0 + y, y0, x + 1);
      vLine(x0 - x, y0, y + 1);
      vLine(x0 - y, y0, x + 1);
    });
  }

  void xbm(int x, int y, int w, int h, Uint8List bits) {
    final perRow = (w + 7) >> 3;
    if (!_crosses(x, y, x + w, y + h)) return;
    for (var j = 0; j < h; j++) {
      for (var i = 0; i < w; i++) {
        if ((bits[j * perRow + (i >> 3)] >> (i & 7)) & 1 == 1) pixel(x + i, y + j);
      }
    }
  }

  // u8x8_utf8_next: "\n" e "\0" acabam o texto; a letra é de 16 bits.
  Iterable<ScreenGlyph?> _glyphs(String s) sync* {
    for (final c in s.runes) {
      if (c == 10 || c == 0) return;
      yield font.glyphs[c & 0xffff];
    }
  }

  void text(int x, int y, String s) {
    for (final g in _glyphs(s)) {
      if (g == null) continue; // o U8g2 não anda numa letra que a fonte não tem
      for (var k = 0; k < g.points.length; k += 2) {
        pixel(x + g.points[k], y + g.points[k + 1]);
      }
      x += g.advance;
    }
  }

  /// u8g2_string_width (com U8G2_BALANCED_STR_WIDTH_CALCULATION): a última letra conta pela
  /// largura dela, não pelo avanço, e o recuo da primeira entra também.
  int textWidth(String s) {
    var w = 0, dx = 0, gw = 0;
    int? first;
    for (final g in _glyphs(s)) {
      if (g != null) {
        dx = g.advance;
        gw = g.width;
        _gx = g.offset;
      } else {
        dx = 0;
      }
      first ??= _gx;
      w += dx;
    }
    if (gw != 0) {
      w += gw + _gx - dx;
      if (first! > 0) w += first;
    }
    return w & 0xffff;
  }
}

/// O que a tela mostra agora: a hora, a música e os ajustes que mudam o desenho.
class ScreenState {
  const ScreenState({
    required this.time,
    this.ms = 0,
    this.playing = false,
    this.title = '',
    this.artist = '',
    this.line = '',
    this.pos = 0,
    this.dur = 0,
    this.vol = 0,
    this.batScreen = -1,
    this.batPhone = -1,
    this.lyr = 'none',
    this.showVolume = false,
    this.lyricsSize = 0,
    this.msPerPx = 40,
    this.semLetra = 0,
    this.vz = '',
  });

  final DateTime time;
  final int ms, pos, dur, batScreen, batPhone, lyricsSize, msPerPx, semLetra;
  final bool playing, showVolume;
  final String title, artist, line, lyr, vz;
  final double vol;
}

const _days = ['dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb'];
const _longDays = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'];
const _months = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
const skinTokens = [
  'HH',
  'H',
  'MM',
  'SS',
  'dd',
  'd',
  'mm',
  'aaaa',
  'dia',
  'DIA',
  'mes',
  'titulo',
  'artista',
  'pos',
  'dur',
  'rest',
  'vol',
  'bat',
  'cel',
];

final _f32 = Float32List(1);
double _float(double v) => (_f32..[0] = v)[0];
int _percent(double vol) => _float(_float(_float(vol) * 100) + 0.5).truncate();

int batteriesAt(ScreenCanvas t, int right, int base, int tb, int tc) {
  t.setFont('4x6');
  var x = right;
  if (tb >= 0) {
    final s = '$tb';
    x -= t.textWidth(s);
    t.text(x, base, s);
    x -= 10;
    t.frame(x, base - 5, 8, 5);
    t.box(x + 8, base - 4, 1, 3);
    t.box(x + 1, base - 4, (6 * tb + 50) ~/ 100, 3);
  }
  if (tc >= 0) {
    final s = '$tc';
    if (x < right) x -= 3;
    x -= t.textWidth(s);
    t.text(x, base, s);
    x -= 5;
    t.frame(x, base - 6, 4, 6);
    t.pixel(x + 1, base - 2);
  }
  return right - x;
}

const _scratch = [
  [0, -2],
  [1, -1],
  [2, 0],
  [1, 1],
  [0, 2],
  [-1, 1],
  [-2, 0],
  [-1, -1],
];
void discAt(ScreenCanvas t, int cx, int cy, int r, bool spin, int ms) {
  final d = _scratch[spin ? ms ~/ 250 % 8 : 0];
  t.disc(cx, cy, r);
  t.color = 0;
  t.pixel(cx, cy);
  t.line(cx + d[0] * (r - 1) ~/ 4, cy + d[1] * (r - 1) ~/ 4, cx + d[0] * (r - 1) ~/ 2, cy + d[1] * (r - 1) ~/ 2);
  t.color = 1;
}

int _linesThatFit(ScreenCanvas t, int h, int max) {
  final tall = t.font.height + 1;
  final n = (h + (tall >> 1)) ~/ tall;
  return n < 1 ? 1 : (n > max ? max : n);
}

// texto.h: só o latino (o editor não tem as fontes de russo, japonês e coreano).
int _fitsUntil(ScreenCanvas t, List<String> letters, int width) {
  var w = 0;
  for (var i = 0; i < letters.length; i++) {
    w += t.textWidth(letters[i]);
    if (w > width) return i > 0 ? i : 1;
  }
  return letters.length;
}

List<String> _wrap(ScreenCanvas t, String s, int max, int width) {
  final letters = [for (final r in s.runes) String.fromCharCode(r)], lines = <String>[];
  var current = <String>[];
  var i = 0;
  while (i <= letters.length && lines.length < max) {
    var end = letters.indexOf(' ', i);
    if (end < 0) end = letters.length;
    var word = letters.sublist(i, end);
    i = end + 1;
    final test = current.isNotEmpty ? [...current, ' ', ...word] : word;
    if (t.textWidth(test.join()) <= width) {
      current = test;
      continue;
    }
    if (current.isNotEmpty) lines.add(current.join());
    while (lines.length < max && t.textWidth(word.join()) > width) {
      final cut = _fitsUntil(t, word, width);
      lines.add(word.sublist(0, cut).join());
      word = word.sublist(cut);
    }
    current = word;
  }
  if (lines.length < max && current.isNotEmpty) lines.add(current.join());
  return lines;
}

// Golfinho de 16x12 subindo, no alto e descendo (XBM: bit 0 = pixel da esquerda), como skin.h.
const _golfinho = [
  [0x00, 0xc0, 0x00, 0x70, 0x30, 0x78, 0x60, 0x7f, 0xc0, 0x7f, 0xe0, 0x3f, 0xf0, 0x1f, 0xf8, 0x17, 0xfc, 0x10, 0x7d, 0x00, 0x0e, 0x00, 0x05, 0x00],
  [0x00, 0x00, 0x00, 0x00, 0x80, 0x01, 0xc0, 0x01, 0xf1, 0x1f, 0xfb, 0x7f, 0xfe, 0xff, 0xf3, 0x3f, 0x01, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],
  [0x05, 0x00, 0x0e, 0x00, 0x7d, 0x0c, 0xf8, 0x0d, 0xf0, 0x1f, 0xe0, 0x3f, 0xc0, 0x7f, 0x80, 0x7f, 0x00, 0x7d, 0x00, 0x79, 0x00, 0x70, 0x00, 0xc0],
];

// Onda da água (0 a 2 px abaixo da superfície) na coluna [c].
int _ondaEm(int c, int t) {
  final q = (c + t ~/ 50) % 12;
  return (q < 6 ? q : 12 - q) ~/ 3;
}

// Um dígito hexadecimal do espectro (0 a 15; outra coisa vale 0).
int _nivelHex(int c) => c >= 0x30 && c <= 0x39 ? c - 0x30 : c >= 0x61 && c <= 0x66 ? c - 0x61 + 10 : 0;

// Música sem letra (ajuste "Sem letra"): barras de som ou um golfinho pulando nas ondas.
// As barras seguem o espectro que o app mede no som que toca ([e.vz]); sem ele (app antigo,
// música tocando em outro aparelho), e o golfinho sempre, andam com a posição da música e
// param na pausa. Só pontos e caixas: valem na cor do elemento, como o resto.
void _semLetraEm(ScreenCanvas t, ScreenState e, int x, int y, int w, int h) {
  final pos = e.pos;
  if (e.semLetra == 1) {
    final n = w ~/ 6, x0 = x + (w - n * 6 + 2) ~/ 2;
    final k = pos ~/ 120;
    final real = e.vz.length == 16;
    for (var i = 0; i < n; i++) {
      var a = (k * (i * 7 % 5 + 2) + i * 11) % 32, b = (k * (i * 3 % 4 + 1) + i * 5) % 22;
      a = a < 16 ? a : 31 - a;
      b = b < 11 ? b : 21 - b;
      final alto = !e.playing
          ? 1
          : real
          ? 1 + _nivelHex(e.vz.codeUnitAt(i * 16 ~/ n)) * (h - 2) ~/ 15
          : 1 + (a + b) * (h - 2) ~/ 25;
      t.box(x0 + i * 6, y + h - alto, 4, alto);
    }
    return;
  }
  final agua = y + h - 4, vao = w - 16;
  if (vao < 1 || h < 16) return;
  // Pulos inteiros na largura: some embaixo d'água na volta, sem pular de lado.
  final pulos = vao ~/ 48 > 0 ? vao ~/ 48 : 1, len = vao ~/ pulos;
  final s = pos ~/ 30 % (pulos * len), p = s % len;
  final topo = agua - (h - 5) * 4 * p * (len - p) ~/ (len * len);
  final g = _golfinho[p * 3 ~/ len];
  for (var c = 0; c < w; c++) {
    t.pixel(x + c, agua + _ondaEm(c, pos));
  }
  for (var j = 0; j < 12; j++) {
    for (var i = 0; i < 16; i++) {
      if (((g[j * 2 + (i >> 3)] >> (i & 7)) & 1) == 1 && topo + j < agua + _ondaEm(s + i, pos)) {
        t.pixel(x + s + i, topo + j);
      }
    }
  }
}

void lyricsInBox(ScreenCanvas t, ScreenState e, int x, int y, int w, int h) {
  t.setFont('6x10');
  if (e.showVolume) {
    final s = 'Volume ${_percent(e.vol)}%';
    final bw = w - 8 < 100 ? w - 8 : 100;
    t.text(x + (w - t.textWidth(s)) ~/ 2, y + 11, s);
    t.frame(x + (w - bw) ~/ 2, y + 17, bw, 8);
    t.box(x + (w - bw) ~/ 2, y + 17, _float(_float(e.vol) * bw).truncate(), 8);
    return;
  }
  if (e.lyr != 'sync') {
    if (e.semLetra != 0 && e.lyr != 'wait') {  // "none" e "plain": não há frase para mostrar
      _semLetraEm(t, e, x, y, w, h);
      return;
    }
    final m = switch (e.lyr) {
      'plain' => 'letra sem sincronia',
      'wait' => 'buscando letra...',
      _ => 'sem letra',
    };
    t.text(x + (w - t.textWidth(m)) ~/ 2, y + (h - 2) ~/ 2, m);
    return;
  }
  final text = e.line.isNotEmpty ? e.line : '~ ~ ~';
  var f = e.lyricsSize == 2 ? '5x7' : '6x10';
  t.setFont(f);
  var lines = _wrap(t, text, 4, w);
  if (e.lyricsSize == 0 && lines.length > _linesThatFit(t, h, 3)) {
    f = '5x7';
    t.setFont(f);
    lines = _wrap(t, text, 4, w);
  }
  lines = lines.take(_linesThatFit(t, h, f == '6x10' ? 3 : 4)).toList();
  final tall = t.font.height + 1;
  final block = (lines.length - 1) * tall + t.font.ascent - t.font.descent;
  final top = y + (h - block) ~/ 2 + t.font.ascent;
  for (var k = 0; k < lines.length; k++) {
    t.text(x + (w - t.textWidth(lines[k])) ~/ 2, top + k * tall, lines[k]);
  }
}

class SkinImage {
  const SkinImage(this.w, this.h, this.bits);
  final int w, h;
  final Uint8List bits; // XBM: linhas de (w + 7) / 8 bytes, bit 0 = pixel da esquerda
}

const _b64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
Uint8List? _base64(String s) {
  final out = <int>[];
  var acc = 0, bits = 0;
  for (final c in s.split('')) {
    if (c == '=') break;
    final v = _b64.indexOf(c);
    if (v < 0) return null;
    acc = ((acc << 6) | v) & 0xffffff;
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      out.add((acc >> bits) & 0xff);
    }
  }
  return Uint8List.fromList(out);
}

/// As imagens do arquivo como a tela guarda: inválida fica vazia (null), no lugar dela.
List<SkinImage?> skinImages(Map<String, dynamic> skin) {
  final img = skin['img'];
  return [
    for (final o in img is List ? img.take(4) : const [])
      if (o case {
        'w': final int w,
        'h': final int h,
        'b': final String b,
      } when w >= 1 && w <= screenWidth && h >= 1 && h <= screenHeight && _base64(b)?.length == ((w + 7) >> 3) * h)
        SkinImage(w, h, _base64(b)!)
      else
        null,
  ];
}

/// Imagem 1 bit (bit 0 = pixel da esquerda) → o "b" do arquivo.
String encodeSkinImage(Uint8List bits) => base64.encode(bits);

const _quarterSine = [0, 105, 208, 309, 407, 500, 588, 669, 743, 809, 866, 914, 951, 978, 995, 1000];
int _sin60(int i) {
  i = i % 60; // o % do Dart já é positivo
  return i <= 15
      ? _quarterSine[i]
      : (i <= 30 ? _quarterSine[30 - i] : (i <= 45 ? -_quarterSine[i - 30] : -_quarterSine[60 - i]));
}

int _scale(int l, int v) => (l * v + (v >= 0 ? 500 : -500)) ~/ 1000;
void _skinLine(ScreenCanvas t, int x1, int y1, int x2, int y2) {
  if (x1 >= 0 && y1 >= 0 && x2 >= 0 && y2 >= 0) t.line(x1, y1, x2, y2);
}

void _hand(ScreenCanvas t, int cx, int cy, int p, int l, int thick) {
  final s = _sin60(p), c = _sin60(p + 15);
  final px = cx + _scale(l, s), py = cy - _scale(l, c), ux = _scale(1, c), uy = _scale(1, s);
  for (var k = 0; k < thick; k++) {
    final o = k - (thick >> 1);
    _skinLine(t, cx + o * ux, cy + o * uy, px + o * ux, py + o * uy);
  }
}

String _two(int n) => '$n'.padLeft(2, '0');
String _clock(int ms) => '${ms ~/ 1000 ~/ 60}:${_two(ms ~/ 1000 % 60)}';

/// [t] com os marcadores trocados ({HH}, {titulo}…). Desconhecido fica como está.
String skinText(String t, ScreenState e) {
  final h = e.time;
  final wd = h.weekday % 7;
  String? value(String k) => switch (k) {
    'HH' => _two(h.hour),
    'H' => '${h.hour}',
    'MM' => _two(h.minute),
    'SS' => _two(h.second),
    'dd' => _two(h.day),
    'd' => '${h.day}',
    'mm' => _two(h.month),
    'aaaa' => '${h.year}',
    'dia' => _days[wd],
    'DIA' => _longDays[wd],
    'mes' => _months[(h.month - 1) % 12],
    'titulo' => e.title,
    'artista' => e.artist,
    'pos' => _clock(e.pos),
    'dur' => _clock(e.dur),
    'rest' => '-${_clock(e.dur > e.pos ? e.dur - e.pos : 0)}',
    'vol' => '${_percent(e.vol)}',
    'bat' => e.batScreen >= 0 ? '${e.batScreen}' : '',
    'cel' => e.batPhone >= 0 ? '${e.batPhone}' : '',
    _ => null,
  };
  final out = StringBuffer();
  for (var i = 0; i < t.length;) {
    final end = t[i] == '{' ? t.indexOf('}', i) : -1;
    final v = end > 0 && end - i <= 9 ? value(t.substring(i + 1, end)) : null;
    if (v != null) {
      out.write(v);
      i = end + 1;
    } else {
      out.write(t[i++]);
    }
  }
  return out.toString();
}

int _number(Map o, String k, int byDefault) {
  final v = o[k];
  return v is int && v >= -(1 << 31) && v < (1 << 31) ? v : byDefault;
}

int _positive(int v) => v < 0 ? 0 : v;
final _nonLatin = RegExp(r'[Ѐ-ӿᄀ-ᇿ　-鿿가-힯＀-￯]');

void _textAt(ScreenCanvas t, Map o, ScreenState e) {
  final s = skinText(o['t'] is String ? o['t'] as String : '', e);
  t.setFont(_nonLatin.hasMatch(s) ? '6x10' : (o['f'] is String ? o['f'] as String : '6x10'));
  var x = _number(o, 'x', 0);
  final y = _number(o, 'y', 10), w = _number(o, 'w', 0);
  final width = t.textWidth(s);
  final align = o['al'] == 'c' ? 1 : (o['al'] == 'd' ? 2 : 0);
  if (w > 0 && width > w) {
    final cycle = width + 30, d = e.ms ~/ e.msPerPx % cycle;
    t.setClipWindow(x < 0 ? 0 : x, 0, x + w, 64);
    t.text(x - d, y, s);
    t.text(x - d + cycle, y, s);
    t.setMaxClipWindow();
    return;
  }
  if (w > 0) {
    x += align == 1 ? (w - width) ~/ 2 : (align == 2 ? w - width : 0);
  } else {
    x -= align == 1 ? width ~/ 2 : (align == 2 ? width : 0);
  }
  t.text(x, y, s);
}

void _element(ScreenCanvas t, Map o, ScreenState e, List<SkinImage?> images) {
  final when = o['se'] is String ? o['se'] as String : '';
  final sec = e.time.second;
  if ((when == 'tocando' && !e.playing) ||
      (when == 'pausado' && e.playing) ||
      (when == 'par' && sec % 2 == 1) ||
      (when == 'impar' && sec % 2 == 0)) {
    return;
  }
  final color = _number(o, 'cor', 1);
  t.color = color < 0 || color > 2 ? 1 : color;
  final x = _positive(_number(o, 'x', 0)), y = _positive(_number(o, 'y', 0));
  final w = _positive(_number(o, 'w', 0)), h = _positive(_number(o, 'h', 0));
  var r = _number(o, 'r', 3);
  r = r < 1 ? 1 : (r > 64 ? 64 : r);
  switch (o['e']) {
    case 'texto':
      _textAt(t, o, e);
    case 'letra':
      lyricsInBox(t, e, x, y, w > 0 ? w : 128, h > 0 ? h : 36);
    case 'barra':
      final full = switch (o['de']) {
        'seg' => (sec + 1) * w ~/ 60,
        'vol' => _float(_float(e.vol) * w).truncate(),
        _ => e.dur > 0 ? w * (e.pos < e.dur ? e.pos : e.dur) ~/ e.dur : 0,
      };
      if (_number(o, 'borda', 1) != 0) t.frame(x, y, w, h);
      t.box(x, y, full, h);
    case 'disco':
      discAt(t, x < r ? r : x, y < r ? r : y, r, e.playing, e.ms);
    case 'baterias':
      batteriesAt(t, _number(o, 'x', 128), y, e.batScreen, e.batPhone);
    case 'marcas' || 'ponteiros':
      if (r < 4) r = 4;
      final cx = x < r ? r : x, cy = y < r ? r : y;
      if (o['e'] == 'marcas') {
        for (var p = 0; p < 60; p += 5) {
          final from = p % 15 != 0 ? r - 3 : r - 6, s = _sin60(p), c = _sin60(p + 15);
          _skinLine(t, cx + _scale(from, s), cy - _scale(from, c), cx + _scale(r - 1, s), cy - _scale(r - 1, c));
        }
      } else {
        final hr = e.time;
        _hand(t, cx, cy, (hr.hour % 12) * 5 + hr.minute ~/ 12, r >> 1, 3);
        _hand(t, cx, cy, hr.minute, r * 3 ~/ 4, 2);
        _hand(t, cx, cy, hr.second, r - 2, 1);
      }
    case 'linha':
      _skinLine(t, x, y, _positive(_number(o, 'x2', 0)), _positive(_number(o, 'y2', 0)));
    case 'caixa':
      _number(o, 'cheia', 0) != 0 ? t.box(x, y, w, h) : t.frame(x, y, w, h);
    case 'circulo':
      _number(o, 'cheio', 0) != 0 ? t.disc(x < r ? r : x, y < r ? r : y, r) : t.circle(x < r ? r : x, y < r ? r : y, r);
    case 'imagem':
      final i = _number(o, 'i', 0);
      final im = i >= 0 && i < images.length ? images[i] : null;
      if (im != null) t.xbm(x, y, im.w, im.h, im.bits);
  }
  t.color = 1;
}

/// Uma tela do arquivo ("relogio" ou "player"), por cima do que já está na [t].
void drawSkin(ScreenCanvas t, Object? elements, ScreenState e, List<SkinImage?> images) {
  for (final o in elements is List ? elements : const []) {
    if (o is Map) _element(t, o, e, images);
  }
  t.color = 1;
  t.setMaxClipWindow();
}

/// Quadro no formato do buffer da tela (1024 bytes, linha a linha, bit 7 à esquerda), em hex.
String screenHex(ScreenCanvas t) {
  final b = StringBuffer();
  for (var i = 0; i < 1024; i++) {
    var v = 0;
    for (var k = 0; k < 8; k++) {
      v = (v << 1) | t.px[i * 8 + k];
    }
    b.write(v.toRadixString(16).padLeft(2, '0'));
  }
  return b.toString();
}

/// Atalho para os testes e o editor: JSON das fontes em texto → fontes.
Map<String, ScreenFont> decodeScreenFonts(String json) => parseScreenFonts(jsonDecode(json) as Map<String, dynamic>);
