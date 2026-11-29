/// Dois dígitos com zero à esquerda: 7 vira "07".
String twoDigits(int n) => n.toString().padLeft(2, '0');

String formatDuration(Duration? d) {
  if (d == null) return '--:--';
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = twoDigits(d.inSeconds.remainder(60));
  return h > 0 ? '$h:${twoDigits(m)}:$s' : '$m:$s';
}

/// "1 h 23 min" para durações longas (álbuns, playlists).
String formatLongDuration(Duration? d) {
  if (d == null) return '';
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h > 0) return '$h h $m min';
  return '$m min';
}

int fnv1a32(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h;
}
