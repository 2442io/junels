// Vorher/Nachher für Freigaben: Was ändert sich, wenn ich zustimme?

/// Eine einzelne Änderung. [after] leer = etwas verschwindet.
class Change {
  const Change(this.before, this.after);
  final String before, after;
  bool get removes => after.isEmpty;
}

/// Liest die Rückfrage eines Werkzeugs: „→ alt  ⇒  neu“ je Zeile, „✕ alt – absagen“ oder „„alt“ → „neu““ über zwei Zeilen.
/// Ergebnis: die Änderungen und der Text, der sonst noch dabeistand. Keine erkannt = leere Liste.
(List<Change>, String) parseChanges(String detail) {
  final out = <Change>[];
  final rest = <String>[];
  final lines = detail.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i].trim();
    final arrow = l.split('⇒');
    if (arrow.length == 2) {
      out.add(Change(arrow[0].replaceFirst(RegExp(r'^→\s*'), '').trim(), arrow[1].trim()));
    } else if (l.startsWith('✕')) {
      out.add(Change(l.substring(1).replaceFirst(RegExp(r'\s*–\s*absagen$'), '').trim(), ''));
    } else if (i + 1 < lines.length && l.isNotEmpty && lines[i + 1].trim().startsWith('→') && !lines[i + 1].contains('⇒')) {
      String bare(String s) => s.trim().replaceAll(RegExp(r'^„|“$'), '');
      out.add(Change(bare(l), bare(lines[++i].trim().substring(1))));
    } else if (l.isNotEmpty) {
      rest.add(l);
    }
  }
  return (out, rest.join('\n'));
}

/// Ein Stück Text im Vergleich: kommt neu dazu, fällt weg oder bleibt.
enum DiffKind { same, added, removed }

/// Wortweiser Vergleich zweier Fassungen (für überarbeitete Entwürfe). Bei sehr langen Texten null – dann stehen beide ganz da.
List<(DiffKind, String)>? wordDiff(String before, String after) {
  final a = RegExp(r'\S+\s*').allMatches(before.trim()).map((m) => m.group(0)!).toList();
  final b = RegExp(r'\S+\s*').allMatches(after.trim()).map((m) => m.group(0)!).toList();
  if (a.length > 700 || b.length > 700) return null;
  bool eq(String x, String y) => x.trim() == y.trim();
  final t = [for (var i = 0; i <= a.length; i++) List<int>.filled(b.length + 1, 0)];
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      t[i][j] = eq(a[i], b[j]) ? t[i + 1][j + 1] + 1 : (t[i + 1][j] >= t[i][j + 1] ? t[i + 1][j] : t[i][j + 1]);
    }
  }
  final out = <(DiffKind, String)>[];
  void add(DiffKind k, String s) {
    if (out.isNotEmpty && out.last.$1 == k) {
      out[out.length - 1] = (k, out.last.$2 + s);
    } else {
      out.add((k, s));
    }
  }

  var i = 0, j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && eq(a[i], b[j])) {
      add(DiffKind.same, b[j]);
      i++;
      j++;
    } else if (j >= b.length || (i < a.length && t[i + 1][j] >= t[i][j + 1])) {
      add(DiffKind.removed, a[i++]);
    } else {
      add(DiffKind.added, b[j++]);
    }
  }
  return out;
}
