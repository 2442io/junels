// Gelernte Wege (selbst geschriebene Skills): Hat Junels einen Vorgang auf einer Website geschafft, merkt er sich die
// Klicks (über die Beschriftungen, ohne persönliche Angaben). Beim nächsten ähnlichen Auftrag auf derselben Seite geht
// er den Weg zuerst so – schneller und ohne das Modell bei jedem Schritt zu fragen.
// Der Kurator räumt auf: lange nicht genutzte oder wiederholt gescheiterte Wege kommen ins Archiv.

import 'dart:convert';
import 'dart:io';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/foundation.dart';

import '../data/models.dart' show newId;

class Recipe {
  Recipe({String? id, required this.name, required this.host, required this.startUrl, required this.goal, required this.steps,
      DateTime? created, this.uses = 0, this.wins = 0, this.fails = 0, this.lastUsed, this.archived = false, this.archivedWhy = '', List<Map<String, dynamic>>? failLog})
      : id = id ?? newId(),
        created = created ?? DateTime.now(),
        failLog = failLog ?? [];
  final String id;
  String name;
  final String host;
  String startUrl;
  String goal;
  List<RecipeStep> steps;
  final DateTime created;
  int uses, wins, fails;
  DateTime? lastUsed;
  bool archived;
  String archivedWhy; // „90 Tage nicht genutzt“ | „öfter gescheitert als geklappt“

  /// Die letzten Fehlschläge mit Ablauf – für den Fehlerbericht (höchstens 5).
  final List<Map<String, dynamic>> failLog;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'host': host,
        'url': startUrl,
        'goal': goal,
        'steps': [for (final s in steps) s.toJson()],
        'created': created.toIso8601String(),
        'uses': uses,
        'wins': wins,
        'fails': fails,
        if (lastUsed != null) 'last': lastUsed!.toIso8601String(),
        if (archived) 'archived': true,
        if (archivedWhy.isNotEmpty) 'why': archivedWhy,
        if (failLog.isNotEmpty) 'failLog': failLog,
      };

  factory Recipe.fromJson(Map<String, dynamic> j) => Recipe(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        host: '${j['host'] ?? ''}',
        startUrl: '${j['url'] ?? ''}',
        goal: '${j['goal'] ?? ''}',
        steps: [for (final s in (j['steps'] as List? ?? const [])) RecipeStep.fromJson((s as Map).cast())],
        created: DateTime.tryParse('${j['created'] ?? ''}'),
        uses: (j['uses'] as num?)?.toInt() ?? 0,
        wins: (j['wins'] as num?)?.toInt() ?? 0,
        fails: (j['fails'] as num?)?.toInt() ?? 0,
        lastUsed: DateTime.tryParse('${j['last'] ?? ''}'),
        archived: j['archived'] == true,
        archivedWhy: '${j['why'] ?? ''}',
        failLog: [for (final f in (j['failLog'] as List? ?? const [])) (f as Map).cast<String, dynamic>()],
      );
}

Set<String> _words(String s) => {
      for (final w in s.toLowerCase().replaceAll(RegExp(r'https?://\S+'), ' ').split(RegExp(r'[^a-zäöüß0-9]+')))
        if (w.length > 3) w,
    };

/// Wie ähnlich zwei Aufträge sind (0…1, Wortüberlappung).
double goalSimilarity(String a, String b) {
  final x = _words(a), y = _words(b);
  if (x.isEmpty || y.isEmpty) return 0;
  return x.intersection(y).length / x.union(y).length;
}

/// Kurzer Name für einen gelernten Weg: „Termin buchen · digitalaustria.gv.at“.
String recipeName(String goal, String host) {
  var g = goal.replaceAll(RegExp(r'https?://\S+'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
  g = g.replaceFirst(RegExp(r'^(bitte |kannst du |könntest du )', caseSensitive: false), '');
  if (g.length > 48) g = '${g.substring(0, 46).trimRight()}…';
  final h = host.replaceFirst(RegExp(r'^www\.'), '');
  return g.isEmpty ? h : '${g[0].toUpperCase()}${g.substring(1)} · $h';
}

class RecipeStore extends ChangeNotifier {
  RecipeStore([this.file]);
  File? file;
  final List<Recipe> recipes = [];

  List<Recipe> get active => [for (final r in recipes) if (!r.archived) r];

  Future<void> load() async {
    final f = file;
    if (f == null) return;
    try {
      if (await f.exists()) {
        recipes
          ..clear()
          ..addAll([for (final j in (jsonDecode(await f.readAsString()) as List)) Recipe.fromJson((j as Map).cast())]);
      }
    } catch (_) {}
  }

  Future<void> save() async {
    await file?.writeAsString(jsonEncode([for (final r in recipes) r.toJson()]));
    notifyListeners();
  }

  /// Passender gelernter Weg für Auftrag + Startseite (gleiche Website, ähnlicher Auftrag).
  Recipe? match(String goal, String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.isEmpty) return null;
    Recipe? best;
    var score = 0.34;
    for (final r in active) {
      if (r.host != host) continue;
      final s = goalSimilarity(goal, r.goal) + (r.startUrl == url ? 0.2 : 0);
      if (s > score) {
        best = r;
        score = s;
      }
    }
    return best;
  }

  /// Nach einem erfolgreichen Lauf: Weg anlegen oder den vorhandenen auffrischen. Gibt ihn zurück (null = zu kurz).
  Future<Recipe?> learn(String goal, String url, List<RecipeStep> steps, {Recipe? used}) async {
    if (steps.length < 2) {
      if (used != null) {
        used.wins++;
        await save();
      }
      return used;
    }
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.isEmpty) return null;
    final r = used ??
        recipes.where((x) => x.host == host && goalSimilarity(goal, x.goal) > 0.6).firstOrNull ??
        Recipe(name: recipeName(goal, host), host: host, startUrl: url, goal: goal, steps: steps);
    if (!recipes.contains(r)) recipes.insert(0, r);
    r
      ..steps = steps
      ..startUrl = url
      ..archived = false
      ..wins = r.wins + 1;
    await save();
    return r;
  }

  /// [outcome]: wie der Lauf endete (frage, limit, fehler …), [steps]: was Junels getan hat, [note]: letzte Meldung.
  Future<void> used(Recipe r, {required bool ok, String outcome = '', String goal = '', String url = '', List<String> steps = const [], String note = '', int recipeHits = 0}) async {
    r
      ..uses = r.uses + 1
      ..lastUsed = DateTime.now();
    if (!ok) {
      r.fails++;
      r.failLog.add({
        'at': DateTime.now().toIso8601String(),
        'outcome': outcome,
        'goal': goal,
        'url': url,
        'hits': recipeHits,
        'steps': steps.length > 25 ? steps.sublist(steps.length - 25) : steps,
        'note': note.length > 600 ? '${note.substring(0, 600)}…' : note,
      });
      if (r.failLog.length > 5) r.failLog.removeRange(0, r.failLog.length - 5);
    }
    await save();
  }

  /// Kurator: lange nicht genutzt (90 Tage) oder öfter gescheitert als geklappt (ab 3 Fehlschlägen) → Archiv.
  /// Gibt die Namen der archivierten Wege zurück.
  Future<List<String>> curate([DateTime? now]) async {
    final n = now ?? DateTime.now();
    final out = <String>[];
    for (final r in active) {
      final idle = n.difference(r.lastUsed ?? r.created).inDays;
      if (idle >= 90 || (r.fails >= 3 && r.fails > r.wins)) {
        r.archived = true;
        r.archivedWhy = idle >= 90 ? '90 Tage nicht genutzt' : 'öfter gescheitert als geklappt';
        out.add(r.name);
      }
    }
    if (out.isNotEmpty) await save();
    return out;
  }

  /// Wege mit Fehlschlägen (die gescheiterten zuerst).
  List<Recipe> get failing => [for (final r in recipes) if (r.failLog.isNotEmpty) r]..sort((a, b) => b.fails.compareTo(a.fails));

  Future<void> remove(Recipe r) async {
    recipes.remove(r);
    await save();
  }
}

const _outcomeText = {
  'frage': 'hat nachgefragt / kam nicht weiter',
  'limit': 'Schrittlimit erreicht',
  'uebergabe': 'an den Nutzer übergeben',
  'fehler': 'Fehler (Modell lieferte keinen Schritt)',
};

/// Fehlerbericht zu einem gelernten Weg – zum Weitergeben an ein stärkeres Modell (Markdown).
String failureReport(Recipe r) {
  String d(String iso) {
    final x = DateTime.tryParse(iso);
    return x == null ? iso : '${x.day}.${x.month}.${x.year} ${x.hour.toString().padLeft(2, '0')}:${x.minute.toString().padLeft(2, '0')}';
  }

  final b = StringBuffer()
    ..writeln('## Gelernter Weg: ${r.name}')
    ..writeln('- Website: ${r.host} (Start: ${r.startUrl})')
    ..writeln('- Auftrag beim Lernen: ${r.goal}')
    ..writeln('- Genutzt: ${r.uses}× · geklappt: ${r.wins}× · gescheitert: ${r.fails}×${r.archived ? ' · archiviert (${r.archivedWhy})' : ''}')
    ..writeln()
    ..writeln('### Gelernte Schritte')
    ..writeln(r.steps.isEmpty ? '(keine)' : '');
  for (final (i, s) in r.steps.indexed) {
    b.writeln('${i + 1}. ${switch (s.action) { 'autofill' => 'Meine Daten eintragen', 'locate' => 'Ort aus Meine Daten', 'select' => 'Wähle „${s.text}“ bei „${s.label}“', _ => 'Klicke „${s.label}“' }}');
  }
  for (final (i, f) in r.failLog.reversed.indexed) {
    b
      ..writeln()
      ..writeln('### Fehlschlag ${i + 1} – ${d('${f['at']}')}')
      ..writeln('- Ergebnis: ${_outcomeText[f['outcome']] ?? f['outcome']}')
      ..writeln('- Auftrag: ${f['goal']}')
      ..writeln('- Seite: ${f['url']}')
      ..writeln('- Schritte aus dem gelernten Weg: ${f['hits'] ?? 0} von ${r.steps.length}');
    final steps = [for (final x in (f['steps'] as List? ?? const [])) '$x'];
    if (steps.isNotEmpty) {
      b.writeln('- Ablauf:');
      for (final x in steps) {
        b.writeln('  - $x');
      }
    }
    if ('${f['note'] ?? ''}'.isNotEmpty) b.writeln('- Letzte Meldung von Junels: ${f['note']}');
  }
  return b.toString().trim();
}

/// Auftrag an ein stärkeres Modell: Ursache finden und den Weg reparieren.
String failureAnalysisPrompt(List<Recipe> list) => 'Junels (ein Agent, der Websites für mich bedient) ist mit diesen gelernten Wegen wiederholt gescheitert. '
    'Bitte analysiere die Fehlerberichte:\n'
    '1. Was ist jeweils die wahrscheinlichste Ursache (z. B. Seite hat sich geändert, falscher Knopf, Anmeldung/Captcha, fehlende Angabe, Timing)?\n'
    '2. Woran erkennt man das im Ablauf?\n'
    '3. Wie sieht ein korrigierter Weg aus (nummerierte Schritte mit den Beschriftungen der Knöpfe)?\n'
    '4. Was soll ich an Junels ändern oder ergänzen (Meine Daten, Anmeldung im Tresor, Auftrag genauer formulieren …)?\n\n'
    '${list.map(failureReport).join('\n\n---\n\n')}';
