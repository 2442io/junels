// Hilfen für gesprochene Ausgabe: Markdown bereinigen und gestreamten Text
// satzweise an die Sprachausgabe weiterreichen.

import 'english_words.dart';

String cleanForSpeech(String md) {
  var s = md.replaceAll(RegExp(r'```.*?```', dotAll: true), ' (Codeblock ausgelassen) ');
  s = s.replaceAll(RegExp(r'```.*$', dotAll: true), ' '); // unvollständiger Codeblock
  s = s.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m[1]!);
  s = s.replaceAllMapped(RegExp(r'https?://([^/\s]+)\S*'), (m) => m[1]!);
  s = s.replaceAll(RegExp(r'\s*\(\s*(Quellen?|Source)\s*:[^)]*\)', caseSensitive: false), ''); // „(Quelle: …)“ nicht vorlesen
  s = s.replaceAll(RegExp(r'^\s*\|.*\|\s*$', multiLine: true), ' ');
  s = s.replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '');
  s = s.replaceAll(RegExp(r'^\s*[-*+]\s+', multiLine: true), '');
  s = s.replaceAll(RegExp(r'[*_`>#]'), '');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Abkürzungen, nach deren Punkt kein Satz endet.
const _abbrev = {
  'z', 'b', 'bzw', 'ca', 'usw', 'etc', 'evtl', 'ggf', 'inkl', 'exkl', 'nr', 'dr', 'prof', 'st', 'hl', 'vgl', 'bspw', 'd', 'h', 'u', 'a',
  'o', 'ä', 'mio', 'mrd', 'tel', 'str', 'abs', 'art', 'max', 'min', 'mind', 'sog', 'zb', 'zt', 'ugs', 'jh', 'jhd', 'kap', 'bzgl', 'gem',
  'mag', 'ing', 'dipl', 'mr', 'mrs', 'vs', 'okt', 'nov', 'dez', 'jan', 'feb', 'aug', 'sept', 'sep',
};

/// Endet bei [i] (Satzzeichen) wirklich ein Satz? Nicht nach „z.“, „Dr.“, „3.“ (Ordnungszahl) usw.
bool _realEnd(String text, int i) {
  final ch = text[i];
  if (ch != '.') return true;
  var j = i - 1;
  while (j >= 0 && RegExp(r'[\p{L}\d]', unicode: true).hasMatch(text[j])) {
    j--;
  }
  final word = text.substring(j + 1, i);
  if (word.isEmpty) return true;
  if (RegExp(r'^\d+$').hasMatch(word)) {
    // „am 3. Mai“ (Ordnungszahl) – aber „… waren es 30.“ am Satzende: nur, wenn ein Wort klein weitergeht oder ein Monat folgt
    final after = text.substring(i + 1).trimLeft();
    if (after.isEmpty) return false; // beim Streamen: abwarten, was folgt
    final month = RegExp(r'^(januar|jänner|februar|märz|april|mai|juni|juli|august|september|oktober|november|dezember)\b')
        .hasMatch(after.toLowerCase());
    final lower = RegExp(r'^\p{Ll}', unicode: true).hasMatch(after);
    return !(month || lower);
  }
  return !_abbrev.contains(word.toLowerCase());
}

/// Zerlegt in Sätze (max. ~220 Zeichen pro Stück, sehr kurze werden angehängt).
List<String> splitForSpeech(String text) {
  final parts = <String>[];
  final raw = <String>[];
  var from = 0;
  for (final m in RegExp(r'[.!?;:](?=\s)').allMatches(text)) {
    if (!_realEnd(text, m.start)) continue;
    raw.add(text.substring(from, m.end));
    from = m.end;
  }
  if (from < text.length) raw.add(text.substring(from));
  for (final r in raw) {
    var p = r.trim();
    if (p.isEmpty) continue;
    while (p.length > 220) {
      final comma = p.lastIndexOf(RegExp(r'[,–—]\s'), 220);
      final space = p.lastIndexOf(' ', 220);
      final at = comma > 80 ? comma + 1 : (space > 80 ? space : 220);
      parts.add(p.substring(0, at).trim());
      p = p.substring(at).trim();
    }
    if (p.isEmpty) continue;
    if (parts.isNotEmpty && parts.last.length < 40) {
      parts[parts.length - 1] = '${parts.last} $p';
    } else {
      parts.add(p);
    }
  }
  return parts;
}

/// Nimmt wachsenden Antworttext entgegen und gibt fertige Sätze heraus,
/// sobald sie abgeschlossen sind – so kann das Vorlesen vor dem Ende beginnen.
class SentenceStreamer {
  int _consumed = 0; // Zeichen des bereinigten Texts, die schon ausgegeben wurden
  String _lastClean = '';

  /// Neue fertige Sätze seit dem letzten Aufruf. [done]: Antwort ist komplett.
  List<String> feed(String fullText, {bool done = false}) {
    final clean = cleanForSpeech(fullText);
    _lastClean = clean;
    if (clean.length <= _consumed) return const [];
    final rest = clean.substring(_consumed);
    if (done) {
      _consumed = clean.length;
      return splitForSpeech(rest);
    }
    // nur bis zum letzten echten Satzende ausgeben (mind. 25 Zeichen, damit kurze Fragmente warten)
    final m = [for (final x in RegExp(r'[.!?;:](?=\s)').allMatches(rest)) if (_realEnd(rest, x.start)) x];
    if (m.isEmpty) {
      // Erster Satz noch nicht fertig, aber lang genug: schon am Komma starten (schnellere erste Worte) …
      if (_consumed == 0 && rest.length >= 30) {
        final c = RegExp(r'[,–—](?=\s)').allMatches(rest).where((x) => x.end >= 18).firstOrNull;
        if (c != null) {
          _consumed += c.end;
          return splitForSpeech(rest.substring(0, c.end));
        }
        // … oder bei sehr langem Satz ohne Komma an einer Wortgrenze
        if (rest.length >= 110) {
          final sp = rest.lastIndexOf(' ', 90);
          if (sp > 40) {
            _consumed += sp;
            return splitForSpeech(rest.substring(0, sp));
          }
        }
      }
      return const [];
    }
    final end = m.last.end;
    if (end < 25) return const [];
    _consumed += end;
    return splitForSpeech(rest.substring(0, end));
  }

  /// Bisher bereits gesprochener (ausgegebener) Text.
  String get spokenSoFar => _lastClean.substring(0, _consumed.clamp(0, _lastClean.length));

  void reset() {
    _consumed = 0;
    _lastClean = '';
  }
}

// ------------------------------------------------------------------ Aussprache

const _units = <String, String>{
  'km/h': 'Kilometer pro Stunde',
  'km': 'Kilometer',
  'm²': 'Quadratmeter',
  'qm': 'Quadratmeter',
  'kg': 'Kilo',
  'mm': 'Millimeter',
  'cm': 'Zentimeter',
  'ml': 'Milliliter',
  'kWh': 'Kilowattstunden',
  'kW': 'Kilowatt',
  'GB': 'Gigabyte',
  'MB': 'Megabyte',
  'TB': 'Terabyte',
  'min': 'Minuten',
  'Std': 'Stunden',
  'Mio': 'Millionen',
  'Mrd': 'Milliarden',
};

const _abbrevSpoken = <String, String>{
  r'z\.\s?B\.': 'zum Beispiel',
  r'd\.\s?h\.': 'das heißt',
  r'u\.\s?a\.': 'unter anderem',
  r'o\.\s?ä\.': 'oder Ähnliches',
  r'u\.\s?U\.': 'unter Umständen',
  r'bzw\.': 'beziehungsweise',
  r'usw\.': 'und so weiter',
  r'etc\.': 'et cetera',
  r'ca\.': 'circa',
  r'evtl\.': 'eventuell',
  r'ggf\.': 'gegebenenfalls',
  r'inkl\.': 'inklusive',
  r'vgl\.': 'vergleiche',
  r'bspw\.': 'beispielsweise',
  r'bzgl\.': 'bezüglich',
  r'Nr\.': 'Nummer',
  r'Dr\.': 'Doktor',
  r'Prof\.': 'Professor',
  r'Str\.': 'Straße',
  r'max\.': 'maximal',
  r'mind\.': 'mindestens',
  r'sog\.': 'sogenannte',
};

/// Eigene Aussprache-Regeln des Nutzers (Wort → so sprechen), gesetzt von der App.
Map<String, String> speechLexicon = {};

/// Englische Wörter und Marken, die deutsche Stimmen (espeak-Phoneme) sonst falsch lesen –
/// als deutsche Lautschrift geschrieben.
const _englishSpoken = <String, String>{
  'youtube': 'Juhtjuhb', 'google': 'Guhgel', 'manhunt': 'Männhant', 'iphone': 'Ei-Fohn', 'ipad': 'Ei-Päd',
  'macbook': 'Mäckbuck', 'macos': 'Mäck-O-Es', 'whatsapp': 'Wotts-Äpp', 'spotify': 'Spotifei', 'netflix': 'Nettflix',
  'chrome': 'Krohm', 'firefox': 'Feierfox', 'amazon': 'Ämmesonn', 'facebook': 'Fäisbuck', 'instagram': 'Instagrämm',
  'tiktok': 'Tick-Tock', 'linkedin': 'Linkt-Inn', 'openai': 'Open-Ei-Ei', 'chatgpt': 'Tschätt-Dschi-Pi-Ti', 'claude': 'Klohd',
  'anthropic': 'Änthropick', 'microsoft': 'Maikrosoft', 'windows': 'Windous', 'apple': 'Äppel', 'android': 'Ändroid',
  'github': 'Gitt-Habb', 'gmail': 'Dschi-Mehl', 'outlook': 'Autluck', 'office': 'Offiss', 'powerpoint': 'Pauerpeunt',
  'zoom': 'Suhm', 'slack': 'Släck', 'notion': 'Nohschn', 'paypal': 'Päipäl', 'ebay': 'Ie-Bäi', 'airbnb': 'Är-Bie-en-Bie',
  'booking': 'Buhking', 'update': 'Apdäit', 'updates': 'Apdäits', 'download': 'Daunlohd', 'downloads': 'Daunlohds',
  'upload': 'Aplohd', 'email': 'I-Mehl', 'e-mail': 'I-Mehl', 'e-mails': 'I-Mehls', 'emails': 'I-Mehls', 'mail': 'Mehl',
  'mails': 'Mehls', 'meeting': 'Mieting', 'meetings': 'Mietings', 'team': 'Tiem', 'teams': 'Tiems', 'laptop': 'Läptop',
  'app': 'Äpp', 'apps': 'Äpps', 'tab': 'Täbb', 'tabs': 'Täbbs', 'browser': 'Brauser', 'website': 'Webseit',
  'websites': 'Webseits', 'smartphone': 'Smartfohn', 'online': 'Onlein', 'offline': 'Offlein', 'feedback': 'Fiedbäck',
  'deadline': 'Dedlein', 'cloud': 'Klaud', 'chat': 'Tschätt', 'chats': 'Tschätts', 'playlist': 'Pläilist', 'game': 'Gehm',
  'games': 'Gehms', 'gaming': 'Gehming', 'stream': 'Striem', 'streaming': 'Strieming', 'server': 'Sörwer', 'software': 'Softwär',
  'hardware': 'Hardwär', 'account': 'Äkaunt', 'accounts': 'Äkaunts', 'news': 'Njuhs', 'ok': 'okay', 'safari': 'Safari',
  'podcast': 'Podkahst', 'livestream': 'Laifstriem', 'shop': 'Schopp', 'shopping': 'Schopping', 'home': 'Hohm',
  'headset': 'Hedset', 'bluetooth': 'Bluhtuhs', 'wifi': 'Waifai', 'wlan': 'W-Lan', 'junels': 'Juhnels',
  // Arbeit, IT und Technik – häufig in Antworten, von deutschen Stimmen sonst deutsch gelesen
  'security': 'Sekjuriti', 'cyber': 'Saiber', 'cybersecurity': 'Saiber-Sekjuriti', 'framework': 'Frehmwörk', 'frameworks': 'Frehmwörks',
  'workshop': 'Wörkschopp', 'workshops': 'Wörkschopps', 'feature': 'Fietscher', 'features': 'Fietschers', 'tool': 'Tuhl', 'tools': 'Tuhls',
  'support': 'Sapport', 'service': 'Sörwis', 'services': 'Sörwises', 'manager': 'Männätscher', 'management': 'Männätschment',
  'business': 'Bisness', 'startup': 'Startapp', 'startups': 'Startapps', 'design': 'Disain', 'designer': 'Disainer', 'interface': 'Interfehs',
  'prompt': 'Prommpt', 'prompts': 'Prommpts', 'content': 'Kontent', 'story': 'Stori', 'stories': 'Storis', 'user': 'Juser', 'users': 'Jusers',
  'login': 'Logg-in', 'logout': 'Logg-aut', 'password': 'Pahswörd', 'backup': 'Bäckapp', 'backups': 'Bäckapps', 'hacker': 'Häcker',
  'phishing': 'Fisching', 'ransomware': 'Rännsomwär', 'malware': 'Mällwär', 'firewall': 'Feierwohl', 'compliance': 'Kompleiens',
  'governance': 'Gawernänts', 'roadmap': 'Rohdmäpp', 'scrum': 'Skramm', 'dashboard': 'Däschbord', 'dashboards': 'Däschbords',
  'workflow': 'Wörkflo', 'workflows': 'Wörkflos', 'insight': 'Insait', 'insights': 'Insaits', 'data': 'Däita', 'machine': 'Mäschien',
  'learning': 'Lörning', 'deep': 'Diep', 'token': 'Tohken', 'tokens': 'Tohkens', 'chatbot': 'Tschättbott', 'chatbots': 'Tschättbotts',
  'bot': 'Bott', 'bots': 'Botts', 'voice': 'Weuss', 'coach': 'Kohtsch', 'coaching': 'Kohtsching', 'consulting': 'Konsalting',
  'performance': 'Pörformens', 'recruiting': 'Rikruting', 'onboarding': 'Onbording', 'newsletter': 'Njuhsletter',
  'influencer': 'Influenzer', 'sharing': 'Schäring', 'community': 'Komjuniti', 'event': 'Iwent', 'events': 'Iwents',
  'timeline': 'Taimlain', 'headline': 'Häddlain', 'keyword': 'Kiewörd', 'keywords': 'Kiewörds', 'search': 'Sörtsch',
  'job': 'Dschobb', 'jobs': 'Dschobbs', 'remote': 'Rimoht', 'lifestyle': 'Laifstail', 'check': 'Tscheck', 'research': 'Rissörtsch',
  'review': 'Riwju', 'reviews': 'Riwjus', 'rating': 'Reiting', 'ranking': 'Ränking', 'benchmark': 'Bentschmark', 'gadget': 'Gädschet',
  'device': 'Diwais', 'devices': 'Diwaises', 'display': 'Displäi', 'screen': 'Skrien', 'screenshot': 'Skrienschott', 'touch': 'Tatsch',
  'smartwatch': 'Smartwotsch', 'notebook': 'Nohtbuck', 'mac': 'Mäck', 'ios': 'Ei-O-Es', 'gemini': 'Dschemini', 'copilot': 'Kopailot',
  'python': 'Paisen', 'javascript': 'Dschawaskript', 'java': 'Dschawa', 'flutter': 'Flatter', 'react': 'Riäckt', 'nvidia': 'Enn-Widia',
  'kubernetes': 'Kubernetis', 'open': 'Ohpen', 'source': 'Sohrs', 'opensource': 'Ohpen-Sohrs', 'agile': 'agil', 'pitch': 'Pitsch',
  'deal': 'Diel', 'deals': 'Diels', 'lead': 'Lied', 'leads': 'Lieds', 'sales': 'Sehls', 'cash': 'Käsch', 'flow': 'Floh',
  'cashflow': 'Käschfloh', 'trade': 'Trehd', 'trading': 'Trehding', 'bitcoin': 'Bittkeun', 'blockchain': 'Blocktschehn', 'crypto': 'Kripto',
  'privacy': 'Priwessi', 'cookie': 'Kucki', 'cookies': 'Kuckis', 'spam': 'Spämm', 'scan': 'Skänn', 'scanner': 'Skänner',
};

/// Abkürzungen, die man buchstabiert.
const _spellOut = {'KI', 'EU', 'SEO', 'CRM', 'ERP', 'B2B', 'VPN', 'IoT', 'LLM', 'GPU', 'CPU', 'SSD', 'NFC', 'OCR', 'AGB', 'GmbH', 'BRZ', 'USA', 'BMW', 'ORF', 'PDF', 'URL', 'API', 'CEO', 'CSV', 'SMS', 'HTML', 'XML', 'BBC', 'ÖBB', 'AMS',
  'ÖAMTC', 'ARD', 'ZDF', 'SUV', 'USB', 'PC', 'TV', 'IT', 'HR', 'FAQ', 'GPS', 'QR', 'AI', 'UI', 'UX', 'ID', 'DSGVO', 'ICE', 'WC'};

// lautgetreu geschrieben: neuronale Stimmen lesen „I Te“ sonst als Wörter und verschlucken sie
const _letterNames = {'A': 'Ah', 'B': 'Beh', 'C': 'Zeh', 'D': 'Deh', 'E': 'Eh', 'F': 'Eff', 'G': 'Geh', 'H': 'Hah', 'I': 'Ih', 'J': 'Jott',
  'K': 'Kah', 'L': 'Ell', 'M': 'Emm', 'N': 'Enn', 'O': 'Oh', 'P': 'Peh', 'Q': 'Kuh', 'R': 'Err', 'S': 'Ess', 'T': 'Teh', 'U': 'Uh',
  'V': 'Fau', 'W': 'Weh', 'X': 'Iks', 'Y': 'Üpsilon', 'Z': 'Zett', 'Ä': 'Äh', 'Ö': 'Öh', 'Ü': 'Üh'};

String _spell(String w) => w.toUpperCase().split('').map((c) => _letterNames[c] ?? c).join(' ');

const _tldSpoken = {'com': 'komm', 'net': 'nett', 'org': 'org', 'app': 'Äpp', 'dev': 'Dev', 'shop': 'Schopp', 'info': 'Info'};

/// youtube.com → Juhtjuhb Punkt komm, orf.at → Oh Er Eff Punkt A Te, www.x.de → We We We Punkt …
String _speakDomain(String host) {
  final parts = host.toLowerCase().split('.');
  final out = <String>[];
  for (var i = 0; i < parts.length; i++) {
    final p = parts[i];
    final last = i == parts.length - 1;
    if (p == 'www') {
      out.add('Weh Weh Weh');
    } else if (last) {
      out.add(_tldSpoken[p] ?? _spell(p));
    } else {
      // Teile mit Bindestrich einzeln: „id-austria“ → I De Austria
      out.add(p
          .split('-')
          .where((x) => x.isNotEmpty)
          .map((x) => _englishSpoken[x] ?? (x.length <= 3 || !RegExp(r'[aeiouäöü]').hasMatch(x) ? _spell(x) : x))
          .join(' '));
    }
  }
  return out.join(' Punkt ');
}

/// Englisches und Domains aussprechbar machen (vor allen anderen Regeln).
String _speakForeign(String t) {
  // Eigene Regeln zuerst – sie gewinnen immer
  for (final e in speechLexicon.entries) {
    if (e.key.trim().isEmpty) continue;
    t = t.replaceAll(RegExp('(?<![\\p{L}\\d])${RegExp.escape(e.key.trim())}(?![\\p{L}\\d])', caseSensitive: false, unicode: true), e.value);
  }
  // E-Mail-Adressen und Domains
  t = t.replaceAllMapped(RegExp(r'\b([\w.+-]+)@([a-z0-9-]+(?:\.[a-z0-9-]+)+)\b', caseSensitive: false),
      (m) => '${m.group(1)!.replaceAll('.', ' Punkt ')} ät ${_speakDomain(m.group(2)!)}');
  t = t.replaceAllMapped(RegExp(r'(?<![\w@/])((?:www\.)?[a-z0-9][a-z0-9-]*(?:\.[a-z0-9-]+)*\.(?:[a-z]{2,4}))(?!\w|\.\w)', caseSensitive: false), (m) {
    final h = m.group(1)!;
    final tld = h.split('.').last.toLowerCase();
    // nur echte Endungen, keine Dateinamen oder Abkürzungen („z.B“, „bericht.pdf“)
    const tlds = {'com', 'de', 'at', 'ch', 'org', 'net', 'io', 'ai', 'eu', 'fyi', 'app', 'dev', 'co', 'uk', 'li', 'it', 'fr', 'es',
      'nl', 'be', 'us', 'tv', 'me', 'info', 'shop', 'gv'};
    return tlds.contains(tld) ? _speakDomain(h) : h;
  });
  // Abkürzung am Wortanfang eines Kompositums: „IT-Sicherheit“, „KI-Lösung“, „EU-Gesetz“ → buchstabiert + Wort (getrennt,
  // sonst verschluckt die Stimme den zweiten Teil)
  t = t.replaceAllMapped(RegExp(r'(?<![\p{L}\d-])([A-ZÄÖÜ][A-Za-zÄÖÜ0-9]{0,4})-(?=\p{L})', unicode: true), (m) {
    final a = m.group(1)!;
    return _spellOut.contains(a) || (a.length >= 2 && a.length <= 3 && a == a.toUpperCase() && RegExp(r'[A-Z]').hasMatch(a) && !_englishSpoken.containsKey(a.toLowerCase()))
        ? '${_spell(a)} '
        : m.group(0)!;
  });
  // englische Wörter und Marken
  t = t.replaceAllMapped(RegExp(r'(?<![\p{L}\d-])([A-Za-z][A-Za-z-]*[A-Za-z])(?![\p{L}\d-])', unicode: true), (m) {
    final w = m.group(1)!;
    if (_spellOut.contains(w)) return _spell(w);
    final hit = _englishSpoken[w.toLowerCase()];
    if (hit != null) return hit;
    // zusammengesetzt: „E-Mail-Adresse“, „YouTube-Kanal“ → Teile einzeln
    if (w.contains('-')) {
      final parts = w.split('-');
      if (parts.length == 2 && parts[0].length == 1 && _englishSpoken.containsKey(w.toLowerCase())) return _englishSpoken[w.toLowerCase()]!;
      final joined = w.toLowerCase().startsWith('e-mail') ? 'I-Mehl${w.substring(6)}' : w;
      return joined.split('-').map((x) => _spellOut.contains(x) ? _spell(x) : (_englishSpoken[x.toLowerCase()] ?? x)).join('-');
    }
    return w;
  });
  return t;
}

/// Markierung englischer Passagen im aufbereiteten Text (nur mit `markEnglish`): die Stimme
/// spricht alles zwischen [speechEnOpen] und [speechEnClose] mit dem englischen Modell.
const speechEnOpen = '\uE000';
const speechEnClose = '\uE001';

/// Entfernt die Markierungen (für Stimmen ohne englisches Modell).
String stripEnglishMarks(String t) => t.replaceAll(speechEnOpen, '').replaceAll(speechEnClose, '');

/// Zerlegt markierten Text in (Text, englisch?)-Stücke.
List<(String, bool)> splitEnglishMarks(String t) {
  final out = <(String, bool)>[];
  var i = 0;
  while (i < t.length) {
    final a = t.indexOf(speechEnOpen, i);
    if (a < 0) break;
    final b = t.indexOf(speechEnClose, a + 1);
    if (b < 0) break;
    if (a > i) out.add((t.substring(i, a), false));
    out.add((t.substring(a + 1, b), true));
    i = b + 1;
  }
  if (i < t.length) out.add((stripEnglishMarks(t.substring(i)), false));
  return [
    for (final p in out)
      if (p.$1.trim().isNotEmpty) p,
  ];
}

const _enConnectors = {'a', 'i', 'in', 'an', 'so', 'no', 'go', 'me', 'we', 'he', 'do', 'up', 'us', 'be', 'by', 'as', 'if'};

/// Findet englische Passagen in deutschem Text: mindestens zwei englische Wörter hintereinander
/// („Safe Mom“, „Open Source“) oder ein zusammengesetzter Name („MomCare“). Einzelne Lehnwörter
/// („Meeting“) bleiben bei der deutschen Stimme (Lautschrift-Liste). Rückgabe: (Start, Ende).
List<(int, int)> englishRuns(String t, {bool single = false}) {
  final runs = <(int, int)>[];
  final words = RegExp(r"[A-Za-zÄÖÜäöüß]+(?:'[a-z]+)?").allMatches(t).toList();
  bool hyphenGlued(int start, int end) =>
      (start > 0 && t[start - 1] == '-') || (end < t.length && t[end] == '-' && end + 1 < t.length && RegExp(r'\p{L}', unicode: true).hasMatch(t[end + 1]));
  List<String> parts(String w) {
    // CamelCase trennen: MomCare → Mom, Care
    final p = w.replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' ').split(' ');
    return [for (final x in p) x.toLowerCase().replaceFirst(RegExp(r"'(s|t|re|ve|ll|d|m)$"), '')];
  }
  bool isEn(String w) => englishOnlyWords.contains(w);
  var i = 0;
  while (i < words.length) {
    final first = words[i];
    final fp = parts(first.group(0)!);
    if (!fp.every(isEn)) {
      i++;
      continue;
    }
    var count = fp.length; // sicher englische Wörter in der Passage
    var j = i;
    while (j + 1 < words.length) {
      final next = words[j + 1];
      final gap = t.substring(words[j].end, next.start);
      if (!RegExp(r'^[ ,]{1,2}$').hasMatch(gap)) break;
      final np = parts(next.group(0)!);
      if (np.every(isEn)) {
        count += np.length;
      } else if (!(np.length == 1 && _enConnectors.contains(np.first))) {
        break;
      }
      j++;
    }
    // Verbindungswörter am Ende gehören nicht mehr dazu („Safe Mom in“ → „Safe Mom“)
    while (j > i && !parts(words[j].group(0)!).every(isEn)) {
      j--;
    }
    final start = first.start, end = words[j].end;
    // [single]: auch ein einzelnes, eindeutig englisches Wort (ab 5 Buchstaben, nicht in der Lautschrift-Liste)
    final one = single && count == 1 && first.group(0)!.length >= 5 && !_englishSpoken.containsKey(first.group(0)!.toLowerCase());
    if ((count >= 2 || one) && !hyphenGlued(start, end)) runs.add((start, end));
    i = j + 1;
  }
  return runs;
}

/// Macht einen Satz für die Sprachausgabe (espeak/Piper/Kokoro) gut aussprechbar:
/// Abkürzungen, Einheiten, Uhrzeiten, Zeichen, Emojis.
/// [markEnglish]: englische Passagen unverändert lassen und markieren (siehe [speechEnOpen]).
String normalizeForSpeech(String s, {String language = 'de', bool markEnglish = false}) {
  var t = s;
  // Englische Passagen vor der deutschen Aufbereitung herausnehmen (Platzhalter), am Ende markiert einsetzen
  final held = <String>[];
  if (markEnglish && language != 'en') {
    final runs = englishRuns(t, single: true);
    for (final r in runs.reversed) {
      if (held.length >= 60) break;
      final ph = String.fromCharCode(0xE100 + held.length);
      held.add(t.substring(r.$1, r.$2));
      t = t.replaceRange(r.$1, r.$2, ph);
    }
  }
  // Emojis und Bildzeichen entfernen
  t = t.replaceAll(RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]', unicode: true), '');
  t = t.replaceAll(RegExp(r'[•·▪►→←↑↓✓✔✗✘]'), ', ');
  if (language != 'en') {
    t = _speakForeign(t);
    for (final e in _abbrevSpoken.entries) {
      t = t.replaceAll(RegExp('(?<![\\p{L}])${e.key}', unicode: true), e.value);
    }
    // Datum zuerst (sonst wird „1.12.“ zur Uhrzeit „1 Uhr 12“): 1.12.2026 → ersten Dezember zweitausendsechsundzwanzig
    t = t.replaceAllMapped(RegExp(r'\b([0-3]?\d)\.\s?(1[0-2]|0?[1-9])\.(?:\s?(\d{4})\b)?'), (m) {
      final d = int.parse(m.group(1)!), mo = int.parse(m.group(2)!);
      if (d < 1 || d > 31) return m.group(0)!;
      return '${germanOrdinal(d)} ${_months[mo - 1]}${m.group(3) == null ? '' : ' ${germanYear(int.parse(m.group(3)!))}'}';
    });
    t = t.replaceAllMapped(RegExp('\\b([0-3]?\\d)\\.\\s+(${_months.join('|')})\\b'), (m) {
      final d = int.parse(m.group(1)!);
      return d < 1 || d > 31 ? m.group(0)! : '${germanOrdinal(d)} ${m.group(2)}';
    });
    // Uhrzeiten: 14:30 → vierzehn Uhr dreißig, 9:00 Uhr → neun Uhr (Punkt nur mit „Uhr“ dahinter)
    String time(Match m) {
      final h = int.parse(m.group(1)!), min = int.parse(m.group(2)!);
      return '${germanNumber(h)} Uhr${min == 0 ? '' : ' ${germanNumber(min)}'}';
    }
    t = t.replaceAllMapped(RegExp(r'\b([01]?\d|2[0-3])\.([0-5]\d)\s*Uhr\b'), time);
    t = t.replaceAllMapped(RegExp(r'\b([01]?\d|2[0-3]):([0-5]\d)(\s*Uhr)?\b'), time);
    t = t.replaceAllMapped(RegExp(r'\b([01]?\d|2[0-3])\s*Uhr\b'), (m) => '${germanNumber(int.parse(m.group(1)!))} Uhr');
    // Temperaturen, Prozent, Währung
    t = t.replaceAllMapped(RegExp(r'(-?\d+(?:[.,]\d+)?)\s?°\s?C\b'), (m) => '${m.group(1)!.replaceFirst('-', 'minus ')} Grad');
    t = t.replaceAll(RegExp(r'°'), ' Grad');
    t = t.replaceAllMapped(RegExp(r'(\d)\s?%'), (m) => '${m.group(1)} Prozent');
    t = t.replaceAllMapped(RegExp(r'€\s?(\d+(?:[.,]\d+)?)'), (m) => '${m.group(1)} Euro');
    t = t.replaceAllMapped(RegExp(r'(\d)\s?€'), (m) => '${m.group(1)} Euro');
    t = t.replaceAllMapped(RegExp(r'\$\s?(\d+(?:[.,]\d+)?)'), (m) => '${m.group(1)} Dollar');
    // Spannen: 3–5 → 3 bis 5
    t = t.replaceAllMapped(RegExp(r'(\d)\s?[–-]\s?(\d)'), (m) => '${m.group(1)} bis ${m.group(2)}');
    // Einheiten nach Zahlen
    for (final e in _units.entries) {
      t = t.replaceAllMapped(RegExp('(\\d)\\s?${RegExp.escape(e.key)}(?![\\p{L}])', unicode: true), (m) => '${m.group(1)} ${e.value}');
    }
    t = t.replaceAll('&', ' und ');
    // Jahreszahlen: 1998 → neunzehnhundert achtundneunzig, 2026 → zweitausend sechsundzwanzig (vor den Tausenderpunkten,
    // damit „1.500“ eine Menge bleibt)
    t = t.replaceAllMapped(RegExp(r'(?<![\d.,])(1[1-9]\d\d|20\d\d)(?![\d,]|\.\d)'), (m) => germanYear(int.parse(m.group(1)!)));
    // Tausenderpunkte: 1.000 → 1000
    t = t.replaceAll(RegExp(r'(?<=\d)\.(?=\d{3}(?!\d))'), '');
    // Übrige Zahlen als Wörter (neuronale Stimmen lesen Ziffern oft holprig): 3,5 → drei Komma fünf;
    // lange Ziffernfolgen (Telefonnummern) Ziffer für Ziffer
    t = t.replaceAllMapped(RegExp(r'(?<![\d.,])(\d+),(\d+)(?![\d.,])'), (m) {
      final i = int.tryParse(m.group(1)!);
      if (i == null || i > 999999) return m.group(0)!;
      return '${germanNumber(i)} Komma ${m.group(2)!.split('').map((c) => germanNumber(int.parse(c))).join(' ')}';
    });
    t = t.replaceAllMapped(RegExp(r'(?<![\d,])(\d+)\.(?=\s+\p{L})(?![\d])', unicode: true), (m) {
      final i = int.parse(m.group(1)!);
      return i >= 1 && i <= 99 ? germanOrdinal(i) : m.group(0)!; // „der 3. Versuch“ → dritten
    });
    t = t.replaceAllMapped(RegExp(r'(?<![\d.,])\d+(?![\d,])'), (m) {
      final d = m.group(0)!;
      if (d.length > 6 || (d.length > 1 && d.startsWith('0'))) return d.split('').map((c) => germanNumber(int.parse(c))).join(' ');
      return germanNumberSpoken(int.parse(d));
    });
  } else {
    t = t.replaceAll('&', ' and ');
  }
  // Klammern als kurze Pause, Schrägstriche zwischen Wörtern als „oder“
  t = t.replaceAll(RegExp(r'\s*[()\[\]]\s*'), ', ');
  t = t.replaceAllMapped(RegExp(r'(\p{L})/(\p{L})', unicode: true), (m) => '${m.group(1)} ${language == 'en' ? 'or' : 'oder'} ${m.group(2)}');
  t = t.replaceAll(RegExp(r'["„“”«»]'), '');
  // Bindestriche zwischen Wortteilen als Leerzeichen: „Open-Source-Modelle“, „E-Mail-Adresse“ – sonst verschluckt die Stimme Teile
  if (language != 'en') t = t.replaceAllMapped(RegExp(r'(\p{L})-(?=\p{L})', unicode: true), (m) => '${m.group(1)} ');
  t = t.replaceAllMapped(RegExp(r'\s*,\s*([.!?])'), (m) => m.group(1)!);
  t = t.replaceAll(RegExp(r'\s*,\s*(,\s*)+'), ', ').replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'^[,\s]+'), '').trim();
  for (var i = 0; i < held.length; i++) {
    t = t.replaceAll(String.fromCharCode(0xE100 + i), '$speechEnOpen${held[i]}$speechEnClose');
  }
  return t;
}

const _months = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];
const _ones = ['null', 'eins', 'zwei', 'drei', 'vier', 'fünf', 'sechs', 'sieben', 'acht', 'neun', 'zehn', 'elf', 'zwölf', 'dreizehn',
  'vierzehn', 'fünfzehn', 'sechzehn', 'siebzehn', 'achtzehn', 'neunzehn'];
const _tens = ['', '', 'zwanzig', 'dreißig', 'vierzig', 'fünfzig', 'sechzig', 'siebzig', 'achtzig', 'neunzig'];

/// 0 … 999 999 auf Deutsch ausgeschrieben (2026 → zweitausendsechsundzwanzig).
String germanNumber(int n) {
  if (n < 0) return 'minus ${germanNumber(-n)}';
  if (n < 20) return _ones[n];
  if (n < 100) {
    final o = n % 10;
    return o == 0 ? _tens[n ~/ 10] : '${o == 1 ? 'ein' : _ones[o]}und${_tens[n ~/ 10]}';
  }
  if (n < 1000) {
    final h = n ~/ 100, r = n % 100;
    return '${h == 1 ? 'ein' : _ones[h]}hundert${r == 0 ? '' : germanNumber(r)}';
  }
  if (n < 1000000) {
    final k = n ~/ 1000, r = n % 1000;
    return '${k == 1 ? 'ein' : germanNumber(k)}tausend${r == 0 ? '' : germanNumber(r)}';
  }
  return '$n';
}

/// Zahl zum Sprechen: lange Zahlwörter an „tausend“ getrennt („zweitausend vierhundert“) – neuronale Stimmen
/// verschlucken sonst Silben in einem einzigen langen Wort.
String germanNumberSpoken(int n) {
  if (n < 1000 || n >= 1000000) return germanNumber(n);
  final k = n ~/ 1000, r = n % 1000;
  return '${k == 1 ? 'eintausend' : '${germanNumber(k)}tausend'}${r == 0 ? '' : ' ${germanNumber(r)}'}';
}

/// Jahreszahl wie gesprochen: 1998 → neunzehnhundert achtundneunzig, 2026 → zweitausend sechsundzwanzig, 1900 → neunzehnhundert.
String germanYear(int y) {
  if (y >= 1100 && y < 2000) {
    final r = y % 100;
    return '${germanNumber(y ~/ 100)}hundert${r == 0 ? '' : ' ${germanNumber(r)}'}';
  }
  return germanNumberSpoken(y);
}

/// Ordnungszahl im Dativ/Akkusativ („am ersten“, „den dritten“, „zum zwanzigsten“).
String germanOrdinal(int n) {
  const special = {1: 'ersten', 3: 'dritten', 7: 'siebten', 8: 'achten'};
  if (special.containsKey(n)) return special[n]!;
  return n < 20 ? '${germanNumber(n)}ten' : '${germanNumber(n)}sten';
}

List<String> _echoTokens(String s) => normalizeForSpeech(s)
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .toList();

/// Eigenes Echo aus dem Gehörten entfernen: Am Lautsprecher hört das Mikrofon die eigene Antwort mit.
/// [spoken] = zuletzt gesprochene Sätze. Liefert null, wenn das Gehörte (fast) nur Echo ist,
/// sonst den Rest (ein vorne angehängtes Echo wird abgeschnitten). Kurze Antworten („Ja“) bleiben immer.
String? withoutEcho(String heard, Iterable<String> spoken) {
  final vocab = <String>{for (final s in spoken) ..._echoTokens(s)};
  if (vocab.isEmpty) return heard;
  final words = heard.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  bool echoWord(String w) {
    final t = _echoTokens(w);
    return t.isNotEmpty && t.every(vocab.contains);
  }

  final flags = [for (final w in words) echoWord(w)];
  final all = _echoTokens(heard);
  final hits = all.where(vocab.contains).length;
  if (words.length >= 3 && all.isNotEmpty && hits / all.length >= 0.75) return null;
  // vorne angehängtes Echo („… Anfang Januar. Mann, das ist ja kalt“) abschneiden
  var lead = 0;
  while (lead < words.length && flags[lead]) {
    lead++;
  }
  if (lead >= 4 && lead < words.length) return words.sublist(lead).join(' ');
  return heard;
}
