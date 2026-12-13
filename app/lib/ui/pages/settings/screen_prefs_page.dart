import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../connect/car_screen.dart';
import '../../../connect/car_screen_sheet.dart';
import '../../../connect/screen_prefs.dart';
import '../../../connect/screen_skin.dart';
import '../../../core/providers.dart';
import '../../../l10n/l10n.dart';
import '../../actions.dart';
import 'common.dart';

/// Tela com knob: a do carro, os arquivos de personalização e as opções que a tela
/// mandou, com os nomes dela. Cada troca vai para a tela na hora.
class ScreenPrefsPage extends ConsumerWidget {
  const ScreenPrefsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(settingsProvider);
    final set = ref.read(settingsProvider.notifier).update;
    final groups = screenMenuOf(s.screenMenu);
    final car = ref.watch(carScreenProvider);

    return SettingsScaffold(
      title: l10n.screenCustomize,
      children: [
        ListTile(subtitle: Text(groups == null ? l10n.screenCustomizeEmpty : l10n.screenCustomizeHint)),
        if (Platform.isAndroid) ...[
          SettingsSection(l10n.carScreen),
          ListTile(
            leading: const Icon(Icons.directions_car_outlined),
            title: Text(s.carScreen == null ? l10n.carScreenChoose : l10n.carScreenChosen),
            subtitle: Text(switch (car) {
              CarScreenStatus.none => l10n.carScreenHint,
              CarScreenStatus.waiting => l10n.carScreenWaiting,
              CarScreenStatus.connected => l10n.carScreenConnected,
            }),
            trailing: s.carScreen == null
                ? const Icon(Icons.chevron_right)
                : IconButton(
                    tooltip: l10n.carScreenForget,
                    icon: const Icon(Icons.close),
                    onPressed: () => set((x) => x.copyWith(clearCarScreen: true)),
                  ),
            onTap: () => showCarScreenPicker(context),
          ),
        ],
        const _SkinsSection(),
        for (final g in groups ?? const <ScreenGroup>[]) ...[
          SettingsSection(g.name),
          for (final o in g.options)
            ChoiceTile<int>(
              title: o.name,
              value: s.screenPrefs[o.key] ?? o.byDefault,
              options: {for (var i = 0; i < o.values.length; i++) i: o.values[i]},
              onChanged: (v) => set((x) => x.copyWith(screenPrefs: {...x.screenPrefs, o.key: v})),
            ),
        ],
        if (groups != null)
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: Text(l10n.screenDefaults),
            // Todas as chaves com o padrão: sem elas no `aj`, a tela ficaria como está.
            onTap: () => set(
              (x) => x.copyWith(
                screenPrefs: {
                  for (final g in groups)
                    for (final o in g.options) o.key: o.byDefault,
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// As opções que a tela mandou (null = nenhuma tela ligou ainda).
List<ScreenGroup>? screenMenuOf(String? raw) {
  try {
    return parseScreenMenu(jsonDecode(raw ?? 'null'));
  } catch (_) {
    return null;
  }
}

String screenSkinErrorText(BuildContext context, ScreenSkinError e) => switch (e) {
  ScreenSkinError.notSkin => context.l10n.screenSkinErrNotSkin,
  ScreenSkinError.tooBig => context.l10n.screenSkinErrTooBig,
  ScreenSkinError.badImage => context.l10n.screenSkinErrBadImage,
};

/// Guarda um arquivo novo no fim da lista e devolve onde ficou.
int addScreenSkin(WidgetRef ref, Map<String, dynamic> json) {
  final i = ref.read(settingsProvider).screenSkins.length;
  ref.read(settingsProvider.notifier).update((x) => x.copyWith(screenSkins: [...x.screenSkins, jsonEncode(json)]));
  return i;
}

/// Usa o arquivo [i] (null = o desenho padrão) e liga os ajustes dele que a tela conhece.
void useScreenSkin(WidgetRef ref, int? i) => ref.read(settingsProvider.notifier).update((x) {
  if (i == null) return x.copyWith(clearScreenSkin: true);
  final skin = parseScreenSkin(x.screenSkins[i]).$1;
  final menu = screenMenuOf(x.screenMenu);
  final sizes = menu == null
      ? null
      : {
          for (final g in menu)
            for (final o in g.options) o.key: o.values.length,
        };
  return x.copyWith(screenSkin: i, screenPrefs: {...x.screenPrefs, if (skin != null) ...skinPrefsFor(skin, sizes)});
});

class _SkinsSection extends ConsumerWidget {
  const _SkinsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(settingsProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final active = activeScreenSkin(s) == null ? null : s.screenSkin;

    Widget choice(int? i, String title, String subtitle, {Widget? trailing}) {
      final on = active == i;
      return ListTile(
        leading: Icon(on ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: on ? primary : null),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: trailing,
        onTap: () => useScreenSkin(ref, i),
      );
    }

    Widget skinTile(int i) {
      final skin = parseScreenSkin(s.screenSkins[i]).$1;
      final name = skin == null || skin.name.isEmpty ? l10n.screenSkinUntitled : skin.name;
      final parts = skin == null
          ? [l10n.screenSkinErrNotSkin]
          : [
              if (skin.hasClock) l10n.screenSkinClock,
              if (skin.hasPlayer) l10n.screenSkinPlayer,
              if (skin.imageCount > 0) l10n.screenSkinImages(skin.imageCount),
              if (skin.prefs.isNotEmpty) l10n.screenSkinPrefs(skin.prefs.length),
            ];
      return choice(
        i,
        name,
        parts.join(' · '),
        trailing: PopupMenuButton<String>(
          onSelected: (a) => switch (a) {
            'edit' => context.push('/settings/screen/edit?i=$i'),
            'export' => _export(context, name, s.screenSkins[i]),
            _ => _delete(context, ref, i, name),
          },
          itemBuilder: (_) => [
            if (skin != null) PopupMenuItem(value: 'edit', child: Text(l10n.screenSkinEdit)),
            PopupMenuItem(value: 'export', child: Text(l10n.screenSkinExport)),
            PopupMenuItem(value: 'delete', child: Text(l10n.screenSkinDelete)),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSection(l10n.screenSkins),
        ListTile(subtitle: Text(l10n.screenSkinsHint)),
        choice(null, l10n.screenSkinDefault, l10n.screenSkinDefaultHint),
        for (var i = 0; i < s.screenSkins.length; i++) skinTile(i),
        ListTile(
          leading: const Icon(Icons.file_open_outlined),
          title: Text(l10n.screenSkinAdd),
          onTap: () => _addFromFile(context, ref),
        ),
        ListTile(
          leading: const Icon(Icons.content_paste),
          title: Text(l10n.screenSkinPaste),
          onTap: () async {
            final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
            if (text != null && context.mounted) _addText(context, ref, text);
          },
        ),
        ListTile(
          leading: const Icon(Icons.collections_outlined),
          title: Text(l10n.screenSkinExamples),
          onTap: () => _examples(context, ref),
        ),
        ListTile(
          leading: const Icon(Icons.brush_outlined),
          title: Text(l10n.screenSkinCreate),
          onTap: () {
            final i = addScreenSkin(ref, {'bk': 1, 'nome': l10n.screenSkinNewName});
            context.push('/settings/screen/edit?i=$i');
          },
        ),
        if (s.screenPrefs.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.bookmark_add_outlined),
            title: Text(l10n.screenSkinSavePrefs),
            onTap: () {
              addScreenSkin(ref, {'bk': 1, 'nome': l10n.screenSkinPrefsName, 'aj': s.screenPrefs});
              showSnack(context, l10n.screenSkinAdded(l10n.screenSkinPrefsName));
            },
          ),
        ListTile(
          leading: const Icon(Icons.open_in_browser),
          title: Text(l10n.screenSkinWeb),
          // O endereço à vista: o app pode estar no celular e o editor no computador.
          subtitle: Text('${l10n.screenSkinWebHint}\n$screenEditorUrl'),
          isThreeLine: true,
          trailing: IconButton(
            tooltip: l10n.jamCopyAddress,
            icon: const Icon(Icons.copy),
            onPressed: () async {
              await Clipboard.setData(const ClipboardData(text: screenEditorUrl));
              if (context.mounted) showSnack(context, l10n.shareLinkCopied(screenEditorUrl));
            },
          ),
          onTap: () => launchUrl(Uri.parse(screenEditorUrl), mode: LaunchMode.externalApplication),
        ),
        ListTile(
          leading: const Icon(Icons.help_outline),
          title: Text(l10n.screenSkinHow),
          onTap: () => showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: Text(l10n.screenSkinHow),
              content: SingleChildScrollView(child: Text(l10n.screenSkinHowText)),
              actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(MaterialLocalizations.of(c).okButtonLabel))],
            ),
          ),
        ),
      ],
    );
  }

  void _addText(BuildContext context, WidgetRef ref, String text) {
    final l10n = context.l10n;
    final (skin, err) = parseScreenSkin(text);
    if (skin == null) return showSnack(context, screenSkinErrorText(context, err!));
    addScreenSkin(ref, skin.json);
    showSnack(context, l10n.screenSkinAdded(skin.name.isEmpty ? l10n.screenSkinUntitled : skin.name));
  }

  Future<void> _addFromFile(BuildContext context, WidgetRef ref) async {
    final f = (await FilePicker.pickFiles(type: FileType.any)).firstOrNull;
    if (f == null) return;
    final bytes = await f.readAsBytes();
    if (!context.mounted) return;
    if (bytes.length > 64 * 1024) return showSnack(context, screenSkinErrorText(context, ScreenSkinError.tooBig));
    _addText(context, ref, utf8.decode(bytes, allowMalformed: true));
  }

  Future<void> _examples(BuildContext context, WidgetRef ref) async {
    final name = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [for (final e in screenSkinExamples) ListTile(title: Text(e), onTap: () => Navigator.pop(c, e))],
        ),
      ),
    );
    if (name == null) return;
    final text = await rootBundle.loadString('assets/tela/exemplos/$name$screenSkinExtension');
    if (context.mounted) _addText(context, ref, text);
  }

  Future<void> _export(BuildContext context, String name, String raw) async {
    final l10n = context.l10n;
    final safe = name.replaceAll(RegExp(r'[^\w\- ]+'), '').trim().replaceAll(' ', '-').toLowerCase();
    try {
      final uri = await FilePicker.saveFile(
        fileName: '${safe.isEmpty ? 'tela' : safe}$screenSkinExtension',
        bytes: Uint8List.fromList(utf8.encode(raw)),
        mimeType: 'application/json',
      );
      if (uri != null && context.mounted) showSnack(context, l10n.fileSaved);
    } catch (e) {
      if (context.mounted) showSnack(context, '$e');
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, int i, String name) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.screenSkinDeleteAsk(name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(MaterialLocalizations.of(c).cancelButtonLabel)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l10n.screenSkinDelete)),
        ],
      ),
    );
    if (ok != true) return;
    ref.read(settingsProvider.notifier).update((x) {
      final a = x.screenSkin;
      return x.copyWith(
        screenSkins: [...x.screenSkins]..removeAt(i),
        screenSkin: a != null && a > i ? a - 1 : a,
        clearScreenSkin: a == i,
      );
    });
  }
}
