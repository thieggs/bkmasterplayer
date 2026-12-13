import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../l10n/l10n.dart';
import 'car_screen.dart';

/// Procura a tela do carro por perto; tocar numa a escolhe (ver [CarScreenNotifier]).
Future<void> showCarScreenPicker(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (_) => const _CarScreenPicker(),
);

class _CarScreenPicker extends ConsumerStatefulWidget {
  const _CarScreenPicker();

  @override
  ConsumerState<_CarScreenPicker> createState() => _CarScreenPickerState();
}

class _CarScreenPickerState extends ConsumerState<_CarScreenPicker> {
  final _found = <String, String>{};
  StreamSubscription<(String, String)>? _sub;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _sub = carScreensFound.listen((f) {
      if (_found[f.$1] != f.$2) setState(() => _found[f.$1] = f.$2);
    });
    startCarScreenScan().then((ok) {
      if (!ok && mounted) setState(() => _failed = true);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    unawaited(stopCarScreenScan());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(l10n.carScreenChoose),
            subtitle: Text(_failed ? l10n.carScreenScanFailed : l10n.carScreenSearching),
          ),
          if (!_failed) const LinearProgressIndicator(),
          for (final e in _found.entries)
            ListTile(
              leading: const Icon(Icons.directions_car_outlined),
              title: Text(e.value),
              subtitle: Text(e.key),
              onTap: () {
                ref.read(settingsProvider.notifier).update((x) => x.copyWith(carScreen: e.key));
                Navigator.pop(context);
              },
            ),
        ],
      ),
    );
  }
}
