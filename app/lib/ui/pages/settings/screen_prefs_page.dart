import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../connect/screen_prefs.dart';
import '../../../core/providers.dart';
import '../../../l10n/l10n.dart';
import 'common.dart';

/// Personalizar a tela com knob: as opções que ela mandou, com os nomes dela.
/// Cada troca vai para a tela no próximo estado (na hora).
class ScreenPrefsPage extends ConsumerWidget {
  const ScreenPrefsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(settingsProvider);
    final set = ref.read(settingsProvider.notifier).update;
    List<ScreenGroup>? groups;
    try {
      groups = parseScreenMenu(jsonDecode(s.screenMenu ?? 'null'));
    } catch (_) {}

    return SettingsScaffold(
      title: l10n.screenCustomize,
      back: '/settings/devices',
      children: [
        ListTile(subtitle: Text(groups == null ? l10n.screenCustomizeEmpty : l10n.screenCustomizeHint)),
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
                  for (final g in groups!)
                    for (final o in g.options) o.key: o.byDefault,
                },
              ),
            ),
          ),
      ],
    );
  }
}
