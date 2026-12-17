// Langzeit-Gedächtnis: kurze Notizen über den Nutzer, über alle Chats hinweg.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

class MemoryNote {
  MemoryNote(this.text, [DateTime? created, this.category = 'sonstiges', this.confirmed = true])
      : created = created ?? DateTime.now();
  final String text;
  final DateTime created;

  /// Wie oft die Erinnerung gebraucht wurde (passte zu einer Frage/Antwort oder wurde gesucht).
  int uses = 0;
  DateTime? lastUsed;

  /// Vom Nutzer angeheftet: steht immer im Systemprompt.
  bool pinned = false;

  /// vorliebe | person | routine | sonstiges
  String category;

  /// Vom Nutzer bestätigt (nur bestätigte Einträge nutzt der Agent).
  bool confirmed;

  static const categories = {
    'vorliebe': 'Vorlieben',
    'person': 'Personen',
    'routine': 'Routinen',
    'sonstiges': 'Sonstiges',
  };

  Map<String, Object> toJson() => {
        't': text,
        'c': created.toIso8601String(),
        if (category != 'sonstiges') 'k': category,
        if (!confirmed) 'ok': false,
        if (uses > 0) 'u': uses,
        if (lastUsed != null) 'l': lastUsed!.toIso8601String(),
        if (pinned) 'p': true,
      };
  factory MemoryNote.fromJson(Map<String, dynamic> j) => MemoryNote(
        j['t'] as String,
        DateTime.tryParse(j['c'] as String? ?? ''),
        categories.containsKey(j['k']) ? j['k'] as String : guessCategory(j['t'] as String),
        j['ok'] as bool? ?? true,
      )
        ..uses = (j['u'] as num?)?.toInt() ?? 0
        ..lastUsed = DateTime.tryParse(j['l'] as String? ?? '')
        ..pinned = j['p'] as bool? ?? false;

  /// Stichwörter für den Abgleich (ohne Füllwörter, auf 5 Zeichen gekürzt – „Wiens“/„Wien“, „Tochter“/„Tochters“).
  static Set<String> keys(String t) => {
        for (final w in t.toLowerCase().split(RegExp(r'[^\p{L}\d]+', unicode: true)))
          if (w.length >= 3 && !_stop.contains(w)) w.length > 5 ? w.substring(0, 5) : w,
      };
  static const _stop = {
    'der', 'die', 'das', 'den', 'dem', 'des', 'ein', 'eine', 'einen', 'einem', 'und', 'oder', 'aber', 'ist', 'sind', 'hat',
    'haben', 'mit', 'für', 'von', 'vom', 'zum', 'zur', 'auf', 'aus', 'bei', 'nach', 'wie', 'was', 'wer', 'wo', 'wann', 'nicht',
    'auch', 'noch', 'sehr', 'mag', 'mein', 'meine', 'meinen', 'nutzer', 'nutzerin', 'user', 'ich', 'mir', 'mich', 'du', 'dir',
    'dich', 'sie', 'er', 'es', 'wir', 'uns', 'the', 'and', 'for', 'with', 'gerne', 'gern', 'immer',
  };

  /// Gewicht für den Platz im Systemprompt: oft und kürzlich gebraucht = vorne; neue Einträge bekommen eine Chance.
  double score(DateTime now) {
    var s = uses.toDouble();
    final lu = lastUsed;
    if (lu != null) s += math.max(0, 4 - now.difference(lu).inDays / 7); // die letzten 4 Wochen zählen extra
    if (now.difference(created).inDays < 7) s += 3;
    if (category == 'vorliebe') s += 1; // Vorlieben betreffen fast jede Antwort
    return s;
  }

  /// Bereich aus dem Text erraten (für alte Einträge und wenn das Modell keinen angibt).
  static String guessCategory(String t) {
    final l = t.toLowerCase();
    if (RegExp(r'\b(jeden|jede|täglich|morgens|abends|immer um|montags|dienstags|mittwochs|donnerstags|freitags|wöchentlich|routine|gewohnheit)\b').hasMatch(l)) {
      return 'routine';
    }
    if (RegExp(r'\b(mag|mögen|liebt|lieber|bevorzug\w*|gern|gerne|hasst|mag nicht|lieblings\w*|vorliebe)').hasMatch(l)) return 'vorliebe';
    if (RegExp(r'\b(frau|mann|partner\w*|tochter|sohn|kind|kinder|mutter|vater|bruder|schwester|chef\w*|kolleg\w*|freund\w*|heißt|kunde|kundin)\b').hasMatch(l)) {
      return 'person';
    }
    return 'sonstiges';
  }

  /// Sensible Themen (Gesundheit, Finanzen, Religion, Politik, …) – standardmäßig nicht merken.
  static final sensitive = RegExp(
      r'\b(krank\w*|krankheit|diagnose|therapie|medikament\w*|depression|diabetes|krebs|schwanger\w*|gesundheit|arzt|ärztin|'
      r'gehalt|einkommen|schulden|kredit\w*|kontostand|iban|passwort|pin\b|religion|religiös|glaube|partei|wähl\w*|politisch|'
      r'sexuell\w*|orientierung|vorstrafe\w*)',
      caseSensitive: false);
}

class MemoryStore {
  MemoryStore(this.file);
  final File file;
  final List<MemoryNote> notes = [];
  static const maxNotes = 60;

  /// Wie oft der Agent nachgeschlagen hat (recall_memory) und wie oft er etwas fand.
  int recalls = 0, recallHits = 0;
  File get _statsFile => File('${file.path}.stats');

  Future<void> recordRecall(bool hit) async {
    recalls++;
    if (hit) recallHits++;
    try {
      await _statsFile.writeAsString(jsonEncode({'r': recalls, 'h': recallHits}));
    } catch (_) {}
  }

  /// Zeichen, die das alte Verfahren (neueste Einträge bis 2.000 Zeichen) in den Prompt gelegt hätte.
  int legacyPromptChars() {
    var n = 0;
    for (final m in confirmedNotes.reversed) {
      if (n + m.text.length + 3 > 2000) break;
      n += m.text.length + 3;
    }
    return n;
  }

  Future<void> load() async {
    try {
      if (await _statsFile.exists()) {
        final j = jsonDecode(await _statsFile.readAsString()) as Map;
        recalls = (j['r'] as num?)?.toInt() ?? 0;
        recallHits = (j['h'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
    notes.clear();
    try {
      if (await file.exists()) {
        final j = jsonDecode(await file.readAsString()) as List;
        notes.addAll([for (final n in j) MemoryNote.fromJson((n as Map).cast())]);
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    final tmp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    await tmp.writeAsString(jsonEncode(notes.map((n) => n.toJson()).toList()));
    await tmp.rename(file.path);
  }

  Future<void> add(String text, {String? category, bool confirmed = true}) async {
    final t = text.trim();
    if (t.isEmpty) return;
    // Dubletten vermeiden
    notes.removeWhere((n) => n.text.toLowerCase() == t.toLowerCase());
    notes.add(MemoryNote(t, null,
        MemoryNote.categories.containsKey(category) && category != 'sonstiges' ? category! : MemoryNote.guessCategory(t), confirmed));
    while (notes.length > maxNotes) {
      notes.removeAt(0);
    }
    await _save();
  }

  /// Für den Abgleich: Notiz übernehmen bzw. löschen (ohne Duplikate).
  Future<void> putSynced(MemoryNote n) async {
    notes.removeWhere((x) => x.text.toLowerCase() == n.text.toLowerCase());
    notes.add(n);
    notes.sort((a, b) => a.created.compareTo(b.created));
    await _save();
  }

  Future<void> removeText(String text) async {
    notes.removeWhere((x) => x.text.toLowerCase() == text.toLowerCase());
    await _save();
  }

  Future<void> remove(MemoryNote n) async {
    notes.remove(n);
    await _save();
  }

  Future<void> confirm(MemoryNote n, {String? category}) async {
    n.confirmed = true;
    if (category != null) n.category = category;
    await _save();
  }

  Future<void> setCategory(MemoryNote n, String category) async {
    n.category = category;
    await _save();
  }

  List<MemoryNote> get pending => [for (final n in notes) if (!n.confirmed) n];

  List<MemoryNote> get confirmedNotes => [for (final n in notes) if (n.confirmed) n];

  /// Kern-Erinnerungen für den Systemprompt: angeheftete zuerst, dann die meistgebrauchten.
  List<MemoryNote> core({int maxChars = 900, int maxItems = 12, DateTime? now}) {
    final t = now ?? DateTime.now();
    final list = confirmedNotes
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        final d = b.score(t).compareTo(a.score(t));
        return d != 0 ? d : b.created.compareTo(a.created);
      });
    final out = <MemoryNote>[];
    var chars = 0;
    for (final n in list) {
      if (out.length >= maxItems && !n.pinned) break;
      if (chars + n.text.length > maxChars && !n.pinned) continue;
      out.add(n);
      chars += n.text.length + 3;
    }
    return out;
  }

  /// Block für den System-Prompt: nur die Kern-Erinnerungen; der Rest ist mit recall_memory auffindbar.
  String promptBlock({int maxChars = 900, bool canRecall = true}) {
    final all = confirmedNotes;
    if (all.isEmpty) return '';
    final c = core(maxChars: maxChars);
    final b = StringBuffer('Was du aus früheren Gesprächen über den Nutzer weißt:\n');
    for (final n in c) {
      b.write('- ${n.text}\n');
    }
    final rest = all.length - c.length;
    if (rest > 0 && canRecall) {
      b.write('(Dazu $rest weitere Erinnerungen – frag recall_memory, wenn eine Frage den Nutzer persönlich betrifft '
          'und die Antwort oben nicht steht.)\n');
    }
    return b.toString();
  }

  /// Erinnerungen, die zu einer Frage passen (Stichwort-Abgleich), beste zuerst.
  List<MemoryNote> search(String query, {int limit = 5}) {
    final q = MemoryNote.keys(query);
    if (q.isEmpty) return const [];
    final scored = <(int, MemoryNote)>[];
    for (final n in confirmedNotes) {
      final hit = MemoryNote.keys(n.text).intersection(q).length;
      if (hit > 0) scored.add((hit, n));
    }
    scored.sort((a, b) => b.$1 != a.$1 ? b.$1.compareTo(a.$1) : b.$2.uses.compareTo(a.$2.uses));
    return [for (final e in scored.take(limit)) e.$2];
  }

  /// Gebrauch zählen: Erinnerungen, die zum Gespräch passten (mind. 2 gemeinsame Stichwörter,
  /// bei sehr kurzen Einträgen 1), wandern im Systemprompt nach vorne.
  Future<int> noteUsage(String text, {DateTime? now}) async {
    final k = MemoryNote.keys(text);
    if (k.isEmpty) return 0;
    final all = confirmedNotes;
    // Wörter, die in vielen Erinnerungen vorkommen, sagen nichts aus (sonst zählt „Notiz“ für alle)
    final df = <String, int>{};
    final keysOf = {for (final m in all) m: MemoryNote.keys(m.text)};
    for (final ks in keysOf.values) {
      for (final w in ks) {
        df[w] = (df[w] ?? 0) + 1;
      }
    }
    final common = math.max(2, (all.length * 0.15).ceil());
    var n = 0;
    for (final m in all) {
      final mk = keysOf[m]!.where((w) => df[w]! <= common).toSet();
      final hit = mk.intersection(k).length;
      if (mk.isEmpty) continue;
      if (hit >= 2 || (hit == 1 && mk.length <= 2)) {
        m.uses++;
        m.lastUsed = now ?? DateTime.now();
        n++;
      }
    }
    if (n > 0) await _save();
    return n;
  }

  Future<void> markUsed(Iterable<MemoryNote> list) async {
    final now = DateTime.now();
    for (final m in list) {
      m.uses++;
      m.lastUsed = now;
    }
    await _save();
  }

  Future<void> setPinned(MemoryNote n, bool pinned) async {
    n.pinned = pinned;
    await _save();
  }
}
