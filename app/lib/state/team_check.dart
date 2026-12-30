// Agent-Team: nachsehen, was es schon gibt (vor der Arbeit und bei der Prüfung), Punkte vergeben, Versionen vergleichen.
// Nur Texte und Regeln, ohne Netz und Modell – damit es sich prüfen lässt.

import 'agent_teams.dart';
import 'changes.dart' show DiffKind;

// ------------------------------------------------------------------- Was nachgesehen werden soll

final _site = RegExp(
    r'(?<![@\w.-])(?:https?://)?((?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+(?:ai|io|com|at|de|org|net|app|dev|fyi|eu|ch|co|li|info|shop|me|tv|cloud|tech|wien|studio|software|online))(?![\w-])(/[^\s)\]>„“"’]*)?',
    caseSensitive: false);

/// Webseiten, die im Auftrag oder Briefing genannt sind („snaff.ai“) – höchstens [max], ohne Doppelte.
List<String> namedSites(String text, {int max = 3}) {
  final out = <String>[], hosts = <String>{};
  for (final m in _site.allMatches(text)) {
    final host = m.group(1)!.toLowerCase();
    if (!hosts.add(host.replaceFirst('www.', ''))) continue;
    final path = (m.group(2) ?? '').replaceFirst(RegExp(r'[.,;:!?]+$'), '');
    out.add('https://$host$path');
    if (out.length >= max) break;
  }
  return out;
}

/// Bevor das Team loslegt: Was soll nachgelesen werden? Das Modell entscheidet, ob und wonach.
String teamLookPrompt(String task, String briefing, DateTime today) => [
      'Heute ist der ${today.day}.${today.month}.${today.year}. Bevor ein Team mit diesem Auftrag beginnt, wird im Web nachgesehen, was es schon gibt.',
      'AUFTRAG: ${task.trim()}',
      if (briefing.trim().isNotEmpty) 'BRIEFING: ${TeamRun.cut(briefing.trim(), 800)}',
      '',
      'Schreib höchstens drei Suchanfragen, jede in einer eigenen Zeile „SUCHE: <Suchbegriffe>“ (kurz, wie für eine Suchmaschine).',
      'Geht es um ein Produkt, eine Idee, ein Angebot, eine Webseite oder eine Strategie: eine Anfrage, ob es das am Markt schon gibt '
          '(Art des Produkts und „Anbieter“, „Alternativen“ oder „Vergleich“), und eine dazu, was Nutzer an den bestehenden loben oder vermissen.',
      'Such nach der Art der Sache, nicht nach dem Namen des eigenen Produkts.',
      'Braucht der Auftrag nichts aus dem Web (rechnen, umformulieren, eigene Notizen), schreib nur „KEINE“.',
    ].join('\n');

/// „SUCHE: …“-Zeilen lesen.
List<String> parseLook(String reply, {int max = 3}) {
  final out = <String>[];
  for (final m in RegExp(r'^\W*(?:SUCHE|SEARCH)\s*:\s*(.+)$', multiLine: true, caseSensitive: false).allMatches(reply)) {
    final q = m.group(1)!.replaceAll(RegExp(r'[„“"*`<>]'), '').trim();
    if (q.length >= 4 && !out.any((x) => x.toLowerCase() == q.toLowerCase())) out.add(TeamRun.cut(q, 120));
    if (out.length >= max) break;
  }
  return out;
}

/// Unterseiten, auf denen steht, was ein Produkt kann – höchstens [max].
List<Uri> featurePages(Iterable<String> hrefs, Uri home, {int max = 4}) {
  const words = ['feature', 'funktion', 'produkt', 'product', 'pricing', 'preis', 'tarif', 'loesung', 'solution', 'how-it', 'so-funktion', 'about', 'ueber', 'monitor', 'tools', 'docs', 'faq'];
  String host(Uri u) => u.host.toLowerCase().replaceFirst('www.', '');
  final found = <(int, Uri)>[], seen = <String>{home.path.replaceFirst(RegExp(r'/$'), '')};
  for (final h in hrefs) {
    final u = Uri.tryParse(h.trim());
    if (u == null) continue;
    final r = home.resolveUri(u);
    if (!r.isScheme('http') && !r.isScheme('https') || host(r) != host(home)) continue;
    final path = r.path.toLowerCase().replaceFirst(RegExp(r'/$'), '');
    if (RegExp(r'\.(png|jpe?g|svg|pdf|zip|css|js|xml|webp|ico)$').hasMatch(path)) continue;
    final rank = words.indexWhere(path.contains);
    if (rank < 0 || !seen.add(path)) continue;
    found.add((rank, r.replace(fragment: '').removeFragment()));
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, u) in found.take(max)) u];
}

/// Eigene Produkte, auf die eine Seite verweist („snaff.ai“ auf 2442.io): fremde Adressen, deren Name auch im Text steht.
List<Uri> linkedProducts(Iterable<String> hrefs, Uri home, String text, {int max = 3}) {
  final low = text.toLowerCase();
  final out = <Uri>[], seen = <String>{home.host.replaceFirst('www.', '')};
  for (final h in hrefs) {
    final u = Uri.tryParse(h.trim());
    if (u == null || !u.isScheme('https') && !u.isScheme('http')) continue;
    final host = u.host.toLowerCase().replaceFirst('www.', '');
    if (_elsewhere.hasMatch(host) || !seen.add(host)) continue;
    if (!low.contains(host) && !RegExp('\\b${RegExp.escape(siteStem(host))}\\b').hasMatch(low)) continue;
    out.add(Uri(scheme: 'https', host: u.host, path: '/'));
    if (out.length >= max) break;
  }
  return out;
}

final _elsewhere = RegExp(r'(^|\.)(facebook|instagram|linkedin|xing|twitter|x|youtube|youtu|tiktok|pinterest|google|apple|github|gitlab|medium|whatsapp|t|wikipedia|cloudflare|mastodon|threads|reddit)\.[a-z.]+$');

/// „snaff.ai“ → „snaff“, „app.snaff.ai“ → „snaff“.
String siteStem(String host) {
  final p = host.replaceFirst('www.', '').split('.');
  return p.length < 2 ? host : p[p.length - 2];
}

/// Bekannte Seiten, um die es im Ergebnis geht: Heißt der Vorschlag „Snaff Pulse“, muss der Prüfer snaff.ai lesen.
List<Uri> sitesInResult(String result, Iterable<Uri> known, {int max = 2}) {
  final low = result.toLowerCase();
  final out = <Uri>[], seen = <String>{};
  for (final u in [...known, for (final s in namedSites(result)) Uri.parse(s)]) {
    final stem = siteStem(u.host);
    if (stem.length < 4 || !RegExp('\\b${RegExp.escape(stem)}').hasMatch(low) || _elsewhere.hasMatch(u.host) || !seen.add(stem)) continue;
    out.add(u);
    if (out.length >= max) break;
  }
  return out;
}

/// Beiträge so kürzen, dass alle zusammen in [max] Zeichen passen – kurze bleiben ganz, keiner fällt weg.
List<(String, String)> fitTeamParts(List<(String, String)> parts, int max) {
  if (parts.fold(0, (n, p) => n + p.$2.length) <= max) return parts;
  var left = max, open = parts.length;
  final order = [for (var i = 0; i < parts.length; i++) i]..sort((a, b) => parts[a].$2.length.compareTo(parts[b].$2.length));
  final cut = <int, String>{};
  for (final i in order) {
    final share = left ~/ open--;
    cut[i] = TeamRun.cut(parts[i].$2.trim(), share < 80 ? 80 : share);
    left -= cut[i]!.length;
  }
  return [for (var i = 0; i < parts.length; i++) (parts[i].$1, cut[i]!)];
}

/// Gerede über das Nachbessern am Anfang („Der Entwurf wies drei Mängel auf …“) weglassen – du willst nur das Ergebnis.
String stripReviseTalk(String text) {
  final t = text.trim();
  final talk = RegExp(r'\b(mängel|entwurf\w*|überarbeitet\w*|korrigiert\w*|prüfer\w*|nachgebessert\w*|revised|reviewer)\b', caseSensitive: false);
  final line = RegExp(r'^\s*(?:\*{3,}|-{3,}|_{3,})\s*$', multiLine: true).firstMatch(t);
  if (line != null && line.start < t.length * 0.6 && talk.hasMatch(t.substring(0, line.start))) {
    final rest = t.substring(line.end).trim();
    if (rest.length > 200) return rest;
  }
  // nur ein einleitender Satz
  final first = RegExp(r'^[^\n]{0,220}\n+').firstMatch(t);
  if (first != null && !first.group(0)!.startsWith('#') && RegExp(r'^(hier ist|here is|gerne|das ist)\b', caseSensitive: false).hasMatch(t) && talk.hasMatch(first.group(0)!) && t.length - first.end > 200) {
    return t.substring(first.end).trim();
  }
  return t;
}

/// Bezieht sich die Nachricht auf etwas, das weiter oben im Chat steht („die vom Team beschriebenen Inhalte“)?
bool refersToEarlier(String input) => RegExp(
        r'\b(vom|des|das|dein\w*) team\b|\b(oben|vorhin|zuvor|vorig\w*|letzte[nr]?) (beschrieb\w*|genannt\w*|erwähnt\w*|antwort|ergebnis|vorschl\w*|bericht)|\bobig\w*|'
        r'\b(beschriebene?n?|genannte?n?|erwähnte?n?|vorgeschlagene?n?|empfohlene?n?) (inhalt\w*|punkt\w*|funktion\w*|feature\w*|produkt\w*|vorschl\w*|idee\w*|empfehlung\w*)|\bdeine[rn]? (antwort|empfehlung|vorschl\w*|bericht|liste)\b',
        caseSensitive: false)
    .hasMatch(input);

/// Etwas Nachgelesenes: Seite oder Suchtreffer.
class TeamSource {
  const TeamSource(this.title, this.url, this.text, {this.query = ''});
  final String title, url, text;

  /// Suchanfrage, die dazu führte (leer = im Auftrag genannte Seite)
  final String query;
}

/// Bestandsaufnahme als Text für Leitung, Mitglieder und Prüfer.
String sourcesText(List<TeamSource> sources, {int maxChars = 5000}) {
  if (sources.isEmpty) return '';
  final each = (maxChars / sources.length).floor().clamp(250, 2600);
  final out = StringBuffer();
  String? query;
  for (final s in sources) {
    if (s.query.isNotEmpty && s.query != query) out.writeln('\nSUCHE „${s.query}“:');
    query = s.query;
    out.writeln('${s.query.isEmpty ? 'SEITE' : '-'} ${s.title.isEmpty ? '' : '${s.title} '}(${s.url}): ${TeamRun.cut(s.text.replaceAll(RegExp(r'\s+'), ' ').trim(), each)}');
  }
  return out.toString().trim();
}

/// Hängt am Auftrag: der wirkliche Stand, bevor jemand Vorschläge macht.
String teamGroundText(List<TeamSource> sources, {int maxChars = 5000}) => sources.isEmpty
    ? ''
    : '\n\nBESTANDSAUFNAHME (gerade im Web nachgelesen – so ist der wirkliche Stand):\n${sourcesText(sources, maxChars: maxChars)}\n'
        'Regeln dazu: Was hier steht, gibt es schon – beschreib es nicht als neue Idee. Sag bei jedem Vorschlag, ob es ihn schon gibt und wo, '
        'was daran wirklich neu oder besser wäre und was sich von den genannten Anbietern lernen lässt.';

// ------------------------------------------------------------------- Prüfung mit Punkten

/// Kriterien mit Gewicht – immer dieselben, damit Versionen vergleichbar bleiben.
const teamMarks = <(String, String, int)>[
  ('auftrag', 'Auftrag erfüllt', 3),
  ('belege', 'Belegt', 2),
  ('neu', 'Neu statt schon da', 2),
  ('umsetzbar', 'Umsetzbar', 2),
  ('klar', 'Verständlich', 1),
];

/// Eine Prüfung: Punkte je Kriterium (0–10) mit Begründung, was es schon gibt, was sich lernen lässt, Mängel.
class TeamCheck {
  TeamCheck({required this.at, Map<String, (int, String)>? marks, List<String>? exists, List<String>? learn, List<String>? issues, List<String>? looked, this.claims = 0, this.proven = 0, this.ownSites = 0})
      : marks = marks ?? {},
        exists = exists ?? [],
        learn = learn ?? [],
        issues = issues ?? [],
        looked = looked ?? [];
  final DateTime at;
  final Map<String, (int, String)> marks;
  final List<String> exists, learn, issues;

  /// Adressen, die dafür gelesen wurden (leer = ohne Internet geprüft)
  final List<String> looked;

  /// Überprüfbare Angaben im Ergebnis und wie viele davon belegt sind
  final int claims, proven;

  /// Wie viele der im Auftrag genannten Seiten gelesen werden konnten
  final int ownSites;

  /// 0–100, gewichtet; null = der Prüfer hat keine lesbaren Punkte vergeben.
  int? get score {
    var sum = 0, weight = 0;
    for (final (id, _, w) in teamMarks) {
      final m = marks[id];
      if (m == null) continue;
      sum += m.$1 * w;
      weight += w;
    }
    // unter drei Kriterien wäre die Zahl Zufall
    return marks.length < 3 ? null : (sum * 10 / weight).round();
  }

  Map<String, dynamic> toJson() => {
        'at': at.toIso8601String(),
        'marks': {for (final e in marks.entries) e.key: [e.value.$1, TeamRun.cut(e.value.$2, 240)]},
        if (exists.isNotEmpty) 'exists': exists,
        if (learn.isNotEmpty) 'learn': learn,
        if (issues.isNotEmpty) 'issues': issues,
        if (looked.isNotEmpty) 'looked': looked.take(16).toList(),
        if (claims > 0) 'claims': claims,
        if (proven > 0) 'proven': proven,
        if (ownSites > 0) 'own': ownSites,
      };

  static TeamCheck? fromJson(Object? j) {
    if (j is! Map) return null;
    List<String> l(String k) => [for (final x in (j[k] as List? ?? const [])) '$x'];
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    return TeamCheck(
      at: DateTime.tryParse('${j['at']}') ?? DateTime(2000),
      marks: {
        for (final e in (j['marks'] as Map? ?? const {}).entries)
          if (e.value is List && (e.value as List).isNotEmpty) '${e.key}': (((e.value as List)[0] as num).toInt(), (e.value as List).length > 1 ? '${(e.value as List)[1]}' : ''),
      },
      exists: l('exists'),
      learn: l('learn'),
      issues: l('issues'),
      looked: l('looked'),
      claims: n('claims'),
      proven: n('proven'),
      ownSites: n('own'),
    );
  }
}

/// Alle Prüfungen eines gespeicherten Laufs, älteste zuerst.
List<TeamCheck> checksOf(Map<String, dynamic> run) => [for (final c in (run['checks'] as List? ?? const [])) if (TeamCheck.fromJson(c) case final k?) k];
int? scoreOf(Map<String, dynamic> run) => checksOf(run).lastOrNull?.score;

/// Der Prüfer kennt nur Auftrag und Ergebnis und nennt, wonach er selbst nachsehen will.
String teamProbePrompt(String task, String result) => [
      'Du prüfst dieses Ergebnis, bevor es jemand bekommt. Du warst nicht dabei und glaubst nichts ungeprüft.',
      'AUFTRAG: ${task.trim()}',
      '',
      'ERGEBNIS:',
      TeamRun.cut(result.trim(), 7000),
      '',
      'Wonach musst du im Web suchen, um zu klären, ob es das Vorgeschlagene schon gibt (beim genannten Produkt selbst oder bei anderen Anbietern) '
          'und ob die wichtigste Behauptung stimmt? Höchstens drei Zeilen „SUCHE: <Suchbegriffe>“, kurz wie für eine Suchmaschine. '
          'Gibt es nichts nachzusehen, schreib nur „KEINE“.',
    ].join('\n');

/// Prüfer mit eigener Recherche: vergleicht das Ergebnis mit dem, was er selbst gefunden hat, und gibt Punkte.
String teamJudgePrompt(String task, String result, {String found = '', String wanted = '', required DateTime today}) => [
      'Du prüfst ein Ergebnis streng und unabhängig. Du kennst nur Auftrag und Ergebnis${found.isEmpty ? '' : ' und das, was du selbst nachgelesen hast'}. Heute ist der ${today.day}.${today.month}.${today.year}.',
      'AUFTRAG: ${task.trim()}',
      if (wanted.trim().isNotEmpty) 'GEWÜNSCHTES ERGEBNIS: ${wanted.trim()}',
      '',
      'ERGEBNIS:',
      result.trim(),
      '',
      if (found.isNotEmpty) ...['SELBST NACHGELESEN:', found, ''],
      'Antworte genau in dieser Form:',
      if (found.isNotEmpty) ...[
        'VORHANDEN:',
        '- <Vorschlag aus dem Ergebnis, den es laut dem Nachgelesenen schon gibt> – <wo, mit Adresse>',
        'LERNEN:',
        '- <Anbieter>: <was er gut macht und was sich davon übernehmen lässt> (<Adresse>)',
      ],
      'MÄNGEL:',
      '- <was fehlt, falsch, unbelegt oder widersprüchlich ist – höchstens vier>',
      'PUNKTE:',
      'Auftrag: <0–10> – <Grund>',
      'Belege: <0–10> – <Grund>',
      if (found.isNotEmpty) 'Neu: <0–10> – <Grund>',
      'Umsetzbar: <0–10> – <Grund>',
      'Klar: <0–10> – <Grund>',
      '',
      'Maßstab: 10 = nichts zu verbessern, 7 = gut mit kleinen Lücken, 5 = brauchbar, 3 = große Lücken, 0 = verfehlt. Vergib nicht überall dasselbe. '
          '${found.isEmpty ? '' : 'Neu: Beschreibt das Ergebnis vor allem, was es schon gibt, höchstens 3 Punkte. Verlangt der Auftrag nichts Neues, bewerte, ob der bestehende Stand richtig berücksichtigt ist. '}'
          'Unter VORHANDEN und LERNEN steht nur, was du wirklich nachgelesen hast. Gibt es zu einem Abschnitt nichts, schreib „- keine“.',
    ].join('\n');

final _nothing = RegExp(r'^(keine?[rs]?|nichts|none|–|-)( (mängel|vorhanden|gefunden|dazu|issues))*\.?$', caseSensitive: false);

/// Urteil lesen. [found]: Nachgelesenes – Adressen, die dort nicht vorkommen, werden entfernt.
({List<String> exists, List<String> learn, List<String> issues, Map<String, (int, String)> marks}) parseJudge(String reply, {String found = ''}) {
  final lists = <String, List<String>>{'v': [], 'l': [], 'm': []};
  final marks = <String, (int, String)>{};
  var at = '';
  final head = RegExp(r'^(vorhanden|lernen|m(?:ä|ae)ngel|punkte|noten)\s*:\s*(.*)$', caseSensitive: false);
  final mark = RegExp(r'^(auftrag|belegt?e?|neu\w*|umsetzbar\w*|klar\w*|verständlich\w*)[^:]{0,24}:\s*(\d{1,2})(?:[.,]\d)?\s*(?:/\s*10)?\s*(?:[–—:-]\s*)?(.*)$', caseSensitive: false);
  String clean(String s) => s
      .replaceAllMapped(RegExp(r'https?://[^\s)\]>,]+'), (m) {
        final u = m.group(0)!.replaceFirst(RegExp(r'[.;:]+$'), '');
        return found.contains(u) ? m.group(0)! : '';
      })
      .replaceAll(RegExp(r'\(\s*\)|\[\s*\]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(RegExp(r'[\s–—-]+$'), '')
      .trim();
  for (final raw in reply.split('\n')) {
    final line = raw.replaceAll(RegExp(r'\*\*|__|^#+\s*'), '').trim().replaceFirst(RegExp(r'^(\d+[.)]\s|[-*•]\s*)'), '').trim();
    if (line.isEmpty) continue;
    final h = head.firstMatch(line);
    if (h != null) {
      at = h.group(1)!.toLowerCase()[0];
      final rest = h.group(2)!.trim();
      if (rest.isNotEmpty && lists.containsKey(at) && !_nothing.hasMatch(rest)) lists[at]!.add(clean(rest));
      continue;
    }
    final m = at == 'p' || at == 'n' ? mark.firstMatch(line) : null;
    if (m != null) {
      final id = switch (m.group(1)!.toLowerCase()[0]) { 'a' => 'auftrag', 'b' => 'belege', 'n' => 'neu', 'u' => 'umsetzbar', _ => 'klar' };
      final n = int.parse(m.group(2)!);
      if (n <= 10) marks.putIfAbsent(id, () => (n, m.group(3)!.trim()));
      continue;
    }
    if (lists.containsKey(at) && line.length > 5 && !_nothing.hasMatch(line)) lists[at]!.add(clean(line));
  }
  // ohne Recherche kann der Prüfer nicht wissen, ob es etwas schon gibt
  if (found.isEmpty) {
    marks.remove('neu');
    lists['v']!.clear();
    lists['l']!.clear();
  }
  List<String> top(String k, int n) => lists[k]!.where((x) => x.length > 5).take(n).toList();
  return (exists: top('v', 6), learn: top('l', 6), issues: top('m', 4), marks: marks);
}

/// Punkte für „Belegt“ mit dem abgleichen, was sich nachrechnen lässt: Sind nur 3 von 10 Angaben belegt, gibt es höchstens 3.
Map<String, (int, String)> capProof(Map<String, (int, String)> marks, int claims, int proven) {
  final m = marks['belege'];
  if (m == null || claims < 3) return marks;
  final most = (proven * 10 / claims).round();
  return m.$1 <= most ? marks : {...marks, 'belege': (most, '$proven von $claims überprüfbaren Angaben belegt')};
}

/// Aus „gibt es schon“ wird ein Mangel, den die Leitung beheben muss.
List<String> issuesFrom(List<String> exists) => [for (final e in exists) 'Gibt es schon, steht aber im Ergebnis wie ein neuer Vorschlag: $e. Kennzeichne es als vorhanden und sag, was daran besser werden soll.'];

// ------------------------------------------------------------------- Versionen

/// Was die letzte Prüfung an der vorigen Version bemängelt hat – die neue Version soll genau das besser machen.
String teamOpenPoints(Map<String, dynamic> run) {
  final c = checksOf(run).lastOrNull;
  if (c == null) return '';
  final points = [...issuesFrom(c.exists), ...c.issues, for (final l in c.learn) 'Berücksichtige: $l'];
  return points.isEmpty ? '' : '\n\nDie letzte Prüfung hat an der vorigen Version bemängelt – mach genau das besser:\n${points.take(10).map((p) => '- $p').join('\n')}';
}

/// Ein Auftrag mit all seinen Versionen (älteste zuerst).
class TeamTopic {
  TeamTopic(this.team, this.rootId, this.runs);
  final AgentTeam team;
  final String rootId;
  final List<Map<String, dynamic>> runs;
  Map<String, dynamic> get latest => runs.last;
  DateTime get at => DateTime.tryParse('${latest['finished'] ?? latest['started']}') ?? DateTime(2000);
  int? get score => scoreOf(latest);
  String get task => '${runs.first['task'] ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Alle Aufträge aller Teams, neueste zuerst.
List<TeamTopic> teamTopics(Iterable<AgentTeam> teams) {
  final out = <TeamTopic>[];
  for (final t in teams) {
    final roots = <String>{for (final h in t.history) '${h['root'] ?? h['id'] ?? ''}'}..remove('');
    for (final r in roots) {
      out.add(TeamTopic(t, r, t.versionsOf(r)));
    }
  }
  return out..sort((a, b) => b.at.compareTo(a.at));
}

/// Zeilenweiser Vergleich zweier Fassungen.
List<(DiffKind, String)> lineDiff(String before, String after) {
  List<String> split(String s) => [for (final l in s.split('\n')) if (l.trim().isNotEmpty) l.trimRight()].take(500).toList();
  String key(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9äöüß]+'), ' ').trim();
  final a = split(before), b = split(after);
  final ka = a.map(key).toList(), kb = b.map(key).toList();
  final t = [for (var i = 0; i <= a.length; i++) List<int>.filled(b.length + 1, 0)];
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      t[i][j] = ka[i] == kb[j] ? t[i + 1][j + 1] + 1 : (t[i + 1][j] >= t[i][j + 1] ? t[i + 1][j] : t[i][j + 1]);
    }
  }
  final out = <(DiffKind, String)>[];
  var i = 0, j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && ka[i] == kb[j]) {
      out.add((DiffKind.same, b[j++]));
      i++;
    } else if (j >= b.length || (i < a.length && t[i + 1][j] >= t[i][j + 1])) {
      out.add((DiffKind.removed, a[i++]));
    } else {
      out.add((DiffKind.added, b[j++]));
    }
  }
  return out;
}

/// Zwei Versionen vom Modell vergleichen lassen.
String teamComparePrompt(String task, String nameA, String a, String nameB, String b) => [
      'Vergleiche zwei Ergebnisse zum selben Auftrag. $nameA ist älter, $nameB neuer. Neuer heißt nicht besser – urteile nach dem Inhalt.',
      'AUFTRAG: ${task.trim()}',
      '',
      '=== $nameA ===',
      TeamRun.cut(a.trim(), 7000),
      '',
      '=== $nameB ===',
      TeamRun.cut(b.trim(), 7000),
      '',
      'Antworte knapp in Markdown, genau mit diesen Teilen:',
      '**Besser: <$nameA oder $nameB oder gleichwertig>** – <ein Satz, warum>',
      '### Neu in $nameB',
      '### Fehlt in $nameB',
      '### Anders beurteilt',
      '### Was ich übernehmen würde',
      'Je Teil höchstens vier Stichpunkte; gibt es nichts, schreib „Nichts“. Nur, was in den Texten steht.',
    ].join('\n');
