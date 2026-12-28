/// Team in Belvin: Fachrollen, die Belvin selbst wählt, eine Kontrolle, die Ergebnisse prüft, bevor du sie siehst,
/// und gesammelte Rückfragen (alles auf einmal statt Stück für Stück). Du sprichst weiter nur mit Belvin.
library;

import 'output_check.dart';

/// Eine Fachrolle: Spezialwissen und Regeln für eine Art von Auftrag.
class CrewRole {
  const CrewRole(this.id, this.name, this.icon, this.what, this.brief, this.pattern);
  final String id;
  final String name;

  /// Material-Icon-Name (für die Oberfläche)
  final String icon;

  /// Wofür die Rolle zuständig ist (kurz, für die Übersicht)
  final String what;

  /// Arbeitsregeln, die an den Auftrag gehängt werden
  final String brief;
  final String pattern;

  RegExp get regex => RegExp(pattern, caseSensitive: false);
}

/// Die Fachrollen. Reihenfolge = Vorrang, wenn mehrere passen (Übersetzung vor Büro: „übersetz die Mail“).
const crewRoles = <CrewRole>[
  CrewRole(
    'uebersetzung',
    'Übersetzung',
    'translate',
    'Übersetzt mit Ton und Anrede, stellt zwischen österreichischem und bundesdeutschem Deutsch um',
    'ROLLE ÜBERSETZUNG: Übersetze vollständig und sinngemäß, nicht Wort für Wort. Ton, Anrede (Du/Sie) und Formatierung bleiben. '
        'Namen, Marken, Beträge und Daten unverändert übernehmen. Fachbegriffe aus „Meine Daten“ bzw. dem Gedächtnis (Glossar) verwenden. '
        'Österreichisch ↔ bundesdeutsch auf Wunsch umstellen (Jänner/Januar, Paradeiser/Tomaten, heuer/dieses Jahr, Matura/Abitur). '
        'Gib nur die Übersetzung aus, ohne Erklärung – außer bei mehrdeutigen Stellen eine kurze Anmerkung am Ende.',
    r'übersetz|\btranslat|auf englisch|ins englische|auf deutsch|ins deutsche|auf (französisch|italienisch|spanisch)|bundesdeutsch|österreichisches deutsch|in (sie|du)-form',
  ),
  CrewRole(
    'finanzen',
    'Finanzen',
    'euro',
    'Angebote, Rechnungen, Belege, Mahnungen, Fristen, Kalkulation',
    'ROLLE FINANZEN: Beträge immer mit Währung, Netto/Brutto und Umsatzsteuer getrennt (Österreich: 20 %, ermäßigt 10 % bzw. 13 %), '
        'Summen nachrechnen (Rechner-Werkzeug, wenn vorhanden). Rechnungen mit Pflichtangaben: Datum, fortlaufende Nummer, Leistung, '
        'Leistungszeitraum, Absender (aus „Meine Daten“), Zahlungsziel. Fristen und Fälligkeiten mit Datum nennen. '
        'Keine Steuer- oder Rechtsberatung: bei Unsicherheit auf die Steuerberatung verweisen.',
    r'rechnung|angebot (für|an|erstell|schreib)|\bbeleg|mahnung|zahlungserinner|kontoauszug|kalkulier|kalkulation|e-rechnung|umsatzsteuer|\bust\b|mwst|steuerberat|zahlungsziel|honorar|stundensatz',
  ),
  CrewRole(
    'buero',
    'Büro',
    'mail',
    'Postfach, Antwortentwürfe, Nachfassen, Termine, Protokolle',
    'ROLLE BÜRO: Mails und Nachrichten erst als Entwurf zur Freigabe vorlegen, nie ungefragt senden. Anrede passend zum Empfänger '
        '(Sie bei Unbekannten/Behörden, Du nur, wenn der Verlauf es zeigt), Betreff kurz und konkret, Datum mit Wochentag und Uhrzeit. '
        'Absender-Angaben aus „Meine Daten“ statt Platzhaltern. Protokolle: Teilnehmer, Entscheidungen, Aufgaben mit Wer/Bis wann.',
    r'\b(e-?)?mail\b|mails?\b|postfach|posteingang|antwort(e|en)? (auf|an)|antwortentwurf|nachfass|protokoll|einladung (an|für|schreib)|absage (an|schreib)|zusage (an|schreib)|brief (an|schreib)|anschreiben|termin (vereinbar|anfrag|absag|verschieb)',
  ),
  CrewRole(
    'recherche',
    'Recherche',
    'travel_explore',
    'Markt, Preise, Förderungen und Fristen – immer mit Quellen',
    'ROLLE RECHERCHE: Jede Angabe mit Quelle (Link aus deiner Suche) und – wo es zählt – mit Stand/Datum. Beträge, Fristen und '
        'Voraussetzungen wörtlich aus der Quelle übernehmen. Was du nicht bestätigen konntest, als „nicht bestätigt“ markieren. '
        'Bei Vergleichen eine Tabelle oder Liste mit denselben Kriterien je Eintrag. Am Ende kurz: Was heißt das für den Nutzer?',
    r'recherchier|förderung|fördermittel|mitbewerber|konkurren|marktpreis|marktüberblick|vergleich (von|zwischen)|vergleiche|finde heraus|was kostet|studie(n)? zu|anbieter (für|von)|zuschuss',
  ),
  CrewRole(
    'text',
    'Texte',
    'edit_note',
    'Artikel, Posts, Newsletter, Zusammenfassungen',
    'ROLLE TEXT: Klar gegliedert (Überschrift, kurze Absätze), aktive Sprache, passend zur Zielgruppe. Keine erfundenen Zahlen oder Zitate. '
        'Werbliche Texte (Post, Newsletter, Anzeige) als Werbung erkennbar und mit Handlungsaufforderung; Aktionen mit Zeitraum/Enddatum.',
    r'schreib(e)? (mir )?(einen|eine|ein) (text|artikel|blog|post|beitrag|newsletter|pressemitteilung|werbetext|anzeige)|linkedin-post|instagram-post|newsletter|formulier|fass .* zusammen|zusammenfassung (von|des|der)',
  ),
];

/// Fachrolle passend zum Auftrag – oder null (Small Talk, Wissensfrage, Rechnen …).
CrewRole? crewFor(String text) {
  final t = text.trim();
  if (t.length < 12) return null;
  for (final r in crewRoles) {
    if (r.regex.hasMatch(t)) return r;
  }
  return null;
}

CrewRole? crewById(String? id) => id == null ? null : crewRoles.where((r) => r.id == id).firstOrNull;

// ------------------------------------------------------------------------------------------ Kontrolle

/// Prompt für die Kontrolle: prüft das Ergebnis gegen Auftrag und Belege.
String controlPrompt({required String task, required String result, String drafts = '', String evidence = '', CrewRole? role, DateTime? today}) {
  String cut(String s, int n) => s.length > n ? '${s.substring(0, n)} …' : s;
  return 'Du bist die KONTROLLE im Team von Belvin. Prüfe das ERGEBNIS, bevor der Nutzer es sieht.\n'
      '${today == null ? '' : 'Heute ist der ${today.day}.${today.month}.${today.year}.\n'}'
      'Prüfe nur Konkretes:\n'
      '- Stimmt es mit den BELEGEN überein (Zahlen, Preise, Daten, Fristen, Namen)? Erfundenes oder Widersprüchliches?\n'
      '- Behauptet es Eigenschaften, die der Auftrag verlangt (z. B. „unterstützt X“), ohne dass sie in den BELEGEN stehen?\n'
      '- Sind Reihenfolge, Zeitangaben und Schlussfolgerungen logisch möglich?\n'
      '- Ist der AUFTRAG erfüllt (fehlt etwas Verlangtes, z. B. Datum, Betrag, Empfänger, Enddatum einer Aktion)?\n'
      '- Passen Ton und Anrede zum Empfänger? Stehen Platzhalter wie [Name] oder XX drin?\n'
      '${role == null ? '' : '- Regeln der Rolle ${role.name}: ${role.brief.replaceFirst(RegExp(r'^ROLLE [A-ZÄÖÜ]+: '), '')}\n'}'
      'Kleinigkeiten (Stil, Geschmack) sind KEIN Mangel.\n\n'
      'AUFTRAG: ${cut(task, 800)}\n\n'
      'ERGEBNIS:\n${cut(result, 2600)}\n'
      '${drafts.isEmpty ? '' : '\nENTWÜRFE ZUR FREIGABE:\n${cut(drafts, 1500)}\n'}'
      '${evidence.isEmpty ? '' : '\nBELEGE (aus Werkzeugen und Dokumenten):\n${cut(relevantEvidence(result, evidence, 4000), 4000)}\n'}'
      '\nAntworte NUR mit „OK“ – oder mit „MÄNGEL:“ und darunter höchstens 3 Zeilen, je „- “ und ein kurzer, konkreter Punkt.';
}

/// Antwort der Kontrolle auswerten: (ok, Mängel).
(bool, List<String>) parseControl(String reply) {
  final r = reply.trim();
  final m = RegExp(r'M(Ä|AE|A)NGEL\s*:?', caseSensitive: false).firstMatch(r);
  if (m == null) return (true, const []);
  final notes = <String>[];
  for (final line in r.substring(m.end).split('\n')) {
    final l = line.replaceFirst(RegExp(r'^\s*([-*•]|\d+[.)])\s*'), '').trim();
    if (l.length < 4 || RegExp(r'^(ok|keine)\b', caseSensitive: false).hasMatch(l)) continue;
    notes.add(l.length > 200 ? '${l.substring(0, 200)}…' : l);
    if (notes.length == 3) break;
  }
  return (notes.isEmpty, notes);
}

/// Prompt zum Nachbessern: Ergebnis mit den Mängeln der Kontrolle überarbeiten.
String revisePrompt({required String task, required String result, required List<String> notes}) =>
    'Die KONTROLLE hat dein Ergebnis zurückgeschickt.\nAUFTRAG: ${task.length > 800 ? task.substring(0, 800) : task}\n\n'
    'DEIN ERGEBNIS:\n$result\n\nMÄNGEL:\n${notes.map((n) => '- $n').join('\n')}\n\n'
    'Schreib das Ergebnis vollständig neu und behebe genau diese Mängel. Ist eine Angabe nicht belegbar, lass sie weg oder '
    'markiere sie als „nicht bestätigt“. Gib nur das überarbeitete Ergebnis aus – ohne Vorbemerkung, ohne die Mängel zu wiederholen.';

/// Lohnt eine Kontrolle? Nur bei echten Arbeitsergebnissen, nicht bei Plaudern, Rückfragen oder kurzen Antworten.
bool worthControl({required String text, required bool hasDrafts, required bool madeFiles, required bool usedWeb, required bool hasRole}) {
  final t = text.trim();
  if (hasDrafts || madeFiles) return true;
  if (t.isEmpty || bundledQuestions(t).isNotEmpty) return false;
  if (hasRole) return t.length >= 250;
  return usedWeb && t.length >= 600;
}

// ------------------------------------------------------------------------------------ Rückfragen

/// Gesammelte Rückfragen am Ende einer Antwort: nummerierte (oder Spiegelstrich-)Zeilen, die mit „?“ enden.
/// Liefert (Frage, Vorschlag) – Vorschlag aus „(z. B. …)“ bzw. „(Vorschlag: …)“ am Zeilenende. Weniger als 2 → leer.
List<(String, String)> bundledQuestions(String text) {
  final lines = text.trimRight().split('\n');
  final found = <(String, String)>[];
  // von hinten: der zusammenhängende Block von Fragen am Ende (Leerzeilen und ein Schlusssatz erlaubt)
  var tail = 0;
  for (var i = lines.length - 1; i >= 0; i--) {
    final raw = lines[i].trim();
    if (raw.isEmpty) continue;
    final m = RegExp(r'^(?:\d+[.)]|[-*•])\s+(.+)$').firstMatch(raw);
    if (m == null) {
      if (found.isEmpty && tail++ < 1 && !raw.endsWith('?')) continue; // ein Schlusssatz („Dann lege ich los.“)
      break;
    }
    var q = m.group(1)!.replaceAll('**', '').trim();
    var hint = '';
    final h = RegExp(r'\s*\((?:z\.\s*b\.|zb|vorschlag|etwa|e\.g\.|default|standard)\s*:?\s*([^)]+)\)\s*\??\s*$', caseSensitive: false).firstMatch(q);
    if (h != null) {
      hint = h.group(1)!.trim();
      q = q.substring(0, h.start).trim();
      if (!q.endsWith('?')) q = '$q?';
    }
    if (!q.endsWith('?')) break;
    found.insert(0, (q, hint));
  }
  return found.length >= 2 ? found : const [];
}

/// Antworten auf gesammelte Rückfragen als eine Nachricht (leere Felder: „entscheide du“).
String answerQuestions(List<(String, String)> qs, List<String> answers) {
  final b = StringBuffer();
  for (var i = 0; i < qs.length; i++) {
    final a = i < answers.length ? answers[i].trim() : '';
    final v = a.isNotEmpty ? a : (qs[i].$2.isNotEmpty ? qs[i].$2 : 'entscheide du');
    b.writeln('${i + 1}. ${qs[i].$1} → $v');
  }
  return b.toString().trim();
}
