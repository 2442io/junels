// „Leg mir einen Agent an, der …“: aus einem Wunsch werden fertige Agent-Profile (Name, Zuständigkeit, Anleitung, Werkzeuge).
// Reine Logik ohne Oberfläche; das Modell schreibt den Entwurf, hier wird er geprüft und ergänzt.

import 'dart:convert';

class AgentDraft {
  AgentDraft({required this.name, required this.duty, required this.prompt, this.tools = const []});
  String name, duty, prompt;

  /// Werkzeug-Namen; leer = alle eingeschalteten
  List<String> tools;
  bool keep = true;
}

final _make = RegExp(
    r'\b(leg\w*|erstell\w*|bau\w*|mach\w*|richte|entwirf|create|build|make|set up)\b(?:\s+(?:mir|uns|bitte|doch|mal|me|us|please))*\s+'
    r'(?:(?:einen|ein|eine|zwei|drei|vier|fünf|[2-8]|neue[nrs]?|eigene[nrs]?|passende[nrs]?|a|an|two|three|four|some|new)\s+)*'
    r'(?:(?!(?:über|für|mit|von|zu|zum|zur|an|dem|den|der|about|for|with|to)\b)[\wäöüß&-]+[- ]){0,2}?(agent|agents|agenten|agentin|ki-agent\w*)\b(?![- ]?(team|profil-))',
    caseSensitive: false);

/// Will der Nutzer Agents anlegen lassen? („Erstell mir einen Agent, der Förderungen sucht“)
bool wantsAgents(String input) {
  final t = input.trim();
  if (t.length < 12 || t.length > 1200 || t.startsWith('/') || t.endsWith('?') && RegExp(r'^(wie|was|warum|how|what|why)\b', caseSensitive: false).hasMatch(t)) return false;
  final m = _make.firstMatch(t);
  // der Wunsch steht am Anfang, nicht irgendwo in einem langen Text
  return m != null && m.start < 40;
}

/// Auftrag ans Modell. [tools] = (Name, Titel) der vorhandenen Werkzeuge, [team] = Mitglieder, die es schon gibt.
String agentDraftRequest(String wish, List<(String, String)> tools, {List<String> team = const []}) => 'Entwirf Agents für eine App. Wunsch des Nutzers:\n„${wish.trim()}“\n\n'
    'Ein Agent ist eine Fachkraft mit einer klaren Aufgabe. Entwirf genau so viele, wie der Nutzer will. Nennt er keine Zahl: einen.\n'
    '${team.isEmpty ? '' : 'Im Team gibt es schon: ${team.join(', ')}. Der neue Agent soll sie ergänzen, nicht wiederholen.\n'}'
    'Antworte nur mit JSON, ohne Erklärung:\n'
    '[{"name":"kurzer Name, 2 bis 4 Wörter","zustaendig":"wofür, ein Satz","anleitung":"Du bist … (Rolle). Dann 4 bis 7 konkrete Regeln oder Schritte, je Zeile einer: wie er vorgeht, '
    'was er prüft, wie das Ergebnis aussieht, was er nicht tut","werkzeuge":["nur nötige Namen aus der Liste"]}]\n'
    'Werkzeuge: ${tools.map((t) => '${t.$1} (${t.$2})').join(', ')}\n'
    'Schreib in der Sprache des Wunsches. Erfinde keine Fähigkeiten, für die es kein Werkzeug gibt.';

/// Entwürfe aus der Antwort lesen. Unbekannte Werkzeuge fallen weg, doppelte und leere Agents auch.
List<AgentDraft> parseAgentDrafts(String raw, Set<String> known, {Set<String> taken = const {}}) {
  final list = _json(raw);
  final out = <AgentDraft>[];
  final names = {for (final n in taken) n.toLowerCase()};
  for (final x in list.whereType<Map>()) {
    String s(List<String> keys) => [for (final k in keys) if (x[k] is String && (x[k] as String).trim().isNotEmpty) (x[k] as String).trim()].firstOrNull ?? '';
    var name = s(['name', 'titel']);
    final how = x['anleitung'] ?? x['prompt'] ?? x['instructions'];
    final prompt = how is List ? how.join('\n').trim() : '${how ?? ''}'.trim();
    if (name.isEmpty || prompt.length < 20) continue;
    if (name.length > 48) name = name.substring(0, 48).trimRight();
    final base = name;
    for (var n = 2; names.contains(name.toLowerCase()); n++) {
      name = '$base $n';
    }
    names.add(name.toLowerCase());
    final t = x['werkzeuge'] ?? x['tools'];
    final want = t is List ? [for (final i in t) '$i'.trim()] : '${t ?? ''}'.split(RegExp(r'[,;\s]+'));
    out.add(AgentDraft(name: name, duty: s(['zustaendig', 'zuständig', 'duty', 'rolle']), prompt: prompt, tools: {for (final w in want) if (known.contains(w)) w}.toList()));
    if (out.length == 8) break;
  }
  return out;
}

List<Object?> _json(String raw) {
  final t = raw.replaceAll(RegExp(r'```(json)?', caseSensitive: false), '').trim();
  for (final (a, b) in [('[', ']'), ('{', '}')]) {
    final i = t.indexOf(a), j = t.lastIndexOf(b);
    if (i < 0 || j <= i) continue;
    try {
      final v = jsonDecode(t.substring(i, j + 1));
      if (v is List) return v;
      if (v is Map) return [for (final k in ['agents', 'agenten']) if (v[k] is List) ...v[k] as List, if (v['name'] != null) v];
    } catch (_) {}
  }
  // abgeschnitten oder ein Komma zu viel: die vollständigen Einträge retten
  final out = <Object?>[];
  var depth = 0, from = -1;
  var quoted = false;
  for (var i = 0; i < t.length; i++) {
    final c = t[i];
    if (c == '"' && (i == 0 || t[i - 1] != r'\')) quoted = !quoted;
    if (quoted) continue;
    if (c == '{' && depth++ == 0) from = i;
    if (c == '}' && depth > 0 && --depth == 0) {
      try {
        out.add(jsonDecode(t.substring(from, i + 1)));
      } catch (_) {}
    }
  }
  return out;
}
