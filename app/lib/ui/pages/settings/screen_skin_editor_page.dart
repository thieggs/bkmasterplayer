import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../connect/connect_service.dart';
import '../../../connect/screen_render.dart';
import '../../../connect/screen_skin.dart';
import '../../../core/providers.dart';
import '../../../data/settings.dart';
import '../../../l10n/l10n.dart';
import '../../../player/player_controller.dart';
import 'screen_prefs_page.dart';

/// Os pixels das fontes da tela, para a prévia.
final _fontsProvider = FutureProvider<Map<String, ScreenFont>>(
  (ref) async => decodeScreenFonts(await rootBundle.loadString('assets/tela/fontes.json')),
);

/// Editor de um arquivo de personalização da tela, com a prévia igual à tela (pixel a
/// pixel: screen_render.dart). Guarda sozinho; se o arquivo está em uso, cada mudança
/// chega na tela.
class ScreenSkinEditorPage extends ConsumerStatefulWidget {
  const ScreenSkinEditorPage({super.key, required this.index});

  final int index;

  @override
  ConsumerState<ScreenSkinEditorPage> createState() => _EditorState();
}

class _EditorState extends ConsumerState<ScreenSkinEditorPage> {
  Map<String, dynamic>? _skin;
  var _tab = 'relogio';
  var _sel = -1;
  (int, int)? _drag;
  Timer? _tick, _saveLater;
  final _clock = Stopwatch()..start();
  late final _settings = ref.read(settingsProvider.notifier);

  @override
  void initState() {
    super.initState();
    final list = ref.read(settingsProvider).screenSkins;
    if (widget.index >= 0 && widget.index < list.length) _skin = parseScreenSkin(list[widget.index]).$1?.json;
    // A tela redesenha umas 10 vezes por segundo: o relógio anda e o texto rola.
    _tick = Timer.periodic(const Duration(milliseconds: 100), (_) => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _tick?.cancel();
    if (_saveLater?.isActive ?? false) _save();
    _saveLater?.cancel();
    super.dispose();
  }

  List? get _elements => _skin?[_tab] is List ? _skin![_tab] as List : null;

  void _changed() {
    setState(() {});
    _saveLater?.cancel();
    _saveLater = Timer(const Duration(milliseconds: 600), _save);
  }

  void _save() {
    final raw = jsonEncode(_skin);
    _settings.update((x) {
      if (widget.index >= x.screenSkins.length || x.screenSkins[widget.index] == raw) return x;
      return x.copyWith(screenSkins: [...x.screenSkins]..[widget.index] = raw);
    });
  }

  /// O que a prévia mostra: a música que toca (ou uma de exemplo) e a hora de agora.
  ScreenState _state(AppSettings s, PlayerState p) {
    final aj = {...s.screenPrefs, ...ScreenSkin(_skin!).prefs};
    final song = p.current?.song;
    final ms = _clock.elapsedMilliseconds;
    var lyr = 'sync', line = 'Is this the real life? Is this just fantasy?';
    if (song != null) {
      final l = ref.watch(lyricsProvider(song));
      final at = l.isLoading ? const {'lyr': 'wait'} : lyricsAt(l.value, p.position);
      lyr = at['lyr'] as String;
      line = at['ly'] as String? ?? '';
    }
    final noBat = aj['bat'] == 0;
    return ScreenState(
      time: DateTime.now(),
      ms: ms,
      playing: song == null || p.playing,
      title: song?.title ?? 'Bohemian Rhapsody',
      artist: song?.displayArtist ?? 'Queen',
      line: line,
      pos: song == null ? ms % 215000 : p.position.inMilliseconds,
      dur: song == null ? 215000 : p.duration.inMilliseconds,
      vol: song == null ? 0.8 : p.volume,
      batScreen: noBat ? -1 : 80,
      batPhone: noBat ? -1 : 55,
      lyr: lyr,
      lyricsSize: aj['letra'] ?? 0,
      msPerPx: const [60, 40, 25][(aj['rolar'] ?? 1).clamp(0, 2)],
      semLetra: aj['anim'] ?? 0,
    );
  }

  int _num(Map o, String k) => o[k] is int ? o[k] as int : screenFieldDefault(o, k) as int;

  void _set(Map o, String k, Object v) {
    if (v == screenFieldDefault(o, k) && k != 't') {
      o.remove(k);
    } else {
      o[k] = v;
    }
    _changed();
  }

  void _move(Map o, int dx, int dy) {
    o['x'] = _num(o, 'x') + dx;
    o['y'] = _num(o, 'y') + dy;
    if (o['e'] == 'linha') {
      o['x2'] = _num(o, 'x2') + dx;
      o['y2'] = _num(o, 'y2') + dy;
    }
    _changed();
  }

  /// O elemento de cima sob o dedo (com 2 px de folga): desenha cada um sozinho.
  /// Toque na prévia: o elemento com um ponto aceso perto do dedo (o de cima primeiro); senão, o
  /// menor que tem o dedo no retângulo dele (o vão entre os traços de um número também conta).
  void _pickAt((int, int) p, ScreenCanvas scratch, ScreenState st, List<SkinImage?> images) {
    final list = _elements ?? const [];
    var best = -1, bestArea = 1 << 30;
    for (var k = list.length - 1; k >= 0; k--) {
      final o = list[k];
      if (o is! Map) continue;
      scratch.clear();
      drawSkin(
        scratch,
        [
          {...o, 'cor': 1, 'se': ''},
        ],
        st,
        images,
      );
      var x0 = screenWidth, y0 = screenHeight, x1 = -1, y1 = -1;
      for (var y = 0; y < screenHeight; y++) {
        for (var x = 0; x < screenWidth; x++) {
          if (scratch.px[y * screenWidth + x] != 1) continue;
          if ((x - p.$1).abs() <= 2 && (y - p.$2).abs() <= 2) {
            setState(() => _sel = k);
            return;
          }
          if (x < x0) x0 = x;
          if (x > x1) x1 = x;
          if (y < y0) y0 = y;
          if (y > y1) y1 = y;
        }
      }
      final area = (x1 - x0 + 1) * (y1 - y0 + 1);
      final inside = x1 >= 0 && p.$1 >= x0 - 2 && p.$1 <= x1 + 2 && p.$2 >= y0 - 2 && p.$2 <= y1 + 2;
      if (inside && area < bestArea) {
        best = k;
        bestArea = area;
      }
    }
    setState(() => _sel = best);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final s = ref.watch(settingsProvider);
    final fonts = ref.watch(_fontsProvider).value;
    final skin = _skin;
    if (skin == null || fonts == null) {
      return _frame(context, l10n.screenSkinEdit, null, [
        if (skin == null) ListTile(title: Text(l10n.screenSkinErrNotSkin)) else const LinearProgressIndicator(),
      ]);
    }
    final images = skinImages(skin);
    final st = _state(s, ref.watch(playerProvider));
    final list = _elements;
    if (_sel >= (list?.length ?? 0)) _sel = -1;

    final tela = ScreenCanvas(fonts), scratch = ScreenCanvas(fonts);
    Uint8List? mark;
    if (list != null) {
      drawSkin(tela, list, st, images);
      if (_sel >= 0 && list[_sel] is Map) {
        drawSkin(
          scratch,
          [
            {...list[_sel] as Map, 'cor': 1, 'se': ''},
          ],
          st,
          images,
        );
        mark = Uint8List.fromList(scratch.px);
      }
    } else {
      tela.setFont('6x10');
      final msg = _tab == 'relogio' ? l10n.screenSkinClock : l10n.screenSkinPlayer;
      tela.text((screenWidth - tela.textWidth(msg)) ~/ 2, 30, msg);
      tela.setFont('5x7');
      final d = l10n.screenSkinDefault;
      tela.text((screenWidth - tela.textWidth(d)) ~/ 2, 42, d);
    }
    final inverted = (ScreenSkin(skin).prefs['cores'] ?? s.screenPrefs['cores']) == 1;
    final name = ScreenSkin(skin).name;
    final bytes = ScreenSkin(skin).bytes;

    final preview = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 512),
      child: AspectRatio(
        aspectRatio: 2,
        child: LayoutBuilder(
          builder: (context, c) {
            (int, int) at(Offset p) =>
                ((p.dx / c.maxWidth * screenWidth).floor(), (p.dy / c.maxHeight * screenHeight).floor());
            return GestureDetector(
              // Escolhe onde o dedo encostou, não onde estava depois de começar a andar.
              dragStartBehavior: DragStartBehavior.down,
              key: const ValueKey('screen-preview'),
              onTapDown: (d) => _pickAt(at(d.localPosition), scratch, st, images),
              onPanStart: (d) {
                _pickAt(at(d.localPosition), scratch, st, images);
                _drag = at(d.localPosition);
              },
              onPanUpdate: (d) {
                final p = at(d.localPosition), last = _drag;
                if (last == null || p == last || list == null || _sel < 0 || list[_sel] is! Map) return;
                _drag = p;
                _move(list[_sel] as Map, p.$1 - last.$1, p.$2 - last.$2);
              },
              onPanEnd: (_) => _drag = null,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.black, width: 6),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: CustomPaint(
                  painter: _ScreenPainter(Uint8List.fromList(tela.px), mark, inverted),
                  size: Size.infinite,
                ),
              ),
            );
          },
        ),
      ),
    );

    return _frame(
      context,
      name.isEmpty ? l10n.screenSkinUntitled : name,
      [IconButton(tooltip: l10n.screenSkinName, icon: const Icon(Icons.edit_outlined), onPressed: () => _rename(name))],
      [
        SwitchListTile(
          title: Text(l10n.screenSkinUse),
          value: s.screenSkin == widget.index,
          onChanged: (v) {
            _save();
            useScreenSkin(ref, v ? widget.index : null);
          },
        ),
        if (list == null)
          ListTile(
            title: Text(l10n.screenSkinUsesDefault),
            trailing: FilledButton.tonal(
              onPressed: () {
                skin[_tab] = [];
                _changed();
              },
              child: Text(l10n.screenSkinMakeOwn),
            ),
          )
        else ...[
          ListTile(dense: true, subtitle: Text(l10n.screenSkinElementHint)),
          for (var k = 0; k < list.length; k++) _elementTile(list, k),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(l10n.screenSkinAddElement),
                  onPressed: () => _addElement(images.length),
                ),
                TextButton(
                  onPressed: () {
                    skin.remove(_tab);
                    _sel = -1;
                    _changed();
                  },
                  child: Text(l10n.screenSkinBackToDefault),
                ),
              ],
            ),
          ),
          if (_sel >= 0 && list[_sel] is Map) _properties(list[_sel] as Map, images.length),
        ],
        ExpansionTile(
          title: Text(l10n.screenSkinTokens),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            SelectableText(skinTokens.map((t) => '{$t}').join('  '), style: const TextStyle(fontFamily: 'monospace')),
          ],
        ),
        _imagesSection(skin, images),
        ..._presetSection(skin, s),
        ListTile(
          dense: true,
          title: Text(
            l10n.screenSkinSize(bytes, screenSkinMaxBytes),
            style: bytes > screenSkinMaxBytes
                ? TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.w600)
                : null,
          ),
          subtitle: bytes > screenSkinMaxBytes ? Text(l10n.screenSkinErrTooBig) : null,
        ),
      ],
      preview: preview,
    );
  }

  /// Cabeçalho e prévia fixos em cima; o resto rola embaixo (arrastar na prévia não rola a página).
  Widget _frame(BuildContext context, String title, List<Widget>? actions, List<Widget> children, {Widget? preview}) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 8, 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => context.canPop() ? context.pop() : context.go('/settings/screen'),
                  ),
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.headlineMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ...?actions,
                ],
              ),
            ),
            if (preview != null) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: preview),
            if (preview != null)
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'relogio', label: Text(context.l10n.screenSkinClock)),
                  ButtonSegment(value: 'player', label: Text(context.l10n.screenSkinPlayer)),
                ],
                selected: {_tab},
                onSelectionChanged: (v) => setState(() {
                  _tab = v.first;
                  _sel = -1;
                }),
              ),
            Expanded(
              child: ListView(padding: const EdgeInsets.only(top: 8, bottom: 40), children: children),
            ),
          ],
        ),
      ),
    );
  }

  Widget _elementTile(List list, int k) {
    final l10n = context.l10n;
    final o = list[k];
    final type = o is Map && o['e'] is String ? o['e'] as String : '?';
    return ListTile(
      dense: true,
      selected: k == _sel,
      title: Text(l10n.screenElement(type)),
      subtitle: o is Map && type == 'texto'
          ? Text('${o['t'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis)
          : null,
      onTap: () => setState(() => _sel = k),
      trailing: PopupMenuButton<String>(
        onSelected: (a) {
          switch (a) {
            case 'up' when k > 0:
              list.insert(k - 1, list.removeAt(k));
              _sel = k - 1;
            case 'down' when k < list.length - 1:
              list.insert(k + 1, list.removeAt(k));
              _sel = k + 1;
            case 'copy':
              list.insert(k + 1, jsonDecode(jsonEncode(o)));
              _sel = k + 1;
            case 'delete':
              list.removeAt(k);
              _sel = -1;
          }
          _changed();
        },
        itemBuilder: (_) => [
          PopupMenuItem(value: 'up', child: Text(l10n.screenSkinUp)),
          PopupMenuItem(value: 'down', child: Text(l10n.screenSkinDown)),
          PopupMenuItem(value: 'copy', child: Text(l10n.screenSkinDuplicate)),
          PopupMenuItem(value: 'delete', child: Text(l10n.screenSkinDelete)),
        ],
      ),
    );
  }

  Future<void> _addElement(int images) async {
    final l10n = context.l10n;
    final type = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final t in screenElementFields.keys)
              if (t != 'imagem' || images > 0)
                ListTile(title: Text(l10n.screenElement(t)), onTap: () => Navigator.pop(c, t)),
          ],
        ),
      ),
    );
    if (type == null) return;
    final list = _elements ?? (_skin![_tab] = []);
    list.add({'e': type, ...screenElementStart[type]!});
    _sel = list.length - 1;
    _changed();
  }

  String _valueName(String k, Object v) {
    final l10n = context.l10n;
    return switch (k) {
      'f' => '$v',
      'i' => l10n.screenSkinImageN((v as int) + 1),
      'borda' || 'cheia' || 'cheio' => l10n.screenFieldValue(v == 1 ? 'sim' : 'nao'),
      'cor' => l10n.screenFieldValue(const ['apaga', 'acende', 'inverte'][v as int]),
      'se' => l10n.screenFieldValue(v == '' ? 'sempre' : '$v'),
      _ => l10n.screenFieldValue('$v'),
    };
  }

  Widget _properties(Map o, int images) {
    final l10n = context.l10n;
    final fields = [...?screenElementFields[o['e']], 'cor', 'se'];
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final k in fields)
              if (k == 't')
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: TextFormField(
                    key: ValueKey('t-$_tab-$_sel'),
                    initialValue: o['t'] is String ? o['t'] as String : '',
                    decoration: InputDecoration(labelText: l10n.screenField('t')),
                    onChanged: (v) => _set(o, 't', v),
                  ),
                )
              else if (k == 'i' || screenFieldChoices.containsKey(k))
                () {
                  final choices = k == 'i' ? [for (var n = 0; n < images; n++) n] : screenFieldChoices[k]!;
                  final v = choices.contains(o[k])
                      ? o[k]
                      : (choices.contains(screenFieldDefault(o, k)) ? screenFieldDefault(o, k) : null);
                  return ListTile(
                    dense: true,
                    title: Text(l10n.screenField(k)),
                    trailing: DropdownButton<Object>(
                      value: v,
                      items: [for (final c in choices) DropdownMenuItem(value: c, child: Text(_valueName(k, c)))],
                      onChanged: (c) => c == null ? null : _set(o, k, c),
                    ),
                  );
                }()
              else
                ListTile(
                  dense: true,
                  title: Text(l10n.screenField(k)),
                  trailing: _NumberField(value: _num(o, k), onChanged: (v) => _set(o, k, v)),
                ),
            if (o['e'] == 'texto') ListTile(dense: true, subtitle: Text(l10n.screenSkinTextHint)),
          ],
        ),
      ),
    );
  }

  Widget _imagesSection(Map<String, dynamic> skin, List<SkinImage?> images) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(title: Text(l10n.screenSkinImagesTitle), subtitle: Text(l10n.screenSkinImagesHint)),
        for (var n = 0; n < images.length; n++)
          ListTile(
            dense: true,
            leading: images[n] == null
                ? const Icon(Icons.broken_image_outlined)
                : SizedBox(
                    width: 64,
                    height: 32,
                    child: CustomPaint(painter: _ScreenPainter(_pixels(images[n]!), null, false)),
                  ),
            title: Text(l10n.screenSkinImageN(n + 1)),
            subtitle: images[n] == null ? null : Text('${images[n]!.w}×${images[n]!.h}'),
            trailing: IconButton(
              tooltip: l10n.screenSkinDelete,
              icon: const Icon(Icons.close),
              onPressed: () {
                (skin['img'] as List).removeAt(n);
                if ((skin['img'] as List).isEmpty) skin.remove('img');
                for (final t in ['relogio', 'player']) {
                  for (final o in skin[t] is List ? skin[t] as List : const []) {
                    if (o is Map && o['e'] == 'imagem' && o['i'] is int && (o['i'] as int) > n) {
                      o['i'] = (o['i'] as int) - 1;
                    }
                  }
                }
                _changed();
              },
            ),
          ),
        if (images.length < 4)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(l10n.screenSkinAddImage),
                onPressed: _addImage,
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _addImage() async {
    final f = (await FilePicker.pickFiles(type: FileType.image)).firstOrNull;
    if (f == null) return;
    final bytes = await f.readAsBytes();
    final frame = await (await ui.instantiateImageCodec(bytes)).getNextFrame();
    final size = (frame.image.width, frame.image.height);
    frame.image.dispose();
    if (!mounted) return;
    final img = await showDialog<Map<String, Object>>(
      context: context,
      builder: (_) => _ImageDialog(bytes: bytes, size: size),
    );
    if (img == null || !mounted) return;
    final skin = _skin!;
    final all = (skin['img'] ??= <Object>[]) as List;
    all.add(img);
    final list = _elements ?? (skin[_tab] = []);
    list.add({'e': 'imagem', 'x': 0, 'y': 0, 'i': all.length - 1});
    _sel = list.length - 1;
    _changed();
  }

  List<Widget> _presetSection(Map<String, dynamic> skin, AppSettings s) {
    final l10n = context.l10n;
    final groups = screenMenuOf(s.screenMenu);
    if (groups == null) return const [];
    final aj = skin['aj'] is Map ? skin['aj'] as Map : const {};
    return [
      ListTile(title: Text(l10n.screenSkinPreset), subtitle: Text(l10n.screenSkinPresetHint)),
      for (final g in groups)
        for (final o in g.options)
          ListTile(
            dense: true,
            title: Text(o.name),
            trailing: DropdownButton<int>(
              value: aj[o.key] is int && (aj[o.key] as int) >= 0 && (aj[o.key] as int) < o.values.length
                  ? aj[o.key] as int
                  : -1,
              items: [
                DropdownMenuItem(value: -1, child: Text(l10n.screenSkinNoChange)),
                for (var i = 0; i < o.values.length; i++) DropdownMenuItem(value: i, child: Text(o.values[i])),
              ],
              onChanged: (v) {
                final m = skin['aj'] is Map ? skin['aj'] as Map : (skin['aj'] = <String, dynamic>{}) as Map;
                if (v == null || v < 0) {
                  m.remove(o.key);
                } else {
                  m[o.key] = v;
                }
                if (m.isEmpty) skin.remove('aj');
                _changed();
              },
            ),
          ),
    ];
  }

  Future<void> _rename(String name) async {
    final l10n = context.l10n;
    final c = TextEditingController(text: name);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(l10n.screenSkinName),
        content: TextField(controller: c, autofocus: true, onSubmitted: (t) => Navigator.pop(d, t)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text(MaterialLocalizations.of(d).cancelButtonLabel)),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: Text(MaterialLocalizations.of(d).okButtonLabel),
          ),
        ],
      ),
    );
    c.dispose();
    if (v == null) return;
    _skin!['nome'] = v.trim();
    _changed();
  }
}

/// Uma imagem do arquivo como pixels de tela (no canto de cima, à esquerda).
Uint8List _pixels(SkinImage im) {
  final t = ScreenCanvas(const {'6x10': ScreenFont(0, 0, 0, {})})..xbm(0, 0, im.w, im.h, im.bits);
  return t.px;
}

/// Foto → imagem de 1 bit, com a prévia na tela.
class _ImageDialog extends StatefulWidget {
  const _ImageDialog({required this.bytes, required this.size});

  final Uint8List bytes;
  final (int, int) size;

  @override
  State<_ImageDialog> createState() => _ImageDialogState();
}

class _ImageDialogState extends State<_ImageDialog> {
  late var _width = widget.size.$1.clamp(8, screenWidth);
  var _threshold = 128.0;
  var _dither = false, _invert = false;
  (int, int, Uint8List)? _rgba; // w, h e os pixels já no tamanho

  (int, int) get _dims {
    final (sw, sh) = widget.size;
    var w = _width, h = (sh * w / sw).round().clamp(1, screenHeight);
    if (sh * w / sw > screenHeight) w = (sw * screenHeight / sh).round().clamp(1, screenWidth);
    return (w, h);
  }

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    final (w, h) = _dims;
    final frame = await (await ui.instantiateImageCodec(widget.bytes, targetWidth: w, targetHeight: h)).getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    frame.image.dispose();
    if (mounted && data != null) setState(() => _rgba = (w, h, data.buffer.asUint8List()));
  }

  Map<String, Object>? get _result {
    final r = _rgba;
    if (r == null) return null;
    final bits = imageToScreenBits(r.$3, r.$1, r.$2, threshold: _threshold.round(), dither: _dither, invert: _invert);
    return {'w': r.$1, 'h': r.$2, 'b': encodeSkinImage(bits)};
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final res = _result;
    final img = res == null
        ? null
        : skinImages({
            'img': [res],
          }).first;
    return AlertDialog(
      title: Text(l10n.screenSkinAddImage),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 2,
              child: DecoratedBox(
                decoration: BoxDecoration(border: Border.all(color: Colors.black, width: 4)),
                child: CustomPaint(
                  painter: _ScreenPainter(
                    img == null ? Uint8List(screenWidth * screenHeight) : _pixels(img),
                    null,
                    false,
                  ),
                ),
              ),
            ),
            if (img != null) Text('${img.w}×${img.h}'),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.screenSkinImageWidth),
              subtitle: Slider(
                value: _width.toDouble(),
                min: 8,
                max: screenWidth.toDouble(),
                onChanged: (v) => setState(() => _width = v.round()),
                onChangeEnd: (_) => _decode(),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.screenSkinThreshold),
              subtitle: Slider(value: _threshold, min: 1, max: 255, onChanged: (v) => setState(() => _threshold = v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.screenSkinDither),
              value: _dither,
              onChanged: (v) => setState(() => _dither = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.screenSkinInvert),
              value: _invert,
              onChanged: (v) => setState(() => _invert = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: res == null ? null : () => Navigator.pop(context, res),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}

class _NumberField extends StatefulWidget {
  const _NumberField({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late final _c = TextEditingController(text: '${widget.value}');

  @override
  void didUpdateWidget(_NumberField old) {
    super.didUpdateWidget(old);
    if (int.tryParse(_c.text) != widget.value) _c.text = '${widget.value}'; // mudou arrastando
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(icon: const Icon(Icons.remove), onPressed: () => widget.onChanged(widget.value - 1)),
      SizedBox(
        width: 56,
        child: TextField(
          controller: _c,
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(signed: true),
          onChanged: (t) {
            final v = int.tryParse(t);
            if (v != null) widget.onChanged(v);
          },
        ),
      ),
      IconButton(icon: const Icon(Icons.add), onPressed: () => widget.onChanged(widget.value + 1)),
    ],
  );
}

/// A tela: fundo azul e pixels claros (ou o contrário, com as cores invertidas); o
/// elemento escolhido em amarelo. Junta os pixels de cada linha em retângulos.
class _ScreenPainter extends CustomPainter {
  _ScreenPainter(this.px, this.mark, this.inverted);

  final Uint8List px;
  final Uint8List? mark;
  final bool inverted;

  int _kind(int i) => mark != null && mark![i] == 1 ? (px[i] == 1 ? 2 : 3) : px[i];

  @override
  void paint(Canvas canvas, Size size) {
    final blue = const Color(0xFF1840C8), light = const Color(0xFFEBF2FF);
    canvas.drawRect(Offset.zero & size, Paint()..color = inverted ? light : blue);
    final paints = [
      for (final c in [inverted ? blue : light, const Color(0xFFFFCD46), const Color(0xFF8C6414)])
        Paint()
          ..color = c
          ..isAntiAlias = false,
    ];
    final sx = size.width / screenWidth, sy = size.height / screenHeight;
    for (var y = 0; y < screenHeight; y++) {
      var x = 0;
      while (x < screenWidth) {
        final k = _kind(y * screenWidth + x);
        var e = x + 1;
        while (e < screenWidth && _kind(y * screenWidth + e) == k) {
          e++;
        }
        if (k > 0) canvas.drawRect(Rect.fromLTRB(x * sx, y * sy, e * sx, (y + 1) * sy), paints[k - 1]);
        x = e;
      }
    }
  }

  @override
  bool shouldRepaint(_ScreenPainter old) => true;
}
