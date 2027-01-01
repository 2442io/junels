// Begleit-Modus: Belvin geht mit dem Nutzer gemeinsam durch eine Webseite (Amtsweg, Tickets, Buchung …).
// Plan mit Häkchen, jede Browser-Aktion sichtbar, Übergabe bei Anmeldung/Captcha/Zahlung,
// Warten & melden (Warteschlange), am Ende als Vorlage speicherbar.

import 'package:agent_engine/agent_engine.dart';

import '../data/models.dart';
import '../l10n.dart';
import 'browser_service.dart';

/// Möchte der Nutzer mit Belvin etwas auf einer Webseite erledigen?
bool wantsGuide(String input) {
  final t = input.toLowerCase();
  final url = RegExp(r'https?://\S+|\b[a-z0-9-]+\.(at|de|ch|com|org|net|eu|gv\.at|io)/\S*').hasMatch(t);
  final verb = RegExp(
          r'mach|durchführ|durchfuehr|erledig|beantrag|bestell|buch|hilf|begleit|gemeinsam|mit mir|zusammen|ausfüll|ausfuell|'
          r'anmeld|registrier|kauf|ticket|termin|warteschlange|schritt für schritt|führ mich|fuehr mich|amtsweg|antrag|formular|abschließ|abschliess')
      .hasMatch(t);
  return url && verb;
}

/// „/begleiten finde die besten TV …“: Begleiten ohne Seite und ohne Amtsweg, gesucht wird nur etwas.
bool isLooseSearch(String input) {
  final m = RegExp(r'^\s*/begleiten\s+(.+)$', caseSensitive: false, dotAll: true).firstMatch(input);
  if (m == null) return false;
  final t = m[1]!;
  if (firstUrl(t) != null || wantsGuide(t) || wantsAmtsweg(t)) return false;
  if (RegExp(r'antrag|formular|ausfüll|buch(e|en|ung)\b|reservier|anmeld|registrier|bestell|kündig|tickets?\b', caseSensitive: false).hasMatch(t)) return false;
  return RegExp(r'\b(beste[nrs]?|günstigste\w*|vergleich\w*|empfehl\w*|tests?\b|such\w*|recherchier\w*|finde)', caseSensitive: false).hasMatch(t);
}

/// Geht es um einen Amtsweg / eine Lebenslage (ohne konkrete Adresse)? → Skill „Begleiten“ (Infos aus offiziellen Quellen, dann Formular)
bool wantsAmtsweg(String input) {
  final t = input.toLowerCase();
  if (RegExp(r'https?://').hasMatch(t)) return false;
  final topic = RegExp(
      r'amtsweg|behörde|behoerde|magistrat|bezirksamt|meldezettel|wohnsitz|ummelden|umzug|übersiedl|ziehe .*\bum\b|'
      r'reisepass|personalausweis|staatsbürgerschaft|geburtsurkunde|heiratsurkunde|sterbeurkunde|parkpickerl|'
      r'familienbeihilfe|kinderbetreuungsgeld|familienbonus|pflegegeld|mindestsicherung|wohnbeihilfe|arbeitnehmerveranlagung|'
      r'führerschein|fuehrerschein|zulassung|ummeldung|abmeldung|anmeldebescheinigung|e-card|id austria|handysignatur|'
      r'lebenslage|todesfall|erbschaft|verlassenschaft|eheschließung|standesamt|gewerbe anmelden|hundeabgabe|wahlkarte',
      caseSensitive: false);
  final ask = RegExp(r'\b(wie|was|wo|welche|brauch|muss|kann ich|beantrag|antrag|anmeld|ummeld|verläng|verlaeng|hilf|unterlagen|kosten|frist)',
      caseSensitive: false);
  return topic.hasMatch(t) && ask.hasMatch(t);
}

/// Erste Adresse in einem Text.
String? firstUrl(String text) {
  final m = RegExp(r'https?://[^\s)>\]]+').firstMatch(text);
  return m?.group(0)?.replaceAll(RegExp(r'[.,;:!?]+$'), '');
}

class GuideStep {
  GuideStep(this.text, {this.you = false, this.status = 'offen', this.proof = '', this.unsure = false});
  String text;
  bool you; // macht der Nutzer selbst (Anmelden, Zahlen …)
  String status; // offen | aktiv | erledigt

  /// Woran man es sieht: Text, der wirklich auf der Seite stand
  String proof;

  /// Als erledigt gemeldet, aber ohne Beleg auf der Seite
  bool unsure;

  Map<String, Object> toJson() => {'t': text, if (you) 'du': true, 's': status, if (proof.isNotEmpty) 'b': proof, if (unsure) 'u': true};
  factory GuideStep.fromJson(Map<String, dynamic> j) =>
      GuideStep('${j['t'] ?? ''}', you: j['du'] == true, status: '${j['s'] ?? 'offen'}', proof: '${j['b'] ?? ''}', unsure: j['u'] == true);
}

/// Zustand einer Begleitung (liegt am Chat).
class Guide {
  Guide({required this.goal, required this.url, List<GuideStep>? steps, List<String>? history, this.state = 'aktiv', this.note = '', this.asked = false})
      : steps = steps ?? [],
        history = history ?? [];
  String goal;
  String url;
  final List<GuideStep> steps;

  /// Verlauf des Web-Piloten (was Belvin getan hat, was der Nutzer gesagt hat) – das Gedächtnis über mehrere Nachrichten
  final List<String> history;

  /// Protokoll für den Bericht: jeder Schritt mit Begründung und Ergebnis ({n, was, warum, ergebnis, art})
  final List<Map<String, String>> log = [];
  /// Verbindlich gedrückte Knöpfe (Aufschrift, wann) – vor dem Klick gespeichert, damit nichts doppelt ausgelöst wird
  final List<(String, String)> pressed = [];
  String state; // aktiv | fertig
  String note; // z. B. Ergebnis der Beobachtung
  bool asked; // Modell-Frage (Cloud) schon gestellt

  bool get active => state == 'aktiv';
  int get current => steps.indexWhere((s) => s.status == 'aktiv');
  int get done => steps.where((s) => s.status == 'erledigt').length;

  Map<String, dynamic> toJson() => {
        'goal': goal,
        'url': url,
        'steps': [for (final s in steps) s.toJson()],
        'state': state,
        if (note.isNotEmpty) 'note': note,
        if (asked) 'asked': true,
        if (history.isNotEmpty) 'hist': history.length > 60 ? history.sublist(history.length - 60) : history,
        if (pressed.isNotEmpty) 'press': [for (final p in pressed) [p.$1, p.$2]],
        if (log.isNotEmpty) 'log': log.length > 120 ? log.sublist(log.length - 120) : log,
      };

  factory Guide.fromJson(Map<String, dynamic> j) => Guide(
        goal: '${j['goal'] ?? ''}',
        url: '${j['url'] ?? ''}',
        steps: [for (final s in (j['steps'] as List? ?? const [])) GuideStep.fromJson((s as Map).cast())],
        state: '${j['state'] ?? 'aktiv'}',
        note: '${j['note'] ?? ''}',
        asked: j['asked'] == true,
        history: [for (final h in (j['hist'] as List? ?? const [])) '$h'],
      )
        ..log.addAll([for (final x in (j['log'] as List? ?? const [])) if (x is Map) x.map((k, v) => MapEntry('$k', '$v'))])
        ..pressed.addAll([for (final p in (j['press'] as List? ?? const [])) if (p is List && p.length == 2) ('${p[0]}', '${p[1]}')]);

  /// Zu Ende, aber die Seite hat den Abschluss nicht bestätigt
  bool get unconfirmed => !active && steps.isNotEmpty && steps.last.unsure;

  static Guide? of(Conversation? c) => c?.guide == null ? null : Guide.fromJson(c!.guide!);

  /// Plan aus Zeilen („1. Urkundenart wählen“, „Anmelden (du)“).
  void setPlan(String lines) {
    final list = [
      for (final l in lines.split(RegExp(r'\n|;|\|')))
        if (l.trim().replaceAll(RegExp(r'^\s*(\d+[.)]|[-*•])\s*'), '').isNotEmpty) l.trim().replaceAll(RegExp(r'^\s*(\d+[.)]|[-*•])\s*'), ''),
    ];
    if (list.isEmpty) return;
    steps
      ..clear()
      ..addAll([
        for (final l in list.take(12))
          GuideStep(
            l.replaceAll(RegExp(r'\s*\((du|nutzer|selbst|user)\)\s*', caseSensitive: false), ' ').trim(),
            you: RegExp(r'\((du|nutzer|selbst|user)\)', caseSensitive: false).hasMatch(l) ||
                RegExp(r'anmeld|login|einlogg|bezahl|zahlung|unterschr|signatur|captcha|id austria', caseSensitive: false).hasMatch(l),
          ),
      ]);
    steps.first.status = 'aktiv';
  }

  /// Schritt nr (1-basiert) erledigt → nächster wird aktiv. [proof] = Beleg; ohne gilt er als nicht bestätigt.
  /// Übersprungene Schritte davor bekommen keinen fremden Beleg.
  void complete(int nr, {String proof = ''}) {
    if (nr < 1 || nr > steps.length) return;
    for (var i = 0; i < nr; i++) {
      final s = steps[i];
      if (s.status == 'erledigt') continue;
      s.status = 'erledigt';
      if (i == nr - 1 && proof.isNotEmpty) s.proof = proof;
      s.unsure = s.proof.isEmpty;
    }
    if (nr < steps.length) {
      steps[nr].status = 'aktiv';
    } else {
      state = 'fertig';
    }
  }

  void activate(int nr) {
    if (nr < 1 || nr > steps.length) return;
    for (final s in steps) {
      if (s.status == 'aktiv') s.status = 'offen';
    }
    steps[nr - 1].status = 'aktiv';
  }

  /// Kurzfassung für das Modell (jede Runde).
  String brief() {
    final b = StringBuffer('[BEGLEITUNG aktiv] Ziel: $goal\nStartseite: $url\nPlan:\n');
    for (var i = 0; i < steps.length; i++) {
      final s = steps[i];
      final mark = switch (s.status) { 'erledigt' => '✓', 'aktiv' => '▶', _ => '○' };
      b.writeln('$mark ${i + 1}. ${s.text}${s.you ? ' (macht der Nutzer)' : ''}${s.unsure ? ' – NICHT bestätigt' : ''}');
    }
    if (note.isNotEmpty) b.writeln('Hinweis: $note');
    b.write('Arbeite am Schritt mit ▶ SELBST: Seite lesen (browser read) und handeln – Knöpfe, Links, Kacheln und „Fenster“ '
        'klickst du selbst (browser click), statt sie dem Nutzer zu beschreiben. Hat ein Klick nichts bewirkt, nimm ein anderes Element. '
        'FORMULAR auf der Seite: begleiten aktion formular (liest alle Felder F1, F2 …, trägt „Meine Daten“ – Name, Adresse, E-Mail, '
        'Telefon – automatisch ein). Diese Angaben NIE beim Nutzer erfragen. Erkläre nur die noch offenen Felder in einfachen Worten '
        '(was gemeint ist, wo man die Angabe findet). Frag höchstens 3 Angaben auf einmal '
        'und trag sie mit browser type/select/check (target = F-Nummer) ein. Wahlmöglichkeiten (Filiale, Leistung, Termin) '
        'wählst du passend zum Ziel selbst; frag nur, wenn das Ziel dazu nichts sagt. 🔒-Felder (SV-Nummer, Passnummer, IBAN, Passwort) '
        'trägt der Nutzer selbst ein: begleiten aktion zeigen (nr = F-Nummer, text = Erklärung). Vor dem Absenden: begleiten aktion pruefen. '
        'Ist ein Schritt geschafft: begleiten aktion schritt (nr, text = wörtlicher Text der Seite, an dem man es sieht). Anmeldung, Captcha, Zahlung, Unterschrift: begleiten aktion uebergabe. '
        'Warteschlange/auf etwas warten: begleiten aktion warten. Antworte knapp: was du getan hast und was als Nächstes kommt.');
    return b.toString();
  }

  /// Wiederverwendbarer Leitfaden (Prompt-Vorlage).
  String asTemplate() {
    final b = StringBuffer('Begleite mich Schritt für Schritt: $goal\nStartseite: $url\n');
    if (steps.isNotEmpty) {
      b.writeln('Bewährter Ablauf:');
      for (var i = 0; i < steps.length; i++) {
        b.writeln('${i + 1}. ${steps[i].text}${steps[i].you ? ' (du)' : ''}');
      }
    }
    b.write('Öffne die Seite im Browser (Werkzeug begleiten, aktion start) und führe mich durch – Anmeldung und Zahlung mache ich selbst.');
    return b.toString();
  }
}

/// Werkzeug „begleiten“: Plan führen, übergeben, warten, als Vorlage speichern.
class GuideTool extends AgentTool {
  GuideTool({
    required this.conversation,
    required this.save,
    required this.browser,
    required this.service,
    required this.notify,
    required this.saveTemplate,
  });

  final Conversation? Function() conversation;
  final Future<void> Function(Conversation c) save;
  final BrowserTool browser;
  final BrowserService service;
  final Future<void> Function(String title, String body, String? conversationId) notify;
  final Future<void> Function(String title, String text) saveTemplate;

  @override
  String get name => 'begleiten';
  @override
  String get title => 'Begleiten (gemeinsam durch Webseiten)';
  @override
  String get keywords => 'begleiten gemeinsam amtsweg antrag formular beantragen bestellen ticket termin warteschlange schritt für schritt';
  @override
  bool get requiresNetwork => true;
  @override
  String get description =>
      'Führt den Nutzer gemeinsam durch eine Webseite (Amtsweg, Antrag, Tickets, Buchung, Kauf). aktion: '
      '"start" (url, ziel) öffnet die Seite im Browser, den der Nutzer sieht; '
      '"plan" (schritte = 3–8 kurze Schritte, je Zeile, Schritte des Nutzers mit „(du)“: Anmelden, Zahlen, Unterschreiben); '
      '"formular" liest das Formular der Seite (Felder F1 …, Pflicht, Hinweise, ausgefüllt ja/nein); '
      '"zeigen" (nr = F-Nummer, text = Erklärung) hebt ein Feld für den Nutzer hervor; '
      '"pruefen" zeigt vor dem Absenden offene Pflichtfelder und Fehlermeldungen; '
      '"schritt" (nr = geschaffter Schritt, text = wörtlicher Text der Seite als Beleg, z. B. „Buchungsnummer AB123“); '
      '"uebergabe" (text = was der Nutzer selbst tun soll: Anmeldung/ID Austria, Captcha, '
      'Zahlung) – wartet, bis er „Weiter“ tippt; "warten" (text = Wort, auf das gewartet wird, leer = Warteschlange) beobachtet '
      'die Seite und benachrichtigt; "fertig" (text = wörtlicher Text der Seite, der den Abschluss zeigt); '
      '"vorlage" (text = Name) speichert den Ablauf. Die Seite bedienst du mit dem Werkzeug browser. '
      'Nie Passwörter, Ausweis- oder Zahlungsdaten eintippen; vor dem Absenden fragt Belvin nach.';
  @override
  List<ToolParam> get params => const [
        ToolParam('aktion', ParamType.enumeration, 'Was tun',
            values: ['start', 'plan', 'formular', 'zeigen', 'pruefen', 'schritt', 'uebergabe', 'warten', 'fertig', 'vorlage']),
        ToolParam('url', ParamType.string, 'Adresse (bei start, sonst "")'),
        ToolParam('ziel', ParamType.string, 'Was der Nutzer erreichen will (bei start, sonst "")'),
        ToolParam('schritte', ParamType.string, 'Plan: ein Schritt pro Zeile (bei plan, sonst "")'),
        ToolParam('nr', ParamType.string, 'Nummer des geschafften Schritts (bei schritt) bzw. Feld F-Nummer (bei zeigen), sonst ""'),
        ToolParam('text', ParamType.string, 'Beleg von der Seite (bei schritt/fertig), Hinweis für den Nutzer, Wartebedingung oder Name (sonst "")'),
      ];

  /// Schon einmal ohne Beleg abgelehnt (Chat|Schritt): beim zweiten Mal geht es weiter, aber als „nicht bestätigt“.
  final Set<String> _refused = {};

  static const _unconfirmed = 'Die Schritte sind durch, aber die Seite zeigt KEINE Bestätigung. Sag dem Nutzer genau das: Du weißt nicht sicher, ob es geklappt hat, '
      'und woran er es erkennt (Bestätigungsmail, „Meine Buchungen“). Behaupte nicht, dass es erledigt ist, und wiederhol das Absenden nicht.';

  static String _noProof(String what, String quote) => '$what ist NOCH NICHT abgehakt: '
      '${quote.isEmpty ? 'Der Beleg fehlt.' : '„$quote“ steht so nicht auf der Seite oder ist nur die Aufschrift eines Knopfs.'} '
      'Lies die Seite (browser read) und ruf es noch einmal auf, mit text = wörtlicher Text der Seite, an dem man es sieht. '
      'Zeigt die Seite nichts dergleichen, ist der Schritt noch offen: Mach ihn zuerst.';

  /// Beleg prüfen: Der genannte Text muss wirklich auf der Seite stehen. Beim letzten Schritt zählt auch, was die Seite selbst bestätigt.
  Future<String> _proof(ToolContext ctx, String quote, {required bool last}) async {
    try {
      await browser.run({'action': 'read', 'target': '', 'text': ''}, ctx);
    } catch (_) {
      return '';
    }
    final page = browser.pageText;
    if (last) {
      final own = confirmationOn(page);
      if (own.isNotEmpty) return own;
    }
    if (proofOnPage(page, quote, notJust: browser.pageButtons)) return quote.length > 160 ? '${quote.substring(0, 160)}…' : quote;
    // Formularschritte: ausgefüllt ist belegt, wenn kein Pflichtfeld offen und nichts fehlerhaft ist
    if (!last && browser.openIssues.isEmpty && browser.lastElements.any((e) => (e['kind'] == 'input' || e['kind'] == 'select') && e['search'] != 1 && e['req'] == 1 && e['filled'] == 1)) {
      return tr('alle Pflichtfelder ausgefüllt');
    }
    return '';
  }

  Future<void> _store(Conversation c, Guide g) async {
    c.guide = g.toJson();
    await save(c);
  }

  /// Nach dem Öffnen: Formular gleich lesen, Fehlerseite/Anmeldung erkennen, Plan aus den Formular-Abschnitten.
  Future<String> _afterOpen(Conversation c, Guide g, String page, ToolContext ctx) async {
    final low = page.toLowerCase();
    // Seite sagt, dass der Link so nicht geht (z. B. Formularserver ohne konkretes Formular, abgelaufene Sitzung)
    final broken = RegExp(r'nur unter angabe eines konkreten formular|seite (wurde )?nicht gefunden|\b404\b|sitzung (ist )?abgelaufen|'
            r'nicht mehr gültig|ungültige(r|s)? (link|aufruf|anfrage)|ein fehler ist aufgetreten|zugriff verweigert')
        .hasMatch(low);
    if (broken) {
      g.setPlan('Passendes Formular finden\nAngaben sammeln\nFormular ausfüllen\nPrüfen & absenden (du bestätigst)');
      await _store(c, g);
      final hasGoal = !g.goal.startsWith('Vorgang auf');
      return 'Seite geöffnet, aber sie zeigt KEIN Formular, sondern einen Fehler/Hinweis:\n$page\n\n'
          '${hasGoal ? 'SO WEITER: Das Ziel ist „${g.goal}“. Such das passende Online-Formular selbst (site_search auf wien.gv.at bzw. '
              'oesterreich.gv.at, oder browser search), öffne es mit browser open und lies es mit begleiten aktion formular. '
              'Frag den Nutzer nur, wenn es mehrere passende Formulare gibt.' : 'SO WEITER: Sag in EINEM Satz, dass dieser Link kein bestimmtes '
              'Formular öffnet (zitiere kurz die Meldung), und frag, was der Nutzer erledigen will – mit 3 konkreten Beispielen '
              '(z. B. Meldezettel, Parkpickerl, Hundeabgabe). Keine Pläne oder Listen, keine Werkzeugnamen im Text.'}';
    }
    // Anmeldung nötig (ID Austria, Mein Wien …): an den Nutzer übergeben
    if (RegExp(r'id austria|handy-?signatur|mit (ihrer|deiner) id|anmelden|einloggen|login').hasMatch(low) &&
        RegExp(r'passwort|password|anmelden mit|login mit|id austria').hasMatch(low) &&
        !RegExp(r'formular|antrag').hasMatch(low.length > 2000 ? low.substring(0, 2000) : low)) {
      g.setPlan('Anmelden (du)\nAngaben sammeln\nFormular ausfüllen\nPrüfen & absenden (du bestätigst)');
      await _store(c, g);
      return 'Seite geöffnet – sie verlangt eine Anmeldung:\n$page\n\n'
          'SO WEITER: Ruf begleiten aktion uebergabe auf (text: „Bitte melde dich an, z. B. mit ID Austria – danach mache ich weiter.“).';
    }
    var (form, fields) = await _readForm(ctx);
    const went = '';
    const loggedIn = false;
    if (fields.length >= 2) {
      final filled = await _autofill(ctx);
      if (filled.isNotEmpty) (form, fields) = await _readForm(ctx, note: filled);
      final sections = <String>[];
      for (final f in fields) {
        final sec = '${f['section'] ?? ''}'.trim();
        if (sec.isNotEmpty && !sections.contains(sec) && sections.length < 5) sections.add(sec);
      }
      g.setPlan([
        if (sections.isEmpty) 'Angaben eintragen' else for (final x in sections) x,
        if ((browser.lastForm?['step'] ?? '').toString().isNotEmpty) 'Weiter zum nächsten Formularschritt',
        'Prüfen & absenden (du bestätigst)',
      ].join('\n'));
      final open = fields.where((x) => x['required'] == true && x['filled'] != true).length;
      g.note = 'Formular: ${fields.length} Felder, $open Pflichtfelder offen';
      await _store(c, g);
      return 'Begleitung gestartet – der Nutzer sieht das Formular im Browser.\n$went$form\n\n'
          'SO WEITER (keine Pläne, keine Werkzeugnamen im Text): Was aus „Meine Daten“ passt, ist schon eingetragen – NICHT danach '
          'fragen. Auswahlfelder (Filiale, Leistung, Datum/Uhrzeit …) wählst du passend zum Ziel „${g.goal}“ selbst aus. '
          'Sag in 1 Satz, was du schon erledigt hast, und frag dann NUR die Pflichtangaben, die wirklich noch offen sind '
          '(höchstens 3, je mit kurzer Erklärung). Ist nichts mehr offen: begleiten aktion pruefen.';
    }
    if (!loggedIn) {
      g.setPlan('Zum Formular finden\nAngaben sammeln\nFormular ausfüllen\nPrüfen & absenden (du bestätigst)');
      await _store(c, g);
    }
    return 'Begleitung gestartet – der Nutzer sieht die Seite im Browser.\n$went$page\n\n'
        'SO WEITER: Hier ist noch kein Formular. Handle SELBST: klick den Knopf/Link/die Kachel, die zum Ziel „${g.goal}“ führt '
        '(z. B. „Termin buchen“, „Online-Antrag“, eine Filiale/Leistung, ein „Fenster“-Element = eingebettete Buchung) mit browser click; '
        'gibt es eine Orts-/Filialsuche: browser locate (nimmt PLZ/Ort aus „Meine Daten“); scroll, wenn nichts passt, und lies danach begleiten aktion formular. Beschreib dem Nutzer nicht, was du siehst – tu es. '
        'Frag nur, wenn es mehrere gleich gute Wege gibt. Keine Pläne oder Werkzeugnamen im Text.';
  }

  Future<(String, List<Map>)> _readForm(ToolContext ctx, {String note = ''}) async {
    String form;
    try {
      form = await browser.run({'action': 'form', 'target': '', 'text': ''}, ctx);
    } catch (_) {
      form = '';
    }
    return ('${note.isEmpty ? '' : '$note\n'}$form', ((browser.lastForm?['fields'] as List?) ?? const []).cast<Map>());
  }

  /// „Meine Daten“ eintragen, bevor der Nutzer gefragt wird. Liefert einen kurzen Hinweis fürs Modell (leer = nichts getan).
  Future<String> _autofill(ToolContext ctx) async {
    try {
      final r = await browser.run({'action': 'autofill', 'target': '', 'text': ''}, ctx);
      if (r.startsWith('„Meine Daten“ sind noch leer')) {
        return 'Hinweis: „Meine Daten“ sind leer – sag dem Nutzer am Ende in einem Satz, dass er sie unter Einstellungen → Meine Daten '
            'einmal hinterlegen kann, dann füllt Belvin das künftig selbst aus.';
      }
      final first = r.split('\n').first;
      return first.startsWith('Aus „Meine Daten“') ? first : '';
    } catch (_) {
      return '';
    }
  }

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final c = conversation();
    if (c == null) throw ToolException('Begleiten geht nur in einem Chat');
    final action = '${args['aktion'] ?? 'start'}'.trim().toLowerCase();
    final text = '${args['text'] ?? ''}'.trim();
    var g = Guide.of(c);

    if (action == 'start') {
      final url = '${args['url'] ?? ''}'.trim().isNotEmpty ? '${args['url']}'.trim() : (firstUrl(ctx.userRequest) ?? g?.url ?? '');
      if (url.isEmpty) throw ToolException('url fehlt – frag den Nutzer nach der Adresse');
      // schon offen (z. B. von der App gestartet): nicht neu laden, Stand melden
      if (g != null && g.active && g.url == url && (browser.lastForm != null || browser.lastElements.isNotEmpty)) {
        return 'Begleitung läuft bereits, die Seite ist offen – NICHT neu starten.\n${g.brief()}\n'
            '${await browser.run({'action': 'read', 'target': '', 'text': ''}, ctx)}';
      }
      final goal = '${args['ziel'] ?? ''}'.trim().isNotEmpty
          ? '${args['ziel']}'.trim()
          : ctx.userRequest
              .replaceAll(RegExp(r'https?://\S+'), '')
              .replaceFirst(RegExp(r'^\s*/[a-z0-9äöüß-]+', caseSensitive: false), '')
              .replaceAll(RegExp(r'\b(hilf mir|bitte|begleite mich|mit dem formular|dabei)\b', caseSensitive: false), '')
              .trim();
      g = Guide(goal: goal.isEmpty ? 'Vorgang auf ${Uri.tryParse(url)?.host ?? url}' : goal, url: url, asked: g?.asked ?? false)
        ..setPlan('Seite verstehen und Ablauf klären\nAngaben sammeln\nFormular ausfüllen\nPrüfen & absenden (du bestätigst)');
      await _store(c, g);
      service.stopWatch();
      final page = await browser.run({'action': 'open', 'target': url, 'text': ''}, ctx);
      return _afterOpen(c, g, page, ctx);
    }
    if (g == null) throw ToolException('Noch keine Begleitung – zuerst aktion start mit der Adresse');

    switch (action) {
      case 'formular':
        var (form, fields) = await _readForm(ctx);
        if (fields.length >= 2) {
          final filled = await _autofill(ctx);
          if (filled.isNotEmpty) (form, fields) = await _readForm(ctx, note: filled);
        }
        final open = fields.where((x) => x['required'] == true && x['filled'] != true).length;
        g.note = fields.isEmpty ? '' : 'Formular: ${fields.length} Felder, $open Pflichtfelder offen';
        await _store(c, g);
        if (fields.isEmpty) {
          return '$form\nAuf dieser Seite ist kein Formular. Lies die Seite (browser read) und klick selbst zum Formular '
              '(Knopf, Kachel oder „Fenster“-Element) – nicht dem Nutzer beschreiben.';
        }
        return '$form\n\nSO WEITER: Was aus „Meine Daten“ passt, ist schon eingetragen – nicht danach fragen. Sag in 1–2 Sätzen, '
            'worum es geht, und frag dann nur die noch offenen Pflichtangaben (höchstens 3, mit kurzer Erklärung). '
            '🔒-Felder nicht erfragen – mit begleiten aktion zeigen hervorheben, der Nutzer tippt selbst.';
      case 'zeigen':
        final nr = '${args['nr'] ?? ''}'.trim().isNotEmpty ? '${args['nr']}'.trim() : text;
        if (nr.isEmpty) throw ToolException('nr (Feld, z. B. F3) fehlt');
        return browser.run({'action': 'mark', 'target': nr.toUpperCase().startsWith('F') ? nr : 'F$nr', 'text': text == nr ? '' : text}, ctx);
      case 'pruefen':
        final form = await browser.run({'action': 'form', 'target': '', 'text': ''}, ctx);
        final f = browser.lastForm;
        final fields = ((f?['fields'] as List?) ?? const []).cast<Map>();
        final missing = [for (final x in fields) if (x['required'] == true && x['filled'] != true) '${x['id']} ${x['label']}'];
        final bad = [for (final x in fields) if (x['invalid'] == true) '${x['id']} ${x['label']}'];
        final errs = ((f?['errors'] as List?) ?? const []);
        if (missing.isEmpty && bad.isEmpty && errs.isEmpty) {
          return '$form\n\nALLES AUSGEFÜLLT. Fass für den Nutzer in 2–3 Sätzen zusammen, was eingetragen wurde (ohne 🔒-Angaben), '
              'erinnere an Beilagen/Unterschrift und frag, ob abgeschickt werden soll. Den Absende-Knopf klickst du erst nach seinem Ja '
              '(Belvin fragt zusätzlich nach).';
        }
        return '$form\n\nNOCH NICHT FERTIG: ${missing.isEmpty ? '' : 'offene Pflichtfelder: ${missing.join(', ')}. '}'
            '${bad.isEmpty ? '' : 'fehlerhaft: ${bad.join(', ')}. '}${errs.isEmpty ? '' : 'Meldungen: ${errs.join(' · ')}. '}'
            'Erklär dem Nutzer kurz, was fehlt bzw. falsch ist und wie es richtig geht (z. B. Datumsformat TT.MM.JJJJ).';
      case 'plan':
        final lines = '${args['schritte'] ?? ''}'.trim().isNotEmpty ? '${args['schritte']}' : text;
        if (lines.trim().isEmpty) throw ToolException('schritte fehlen (ein Schritt pro Zeile)');
        g.setPlan(lines);
        await _store(c, g);
        return 'Plan gespeichert (der Nutzer sieht ihn als Liste):\n${g.brief()}';
      case 'schritt':
        final nr = int.tryParse('${args['nr'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '')) ?? (g.current + 1);
        if (nr < 1 || nr > g.steps.length) throw ToolException('Schritt $nr gibt es nicht (1 bis ${g.steps.length})');
        final last = nr == g.steps.length;
        final proof = await _proof(ctx, text, last: last);
        if (proof.isEmpty && g.steps[nr - 1].proof.isEmpty && _refused.add('${c.id}|$nr|${g.steps[nr - 1].text}')) return _noProof('Schritt $nr', text);
        g.complete(nr, proof: proof);
        await _store(c, g);
        if (g.unconfirmed) return _unconfirmed;
        if (!g.active) return 'Alle Schritte erledigt. Sag dem Nutzer, dass es geschafft ist, und biete an, den Ablauf als Vorlage zu speichern.';
        return '${g.steps[nr - 1].unsure ? 'Schritt $nr ist weitergezählt, steht aber beim Nutzer als „nicht bestätigt“.' : 'Schritt $nr erledigt – Beleg: „${g.steps[nr - 1].proof}“.'}\n${g.brief()}';
      case 'uebergabe':
        final msg = text.isEmpty ? 'Bitte erledige diesen Schritt selbst im Browser und tippe dann auf „Weiter“.' : text;
        final ok = await service.handOver('🙋 $msg');
        final page = await browser.run({'action': 'read', 'target': '', 'text': ''}, ctx);
        // Was du selbst erledigst und mit „Weiter“ bestätigst, ist belegt – durch dich
        if (ok && g.current >= 0 && g.steps[g.current].you) {
          g.steps[g.current].proof = tr('von dir bestätigt');
          await _store(c, g);
        }
        return ok
            ? 'Der Nutzer hat übernommen und „Weiter“ getippt. Aktuelle Seite:\n$page\nPrüfe, ob der Schritt geklappt hat (dann begleiten aktion schritt), und mach weiter.'
            : 'Der Nutzer hat abgebrochen bzw. nicht reagiert. Frag kurz, wie es weitergehen soll.';
      case 'warten':
        final convId = c.id;
        service.startWatch(
          until: text,
          everySeconds: text.isEmpty ? 20 : 45,
          onHit: (msg) async {
            final cur = Guide.of(c);
            if (cur != null) {
              cur.note = '$msg (${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')})';
              await _store(c, cur);
            }
            await notify('Belvin: ${g!.goal.length > 40 ? '${g.goal.substring(0, 40)}…' : g.goal}', msg, convId);
          },
        );
        g.note = text.isEmpty ? 'Belvin beobachtet die Warteschlange.' : 'Belvin wartet auf „$text“.';
        await _store(c, g);
        ctx.answerNow = true;
        return 'Beobachtung läuft (${text.isEmpty ? 'Warteschlange/Änderung' : '„$text“'}). Der Nutzer bekommt eine Benachrichtigung, '
            'sobald es so weit ist – Belvin muss dafür geöffnet bleiben (darf im Hintergrund sein). Sag ihm das kurz.';
      case 'fertig':
        final proof = await _proof(ctx, text, last: true);
        if (proof.isEmpty && _refused.add('${c.id}|fertig|${g.goal}')) return _noProof('Der Abschluss', text);
        if (g.steps.isEmpty) g.steps.add(GuideStep(g.goal));
        final sure = g.steps.last.status == 'erledigt' && !g.steps.last.unsure;
        g.complete(g.steps.length, proof: proof);
        if (proof.isNotEmpty && !sure) {
          g.steps.last
            ..proof = proof
            ..unsure = false;
        }
        g.state = 'fertig';
        service.stopWatch();
        await _store(c, g);
        if (g.unconfirmed) return _unconfirmed;
        return 'Begleitung abgeschlossen. Fasse in 1–2 Sätzen zusammen und biete an, den Ablauf als Vorlage zu speichern.';
      case 'vorlage':
        final name = text.isEmpty ? g.goal : text;
        await saveTemplate(name.length > 60 ? '${name.substring(0, 60)}…' : name, g.asTemplate());
        return 'Als Vorlage „$name“ gespeichert (Vorlagen im Eingabefeld). Sag es dem Nutzer kurz.';
      default:
        throw ToolException('Unbekannte aktion „$action“');
    }
  }
}
