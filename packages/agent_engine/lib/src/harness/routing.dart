/// Werkzeug-Auswahl des Agenten: Welche Werkzeuge sieht das Modell bei einer Nachricht,
/// und welches muss es benutzen? Reine Logik – im Test-Satz geprüft (test/agent_cases).
library;

import '../agent/country.dart';
import '../agent/link_wish.dart';
import '../agent/fact_check.dart';

/// Kurzbeschreibung eines Werkzeugs für die Auswahl (Name reicht für eingebaute Werkzeuge).
typedef ToolInfo = ({String name, String title, String description});

class ToolRouter {
  ToolRouter._();

  static final _makeVerb = RegExp(r'erstell|mach|bau|generier|erzeug|schreib|gestalt|überarbeit|entwirf|entwerf|anlegen|leg .* an|exportier|als (pdf|powerpoint|pptx|datei)|brauche|hätte gern|möchte',
      caseSensitive: false);
  static final deckWord = RegExp(r'präsentation|powerpoint|folien|pptx|slides|foliensatz|slide ?deck', caseSensitive: false);
  static final _docWord = RegExp(r'\bpdf\b|dokument|handout|bericht als', caseSensitive: false);
  static final wordWord = RegExp(r'\bword\b|\bdocx\b|word-?(dokument|datei)', caseSensitive: false);
  static final textWord = RegExp(r'text-?(datei|file)|\btxt\b|markdown-?datei|\.md\b|als (text|datei|file)\b|\b(ein|eine|das|die) (file|datei)\b', caseSensitive: false);
  static final excelWord = RegExp(r'excel|\bxlsx\b|tabellenkalkulation|spreadsheet|kalkulationstabelle', caseSensitive: false);

  /// Verlangt die Nachricht eine Datei? → Werkzeug, das der Agent dafür nutzen muss.
  static final _editIntent = RegExp(
      r'(folie|abschnitt|kapitel|seite)\s*\d+|überarbeit|ändere|ersetze|lösche|füge .* ein|ergänze|kürze|korrigier|'
      r'(tabelle|zelle|spalte|zeile|blatt|liste)\b.*\btrag\w* .*\bein\b|\btrag\w* .*(tabelle|zelle|spalte|blatt)\b.*\bein\b|\d+ statt \d+',
      caseSensitive: false);

  static final _sendVerb = RegExp(r'\b(schreib|schick|send|verschick|verfass|formulier|bereite|öffne|erstell|draft|write|prepare|open)\w*', caseSensitive: false);

  /// Soll am Ende eine WhatsApp stehen? [skill]: Anleitung eines Skills (Verb und „WhatsApp“ dürfen weit auseinander liegen).
  static String? sendToolFor(String text, {bool skill = false}) {
    final t = text.toLowerCase();
    if (!RegExp(r'whats ?app').hasMatch(t) || RegExp(r'zusammenfass|fass\w* .*zusammen|auswert|analysier|export').hasMatch(t)) return null;
    if (skill) return _sendVerb.hasMatch(t) ? 'compose_whatsapp' : null;
    if (t.contains('?') || RegExp(r'^\s*(wie|warum|wieso|was|kann|wo|how|why|what)\b').hasMatch(t)) return null;
    return RegExp(r'\b(schreib|schick|send|verschick|verfass|formulier|bereite|draft|write)\w*[^.!?\n]{0,60}(\b(per|via)\s+whats ?app|\b(eine?|ne|a)\s+whats ?app|whats ?app[\w-]*\s+(an|to)\b)').hasMatch(t)
        ? 'compose_whatsapp'
        : null;
  }

  static String? requiredToolFor(String text, {bool hasFiles = false}) {
    // Bestehende Datei ändern („Folie 3 überarbeiten“) – edit_file oder neu erstellen zählt
    if (hasFiles &&
        _editIntent.hasMatch(text) &&
        !RegExp(r'neue (präsentation|powerpoint|datei|pdf|tabelle|mappe)|kalender|termin', caseSensitive: false).hasMatch(text)) {
      return 'edit_file|create_presentation|create_document|create_word|create_excel';
    }
    // „Bau mir einen Skill, der …“ – den Skill anlegen, nicht die Beschreibung im Web suchen
    if (wantsSkill(text)) return 'skill_erstellen';
    if (_makeVerb.hasMatch(text)) {
      if (deckWord.hasMatch(text)) return 'create_presentation';
      if (excelWord.hasMatch(text)) return 'create_excel';
      if (wordWord.hasMatch(text)) return 'create_word';
      if (_docWord.hasMatch(text)) return 'create_document';
      if (textWord.hasMatch(text)) return 'create_text';
    }
    // „Schreib Lisa per WhatsApp …“: die Nachricht vorlegen, nicht beschreiben
    if (sendToolFor(text) case final String send) return send;
    // Fragen zu den eigenen Daten: nachsehen statt raten
    for (final e in _ownData.entries) {
      if (e.value.hasMatch(text)) return e.key;
    }
    // „Was ist Snaff.ai?“, „Was kann Mouse Bot?“: unbekannter Name → nachschlagen statt erfinden
    if (asksAboutName(text)) return 'web_search';
    // Pension, Steuer, Behörde: nur amtliche Angaben zählen, auch bei „Meine Mutter möchte …“
    if (needsOfficialSource(text) || needsSafetySource(text) || wantsLink(text)) return 'web_search';
    // Filme, Personen, Jahre, Zahlen: nachschlagen statt aus dem Gedächtnis
    if (needsLookup(text)) return 'web_search';
    return null;
  }

  static final _skillIntent = RegExp(
      r'\b(bau|baue|bauen|erstell\w*|mach\w*|leg\w*|schreib\w*|entwirf|entwerf\w*|entwickel\w*|programmier\w*|anleg\w*|create|build|make)\b[^.?!]{0,40}\bskills?\b|'
      r'\bskills?\b[^.?!]{0,30}\b(bauen|erstellen|anlegen|machen|entwerfen|programmieren)\b|\bneue[nr]? skills?\b',
      caseSensitive: false);

  /// Will der Nutzer einen neuen Skill anlegen lassen?
  static bool wantsSkill(String text) => _skillIntent.hasMatch(text);

  static final _nameQuestion = RegExp(
      r'^\s*(was|wer|wie)\s+(ist|sind|war|kann|macht|bedeutet|heißt|funktioniert|kostet)\s+(?:(?:der|die|das|ein|eine)\s+)?(.+?)[\s?!.]*$',
      caseSensitive: false);

  /// Fragt [text] nach einem Eigennamen, Produkt oder Projekt? Erkennbar an zwei großgeschriebenen Wörtern nacheinander
  /// („Muse Glimmer“), Binnen-Großbuchstaben („NandhaKishor“), Punkt („Snaff.ai“), Bindestrich („Krokodil-Coin“)
  /// oder Ziffern („iPhone 18“). Ein einzelnes Hauptwort („Was ist Resilienz?“) zählt nicht.
  static bool asksAboutName(String text) {
    final m = _nameQuestion.firstMatch(text.trim());
    if (m == null) return false;
    final rest = m.group(3)!.trim();
    if (rest.split(RegExp(r'\s+')).length > 6) return false; // ganze Sätze sind keine Namen
    final words = rest.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    // zwei großgeschriebene Wörter direkt hintereinander („Muse Glimmer“) – nicht „Hauptstadt von Australien“
    // (deutsche Hauptwörter sind ohnehin groß)
    for (var i = 0; i + 1 < words.length; i++) {
      if (words.length <= 4 && RegExp(r'^[A-ZÄÖÜ]').hasMatch(words[i]) && RegExp(r'^[A-ZÄÖÜ]').hasMatch(words[i + 1])) return true;
    }
    if (words.any((w) => RegExp(r'[a-zäöü][A-ZÄÖÜ]').hasMatch(w))) return true; // iPhone, NandhaKishor
    if (words.any((w) => RegExp(r'^[\wÄÖÜäöü]+\.[a-z]{2,4}$').hasMatch(w))) return true; // snaff.ai
    if (words.any((w) => RegExp(r'^[A-ZÄÖÜ][\wäöü]*-[A-Za-zÄÖÜ]').hasMatch(w))) return true; // Krokodil-Coin
    // „Pixel 9“, „Galaxy S25“ – aber keine Rechnung („17,5 % von 2.340 Euro“)
    if (words.length <= 3 && !rest.contains('%') && words.any((w) => RegExp(r'^[A-ZÄÖÜ]').hasMatch(w)) && words.any((w) => RegExp(r'^[A-Za-z]*\d+[A-Za-z]*$').hasMatch(w))) {
      return true;
    }
    return false;
  }

  /// Eigene Daten des Nutzers – ohne Werkzeug kann das Modell nur raten (erfundene Termine o. Ä.)
  static final _ownData = <String, RegExp>{
    // ausdrückliche Aufträge (der Nutzer bestätigt danach selbst)
    // Termine verschieben/absagen: Verb UND etwas, das nach Termin klingt (nicht „verschieb die Datei“)
    'calendar_change': RegExp(
        r'\b(lösch\w*|entfern\w*) .*\btermin|\btermin\w* .*\b(lösch\w*|entfern\w*)|'
        r'^(?=.*\b(verschieb\w*|verleg\w*|absag\w*|sag\w* .* ab\b|umplan\w*)\b)'
        r'(?=.*\b(termin\w*|treffen|meeting|besprechung|reservierung|tisch|zahnarzt|arzt|ärztin|friseur|essen|abendessen|mittagessen|call|'
        r'kalender|\d{1,2}[:.]\d{2}|uhr|heute|morgen|übermorgen|montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag)\b)',
        caseSensitive: false, dotAll: true),
    'calendar_add': RegExp(r'\btrag\w* .*\bein\b|termin .*(eintragen|anlegen|ausmachen)|in (den|meinen) kalender', caseSensitive: false),
    'send_notification': RegExp(r'\berinner\w* mich\b', caseSensitive: false),
    'calendar_list': RegExp(
        r'(was steht|was hab ich|was habe ich|hab ich|habe ich)\b.*\b(heute|morgen|übermorgen|termin|kalender)|'
        r'mein(em|en)? (kalender|terminen?)\b|meine termine|wann ist mein(e|en)? |bin ich .*(frei|verfügbar)',
        caseSensitive: false),
    'mail_inbox': RegExp(r'ungelesene? (mails?|e-?mails?)|meine (mails|e-?mails)|posteingang|neue (mails|e-?mails)', caseSensitive: false),
    'contacts_search': RegExp(r'(telefon|handy)?nummer von|e-?mail-?adresse von', caseSensitive: false),
    'remember': RegExp(r'\bmerk(e)? dir\b', caseSensitive: false),
    // Fakten, die sich ändern: nachsehen statt aus dem (veralteten) Wissen antworten
    'web_search': RegExp(r'wer ist (der|die|das) (aktuelle|derzeitige|jetzige|neue)|aktuelle[rn]? (preis|kurs|wechselkurs|stand)|wie steht (der|die) (kurs|aktie)',
        caseSensitive: false),
  };

  /// Auslöser je Werkzeug: Nur wenn die Nachricht danach klingt, bekommt das Modell
  /// das Werkzeug zu sehen. Für „Hi“ oder normale Fragen gibt es gar keine Werkzeuge –
  /// dann antwortet das Modell direkt (ein Durchlauf statt Agenten-Schleife).
  static final triggers = <String, RegExp>{
    'inserate': RegExp(r'grundst[üu]ck|baugrund|bauland|immobilie|inserat|\b(haus|häuser|wohnung\w*)\b .*(kauf|miet|such|find)|(kauf|miet|such|find)\w* .*\b(haus|häuser|wohnung\w*)\b'),
    'browser': RegExp(r'browser|https?://|flug|flüge|flight|\bvols?\b|vuelos?|voli\b|hotel|unterkunft|zimmer frei|bahn|zugticket|train|billet|ticket|reservier|buchen|booking|verfügbar|'
        r'tarif|\bprix\b|price|prezz|precio|günstigst|cheapest|moins cher|'
        r'\b[a-z0-9-]+\.(at|de|com|ch|li|net|org|io|eu|info|fyi|app|dev|ai|co|shop)\b|öffne\w* .*(seite|webseite|website)|geh\w* auf|navigier|klick|surf|'
        r'amazon|ebay|willhaben|shop|bestell|anmelde|formular|auf der seite|im browser|such\w* (auf|bei) |'
        r'termin (bei|beim|im|in der|für)|termin\w* .*(vereinbar|buchen|ausmachen)|vereinbar\w* .*termin|online (buchen|bestellen|anmelden)'),
    'web_fetch': RegExp(r'https?://|www\.|\b[\w-]+\.(com|at|de|ch|li|org|net|io|eu|fyi|ai|app)\b|webseite|website|link\b|artikel'),
    'site_search': RegExp(r'amazon|ebay|geizhals|idealo|willhaben|otto\.de|mediamarkt|thalia|chefkoch|wikipedia|'
        r'shop|kaufen|bestell|angebot|günstig|preisvergleich|produkt|auf [\w-]+\.(at|de|com)\b.*such|such\w* (auf|bei) '),
    'web_search': RegExp(r'internet|im netz|online|google|web\b|search|look up|find\b|cherche|recherche|regarde|trouve|busca|cerca|'
        r'flug|flüge|flight|\bvols?\b|hotel|tarif|\bprix\b|price|prezz|precio|actuel|current|latest|'
        r'such(e|en)? (im|nach|mal|mir)|such mir|finde (mir|im)|recherch|'
        r'angebot|kaufen|empfehl\w* .*(produkt|marke)|vergleich|test(sieger|bericht)|'
        r'aktuell|neueste|letzte woche|börse|aktienkurs|wechselkurs|was kostet|preis von|wer ist (der|die) (aktuelle|neue)|'
        // Dinge, die sich ändern – ohne das Wort „suchen“
        r'\bgerade\b|derzeit|zurzeit|momentan|neue[rnsm]? (ceo|chef\w*|version|infos?|update|modell)|update für|'
        r'\bkurs\b|bitcoin|krypto|leitzins|inflation|gewonnen|(hat|haben) .* gespielt|spielstand|ergebnis(se)? (von|vom|der)|kino|läuft .* (im|in)|'
        r'\b(hat|haben|ist|sind)\b .*\b(offen|geöffnet)\b|öffnungszeit|gesperrt|\bstau\b|verkehrslage|einwohner'),
    // Wortgrenzen: „Regenbogen“, „Windows“, „Jackett“ sind keine Wetterfragen
    'weather': RegExp(r'wetter|weather|forecast|temperature|\brain(ing|y)?\b|\bregen\b|regnet|regnen|regenschirm|temperatur|\d+\s*grad\b|\bgrad (wird|hat|haben)|\bschnee\b|schneit|sonnig|'
        r'\bwind(ig)?\b|gewitter|\bschirm\b|\bjacke\b|vorhersage|'
        r'(wird|ist|bleibt) es .*(warm|kalt|heiß|sonnig|nass|frostig)|wie (warm|kalt|heiß) (wird|ist)|\bfrost\b|hitze'),
    'news': RegExp(r'news|nachrichten|schlagzeilen|neuigkeiten|neues (zu|von|aus|über|bei|in)|was gibt.s neues|was gibt es neues|meldungen|presse|morgen-übersicht'),
    'contacts_search': RegExp(r'nummer von|telefonnummer|handynummer|e-?mail-?adresse von|adresse von|kontakt'),
    'compose_email': RegExp(r'e-?mail|\bmail\b|mail an|mailen'),
    'compose_whatsapp': RegExp(r'whats ?app|\bwa\b'),
    'call_phone': RegExp(r'ruf\w* .*\ban\b|anrufen|telefonier|\banruf'),
    'calendar_add': RegExp(r'termin|kalender|eintragen|trag .* ein|plan\w* .*(treffen|meeting|termin)|treffen mit|verabred|meeting|besprechung|einladung|veranstaltung|plakat|flyer'),
    'calendar_list': RegExp(r'termin|kalender|was steht (heute|morgen|übermorgen|diese|nächste|noch|an\b)|was steht .* an\b|'
        r'treffen mit|nächste[sn]? (meeting|besprechung)|hab\w* ich .*\bzeit\b|hab ich (heute|morgen|.*) noch was|was hab ich|habe ich (heute|morgen)|agenda|tagesplan|morgen-übersicht|bin ich (frei|verfügbar)'),
    'file_search': RegExp(r'datei|dateien|ordner|dokumente? (finden|suchen)|finde .*\.(pdf|docx?|xlsx?|jpg|png)|downloads|schreibtisch'),
    'file_rename': RegExp(r'umbenenn|benenn|dateinamen?'),
    'file_move': RegExp(r'verschieb|sortier|aufräumen|ordne|in den ordner'),
    'calculator': RegExp(r'\d\s*(%|prozent|[+*/^×÷]|mal\b|geteilt|plus|minus|hoch)|rechne|berechne|wurzel|zins'),
    'datetime': RegExp(r'uhrzeit|wie spät|datum|wochentag|welcher tag|kalenderwoche|wie lange (noch )?bis|in \d+ tagen'),
    'remember': RegExp(r'merk dir|merke dir|vergiss|behalt|notier dir|erinnere dich|was weißt du über mich|wie (heißt|alt ist) mein|mein(e)? lieblings'),
    'send_notification': RegExp(r'erinner|wecker|weck mich|timer|stoppuhr|bescheid (geben|sagen)|sag mir bescheid|benachrichtig|push|in \d+ (minuten|stunden)|um \d{1,2}[:.]\d{2}|morgen um'),
    // Nur bei Speicher-/Zeitplan-Wunsch – „schreib mir einen System-Prompt“ will den Text sehen, nichts ablegen
    'save_prompt': RegExp(r'\b(ab)?(speicher|sicher|leg|merk|heb)\w* .*(prompt|vorlage)|(prompt|vorlage)\w* .*(speicher|sicher|ableg|anleg|aufheb|merk)|'
        r'\bleg\w* .*(prompt|vorlage).*\b(an|ab)\b|als (prompt|vorlage)|'
        r'jeden (morgen|abend|tag|montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag)|täglich|wöchentlich|werktags'),
    'create_document': RegExp(r'\bpdf\b|dokument|bericht|report|handout'),
    'create_word': RegExp(r'\bword\b|docx|brief\b|anschreiben|kündigung|vorlage|bearbeitbar'),
    'create_excel': RegExp(r'excel|xlsx|tabellenkalkulation|spreadsheet|kalkulation|budget|haushaltsbuch|als tabelle'),
    'create_presentation': RegExp(r'präsentation|folien|powerpoint|pptx|slides'),
    // Nur bei App-/Musik-Wunsch – nicht bei jedem „such“ (Flugsuche!) oder „Beispiel“
    'control_app': RegExp(r'spotify|\bapp\b|öffne|starte|\bspiel(e|en)?\b|abspielen|\bplay\b|pause|nächste[rns]? (lied|titel|song)|lauter|leiser|'
        r'musik|playlist|podcast|youtube|\bhör\w* (mir|mal|musik|was)|jazz|\bsong|\blied\b|album|künstler|\bband\b'),
    // Mac bedienen (nur wenn Apps dafür freigegeben sind – sonst gibt es das Werkzeug gar nicht)
    'computer': RegExp(r'klick|tipp\w* (in|ein)|fenster|ausfüll|bedien|menü|knopf|schaltfläche|bildschirm|\bapp\b|öffne|starte|'
        r'programm|\bmac\b|finder|scroll|popup|pop-up|\btabs?\b|einstellung|markier|kopier|einfüg|speicher\w* (die|das|den|unter)|schreib\w* (in|ins)'),
    'mail_inbox': RegExp(r'\bmails?\b|e-?mails?|posteingang|postfach|nachricht von|was hat mir .* geschrieben|schon (gekommen|eingetroffen|da)\b|antwort\w* auf (die|seine|ihre|meine) (letzte )?nachricht|inbox|unbeantwortet|ungelesen|nachrichten von|hat .* geschrieben|liegengeblieben|unerledigt'),
    'find_loose_ends': RegExp(r'liegengeblieben|liegen geblieben|unerledigt|was (ist|hab ich|habe ich) (noch )?(offen|vergessen)|offene (punkte|aufgaben|sachen|dinge|themen)|nachfassen|was steht (noch )?aus'),
    'edit_file': RegExp(r'folie\s*\d|abschnitt|kapitel|zelle|spalte|\bblatt\b|zeilen? (an|hinzu|ein)|\d+ statt \d+|überarbeit|änder|ersetz|lösch|einfüg|füg .* (ein|hinzu)|korrigier|tausch|umschreib|kürz|ergänz'),
    'create_chart': RegExp(r'diagramm|chart|grafik|balken|kurve|visualisier'),
    'skill_erstellen': RegExp(r'\bskills?\b|fähigkeit'),
    'generate_image': RegExp(r'(erstell|generier|mal|mach|zeichne|erzeug)\w* .*(bild|foto|illustration|logo|grafik)\b|bild von|zeichne|\bmal\w* mir\b|illustration|'
        r'(das|dem|im|am) bild\b|\b(heller|dunkler|bunter|realistischer|schärfer)\b|(himmel|hintergrund) .*(mach|änder|tausch)|(mach|änder|tausch)\w* .*(himmel|hintergrund)'),
    'knowledge_search': RegExp(r'wissensbasis|meine(n)? (dokument|unterlagen|quellen|notizen)|laut (dem|der|meinen)|im dokument|\bcluster\b'),
    'search_history': RegExp(r'früher|letztes mal|haben wir (schon|mal)|hatte ich|verlauf|vorhin|gestern (gesagt|gefragt)'),
    'read_file': RegExp(r'datei|file|\.txt|\.csv|\.md\b'),
    'text_search': RegExp(r'such(e|en)? (in|im) (der|dem|den) (datei|text)'),
    'json_query': RegExp(r'\bjson\b'),
    'junels_hilfe': RegExp(r'\bjunels\b|in der app|wo finde ich|zeig mir (die|den|das|meine)|bring mich (zu|in)|'
        r'wie (erstelle|baue|lege|teile|lösche|ändere|öffne|starte|stoppe|bekomme|installiere|finde|funktioniert|geht) (ich|man|das|die|der)\b|'
        r'mini-?apps?|galerie|geführte tour|was ist neu|neu in (der )?version|hilfe zu'),
    'im_blick': RegExp(r'im blick|im auge|beobacht\w* (das|den|die|mal)? ?(fenster|app|bildschirm|build|download|export|upload)|'
        r'(sag|gib|meld)\w* (mir )?(bescheid|dich)\W*,? (wenn|sobald)|wenn .* (fertig|durch|abgeschlossen) ist|hör auf zu beobachten'),
    'mini_app': RegExp(r'mini-?apps?|tracker|\bapp\b.*\b(bau|erstell|mach)|(bau|erstell|mach)\w* mir .*\b(app|werkzeug|tool|tracker|protokoll|tagebuch|log)\b|'
        r'trag .*\b(ein|nach)\b|eintrag|protokollier|wie viel .* (diese woche|bisher|insgesamt)'),
    'write_artifact': RegExp(r'\bhtml\b|webseite (bauen|erstellen)|artefakt|code (für|schreiben)|skript'),
  };


  /// Werkzeuge im Stil eines MCP-Servers, die bei „Was ist liegengeblieben?“ mitkommen.
  static final looseEndsMcp = RegExp(r'mail|gmail|outlook|inbox|imap|message|slack|todo|task|aufgabe|ticket|issue|jira|linear|asana|trello|notion|github|calendar',
    caseSensitive: false);

  /// Wählt aus [available] die Werkzeuge, die zur Nachricht passen (Reihenfolge bleibt).
  static List<T> select<T>(List<T> available, ToolInfo Function(T) info, String input, {bool hasImages = false, bool hasDocs = false}) {
    final t = input.toLowerCase();
    final words = RegExp(r'[\p{L}\d]{5,}', unicode: true).allMatches(t).map((m) => m.group(0)!).toSet();
    final loose = triggers['find_loose_ends']?.hasMatch(t) ?? false;
    return [
      for (final x in available)
        if (_matches(info(x), t, words, hasImages: hasImages, hasDocs: hasDocs, loose: loose)) x,
    ];
  }

  /// Ausdrücklich nach dem Wetter gefragt (nicht nur „Schnee“ im Bildmotiv)
  static final _weatherExplicit = RegExp(r'wetter|vorhersage|temperatur|regnet|schneit|regenschirm|\bschirm\b|jacke');

  static bool _matches(ToolInfo tool, String t, Set<String> words, {required bool hasImages, required bool hasDocs, required bool loose}) {
    // Bild-Wunsch („Fuchs im Schnee“): Wetter nur, wenn ausdrücklich danach gefragt
    if (tool.name == 'weather' && (triggers['generate_image']?.hasMatch(t) ?? false) && !_weatherExplicit.hasMatch(t)) return false;
    final trig = triggers[tool.name];
    if (trig != null && trig.hasMatch(t)) return true;
    if ((tool.name == 'web_search' || tool.name == 'web_fetch') && (needsOfficialSource(t) || needsSafetySource(t) || wantsLink(t))) return true;
    if (tool.name == 'web_search' && needsLookup(t)) return true;
    if (trig == null) {
      if (tool.name == 'look_at_image' && hasImages) return true;
      // MCP: wenn Wörter aus Name/Beschreibung in der Nachricht vorkommen
      if (tool.name.contains('__') && words.any((w) => '${tool.name} ${tool.title} ${tool.description}'.toLowerCase().contains(w))) return true;
    }
    if (hasDocs && (tool.name == 'knowledge_search' || tool.name == 'read_file')) return true;
    // „Was ist liegengeblieben?“: auch Mail-/Aufgaben-Werkzeuge (MCP) und Kalender
    if (loose && (tool.name == 'calendar_list' || (tool.name.contains('__') && looseEndsMcp.hasMatch('${tool.name} ${tool.title} ${tool.description}')))) {
      return true;
    }
    return false;
  }

  /// Nur Namen (für Tests und den Test-Satz).
  static Set<String> selectNames(Iterable<String> names, String input, {bool hasImages = false, bool hasDocs = false}) => select(
          names.toList(), (String n) => (name: n, title: n, description: ''), input,
          hasImages: hasImages, hasDocs: hasDocs)
      .toSet();
}
