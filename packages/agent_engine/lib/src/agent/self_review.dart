/// Selbstdiagnose: Belvin prüft Chats und Protokoll, erkennt, was hakt, lernt daraus
/// („Erfahrungen“, die in den System-Prompt gehen) und schlägt neue Funktionen vor.
library;

import 'answer_quality.dart';

/// Werkzeug-Statistik.
class ToolHealth {
  ToolHealth(this.tool);
  final String tool;
  int calls = 0, errors = 0;
  double get errorRate => calls == 0 ? 0 : errors / calls;
}

/// Modell-Statistik.
class ModelHealth {
  ModelHealth(this.model);
  final String model;
  int turns = 0, issues = 0, denials = 0;
  final List<int> seconds = [];
  final List<double> tps = [];
  double get issueRate => turns == 0 ? 0 : issues / turns;
  int? get medianSeconds {
    if (seconds.isEmpty) return null;
    final s = [...seconds]..sort();
    return s[s.length ~/ 2];
  }

  double? get medianTps {
    if (tps.isEmpty) return null;
    final s = [...tps]..sort();
    return s[s.length ~/ 2];
  }
}

/// Ergebnis der Selbstdiagnose.
class SelfDiagnosis {
  SelfDiagnosis(this.tools, this.models, this.logAreas, this.logTop, this.findings);
  final List<ToolHealth> tools;
  final List<ModelHealth> models;
  final Map<String, int> logAreas;
  final List<(String, int)> logTop;

  /// Befunde in Klartext, wichtigste zuerst
  final List<String> findings;
}

/// Eine Erfahrung, die Belvin sich merkt und künftig beachtet.
class Lesson {
  Lesson(this.text, {DateTime? created, this.source = 'auto', this.active = true, this.key = ''})
      : created = created ?? DateTime.now();
  final String text;
  final DateTime created;
  final String source;
  bool active;

  /// Zum Wiedererkennen (gleiche Erfahrung nicht doppelt)
  final String key;

  Map<String, dynamic> toJson() => {'t': text, 'at': created.toIso8601String(), 'src': source, 'on': active, 'k': key};
  factory Lesson.fromJson(Map<String, dynamic> j) => Lesson('${j['t'] ?? ''}',
      created: DateTime.tryParse('${j['at'] ?? ''}'), source: '${j['src'] ?? 'auto'}', active: j['on'] != false, key: '${j['k'] ?? ''}');
}

final _logLine = RegExp(r'^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\s+(\w+)\s+\[([^\]]+)\]\s*(.*)$');

/// Protokollzeile → (Bereich, Meldung ohne Zahlen/Pfade), nur Fehler.
(String, String)? parseLogError(String line) {
  final m = _logLine.firstMatch(line);
  if (m == null || !m.group(2)!.toUpperCase().startsWith('FEHLER')) return null;
  final msg = m.group(4)!
      .replaceAll(RegExp(r'(/[^\s/]+)+/?'), '…')
      .replaceAll(RegExp(r'\d+([.,]\d+)?'), '#')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return (m.group(3)!, msg.length > 120 ? '${msg.substring(0, 120)}…' : msg);
}

/// Werkzeuge, Modelle und Protokoll auswerten.
SelfDiagnosis diagnose(List<QualityTurn> turns, List<String> logLines) {
  final tools = <String, ToolHealth>{};
  final models = <String, ModelHealth>{};
  for (final t in turns) {
    for (final name in t.tools) {
      (tools[name] ??= ToolHealth(name)).calls++;
    }
    for (final name in t.toolErrors) {
      (tools[name] ??= ToolHealth(name)).errors++;
    }
    final m = models[t.model.isEmpty ? 'unbekannt' : t.model] ??= ModelHealth(t.model.isEmpty ? 'unbekannt' : t.model);
    m.turns++;
    final k = issueKinds(t);
    if (k.isNotEmpty) m.issues++;
    if (deniesCapability(t.answer)) m.denials++;
    if (t.seconds != null) m.seconds.add(t.seconds!);
    if (t.tps != null && t.tps! > 0) m.tps.add(t.tps!);
  }
  final areas = <String, int>{};
  final msgs = <String, int>{};
  for (final l in logLines) {
    final e = parseLogError(l);
    if (e == null) continue;
    areas[e.$1] = (areas[e.$1] ?? 0) + 1;
    final key = '[${e.$1}] ${e.$2}';
    msgs[key] = (msgs[key] ?? 0) + 1;
  }
  final top = (msgs.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(10).map((e) => (e.key, e.value)).toList();
  final toolList = tools.values.toList()..sort((a, b) => b.errorRate.compareTo(a.errorRate));
  final modelList = models.values.toList()..sort((a, b) => b.turns.compareTo(a.turns));

  final f = <String>[];
  for (final m in modelList) {
    if (m.turns >= 5 && m.issueRate >= 0.35) {
      final better = modelList.where((o) => o != m && o.turns >= 5 && o.issueRate < m.issueRate * 0.6).firstOrNull;
      f.add('Modell „${m.model}“: ${(m.issueRate * 100).round()} % der Antworten mit Problem'
          '${m.denials > 0 ? ', ${m.denials}× abgesagt („kann ich nicht“)' : ''}'
          '${better == null ? ' – ein stärkeres Modell oder den Rechner als Rückfall einrichten.' : ' – „${better.model}“ schafft nur ${(better.issueRate * 100).round()} %.'}');
    }
    if ((m.medianSeconds ?? 0) >= 60 && m.turns >= 3) {
      f.add('Modell „${m.model}“ ist langsam: im Mittel ${m.medianSeconds} s je Antwort'
          '${m.medianTps == null ? '' : ' (${m.medianTps!.toStringAsFixed(1)} Tokens/s)'}.');
    }
  }
  for (final t in toolList) {
    if (t.calls >= 3 && t.errorRate >= 0.3) {
      f.add('Werkzeug „${t.tool}“ schlägt oft fehl: ${t.errors} von ${t.calls} Aufrufen.');
    }
  }
  for (final (msg, n) in top.take(3)) {
    if (n >= 3) f.add('Protokoll: $n× $msg');
  }
  final unused = turns.where((t) => deniesCapability(t.answer) && t.tools.isEmpty).length;
  if (unused >= 2) f.add('$unused× hat das Modell abgesagt, ohne ein Werkzeug zu versuchen.');
  return SelfDiagnosis(toolList, modelList, areas, top, f);
}

/// Erfahrungen ableiten: Themen, bei denen Belvin mehrfach versagt hat → künftig zuerst Werkzeuge nutzen;
/// Werkzeuge, die oft scheitern → Alternative nehmen.
List<Lesson> learnLessons(List<QualityIssue> issues, SelfDiagnosis d) {
  final out = <Lesson>[];
  // Themen: Inhaltswörter, die in mindestens zwei Problem-Fragen vorkommen
  final count = <String, int>{};
  for (final i in issues) {
    for (final w in contentWords(i.turn.question).where((w) => w.length >= 5).toSet()) {
      count[w] = (count[w] ?? 0) + 1;
    }
  }
  final topics = (count.entries.where((e) => e.value >= 2).toList()..sort((a, b) => b.value.compareTo(a.value))).take(3);
  for (final e in topics) {
    final related = issues.where((i) => contentWords(i.turn.question).contains(e.key)).toList();
    final denied = related.any((i) => i.kinds.any((k) => k.startsWith('Absage')));
    out.add(Lesson(
        denied
            ? 'Bei Fragen zu „${e.key}“ nicht absagen, sondern zuerst im Web suchen oder ein passendes Werkzeug nutzen.'
            : 'Fragen zu „${e.key}“ gingen öfter schief (${e.value}×) – dort genauer nachfragen und Ergebnisse mit Quellen belegen.',
        key: 'topic:${e.key}'));
  }
  for (final t in d.tools.where((t) => t.calls >= 3 && t.errorRate >= 0.5).take(2)) {
    out.add(Lesson('Das Werkzeug „${t.tool}“ scheitert oft – schlägt es fehl, gleich eine Alternative nehmen (z. B. Websuche statt Seite öffnen).',
        key: 'tool:${t.tool}'));
  }
  return out;
}

/// Wiederkehrende Anfragen (≥ 3×, an ≥ 2 Tagen) – Kandidaten für einen Skill oder eine Automation.
List<(String question, int times)> repeatedRequests(List<QualityTurn> turns) {
  final groups = <List<QualityTurn>>[];
  for (final t in turns) {
    final w = contentWords(t.question).toSet();
    if (w.length < 2) continue;
    final g = groups.where((g) {
      final o = contentWords(g.first.question).toSet();
      return w.intersection(o).length / w.union(o).length >= 0.5;
    }).firstOrNull;
    if (g == null) {
      groups.add([t]);
    } else {
      g.add(t);
    }
  }
  return [
    for (final g in groups)
      if (g.length >= 3 && g.map((t) => '${t.time.year}-${t.time.month}-${t.time.day}').toSet().length >= 2) (g.first.question, g.length)
  ]..sort((a, b) => b.$2.compareTo(a.$2));
}

/// Vorschläge ohne Modell: aus Diagnose und Wiederholungen.
List<String> ruleSuggestions(SelfDiagnosis d, List<(String, int)> repeated) => [
      for (final (q, n) in repeated.take(3))
        '„${q.length > 60 ? '${q.substring(0, 60)}…' : q}“ kam $n× – als Skill oder tägliche Automation anlegen?',
      if (d.models.any((m) => m.denials >= 2)) 'Rückfall auf ein stärkeres Modell (Rechner/Cloud) einrichten, damit Absagen automatisch übernommen werden.',
      if ((d.logAreas['Sprache'] ?? 0) >= 3) 'Sprachausgabe/-erkennung macht Probleme – im Systemcheck eine schnellere Stimme oder Canary laden.',
    ];

/// Auftrag ans Modell: neue Funktionen und Verbesserungen aus dem Nutzungsverhalten vorschlagen.
String featureSuggestionPrompt(SelfDiagnosis d, List<QualityIssue> issues, List<QualityTurn> turns) {
  final topics = <String, int>{};
  for (final t in turns) {
    for (final w in contentWords(t.question).where((w) => w.length >= 5).toSet()) {
      topics[w] = (topics[w] ?? 0) + 1;
    }
  }
  final top = (topics.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(15).map((e) => '${e.key} (${e.value})').join(', ');
  final tools = d.tools.take(10).map((t) => '${t.tool} ${t.calls}× (${t.errors} Fehler)').join(', ');
  return 'Du bist Produktentwickler der KI-Agenten-App „Belvin“ (läuft offline auf Handy/Mac, hat Websuche, Dateien, Kalender, Mail, Skills, '
      'Automationen, Sprachmodus, Wissensnetz, Ziele).\n'
      'Nutzung der letzten Woche: ${turns.length} Anfragen, ${issues.length} mit Problem.\n'
      'Häufige Themen: $top\n'
      'Werkzeuge: ${tools.isEmpty ? 'kaum genutzt' : tools}\n'
      'Befunde: ${d.findings.isEmpty ? 'keine' : d.findings.join(' | ')}\n'
      'Problem-Anfragen: ${issues.take(15).map((i) => '[${i.kinds.first}] ${i.turn.question.replaceAll('\n', ' ')}').join(' | ')}\n\n'
      'Schlag 3 bis 5 konkrete neue Funktionen oder Verbesserungen vor, die diesem Nutzer am meisten helfen würden. '
      'Je Vorschlag eine Zeile: „- **Titel** – was es tut und warum (Bezug auf die Nutzung)“. Nur die Liste, auf Deutsch.';
}

/// Abschnitte für den Bericht.
String selfReviewMarkdown(SelfDiagnosis d, List<Lesson> learned, List<String> suggestions, String aiSuggestions) {
  final b = StringBuffer();
  b.writeln('\n## Selbstdiagnose\n');
  if (d.findings.isEmpty) {
    b.writeln('Keine auffälligen Befunde.');
  } else {
    for (final f in d.findings) {
      b.writeln('- $f');
    }
  }
  if (d.models.isNotEmpty) {
    b.writeln('\n| Modell | Antworten | mit Problem | Absagen | Median s | Tokens/s |\n|---|---|---|---|---|---|');
    for (final m in d.models) {
      b.writeln('| ${m.model} | ${m.turns} | ${(m.issueRate * 100).round()} % | ${m.denials} | ${m.medianSeconds ?? '–'} | '
          '${m.medianTps?.toStringAsFixed(1) ?? '–'} |');
    }
  }
  if (d.tools.isNotEmpty) {
    b.writeln('\n| Werkzeug | Aufrufe | Fehler |\n|---|---|---|');
    for (final t in d.tools.take(15)) {
      b.writeln('| ${t.tool} | ${t.calls} | ${t.errors} |');
    }
  }
  if (d.logTop.isNotEmpty) {
    b.writeln('\n**Häufigste Fehler im Protokoll:**\n');
    for (final (m, n) in d.logTop) {
      b.writeln('- $n× $m');
    }
  }
  if (learned.isNotEmpty) {
    b.writeln('\n## Was Belvin daraus gelernt hat\n');
    for (final l in learned) {
      b.writeln('- ${l.text}');
    }
  }
  if (suggestions.isNotEmpty || aiSuggestions.trim().isNotEmpty) {
    b.writeln('\n## Vorschläge\n');
    for (final s in suggestions) {
      b.writeln('- $s');
    }
    if (aiSuggestions.trim().isNotEmpty) b.writeln(aiSuggestions.trim());
  }
  b.writeln('\n---\n_Zum Weitergeben: Bericht an die Entwicklung (oder in einen Chat mit Claude) schicken. Private Chats sind ausgenommen, Passwörter und Kontonummern geschwärzt._');
  return b.toString();
}
