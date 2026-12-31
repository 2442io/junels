// Web-Pilot: Das Modell steuert den Browser selbst – Schritt für Schritt.
// Jede Runde: Ziel + bisheriger Verlauf + aktuelle Seite → das Modell wählt EINE Aktion → ausführen → wieder von vorn.
// Keine festen Abläufe oder Stichwort-Regeln: Was geklickt, getippt oder gefragt wird, entscheidet allein das Modell.
// Das Gerüst sorgt nur für Sicherheit (keine Geheimnisse tippen, Absenden bestätigt der Nutzer) und merkt Leerlauf.

import 'dart:convert';

import 'browser_tool.dart';
import 'seen_check.dart';
import 'web_job.dart';
import 'tool.dart';

/// Eine Entscheidung des Modells.
class PilotDecision {
  PilotDecision({required this.action, this.target = '', this.text = '', this.thought = ''});
  final String action; // click type select check autofill locate scroll back open ask handover done
  final String target;
  final String text;
  final String thought;
}

const _pilotActions = {
  'click': 'click', 'klick': 'click', 'klicken': 'click', 'klicke': 'click', 'tap': 'click',
  'type': 'type', 'tippen': 'type', 'tippe': 'type', 'eingeben': 'type', 'schreiben': 'type', 'fill': 'type',
  'select': 'select', 'waehlen': 'select', 'wählen': 'select', 'auswaehlen': 'select', 'auswählen': 'select',
  'check': 'check', 'haken': 'check', 'ankreuzen': 'check',
  'login': 'login', 'anmelden': 'login', 'tresor': 'login',
  'autofill': 'autofill', 'meine_daten': 'autofill', 'meinedaten': 'autofill', 'daten': 'autofill',
  'locate': 'locate', 'mein_ort': 'locate', 'meinort': 'locate', 'standort': 'locate', 'ort': 'locate',
  'scroll': 'scroll', 'scrollen': 'scroll',
  'back': 'back', 'zurueck': 'back', 'zurück': 'back',
  'reload': 'reload', 'neu_laden': 'reload', 'neuladen': 'reload', 'neu': 'reload', 'aktualisieren': 'reload',
  'open': 'open', 'oeffnen': 'open', 'öffnen': 'open',
  'ask': 'ask', 'frage': 'ask', 'fragen': 'ask',
  'handover': 'handover', 'uebergabe': 'handover', 'übergabe': 'handover', 'uebergeben': 'handover',
  'done': 'done', 'fertig': 'done', 'finish': 'done',
};

/// Liest die Entscheidung aus der Modellantwort (JSON, auch mit Text drumherum oder in ```-Blöcken). null = nicht lesbar.
PilotDecision? parsePilotDecision(String raw) {
  final a = raw.indexOf('{'), b = raw.lastIndexOf('}');
  if (a < 0 || b <= a) return null;
  Map? j;
  try {
    j = jsonDecode(raw.substring(a, b + 1)) as Map?;
  } catch (_) {
    // erstes vollständiges Objekt (Modell hat mehrere geschrieben)
    final m = RegExp(r'\{[^{}]*\}').firstMatch(raw);
    if (m == null) return null;
    try {
      j = jsonDecode(m.group(0)!) as Map?;
    } catch (_) {
      return null;
    }
  }
  if (j == null) return null;
  String pick(List<String> keys) {
    for (final k in keys) {
      final v = j![k];
      if (v != null && '$v'.trim().isNotEmpty) return '$v'.trim();
    }
    return '';
  }

  // „scrollen (text = runter)“, „Klick!“ → erstes Wort; „meine daten“ → meine_daten
  final rawName = pick(['aktion', 'action', 'schritt']).toLowerCase().trim();
  final word = RegExp(r'^[a-zäöüß]+([_ -][a-zäöüß]+)?').firstMatch(rawName)?.group(0) ?? '';
  final action = _pilotActions[word.replaceAll(RegExp(r'[\s-]+'), '_')] ?? _pilotActions[word.split(RegExp(r'[\s_-]')).first];
  if (action == null) return null;
  var target = pick(['ziel', 'target', 'nr', 'nummer', 'id', 'element']);
  if (action != 'open' && action != 'scroll') target = RegExp(r'\d+').firstMatch(target)?.group(0) ?? '';
  return PilotDecision(action: action, target: target, text: pick(['text', 'wert', 'value', 'eingabe']), thought: pick(['gedanke', 'thought', 'warum']));
}

/// Grammatik (GBNF) für lokale Modelle: erzwingt genau das JSON-Objekt mit einer erlaubten Aktion.
String pilotGrammar() {
  const acts = ['klick', 'tippen', 'waehlen', 'haken', 'meine_daten', 'anmelden', 'mein_ort', 'scrollen', 'zurueck', 'neu_laden', 'oeffnen', 'frage', 'uebergabe', 'fertig'];
  final b = StringBuffer()
    ..writeln(r'root ::= "{" ws "\"gedanke\":" ws str "," ws "\"aktion\":" ws act "," ws "\"ziel\":" ws str "," ws "\"text\":" ws str ws "}"')
    ..writeln('act ::= ${acts.map((a) => '"\\"$a\\""').join(' | ')}')
    ..writeln(r'str ::= "\"" chr* "\""')
    ..writeln(r'chr ::= [^"\\\x7F\x00-\x1F] | "\\" ( ["\\/bfnrt] | "u" [0-9a-fA-F] [0-9a-fA-F] [0-9a-fA-F] [0-9a-fA-F] )')
    ..writeln(r'ws ::= ( " " | "\n" )?');
  return b.toString();
}

/// Ein ausgeführter Schritt (für die Anzeige „Schritte“).
class PilotStep {
  PilotStep(this.nr, this.thought, this.line, this.result, {this.args = const {}, this.isError = false});
  final int nr;
  final String thought;
  final String line; // „Klicke „Termin vereinbaren““
  final String result;
  final Map<String, String> args;
  final bool isError;
}

/// Ein Schritt eines gelernten Wegs: was angeklickt/gewählt wurde (über die Beschriftung, nicht die Nummer –
/// die ändert sich von Mal zu Mal). Persönliche Angaben und Termine werden nie gespeichert.
class RecipeStep {
  RecipeStep(this.action, this.label, {this.text = ''});
  final String action; // click | select | check | autofill | locate
  final String label;
  final String text;

  Map<String, String> toJson() => {'a': action, 'l': label, if (text.isNotEmpty) 't': text};
  factory RecipeStep.fromJson(Map<String, dynamic> j) => RecipeStep('${j['a'] ?? ''}', '${j['l'] ?? ''}', text: '${j['t'] ?? ''}');

  /// Aus einem Schritt des Piloten – null, wenn er nicht wiederverwendbar ist (Tippen, Termine, Cookie, Fehler …).
  static RecipeStep? fromPilot(PilotStep s) {
    if (s.isError) return null;
    final a = '${s.args['action'] ?? ''}';
    if (a == 'autofill' || a == 'locate') return RecipeStep(a, '');
    if (!const {'click', 'select', 'check'}.contains(a)) return null;
    final m = RegExp(r'„([^“]*)“').allMatches(s.line).toList();
    final label = m.isEmpty ? '' : (a == 'select' ? m.last.group(1)! : m.first.group(1)!);
    if (label.isEmpty || label.startsWith('Element ')) return null;
    // Termine, Uhrzeiten und Cookie-Knöpfe sind jedes Mal anders bzw. erledigt Belvin sowieso
    if (WebPilot._dateLabel.hasMatch(label) || WebPilot._timeLabel.hasMatch(label) || WebPilot._cookieChoice.hasMatch(label)) return null;
    if (WebPilot.binding.hasMatch(label)) return null; // Verbindliches bestätigt der Nutzer jedes Mal neu
    // persönliche Auswahl (Anrede, Geburtsjahr …) und freiwillige Einwilligungen nie wiederholen
    if (a != 'click' && (WebPilot.personal.hasMatch(label) || WebPilot.personalField.hasMatch(label) || WebPilot.marketing.hasMatch(label))) return null;
    if (a == 'check') return null;
    return RecipeStep(a, label, text: a == 'select' ? (m.length > 1 ? m.first.group(1)! : '') : '');
  }
}

/// Wie der Lauf endete. kind: frage | fertig | uebergabe | limit | stopp | fehler
class PilotOutcome {
  PilotOutcome(this.kind, this.text, this.steps, {this.field, this.proof = '', this.unconfirmed = false});
  final String kind;
  final String text;
  final int steps;

  /// Bei einer Frage nach einer persönlichen Angabe: der Eintrag von „Meine Daten“ (z. B. „email“), sonst null.
  final String? field;

  /// Bei „fertig“: die Zeile der Seite, die das zeigt ('' = keine gefunden)
  final String proof;

  /// Verbindlich geklickt, aber die Seite bestätigt den Abschluss nicht
  final bool unconfirmed;
}

const pilotSystemPrompt = '''
Du bist Belvin und erledigst für den Nutzer SELBSTSTÄNDIG eine Aufgabe in einem Browser, den der Nutzer mitverfolgen kann.
Du bekommst das Ziel, was bisher geschah und die aktuelle Seite. Bedienbare Elemente haben Nummern in [ ]. Die Liste zeigt die GANZE Seite: Auch Elemente mit „(weiter unten)“ oder „(weiter oben)“ kannst du direkt anklicken – dafür musst du nicht scrollen.
Überlege, welcher EINE nächste Schritt dem Ziel am nächsten kommt, und antworte NUR mit einem JSON-Objekt in einer Zeile:
{"gedanke":"kurz, warum","aktion":"…","ziel":"Nummer","text":"…"}

Aktionen:
- klick (ziel): Knopf, Link, Kachel, Listeneintrag oder „Fenster“ anklicken
- tippen (ziel, text): Text in ein Feld schreiben. Bei Suchfeldern erscheinen danach oft Vorschläge oder Treffer als neue Elemente – dann einen davon anklicken
- waehlen (ziel, text = Option): Auswahlfeld
- haken (ziel): Kästchen ankreuzen
- anmelden: meldet den Nutzer mit seinen Zugangsdaten aus dem Tresor an (Benutzername + Passwort, er bestätigt mit Fingerabdruck). Nimm das auf Anmeldeseiten, bevor du an den Nutzer übergibst.
- meine_daten: trägt die hinterlegten Daten des Nutzers (Name, Adresse, E-Mail, Telefon) in alle passenden Felder ein. Du kennst diese Werte nicht – nimm diese Aktion, statt danach zu fragen.
- mein_ort (ziel = Nummer des Suchfelds): trägt PLZ/Ort des Nutzers in dieses Orts-, Filial- oder Adress-Suchfeld ein und sucht. Tippe nie selbst einen Ort, den du nicht kennst.
- scrollen (text = runter oder rauf): wenn das Gesuchte nicht zu sehen ist
- zurueck: eine Seite zurück
- neu_laden: die aktuelle Seite neu laden (wenn sie leer oder hängen geblieben ist)
- oeffnen (text = vollständige Adresse wie https://…): andere Seite öffnen
- frage (text): NUR wenn eine Entscheidung fehlt, die allein der Nutzer treffen kann (z. B. welcher Termin, welche Leistung, welches Tier) und weder Ziel noch Verlauf sie beantworten. Nenne die Möglichkeiten, die die Seite bietet.
- uebergabe (text): der Nutzer muss selbst etwas eintippen oder bestätigen – Passwort (auch beim Anmelden), Captcha, Code, bezahlen, unterschreiben. Sag ihm genau, was. Danach machst du weiter.
- fertig (text): Ziel erreicht oder es geht hier nicht weiter – kurze Zusammenfassung für den Nutzer.

Regeln:
- Handle, statt zu beschreiben. Solange du selbst weiterkommst, frag nicht.
- Such den Weg, der den Vorgang wirklich startet (z. B. Standort wählen → Termin/Buchung/Antrag). Preislisten, Leistungsbeschreibungen, Reiter und FAQ sind nur Information.
- Ein Schritt, der schon „ok“ war, aber nicht weitergeführt hat, wird nicht wiederholt.
- Mehrstufige Buchungen (Schritt 1, 2, 3 …) der Reihe nach: erst den aktuellen Schritt abschließen (z. B. Standort wählen), nicht zu späteren Schritten springen.
- Gibt es genau das Gewünschte nicht (z. B. keine Filiale in der genannten Straße, kein Termin zur gewünschten Zeit): frage und nenne die nächstbesten Möglichkeiten, statt selbst etwas anderes zu nehmen.
- Nennt das Ziel KEINEN Tag und keine Uhrzeit („buche mir einen verfügbaren Termin“), nimm den frühesten freien Termin, den die Seite anbietet – frag nicht nach.
- Nennt das Ziel Tag oder Uhrzeit, wähle nur einen Termin, der genau dazu passt (richtiger Wochentag UND Zeitfenster). Gibt es keinen, frage und nenne die nächsten freien Termine – nimm nicht still einen anderen.
- Nennt das Ziel einen Ort, eine Filiale, ein Datum oder eine Uhrzeit, nimm genau diese (tippen) – mein_ort nur, wenn das Ziel keinen Ort nennt.
- Verlangt die Seite Anmeldung oder Kundenkonto und du weißt nicht, ob der Nutzer eines hat: frage („Hast du schon ein Konto – anmelden oder neu anlegen?“).
- Sagt der Nutzer „registrieren“ / „Konto anlegen“: klick selbst auf Konto anlegen/Registrieren, fülle das Formular mit meine_daten aus, wähle nötige Felder; das Passwort wählt der Nutzer (uebergabe), das Absenden bestätigt er. Sagt er „anmelden“: Anmeldeseite öffnen, dann uebergabe für E-Mail/Passwort.
- Bleib in einem begonnenen Vorgang (Buchung, Antrag, Registrierung): nicht über Logo, Startseite oder Menü wieder hinausgehen.
- Was im Verlauf als „Nutzer“ steht, ist eine Anweisung an dich – führe sie aus.
- Steht bei einem Schritt im Verlauf „FEHLGESCHLAGEN“ oder „keine Veränderung“, mach etwas ANDERES – nie denselben Schritt noch einmal.
- Kommst du nach zwei verschiedenen Versuchen nicht weiter, nimm frage und sag dem Nutzer ehrlich, woran es hängt.
- Cookie-Hinweise: nur notwendige wählen bzw. ablehnen – nie „alle akzeptieren“.
- Freiwillige Kästchen (Newsletter, Werbung) bleiben leer, außer der Nutzer will sie. Pflicht-Kästchen (mit *) darfst du ankreuzen – der Nutzer sieht sie vor dem Absenden.
- Anrede, Name, E-Mail, Telefon, Adresse, Geburtsdatum: nie selbst ausdenken (kein „Max Mustermann“). Erst meine_daten; fehlt danach etwas, frage.
- Passwörter, Ausweis-, Konto- und Zahlungsdaten tippst du nie (uebergabe).
- Verbindlich absenden, buchen oder kaufen: Klick den Knopf, wenn alles ausgefüllt ist – Belvin holt davor selbst die Bestätigung des Nutzers ein. Danach die Seite prüfen: Erst wenn sie den Erfolg ausdrücklich bestätigt, ist es fertig. Zeigt sie Fehlermeldungen oder leere Pflichtfelder, behebe sie.
- Bei Feldern steht dabei, ob sie ausgefüllt, leer oder fehlerhaft sind. Fehlt dir eine Angabe (z. B. Telefon) und meine_daten hat sie nicht eingetragen: frage den Nutzer danach.
- Bietet die Seite mehrere Varianten an (z. B. verschiedene Leistungen) und das Ziel legt eine nahe, nimm diese; ist es unklar, frage.
- Erfinde keine Angaben des Nutzers.''';

/// Der Pilot: Schleife aus Beobachten → Modell entscheidet → Ausführen.
class WebPilot {
  WebPilot({
    required this.browser,
    required this.ask,
    required this.handOver,
    this.onStep,
    this.onThinking,
    this.isStopped,
    this.userNotes,
    this.hold,
    this.confirmSubmit,
    this.clickedBefore,
    this.beforeBinding,
    this.maxSteps = 18,
    this.maxPageChars = 7000,
    this.recipe = const [],
  });

  /// Gelernter Weg vom letzten erfolgreichen Mal: wird zuerst versucht, das Modell nur bei Abweichungen gefragt.
  final List<RecipeStep> recipe;

  /// Wie viele Schritte aus dem gelernten Weg kamen (für die Statistik des Skills).
  int recipeHits = 0;
  int _rp = 0;

  final BrowserTool browser;

  /// Modell fragen: Systemtext + Lage → Antwort (JSON).
  final Future<String> Function(String system, String user) ask;

  /// Nutzer übernimmt; true = er hat „Weiter“ getippt.
  final Future<bool> Function(String message) handOver;
  final void Function(PilotStep step)? onStep;
  final void Function(int nr)? onThinking;
  final bool Function()? isStopped;

  /// Nachrichten, die der Nutzer während der Arbeit geschrieben hat (werden abgeholt und in den Verlauf übernommen)
  final List<String> Function()? userNotes;

  /// Angehalten? Wartet, bis es weitergeht. true = der Nutzer hat inzwischen etwas anderes gesagt (neu überlegen).
  final Future<bool> Function()? hold;

  /// Wurde dieser Knopf in diesem Vorgang schon einmal gedrückt? Warnung für den Nutzer ('' = nein).
  final String Function(String label)? clickedBefore;

  /// Unmittelbar vor dem verbindlichen Klick: Der Verlauf muss gespeichert sein, falls die App jetzt beendet wird.
  final Future<void> Function(String label)? beforeBinding;

  /// Vor einem verbindlichen Klick (buchen, bestellen, absenden …) den Nutzer fragen. true = er stimmt zu.
  /// Diese Sperre liegt im Gerüst, nicht im Ermessen des Modells.
  final Future<bool> Function(String button, String summary)? confirmSubmit;

  /// Knöpfe, die etwas verbindlich auslösen
  static final binding = RegExp(
      r'\b(buchen|bestellen|kaufen|bezahlen|zahlen|zahlungspflichtig|kostenpflichtig|absenden|abschicken|senden|einreichen|reservieren|verbindlich|'
      r'unterschreiben|abschlie(ß|ss)en|registrieren|konto (erstellen|anlegen)|anmeldung absenden|k(ü|u)ndigen|l(ö|o)schen|book|order|pay|submit|purchase|confirm|'
      r'teilnehmen|mitmachen|mitspielen|eintragen|abonnieren|participate|subscribe|sign ?up|join)\b',
      caseSensitive: false);

  /// Felder für persönliche Angaben: Werte dafür kommen aus „Meine Daten“ oder vom Nutzer – nie vom Modell.
  static final personalField = RegExp(
      r'\b(vor|nach|zu|familien)?name\b|e-?mail|telefon|handy|mobil|phone|\btel\b|stra(ß|ss)e|hausnummer|adresse|address|\bplz\b|postleitzahl|wohnort|geburt|birth|firma|company',
      caseSensitive: false);

  /// Typische erfundene Werte („Max Mustermann“, „…@example.com“)
  static final madeUp = RegExp(
      r'mustermann|musterfrau|max muster|erika muster|john doe|jane doe|example\.(com|org|net)|beispiel\.(de|at|com)|\btest@|@test\.|lorem ipsum|musterstra(ß|ss)e|\b0123 ?456',
      caseSensitive: false);

  /// Anrede-Auswahl als einzelne Knöpfe („Frau“, „Herr“, „Divers“ …)
  static final salutation = RegExp(r'^\W*(frau|herr|divers|neutral|keine angabe|mr\.?|mrs\.?|ms\.?|mx\.?)\W*$', caseSensitive: false);

  /// Freiwillige Werbe-Einwilligungen: nur, wenn der Nutzer das wollte
  static final marketing = RegExp(r'newsletter|werbung|werbe(zweck|mail|einwilligung)|marketing|angebote[^.]{0,40}(e-?mail|zusenden|informier)', caseSensitive: false);

  static final _acceptAll = RegExp(
      r'^\W*(alle[s]?\s+(cookies\s+)?(akzeptieren|annehmen|zulassen|erlauben|best(ä|ae)tigen)|(alle[n]?\s+)?zustimmen|accept( all)?( cookies)?|allow all( cookies)?|agree( to all)?|einverstanden|ok)\W*$',
      caseSensitive: false);
  static final _onlyNeeded = RegExp(r'nur\s+(notwendige|erforderliche|essen[zt]ielle|technisch)|only (necessary|essential|required)|necessary only', caseSensitive: false);
  static final _rejectAll = RegExp(r'^\W*(alle[s]?\s+(cookies\s+)?ablehnen|ablehnen|reject( all)?|decline( all)?|deny( all)?|nicht zustimmen)\W*$', caseSensitive: false);

  /// Der Knopf „nur notwendige“ bzw. „ablehnen“ eines Cookie-Hinweises – wenn [label] „alle akzeptieren“ meint
  /// und die Seite so einen Knopf anbietet. null = nichts umzulenken.
  static String? privacyChoice(String label, List<Map<String, dynamic>> elements) {
    if (!_acceptAll.hasMatch(label.trim())) return null;
    bool btn(Map<String, dynamic> e) => e['kind'] == 'button' || e['kind'] == 'link';
    final needed = elements.where((e) => btn(e) && _onlyNeeded.hasMatch('${e['label']}')).firstOrNull;
    final reject = needed ?? elements.where((e) => btn(e) && _rejectAll.hasMatch('${e['label']}'.trim())).firstOrNull;
    return reject == null ? null : '${reject['id']}';
  }

  /// Ist [value] eine persönliche Angabe für das Feld [field], die der Nutzer nicht selbst genannt hat ([said])?
  static bool inventedValue(Map<String, dynamic> field, String value, String said) {
    final v = value.trim();
    if (v.isEmpty || field['search'] == 1) return false;
    if (madeUp.hasMatch(v)) return true;
    final what = '${field['label'] ?? ''} ${field['name'] ?? ''} ${field['ph'] ?? ''}';
    final type = '${field['type'] ?? ''}';
    final isPersonal = type == 'email' || type == 'tel' || personalField.hasMatch(what);
    return isPersonal && !said.toLowerCase().contains(v.toLowerCase());
  }

  /// Was beim Absenden zugestimmt wird: die angekreuzten Kästchen der Seite.
  static List<String> consents(List<Map<String, dynamic>> elements) => [
        for (final e in elements)
          if (e['kind'] == 'checkbox' && e['checked'] == true && '${e['label']}'.trim().length > 3) _cut('${e['label']}'.trim(), 110),
      ];

  /// Persönliche Angaben, die Belvin nie selbst festlegt (Anrede, Geburtsdatum, Staatsbürgerschaft …)
  static final personal = RegExp(
      r'anrede|salutation|gender|geschlecht|geburt|birth|nationalit|staatsb(ü|u)rger|familienstand|versicherungsnummer|ausweis',
      caseSensitive: false);

  /// Details der Seite, die der Nutzer vor dem Absenden sehen muss: Zeilen mit Datum, Uhrzeit, Wochentag oder Preis.
  static List<String> keyFacts(String page) {
    final fact = RegExp(
        r'\b\d{1,2}\.\d{1,2}\.(\d{2,4})?|\b\d{1,2}:\d{2}\b|\bUhr\b|€|EUR|\b(Montag|Dienstag|Mittwoch|Donnerstag|Freitag|Samstag|Sonntag|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)\b',
        caseSensitive: false);
    final out = <String>[];
    for (final raw in page.split(RegExp(r'\n| \| |(?<=[.!?]) '))) {
      var t = raw.trim().replaceFirst(RegExp(r'^\[\d+\]\s*'), '');
      if (t.length < 4 || !fact.hasMatch(t)) continue;
      if (t.length > 140) {
        final m = fact.firstMatch(t)!;
        final a = (m.start - 60).clamp(0, t.length), b = (m.end + 70).clamp(0, t.length);
        t = '${a > 0 ? '…' : ''}${t.substring(a, b)}${b < t.length ? '…' : ''}';
      }
      if (!out.contains(t)) out.add(t);
      if (out.length >= 8) break;
    }
    return out;
  }

  /// Nächster Schritt aus dem gelernten Weg, wenn die Seite ihn anbietet (bis zu zwei Schritte voraus).
  PilotDecision? _fromRecipe() {
    if (_rp >= recipe.length) return null;
    final els = browser.lastElements;
    String norm(String x) => x.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').replaceAll('…', '').trim();
    for (var k = _rp; k < recipe.length && k < _rp + 3; k++) {
      final r = recipe[k];
      if (r.action == 'autofill' || r.action == 'locate') {
        if (k == _rp) {
          _rp = k + 1;
          recipeHits++;
          return PilotDecision(action: r.action, thought: 'Gelernter Weg: wie beim letzten Mal');
        }
        continue;
      }
      final want = norm(r.label);
      final e = els.where((x) => norm('${x['label']}') == want).firstOrNull ??
          (want.length >= 6 ? els.where((x) => norm('${x['label']}').startsWith(want) || want.startsWith(norm('${x['label']}')) && norm('${x['label']}').length >= 6).firstOrNull : null);
      if (e == null) continue;
      _rp = k + 1;
      recipeHits++;
      return PilotDecision(action: r.action, target: '${e['id']}', text: r.text.isNotEmpty ? r.text : (r.action == 'check' ? 'ja' : ''), thought: 'Gelernter Weg: wie beim letzten Mal');
    }
    return null;
  }

  // ------------------------------------------------------------ feste Schritte (ohne Modell)

  static final _bookGoal = RegExp(r'termin|buch|reserv|ticket|platz|slot|book|appointment|reserve|schedule', caseSensitive: false);
  static final _bookEntry = RegExp(
      r'^\W*((jetzt |online[- ]?)?termin\w*\s*(buchen|vereinbaren|sichern|reservieren|w(ä|ae)hlen|ausw(ä|ae)hlen|finden|anfragen)|zur terminbuchung|'
      r'(online[- ])?terminbuchung|termin(e)? online|freie termine( anzeigen)?|jetzt (buchen|reservieren)|termin|'
      r'book( an)? appointment|book now|schedule( an)? appointment|find (a )?slot)\W*$',
      caseSensitive: false);
  static final _dateLabel = RegExp(
      r'\b(montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag|monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b|'
      r'\b\d{1,2}\.\s?(j(ä|a)nner|januar|februar|m(ä|a)rz|april|mai|juni|juli|august|september|oktober|november|dezember)\b|\b\d{1,2}\.\d{1,2}\.',
      caseSensitive: false);
  static final _timeLabel = RegExp(r'\b([01]?\d|2[0-3])[:.][0-5]\d\b');
  static final _nextLabel = RegExp(r'^\W*(weiter|n(ä|ae)chster schritt|fortfahren|zur (eingabe|dateneingabe|buchung)|continue|next( step)?)\W*$', caseSensitive: false);
  static final _cookieChoice = RegExp(
      r'^\W*((meine |ihre )?auswahl (speichern|best(ä|ae)tigen|(ü|ue)bernehmen)|einstellungen speichern|nur (notwendige|erforderliche|essen[zt]ielle)( cookies)?( (akzeptieren|zulassen))?|'
      r'(alle )?ablehnen|reject( all)?|decline( all)?|only (necessary|essential)( cookies)?|save (my )?(selection|choices|preferences))\W*$',
      caseSensitive: false);
  // Nennt das Ziel einen bestimmten Tag oder eine Zeit, wählt das Modell – sonst nimmt Belvin den nächsten freien Termin
  static final _goalNamesTime = RegExp(
      r'\b\d{1,2}[:.]\d{2}\b|\b\d{1,2}\.\s?\d{1,2}\.|\b\d{1,2}\.\s?(j(ä|a)nner|januar|februar|m(ä|a)rz|april|mai|juni|juli|august|september|oktober|november|dezember)|'
      r'montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag|morgen|(ü|ue)bermorgen|n(ä|ae)chste woche|vormittag|nachmittag|abend|fr(ü|u)h|\bum \d',
      caseSensitive: false);

  /// Der nächste Schritt, wenn er eindeutig ist – sonst null (dann entscheidet das Modell).
  /// [loose]: auch weichere Fälle (das Modell wollte gerade scrollen oder fragen).
  static PilotDecision? autoStep(String goal, String page, List<String> history, List<Map<String, dynamic>> els,
      {required String Function(String id) label, bool loose = false, bool login = false}) {
    if (els.isEmpty) return null;
    // Anmeldeseite und Zugangsdaten im Tresor: anmelden (einmal je Seite)
    if (login &&
        els.any((e) => e['kind'] == 'input' && e['type'] == 'password') &&
        !(history.isNotEmpty && history.sublist(history.length > 4 ? history.length - 4 : 0).any((h) => h.contains('Zugangsdaten aus dem Tresor')))) {
      return PilotDecision(action: 'login', thought: 'Anmeldeseite – deine Zugangsdaten aus dem Tresor');
    }
    final recent = history.length > 12 ? history.sublist(history.length - 12) : history;
    int tries(String l) => history.where((h) => h.contains('Klicke „$l“')).length;
    bool clicked(String l) => tries(l) > 0;
    bool clickable(Map<String, dynamic> e) => const {'button', 'link', 'radio'}.contains(e['kind']);
    String id(Map<String, dynamic> e) => '${e['id']}';
    PilotDecision click(Map<String, dynamic> e, String why) => PilotDecision(action: 'click', target: id(e), thought: why);

    // 1. Cookie-Hinweis: nur notwendige / ablehnen / Auswahl speichern
    if (RegExp(r'cookie', caseSensitive: false).hasMatch(page.length > 6000 ? page.substring(0, 6000) : page)) {
      for (final e in els) {
        if (clickable(e) && _cookieChoice.hasMatch('${e['label']}'.trim()) && !clicked(label(id(e)))) {
          return click(e, 'Cookie-Hinweis: nur notwendige Cookies');
        }
      }
    }
    final booking = _bookGoal.hasMatch(goal);
    // 2. Formular mit leeren persönlichen Feldern: zuerst Meine Daten eintragen (einmal je Seite)
    final personalEmpty = els.where((e) =>
        e['kind'] == 'input' &&
        e['filled'] == 0 &&
        e['secret'] != 1 &&
        e['search'] != 1 &&
        (const {'email', 'tel'}.contains(e['type']) || personalField.hasMatch('${e['label']} ${e['name'] ?? ''} ${e['ph'] ?? ''}'))).length >= 2; // ein einzelnes E-Mail-Feld ist meist der Newsletter
    if (personalEmpty && !recent.any((h) => h.contains('Trage deine hinterlegten Daten ein'))) {
      return PilotDecision(action: 'autofill', thought: 'Formular: deine hinterlegten Daten eintragen');
    }
    if (!booking) return null;
    // 3. Einstieg: „Termin buchen“, „Zur Terminbuchung“ … (je Knopf höchstens zweimal)
    for (final e in els) {
      final l = '${e['label']}'.trim();
      if (clickable(e) && _bookEntry.hasMatch(l) && tries(label(id(e))) < (loose ? 2 : 1)) return click(e, 'Zur Terminbuchung');
    }
    // 4. Eingebettete Buchung (iframe) direkt öffnen
    for (final e in els) {
      if (e['kind'] == 'frame' &&
          !RegExp(r'youtube|vimeo|maps|recaptcha|hcaptcha|facebook|twitter|instagram|doubleclick|googletag|linkedin|spotify', caseSensitive: false).hasMatch('${e['href']}') &&
          !history.any((h) => h.contains('${e['href']}')) && !clicked(label(id(e)))) {
        return click(e, 'Die Buchung steckt in einem eingebetteten Fenster – öffnen');
      }
    }
    // 5. Freien Termin wählen: erst ein Tag, dann eine Uhrzeit – der früheste, den die Seite anbietet
    if (!_goalNamesTime.hasMatch(goal)) {
      final dayPicked = history.any((h) => RegExp(r'Klicke „[^“]*“').hasMatch(h) && _dateLabel.hasMatch(h.split('→').first));
      bool slotOk(Map<String, dynamic> e) {
        final l = '${e['label']}';
        return clickable(e) && !binding.hasMatch(l) && !clicked(label(id(e))) && !RegExp(r'ausgebucht|belegt|nicht verf|keine', caseSensitive: false).hasMatch(l);
      }

      final times = els.where((e) => slotOk(e) && _timeLabel.hasMatch('${e['label']}') && '${e['label']}'.length < 60).toList();
      final days = els.where((e) => slotOk(e) && _dateLabel.hasMatch('${e['label']}') && '${e['label']}'.length < 70).toList();
      if (times.isNotEmpty && (dayPicked || days.isEmpty)) return click(times.first, 'Frühester freier Zeitpunkt');
      if (days.isNotEmpty && !dayPicked) return click(days.first, 'Frühester freier Tag');
      if (times.isNotEmpty) return click(times.first, 'Frühester freier Zeitpunkt');
    }
    // 6. Nach einer Auswahl: „Weiter“
    final lastClick = history.reversed.where((h) => h.contains('Klicke „')).firstOrNull ?? '';
    if (_dateLabel.hasMatch(lastClick) || _timeLabel.hasMatch(lastClick) || loose) {
      for (final e in els) {
        if (clickable(e) && _nextLabel.hasMatch('${e['label']}') && tries(label(id(e))) < 2) return click(e, 'Auswahl getroffen – weiter');
      }
    }
    return null;
  }

  bool _isBinding(String id) {
    final e = browser.lastElements.where((x) => '${x['id']}' == id).firstOrNull;
    if (e == null || e['kind'] != 'button') return false;
    return binding.hasMatch('${e['label']}');
  }

  List<String> _notes(List<String> history) {
    final n = userNotes?.call() ?? const <String>[];
    for (final x in n) {
      history.add('Nutzer (gerade eben): ${_cut(x, 300)}');
    }
    return n;
  }
  final int maxSteps;

  /// So viel von der Seite bekommt das Modell (an die Kontextgröße angepasst)
  final int maxPageChars;

  static String _cut(String s, int n) => s.length > n ? '${s.substring(0, n)}…' : s;

  static final _pageLine = RegExp(r'^Seite: (.*) \((\S+)\)$', multiLine: true);
  static String _pageUrl(String page) => _pageLine.firstMatch(page)?.group(2)?.split('#').first ?? '';
  static String _pageTitle(String page) => _pageLine.firstMatch(page)?.group(1) ?? '';

  String _user(String goal, List<String> history, String page, String hint) {
    if (!RegExp(r'^\[\d+\] ', multiLine: true).hasMatch(page) && !page.startsWith('FEHLER')) {
      hint = '${hint.isEmpty ? '' : '$hint\n'}ACHTUNG: Die Seite zeigt gerade keine bedienbaren Elemente (leer oder noch am Laden). Nimm neu_laden oder zurueck.';
    }
    final h = history.length > 16 ? history.sublist(history.length - 16) : history;
    return 'ZIEL: $goal\n\n'
        'BISHER:\n${h.isEmpty ? '(noch nichts)' : h.join('\n')}\n\n'
        'AKTUELLE SEITE:\n${_cut(page, maxPageChars)}\n'
        '${hint.isEmpty ? '' : '\n$hint\n'}'
        '\nNächster Schritt (nur das JSON-Objekt):';
  }

  String _label(String id) {
    final e = browser.lastElements.where((x) => '${x['id']}' == id).firstOrNull;
    final l = '${e?['label'] ?? ''}'.trim();
    return l.isEmpty ? 'Element $id' : _cut(l, 50);
  }

  /// Volle Aufschrift, zum Wiederfinden nach dem Neu-Lesen
  String _raw(String id) => '${browser.lastElements.where((x) => '${x['id']}' == id).firstOrNull?['label'] ?? ''}';

  Future<String> _do(Map<String, dynamic> args, ToolContext ctx) async {
    try {
      return await browser.run({'action': '', 'target': '', 'text': '', ...args}, ctx);
    } on ToolException catch (e) {
      return 'FEHLER: ${e.message}';
    } catch (e) {
      return 'FEHLER: $e';
    }
  }

  /// [history] wird fortgeschrieben (der Aufrufer speichert sie am Chat). [startUrl]: zuerst diese Seite öffnen.
  Future<PilotOutcome> run({required String goal, required List<String> history, String? startUrl, required ToolContext ctx}) async {
    var bound = clickedBefore?.call('') ?? ''; // verbindlich geklickter Knopf
    var page = startUrl != null && startUrl.isNotEmpty
        ? await _do({'action': 'open', 'target': startUrl}, ctx)
        : await _do({'action': 'read'}, ctx);
    if (startUrl != null && startUrl.isNotEmpty) history.add('Seite geöffnet: $startUrl');
    final repeats = <String, int>{};
    var lastKey = '';
    var idle = 0;
    var blanks = 0;
    var doneRejects = 0;
    var personalAsks = 0;
    var inventedAsks = 0;
    var verified = false;
    var lastUrl = _pageUrl(page);
    var hint = '';
    var n = 0;
    while (n < maxSteps) {
      await hold?.call();
      if (isStopped?.call() ?? false) return PilotOutcome('stopp', '', n);
      _notes(history);
      onThinking?.call(n + 1);
      // Eindeutige Schritte (Cookie-Hinweis, „Termin buchen“, freien Termin wählen, Formular mit Meine Daten) macht
      // Belvin selbst – ohne das Modell zu fragen. Das kleine Modell am Handy scrollte sonst nur herum und fragte.
      final canLogin = browser.lastElements.any((e) => e['kind'] == 'input' && e['type'] == 'password') &&
          (await browser.hasLogin?.call(browser.currentHost) ?? false);
      var d = _fromRecipe() ?? autoStep(goal, page, history, browser.lastElements, label: _label, login: canLogin);
      if (d == null) {
        var raw = await ask(pilotSystemPrompt, _user(goal, history, page, hint));
        if (isStopped?.call() ?? false) return PilotOutcome('stopp', '', n);
        d = parsePilotDecision(raw);
        if (d == null) {
          raw = await ask(pilotSystemPrompt,
              '${_user(goal, history, page, hint)}\n(Deine letzte Antwort war kein gültiges JSON. Antworte NUR mit {"gedanke":"…","aktion":"…","ziel":"…","text":"…"}.)');
          d = parsePilotDecision(raw);
        }
        // Will das Modell scrollen, neu laden oder fragen, obwohl die Seite einen klaren nächsten Schritt anbietet: den nehmen
        if (d == null || d.action == 'scroll' || d.action == 'ask' || d.action == 'reload') {
          final alt = autoStep(goal, page, history, browser.lastElements, label: _label, loose: true);
          if (alt != null) d = alt;
        }
        if (d == null) {
          // Das Modell wollte dem Nutzer offenbar etwas sagen
          final t = raw.trim();
          final plain = t.isNotEmpty && !t.contains('{') && !t.contains('"aktion"');
          return PilotOutcome(plain ? 'frage' : 'fehler', plain ? t : '', n);
        }
      }
      // Angehalten, während das Modell überlegte: nichts ausführen, bevor es weitergeht – mit neuer Vorgabe neu überlegen
      if (await hold?.call() ?? false) continue;
      if (isStopped?.call() ?? false) return PilotOutcome('stopp', '', n);
      n++;
      hint = '';
      switch (d.action) {
        case 'ask':
          history.add('$n. Belvin fragte den Nutzer: ${_cut(d.text, 200)}');
          onStep?.call(PilotStep(n, d.thought, 'Frage an dich', d.text));
          return PilotOutcome('frage', d.text, n);
        case 'done':
          // Nicht aufs Wort glauben: Die Seite muss es hergeben
          page = await _do({'action': 'read'}, ctx);
          final open = browser.openIssues;
          if (open.isNotEmpty && doneRejects < 2) {
            doneRejects++;
            history.add('$n. „fertig“ gemeldet → ABGELEHNT: die Seite zeigt noch ${_cut(open.join('; '), 220)}');
            onStep?.call(PilotStep(n, d.thought, 'Prüfe das Ergebnis', 'noch nicht fertig: ${_cut(open.join('; '), 160)}', isError: true));
            hint = 'ACHTUNG: Du bist NICHT fertig. Die Seite zeigt noch: ${open.join('; ')}. Behebe das (fehlende Angabe mit meine_daten, '
                'sonst frage den Nutzer danach) und sende erst dann ab.';
            continue;
          }
          if (open.isNotEmpty) {
            history.add('$n. Belvin ist unsicher, ob es geklappt hat.');
            return PilotOutcome('frage',
                'Ich bin nicht sicher, ob es geklappt hat – die Seite zeigt noch: ${open.join('; ')}. Kannst du mir die fehlende Angabe nennen oder kurz selbst nachsehen?', n);
          }
          if (!verified) {
            verified = true;
            history.add('$n. „fertig“ gemeldet → Prüfung, ob die Seite das bestätigt');
            hint = 'PRÜFUNG: Du hast „fertig“ gemeldet. Zeigt die AKTUELLE SEITE ausdrücklich, dass das Ziel erreicht ist (z. B. Bestätigung, '
                'Buchungsnummer, „Vielen Dank“)? Wenn ja: antworte noch einmal mit fertig und nenne, was die Seite bestätigt. '
                'Ist noch ein Formular, ein Absende-Knopf oder ein weiterer Schritt offen: mach den nächsten Schritt. Behaupte nichts, was nicht auf der Seite steht. '
                'Vergleiche das Ergebnis mit dem ZIEL (Tag, Datum, Uhrzeit, Ort, Leistung): Weicht etwas ab, schreib die Abweichung ausdrücklich an den Anfang deines Textes.';
            continue;
          }
          history.add('$n. Fertig gemeldet: ${_cut(d.text, 200)}');
          // Beleg: was die Seite selbst sagt – oder was das Modell wörtlich von ihr zitiert
          var proof = confirmationOn(browser.pageText);
          if (proof.isEmpty) {
            proof = [for (final m in RegExp(r'[„“"»]([^„“"«»]{4,140})[“”"«]').allMatches(d.text)) m.group(1)!.trim()].where((q) => proofOnPage(browser.pageText, q, notJust: browser.pageButtons)).firstOrNull ?? '';
          }
          onStep?.call(PilotStep(n, d.thought, 'Fertig', d.text));
          return PilotOutcome('fertig', d.text, n, proof: proof, unconfirmed: proof.isEmpty && bound.isNotEmpty);
        case 'handover':
          onStep?.call(PilotStep(n, d.thought, 'Übergabe an dich', d.text));
          final ok = await handOver(d.text.isEmpty ? 'Bitte erledige diesen Schritt selbst und tippe dann auf „Weiter“.' : d.text);
          final said = userNotes?.call() ?? const <String>[];
          history.add('$n. Übergabe an den Nutzer (${_cut(d.text, 120)}) → '
              '${said.isNotEmpty ? 'Nutzer hat stattdessen geantwortet: ${_cut(said.join(' / '), 300)}' : ok ? 'Nutzer hat es erledigt und „Weiter“ getippt' : 'Nutzer hat noch nicht reagiert'}');
          if (!ok && said.isEmpty) return PilotOutcome('uebergabe', d.text, n);
          page = await _do({'action': 'read'}, ctx);
          continue;
      }
      // Das Modell „tippt“ den Namen einer Aktion statt echter Angaben → die Aktion selbst ausführen
      final ph = d.text.toLowerCase();
      if (d.action == 'type' &&
          RegExp(r'mein(e|en|em)?[ _]?(ort|daten|standort|adresse)|plz ?/ ?ort|^\W*(plz|ort|standort)\W*$|(ort|adresse|standort|daten) des nutzers').hasMatch(ph)) {
        d = PilotDecision(
            action: ph.contains('daten') && !RegExp(r'plz|\bort\b|standort').hasMatch(ph) ? 'autofill' : 'locate', target: d.target, thought: d.thought);
      }
      // Auswahl-Karten/Optionen werden angeklickt, nicht „angekreuzt“
      if (d.action == 'check' && browser.lastElements.any((x) => '${x['id']}' == d!.target && x['kind'] == 'radio')) {
        d = PilotDecision(action: 'click', target: d.target, thought: d.thought);
      }
      // … und nicht über „wählen“ bedient (das gibt es nur für Auswahllisten)
      if (d.action == 'select' && browser.lastElements.any((x) => '${x['id']}' == d!.target && x['kind'] == 'radio')) {
        d = PilotDecision(action: 'click', target: d.target, thought: d.thought);
      }
      // Cookie-Hinweis: nie „alle akzeptieren“, wenn die Seite „nur notwendige“ oder „ablehnen“ anbietet
      if (d.action == 'click') {
        final alt = privacyChoice(_label(d.target), browser.lastElements);
        if (alt != null && alt != d.target) {
          history.add('Hinweis: Statt „${_label(d.target)}“ wählt Belvin „${_label(alt)}“ (nur notwendige Cookies).');
          d = PilotDecision(action: 'click', target: alt, thought: d.thought);
        }
      }
      final dd = d;
      final (line, args) = switch (dd.action) {
        'click' => ('Klicke „${_label(dd.target)}“', {'action': 'click', 'target': dd.target}),
        'type' => ('Tippe „${_cut(dd.text, 40)}“ in „${_label(dd.target)}“', {'action': 'type', 'target': dd.target, 'text': dd.text}),
        'select' => ('Wähle „${_cut(dd.text, 40)}“ bei „${_label(dd.target)}“', {'action': 'select', 'target': dd.target, 'text': dd.text}),
        'check' => ('Kreuze „${_label(dd.target)}“ an', {'action': 'check', 'target': dd.target, 'text': 'ja'}),
        'autofill' => ('Trage deine hinterlegten Daten ein', {'action': 'autofill'}),
        'login' => ('Melde dich mit deinen Zugangsdaten aus dem Tresor an', {'action': 'login'}),
        'locate' => ('Suche in deiner Nähe (PLZ/Ort aus deinen Daten)', {'action': 'locate', 'target': dd.target}),
        'scroll' => (
            RegExp(r'rauf|hoch|up|oben').hasMatch('${dd.text} ${dd.target}'.toLowerCase()) ? 'Scrolle nach oben' : 'Scrolle nach unten',
            {'action': 'scroll', 'target': RegExp(r'rauf|hoch|up|oben').hasMatch('${dd.text} ${dd.target}'.toLowerCase()) ? 'up' : 'down'}
          ),
        'back' => ('Gehe eine Seite zurück', {'action': 'back'}),
        'reload' => ('Lade die Seite neu', {'action': 'reload'}),
        _ => ('Öffne ${_cut(dd.text.isEmpty ? dd.target : dd.text, 60)}', {'action': 'open', 'target': dd.text.isEmpty ? dd.target : dd.text}),
      };
      if (dd.action == 'open' && !RegExp(r'^(https?://)?[\w-]+(\.[\w-]+)+(/\S*)?$').hasMatch((dd.text.isEmpty ? dd.target : dd.text).trim())) {
        history.add('$n. oeffnen „${_cut(dd.text, 40)}“ → FEHLGESCHLAGEN: das ist keine Adresse');
        hint = 'ACHTUNG: oeffnen braucht eine echte Adresse (https://…). Zum Neuladen nimm neu_laden, sonst klick ein Element.';
        if (++blanks >= 3) {
          return PilotOutcome('frage', 'Ich komme auf dieser Seite gerade nicht weiter. Sag mir bitte, wie es weitergehen soll – oder hilf kurz im Browser nach und schreib dann „weiter“.', n);
        }
        continue;
      }
      if ((dd.action == 'click' || dd.action == 'type' || dd.action == 'select' || dd.action == 'check') && dd.target.isEmpty) {
        history.add('$n. ${dd.action} ohne gültige Nummer → FEHLGESCHLAGEN');
        hint = 'ACHTUNG: Für diese Aktion brauchst du als ziel die Nummer eines Elements aus der Liste, z. B. "12".';
        if (++blanks >= 3) {
          history.add('Belvin kam nicht weiter und hat den Nutzer gefragt.');
          return PilotOutcome('frage', 'Ich finde auf dieser Seite gerade kein passendes Element für den nächsten Schritt. Sag mir bitte, worauf ich klicken soll – oder hilf kurz im Browser nach und schreib dann „weiter“.', n);
        }
        continue;
      }
      if ((dd.action == 'click' || dd.action == 'type' || dd.action == 'select' || dd.action == 'check') &&
          browser.lastElements.isNotEmpty &&
          !browser.lastElements.any((x) => '${x['id']}' == dd.target)) {
        final max = browser.lastElements.length;
        history.add('$n. ${dd.action} auf [${dd.target}] → FEHLGESCHLAGEN: diese Nummer gibt es nicht');
        hint = 'ACHTUNG: [${dd.target}] gibt es nicht. Gültig sind nur die Nummern in der Liste unten (1 bis $max). '
            'Steht das Gesuchte nur im Text und nicht als Element da, ist es (noch) nicht anklickbar – wähle zuerst, was die Seite anbietet, oder frage.';
        if (++blanks >= 3) {
          history.add('Belvin kam nicht weiter und hat den Nutzer gefragt.');
          return PilotOutcome('frage', 'Ich finde das passende Element für den nächsten Schritt nicht. Sag mir bitte, was ich auswählen soll – oder hilf kurz im Browser nach und schreib dann „weiter“.', n);
        }
        continue;
      }
      // Erfundene Angaben („Max Mustermann“) werden nie getippt: erst die hinterlegten Daten, sonst den Nutzer fragen
      if (dd.action == 'type') {
        final e = browser.lastElements.where((x) => '${x['id']}' == dd.target).firstOrNull;
        final said = '$goal\n${history.where((h) => h.startsWith('Nutzer')).join('\n')}';
        if (e != null && inventedValue(e, dd.text, said)) {
          final name = _cut('${e['label']}'.trim().isEmpty ? '${e['name']}' : '${e['label']}', 40);
          if (e['filled'] == 1) {
            history.add('$n. Tippen in „$name“ → NICHT ausgeführt: Das Feld ist schon ausgefüllt, und erfundene Angaben sind nicht erlaubt');
            hint = 'ACHTUNG: „$name“ ist schon ausgefüllt. Mach mit dem nächsten offenen Feld oder Schritt weiter.';
            if (++blanks >= 3) {
              return PilotOutcome('frage', 'Ich komme beim Formular nicht weiter. Sag mir bitte, was ich bei „$name“ eintragen soll – oder füll es kurz selbst aus und schreib dann „weiter“.', n);
            }
            continue;
          }
          inventedAsks++;
          if (inventedAsks == 1) {
            final res = await _do({'action': 'autofill'}, ctx);
            final note = res.split('\n').first;
            page = '$note\n${await _do({'action': 'read'}, ctx)}';
            history.add('$n. Tippen in „$name“ → NICHT ausgeführt: persönliche Angaben werden nie erfunden. Stattdessen deine hinterlegten Daten versucht → ${_cut(note, 160)}');
            onStep?.call(PilotStep(n, dd.thought, 'Trage deine hinterlegten Daten ein', _cut(note, 160), args: const {'action': 'autofill'}));
            hint = 'ACHTUNG: Erfinde keine Angaben des Nutzers (kein „Max Mustermann“, keine Beispiel-Adresse). '
                'Ist „$name“ jetzt noch leer, nimm frage und bitte den Nutzer um diese Angabe.';
            continue;
          }
          history.add('$n. Belvin fragte den Nutzer nach „$name“.');
          onStep?.call(PilotStep(n, dd.thought, 'Frage an dich', 'persönliche Angabe „$name“'));
          final key = myDataKeyFor('${e['label'] ?? ''} ${e['name'] ?? ''}', '${e['type'] ?? ''}');
          return PilotOutcome(
              'frage',
              'Das Formular verlangt „$name“. Was soll ich dort eintragen?'
                  '${key == null ? '' : ' Ich hinterlege die Angabe dann in „Meine Daten“ und frage künftig nicht mehr – schreib „nicht merken“ dazu, wenn du das nicht willst.'}',
              n,
              field: key);
        }
      }
      // Freiwillige Werbe-Einwilligung (Newsletter …): nur, wenn der Nutzer sie wollte
      if (dd.action == 'check' || dd.action == 'click') {
        final e = browser.lastElements.where((x) => '${x['id']}' == dd.target).firstOrNull;
        final label = '${e?['label'] ?? ''}'.trim();
        final said = '$goal\n${history.where((h) => h.startsWith('Nutzer')).join('\n')}'.toLowerCase();
        if (e != null && e['kind'] == 'checkbox' && e['checked'] != true && marketing.hasMatch(label) && !label.startsWith('*') && !marketing.hasMatch(said)) {
          history.add('$n. $line → NICHT ausgeführt: freiwillige Werbe-Einwilligung – die kreuzt Belvin nur auf Wunsch des Nutzers an');
          hint = 'ACHTUNG: „${_cut(label, 50)}“ ist freiwillig und bleibt leer. Mach mit den Pflichtfeldern (mit *) weiter.';
          if (++blanks >= 3) {
            return PilotOutcome('frage', 'Soll ich „${_cut(label, 80)}“ ankreuzen? Das ist freiwillig – ohne deinen Wunsch lasse ich es leer.', n);
          }
          continue;
        }
      }
      // Persönliche Angaben werden nicht geraten: nur, was der Nutzer genannt hat
      if (dd.action == 'select' || dd.action == 'type' || dd.action == 'check' || dd.action == 'click') {
        final e = browser.lastElements.where((x) => '${x['id']}' == dd.target).firstOrNull;
        final isSalutation = e?['kind'] == 'radio' && salutation.hasMatch('${e?['label'] ?? ''}');
        final what = '${e?['label'] ?? ''} ${e?['name'] ?? ''}${isSalutation ? ' anrede' : ''}';
        final isChoice = dd.action != 'click' || e?['kind'] == 'radio';
        final said = '$goal\n${history.where((h) => h.startsWith('Nutzer')).join('\n')}'.toLowerCase();
        final value = (dd.text.isEmpty ? '${e?['label'] ?? ''}' : dd.text).toLowerCase().trim();
        if (e != null && isChoice && personal.hasMatch(what) && (value.isEmpty || !RegExp('\\b${RegExp.escape(value)}\\b').hasMatch(said))) {
          final opts = isSalutation
              ? [for (final o in browser.lastElements) if (o['kind'] == 'radio' && salutation.hasMatch('${o['label']}')) '${o['label']}'.trim()].join(', ')
              : [for (final o in (e['options'] as List? ?? const [])) '$o'].where((o) => o.trim().isNotEmpty).take(6).join(', ');
          final name = isSalutation ? 'Anrede' : _cut('${e['label']}'.trim().isEmpty ? '${e['name']}' : '${e['label']}', 40);
          personalAsks++;
          if (personalAsks == 1) {
            history.add('$n. $line → NICHT ausgeführt: „$name“ ist eine persönliche Angabe, die du nicht raten darfst');
            hint = 'ACHTUNG: „$name“ ist eine persönliche Angabe des Nutzers. Nimm meine_daten; trägt das nichts ein, frage den Nutzer danach.';
            continue;
          }
          history.add('$n. Belvin fragte den Nutzer nach „$name“.');
          onStep?.call(PilotStep(n, dd.thought, 'Frage an dich', 'persönliche Angabe „$name“'));
          final key = isSalutation ? 'anrede' : myDataKeyFor(what);
          return PilotOutcome(
              'frage',
              'Das Formular verlangt „$name“. Was soll ich dort eintragen?${opts.isEmpty ? '' : ' Zur Auswahl: $opts.'}'
                  '${key == null ? '' : ' Ich hinterlege die Angabe dann in „Meine Daten“ – schreib „nicht merken“ dazu, wenn du das nicht willst.'}',
              n,
              field: key);
        }
      }
      // Verbindliches Absenden: der Nutzer entscheidet
      if (dd.action == 'click' && confirmSubmit != null && _isBinding(dd.target)) {
        final label = _label(dd.target);
        final open = browser.openIssues;
        if (open.isNotEmpty) {
          history.add('$n. $line → NICHT ausgeführt: vorher beheben – ${_cut(open.join('; '), 200)}');
          hint = 'ACHTUNG: Vor „$label“ muss noch erledigt werden: ${open.join('; ')}. Fehlende Angaben mit meine_daten eintragen; '
              'was dort nicht steht, mit frage vom Nutzer holen.';
          if (++blanks >= 3) {
            return PilotOutcome('frage', 'Vor dem Absenden fehlt noch etwas: ${open.join('; ')}. Kannst du mir das nennen?', n);
          }
          continue;
        }
        onStep?.call(PilotStep(n, dd.thought, 'Frage dich vor „$label“', 'warte auf deine Bestätigung'));
        final raw = _raw(dd.target);
        final prior = clickedBefore?.call(raw) ?? '';
        var changed = const <String>[];
        String? target = dd.target;
        for (var round = 1; ; round++) {
          final facts = keyFacts(page);
          final agreed = consents(browser.lastElements);
          final seen = browser.seenFor(raw);
          final yes = await confirmSubmit!(
              label,
              '${prior.isEmpty ? '' : '$prior\n\n'}'
              '${changed.isEmpty ? '' : 'Seit deinem Ja hat sich die Seite geändert:\n${changed.take(5).map((f) => '• $f').join('\n')}\n\n'}'
              'Dein Auftrag: ${_cut(goal, 220)}\n\n'
              '${facts.isEmpty ? 'Bitte prüfe die Angaben im Browser.' : 'Auf der Seite steht jetzt:\n${facts.map((f) => '• $f').join('\n')}'}'
              '${agreed.isEmpty ? '' : '\n\nMit „$label“ stimmst du zu:\n${agreed.map((f) => '• $f').join('\n')}'}');
          if (!yes) {
            history.add('$n. $line → vom Nutzer NICHT freigegeben');
            return PilotOutcome('frage', 'Okay, ich habe „$label“ nicht geklickt. Was soll ich ändern – oder möchtest du es selbst abschließen?', n);
          }
          // Das Ja gilt für das, was dastand: vor dem Klick neu lesen und vergleichen
          final fresh = await _do({'action': 'read'}, ctx);
          if (fresh.startsWith('FEHLER:')) {
            target = null;
            break;
          }
          page = fresh;
          final now = browser.seenFor(raw);
          target = seen.again(now, target!);
          if (target == null) break;
          changed = seen.changes(now);
          if (changed.isEmpty) break;
          history.add('$n. Nach der Freigabe hat sich die Seite geändert: ${_cut(changed.join('; '), 200)}');
          if (round >= 3) {
            return PilotOutcome('frage', 'Ich habe „$label“ nicht geklickt: Die Seite ändert sich laufend (${_cut(changed.join('; '), 200)}). Bitte drück den Knopf selbst und schreib dann „weiter“.', n);
          }
        }
        if (target == null) {
          history.add('$n. $line → NICHT ausgeführt: „$label“ ist nach der Freigabe nicht mehr da');
          onStep?.call(PilotStep(n, dd.thought, line, 'nicht geklickt – die Seite hat sich inzwischen geändert', isError: true));
          hint = 'ACHTUNG: „$label“ ist nicht mehr da oder nicht mehr eindeutig. Lies die Seite neu und entscheide.';
          if (++blanks >= 3) return PilotOutcome('frage', 'Der Knopf „$label“ ist verschwunden, bevor ich klicken konnte. Magst du kurz im Browser nachsehen und dann „weiter“ schreiben?', n);
          continue;
        }
        args['target'] = target;
        history.add('$n. Nutzer hat „$label“ freigegeben – der Knopf wird jetzt EINMAL gedrückt. Bricht es hier ab: zuerst auf der Seite nachsehen, ob es geklappt hat');
        await beforeBinding?.call(raw);
        browser.approvedLabel = raw;
        bound = label;
        verified = false;
      }
      final elLabel = dd.target.isEmpty ? '' : _label('${args['target'] ?? dd.target}');
      final y0 = browser.lastScrollY;
      final res = await _do(args, ctx);
      final stuckScroll = dd.action == 'scroll' && browser.lastScrollY == y0;
      final note = res.split('\n').first;
      final failed = res.startsWith('FEHLER:') || note.startsWith('FEHLGESCHLAGEN') || note.contains('sind noch leer') ||
          note.contains('weder PLZ noch Ort') || note.startsWith('Kein Feld passt') || note.startsWith('Der Nutzer möchte hier keine');
      final noChange = res.startsWith('HINWEIS: Nach dem Klick') || res.startsWith('HINWEIS: „') || stuckScroll;
      // Leerlauf über verschiedene Elemente hinweg: mehrere Schritte hintereinander ohne jede Wirkung
      idle = (noChange || failed) ? idle + 1 : 0;
      if (dd.action == 'autofill' || dd.action == 'locate' || dd.action == 'login') {
        // danach wieder die bedienbaren Elemente (Nummern) zeigen
        page = '$note\n${await _do({'action': 'read'}, ctx)}';
      } else {
        page = res;
      }
      final short = failed
          ? 'FEHLGESCHLAGEN: ${_cut(note.replaceFirst(RegExp(r'^(FEHLER|FEHLGESCHLAGEN):\s*'), ''), 160)}'
          : noChange
              ? (stuckScroll ? 'keine Veränderung – die Seite ist dort schon am Ende; scrollen bringt nichts' : 'keine sichtbare Veränderung')
              : (dd.action == 'autofill' || dd.action == 'locate' || dd.action == 'login')
                  ? _cut(note, 160)
                  : _pageUrl(page).isNotEmpty && _pageUrl(page) != lastUrl
                      ? 'ok – neue Seite ${Uri.tryParse(_pageUrl(page))?.path ?? ''} (${_cut(_pageTitle(page), 50)})'
                      : (dd.action == 'click' ? 'ok – gleiche Seite, Inhalt hat sich geändert' : 'ok');
      if (_pageUrl(page).isNotEmpty) lastUrl = _pageUrl(page);
      history.add('$n. $line → $short');
      onStep?.call(PilotStep(n, dd.thought, line, short, args: {for (final e in args.entries) e.key: e.value}, isError: failed));
      // Leerlauf erkennen: derselbe Schritt ohne Wirkung – oder überhaupt derselbe Schritt direkt hintereinander
      final key = dd.action == 'scroll' ? 'scroll' : '${dd.action}|${dd.target.isEmpty ? '' : elLabel}|${dd.text}';
      final same = key == lastKey;
      lastKey = key;
      if (failed || noChange || same || dd.action == 'scroll') {
        final c = repeats[key] = (repeats[key] ?? 0) + 1;
        final scroll = dd.action == 'scroll' && !failed && !stuckScroll;
        if (c >= (scroll ? 3 : 1) && (failed || noChange || c >= 2)) {
          hint = scroll
              ? 'ACHTUNG: Du hast schon $c-mal gescrollt. Nimm jetzt ein Element der Seite – oder frage / uebergabe / fertig.'
              : 'ACHTUNG: „$line“ hat ${c == 1 ? 'nicht funktioniert' : 'schon $c-mal nicht funktioniert'} ($short). '
                  'Wähle jetzt einen ANDEREN Schritt – oder frage den Nutzer.';
        }
        if (c >= (scroll ? 6 : 3)) {
          final why = failed ? ' (${short.replaceFirst('FEHLGESCHLAGEN: ', '')})' : '';
          history.add('Belvin kam nicht weiter und hat den Nutzer gefragt.');
          return PilotOutcome('frage',
              'Ich komme hier nicht weiter: „$line“ klappt nicht$why. Kannst du mir sagen, wie es weitergehen soll – oder kurz im Browser nachhelfen und dann „weiter“ schreiben?', n);
        }
      } else {
        repeats.remove(key);
      }
      // Abwechselnd verschiedene Knöpfe ohne Wirkung: nach dem 2. warnen, nach dem 3. den Nutzer fragen
      if (idle == 2 && hint.isEmpty) {
        hint = 'ACHTUNG: Die letzten 2 Schritte hatten keine Wirkung. Klick nicht weiter herum: Lies den Text der Seite – '
            'steht dort, dass es keine freien Termine/Treffer gibt oder was fehlt? Dann sag das dem Nutzer (frage). Sonst scrollen oder zurueck.';
      }
      if (idle >= 3) {
        history.add('Belvin kam nicht weiter und hat den Nutzer gefragt.');
        return PilotOutcome('frage',
            'Ich komme auf dieser Seite nicht weiter: Die letzten $idle Schritte (zuletzt „$line“) haben nichts bewirkt. '
            'Möglicherweise gibt es dort gerade nichts zum Auswählen (z. B. keine freien Termine) oder die Buchung läuft über eine andere Seite. '
            'Kannst du kurz im Browser nachsehen und mir sagen, wie es weitergehen soll – oder „weiter“ schreiben, wenn du nachgeholfen hast?', n);
      }
    }
    return PilotOutcome('limit', '', n);
  }
}
