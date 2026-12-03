// Begleit-Modus: Junels geht mit dem Nutzer gemeinsam durch eine Webseite (Amtsweg, Tickets, Buchung …).
// Plan mit Häkchen, jede Browser-Aktion sichtbar, Übergabe bei Anmeldung/Captcha/Zahlung,
// Warten & melden (Warteschlange), am Ende als Vorlage speicherbar.

import 'package:agent_engine/agent_engine.dart';

import '../data/models.dart';
import 'browser_service.dart';

/// Möchte der Nutzer mit Junels etwas auf einer Webseite erledigen?
bool wantsGuide(String input) {
  final t = input.toLowerCase();
  final url = RegExp(r'https?://\S+|\b[a-z0-9-]+\.(at|de|ch|com|org|net|eu|gv\.at|io)/\S*').hasMatch(t);
  final verb = RegExp(
          r'mach|durchführ|durchfuehr|erledig|beantrag|bestell|buch|hilf|begleit|gemeinsam|mit mir|zusammen|ausfüll|ausfuell|'
          r'anmeld|registrier|kauf|ticket|termin|warteschlange|schritt für schritt|führ mich|fuehr mich|amtsweg|antrag|formular|abschließ|abschliess')
      .hasMatch(t);
  return url && verb;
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
  GuideStep(this.text, {this.you = false, this.status = 'offen'});
  String text;
  bool you; // macht der Nutzer selbst (Anmelden, Zahlen …)
  String status; // offen | aktiv | erledigt

  Map<String, Object> toJson() => {'t': text, if (you) 'du': true, 's': status};
  factory GuideStep.fromJson(Map<String, dynamic> j) =>
      GuideStep('${j['t'] ?? ''}', you: j['du'] == true, status: '${j['s'] ?? 'offen'}');
}

/// Zustand einer Begleitung (liegt am Chat).
class Guide {
  Guide({required this.goal, required this.url, List<GuideStep>? steps, this.state = 'aktiv', this.note = '', this.asked = false})
      : steps = steps ?? [];
  String goal;
  String url;
  final List<GuideStep> steps;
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
      };

  factory Guide.fromJson(Map<String, dynamic> j) => Guide(
        goal: '${j['goal'] ?? ''}',
        url: '${j['url'] ?? ''}',
        steps: [for (final s in (j['steps'] as List? ?? const [])) GuideStep.fromJson((s as Map).cast())],
        state: '${j['state'] ?? 'aktiv'}',
        note: '${j['note'] ?? ''}',
        asked: j['asked'] == true,
      );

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

  /// Schritt nr (1-basiert) erledigt → nächster wird aktiv.
  void complete(int nr) {
    if (nr < 1 || nr > steps.length) return;
    for (var i = 0; i < nr; i++) {
      steps[i].status = 'erledigt';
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
      b.writeln('$mark ${i + 1}. ${s.text}${s.you ? ' (macht der Nutzer)' : ''}');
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
        'Ist ein Schritt geschafft: begleiten aktion schritt (nr). Anmeldung, Captcha, Zahlung, Unterschrift: begleiten aktion uebergabe. '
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
      '"schritt" (nr = geschaffter Schritt); "uebergabe" (text = was der Nutzer selbst tun soll: Anmeldung/ID Austria, Captcha, '
      'Zahlung) – wartet, bis er „Weiter“ tippt; "warten" (text = Wort, auf das gewartet wird, leer = Warteschlange) beobachtet '
      'die Seite und benachrichtigt; "fertig"; "vorlage" (text = Name) speichert den Ablauf. Die Seite bedienst du mit dem Werkzeug browser. '
      'Nie Passwörter, Ausweis- oder Zahlungsdaten eintippen; vor dem Absenden fragt Junels nach.';
  @override
  List<ToolParam> get params => const [
        ToolParam('aktion', ParamType.enumeration, 'Was tun',
            values: ['start', 'plan', 'formular', 'zeigen', 'pruefen', 'schritt', 'uebergabe', 'warten', 'fertig', 'vorlage']),
        ToolParam('url', ParamType.string, 'Adresse (bei start, sonst "")'),
        ToolParam('ziel', ParamType.string, 'Was der Nutzer erreichen will (bei start, sonst "")'),
        ToolParam('schritte', ParamType.string, 'Plan: ein Schritt pro Zeile (bei plan, sonst "")'),
        ToolParam('nr', ParamType.string, 'Nummer des geschafften Schritts (bei schritt) bzw. Feld F-Nummer (bei zeigen), sonst ""'),
        ToolParam('text', ParamType.string, 'Hinweis für den Nutzer, Wartebedingung oder Name (sonst "")'),
      ];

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
    // Formular gleich lesen – sonst selbst den Weg dorthin suchen (Buchungs-Knopf, eingebettetes Fenster)
    var (form, fields) = await _readForm(ctx);
    final path = <String>[];
    _tried.clear();
    _located = false;
    for (var hop = 0; fields.length < 2 && hop < 6; hop++) {
      final label = await _stepTowardsForm(g, ctx);
      if (label == null) break;
      if (label.isNotEmpty) path.add(label);
      (form, fields) = await _readForm(ctx);
    }
    if (path.isNotEmpty) page = await browser.run({'action': 'read', 'target': '', 'text': ''}, ctx);
    var went = path.isEmpty ? '' : 'Junels hat selbst erledigt: ${path.map((x) => '„$x“').join(' → ')}.\n';
    // Unterwegs kommt eine Anmeldung (Kundenkonto): gleich an den Nutzer übergeben, danach weitermachen
    var loggedIn = false;
    if (fields.length < 2 && path.isNotEmpty && _loginWall(page)) {
      g.setPlan('Zur Buchung finden\nAnmelden oder Konto anlegen (du)\nAngaben & Termin wählen\nPrüfen & absenden (du bestätigst)');
      g.complete(1);
      await _store(c, g);
      final ok = await service.handOver('🙋 Ich bin bis zur Buchung gekommen (${path.join(' → ')}). Bitte melde dich an oder leg ein '
          'Kundenkonto an – danach tippe auf „Weiter“ und ich mache weiter.');
      page = await browser.run({'action': 'read', 'target': '', 'text': ''}, ctx);
      if (!ok || _loginWall(page)) {
        return '$went$page\n\nSO WEITER: Die Seite verlangt jetzt eine Anmeldung bzw. ein Kundenkonto – das macht der Nutzer selbst. '
            'Sag in 2 Sätzen, was du schon erledigt hast und dass er sich im Browser anmelden und danach „Weiter“ sagen soll. '
            'Keine Pläne oder Werkzeugnamen im Text.';
      }
      loggedIn = true;
      g.complete(2);
      await _store(c, g);
      went += 'Der Nutzer hat sich angemeldet.\n';
      (form, fields) = await _readForm(ctx);
    }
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
            'einmal hinterlegen kann, dann füllt Junels das künftig selbst aus.';
      }
      final first = r.split('\n').first;
      return first.startsWith('Aus „Meine Daten“') ? first : '';
    } catch (_) {
      return '';
    }
  }

  static final _wayWords = RegExp(
      r'termin|buch|reservier|online[- ]?(antrag|formular|termin)|jetzt (beantragen|anfragen|starten)|zum formular|'
      r'formular|antrag stellen|anfrage|anmeldung starten|weiter zur|vereinbar|book|appointment|schedule',
      caseSensitive: false);
  static final _offWay = RegExp(
      r'google|maps|karte|route|fehler .*melden|melden|cookie|datenschutz|impressum|agb|newsletter|login|anmelden$|einloggen|'
      r'konto|warenkorb|facebook|instagram|youtube|teilen|share|app (laden|herunterladen)|jobs?|karriere',
      caseSensitive: false);

  final _tried = <String>{};
  bool _located = false;

  static bool _loginWall(String page) {
    final low = page.toLowerCase();
    return RegExp(r'kundenkonto|konto anlegen|konto erstellen|registrier|passwort|id austria').hasMatch(low) &&
        RegExp(r'anmelden|einloggen|login|log in').hasMatch(low);
  }

  /// Einen Schritt Richtung Formular selbst gehen: eingebettetes Buchungsfenster öffnen, Ortssuche mit „Meine Daten“
  /// ausfüllen oder den passenden Knopf drücken. null = nichts Passendes mehr, '' = versucht, aber ohne Wirkung.
  Future<String?> _stepTowardsForm(Guide g, ToolContext ctx) async {
    try {
      await browser.run({'action': 'read', 'target': '', 'text': ''}, ctx);
    } catch (_) {
      return null;
    }
    final els = browser.lastElements;
    final frame = els.where((e) => e['kind'] == 'frame' && !_tried.contains('frame:${e['href']}')).firstOrNull;
    if (frame != null) {
      _tried.add('frame:${frame['href']}');
      try {
        await browser.run({'action': 'click', 'target': '${frame['id']}', 'text': ''}, ctx);
        return 'Buchungsfenster geöffnet';
      } catch (_) {
        return '';
      }
    }
    final goalStems = [
      for (final w in g.goal.toLowerCase().split(RegExp(r'[^a-zäöüß0-9]+')))
        if (w.length >= 5) w.substring(0, w.length > 7 ? 6 : w.length - 1),
    ];
    String key(Map<String, dynamic> e) => '${e['label']}'.toLowerCase().trim();
    int score(Map<String, dynamic> e) {
      final l = '${e['label'] ?? ''}';
      if (l.isEmpty || l.length > 80 || _offWay.hasMatch(l) || _tried.contains(key(e))) return 0;
      var s = _wayWords.hasMatch(l) ? 3 : 0;
      final low = l.toLowerCase();
      s += goalStems.where(low.contains).length;
      if (s == 0) return 0;
      if (e['kind'] == 'button') s++;
      if (e['dlg'] == 1) s += 3; // offenes Fenster (z. B. gewählte Filiale) geht vor
      if (low.startsWith('jetzt')) s++;
      final href = '${e['href'] ?? ''}';
      if (href.contains('#') && Uri.tryParse(href)?.fragment.isNotEmpty == true) s -= 1; // springt nur auf der Seite
      return s;
    }

    final ranked = [
      for (final e in els)
        if ((e['kind'] == 'button' || e['kind'] == 'link') && score(e) >= 2) e,
    ]..sort((a, b) => score(b) - score(a));
    final inDialog = ranked.where((e) => e['dlg'] == 1).firstOrNull;
    // Orts-/Filialsuche („Salon in deiner Nähe“): PLZ/Ort aus „Meine Daten“ – außer ein offenes Fenster bietet schon den nächsten Schritt
    if (!_located && inDialog == null && locationField(els) != null) {
      _located = true;
      try {
        final r = await browser.run({'action': 'locate', 'target': '', 'text': ''}, ctx);
        if (r.startsWith('PLZ/Ort aus')) return 'in deiner Nähe gesucht';
      } catch (_) {}
      return '';
    }
    final pick = inDialog ?? ranked.firstOrNull;
    if (pick == null) return null;
    _tried.add(key(pick));
    final label = '${pick['label']}';
    try {
      final r = await browser.run({'action': 'click', 'target': '${pick['id']}', 'text': ''}, ctx);
      if (r.startsWith('HINWEIS: Nach dem Klick')) return '';
    } catch (_) {
      return '';
    }
    return label.length > 40 ? '${label.substring(0, 39)}…' : label;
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
          final label = await _stepTowardsForm(g, ctx);
          if (label != null && label.isNotEmpty) {
            final (f2, fl2) = await _readForm(ctx);
            if (fl2.length >= 2) {
              final filled = await _autofill(ctx);
              final (f3, _) = filled.isEmpty ? (f2, fl2) : await _readForm(ctx, note: filled);
              return 'Junels hat „$label“ geklickt und das Formular gefunden.\n$f3\n\nSO WEITER: „Meine Daten“ sind eingetragen – '
                  'frag nur, was noch offen ist (höchstens 3 Angaben), Auswahlfelder passend zum Ziel selbst wählen.';
            }
            return 'Junels hat „$label“ geklickt.\n${await browser.run({'action': 'read', 'target': '', 'text': ''}, ctx)}\n'
                'Noch kein Formular – klick weiter selbst Richtung Ziel (browser click), dann begleiten aktion formular.';
          }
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
              '(Junels fragt zusätzlich nach).';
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
        g.complete(nr);
        await _store(c, g);
        if (!g.active) return 'Alle Schritte erledigt. Sag dem Nutzer, dass es geschafft ist, und biete an, den Ablauf als Vorlage zu speichern.';
        return 'Schritt $nr erledigt.\n${g.brief()}';
      case 'uebergabe':
        final msg = text.isEmpty ? 'Bitte erledige diesen Schritt selbst im Browser und tippe dann auf „Weiter“.' : text;
        final ok = await service.handOver('🙋 $msg');
        final page = await browser.run({'action': 'read', 'target': '', 'text': ''}, ctx);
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
            await notify('Junels: ${g!.goal.length > 40 ? '${g.goal.substring(0, 40)}…' : g.goal}', msg, convId);
          },
        );
        g.note = text.isEmpty ? 'Junels beobachtet die Warteschlange.' : 'Junels wartet auf „$text“.';
        await _store(c, g);
        ctx.answerNow = true;
        return 'Beobachtung läuft (${text.isEmpty ? 'Warteschlange/Änderung' : '„$text“'}). Der Nutzer bekommt eine Benachrichtigung, '
            'sobald es so weit ist – Junels muss dafür geöffnet bleiben (darf im Hintergrund sein). Sag ihm das kurz.';
      case 'fertig':
        for (final s in g.steps) {
          s.status = 'erledigt';
        }
        g.state = 'fertig';
        service.stopWatch();
        await _store(c, g);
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
