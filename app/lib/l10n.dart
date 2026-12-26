// Sprache der Oberfläche: Deutsch (Quelltext) oder Englisch (Übersetzungstabelle).
// tr('Deutscher Text') liefert in Englisch die Übersetzung – fehlt sie, bleibt der deutsche Text.

import 'l10n_en.dart';

/// 'de' oder 'en' – wird beim Start aus den Einstellungen gesetzt
String appLang = 'de';

bool get isEnglish => appLang == 'en';

String tr(String de) => appLang == 'en' ? (enStrings[de] ?? de) : de;

/// Zusammengesetzte Kurztexte (Zeitpläne, Abstände, Auslöser): ganzer Text aus der Tabelle, sonst bekannte Teile ersetzen.
/// Text in Anführungszeichen stammt vom Nutzer und bleibt unverändert.
String trPhrase(String de) {
  if (!isEnglish) return de;
  final whole = enStrings[de];
  if (whole != null) return whole;
  return de.splitMapJoin(RegExp('„[^“]*“'), onMatch: (m) => '“${m[0]!.substring(1, m[0]!.length - 1)}”', onNonMatch: (part) {
    var s = part;
    for (final (re, en) in _phrases) {
      s = s.replaceAllMapped(re, (m) => m.groupCount == 0 ? en : en.replaceFirst('#', m[1]!));
    }
    return s;
  });
}

final _phrases = <(RegExp, String)>[
  (RegExp('plant die Schritte'), 'planning the steps'),
  (RegExp('wartet auf dich'), 'waiting for you'),
  (RegExp('pausiert bei'), 'paused at'),
  (RegExp('Problem bei'), 'problem at'),
  (RegExp('abgebrochen'), 'cancelled'),
  (RegExp('fertig'), 'done'),
  (RegExp('Schritte'), 'steps'),
  (RegExp('Schritt'), 'Step'),
  (RegExp(r'alle (\d+) (?:min|Minuten)'), 'every # min'),
  (RegExp(r'alle (\d+) (?:h|Stunden)'), 'every # hours'),
  (RegExp(r'alle (\d+) Tage'), 'every # days'),
  (RegExp('jede Minute'), 'every minute'),
  (RegExp('stündlich'), 'hourly'),
  (RegExp('täglich'), 'daily'),
  (RegExp('wöchentlich'), 'weekly'),
  (RegExp('Mo–Fr'), 'Mon–Fri'),
  (RegExp(' Uhr'), ''),
  (RegExp('beobachtet'), 'watches'),
  (RegExp('enthält nicht'), 'does not contain'),
  (RegExp('enthält'), 'contains'),
];
