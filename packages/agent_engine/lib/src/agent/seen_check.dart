// Verbindliche Klicks: Das Ja des Nutzers gilt nur für das, was er gesehen hat, nichts wird aus Versehen doppelt
// ausgelöst, und „erledigt“ heißt nur, was die Seite auch zeigt. Reine Logik, ohne Browser.

import 'web_pilot.dart';

/// Was auf der Seite stand, als der Nutzer gefragt wurde.
class SeenPage {
  const SeenPage({required this.place, required this.label, this.facts = const [], this.agreed = const [], this.ids = const []});

  factory SeenPage.of({required String url, required String label, required String text, required List<Map<String, dynamic>> elements}) => SeenPage(
        place: _place(url),
        label: _one(label),
        facts: seenFacts(text),
        agreed: WebPilot.consents(elements),
        ids: [for (final e in elements) if (_one('${e['label']}') == _one(label)) '${e['id']}'],
      );

  /// Adresse ohne Zusätze (? und #)
  final String place;
  final String label;

  /// Zeilen mit Datum, Uhrzeit oder Preis
  final List<String> facts;

  /// Angekreuzte Einwilligungen
  final List<String> agreed;

  /// Alle Elemente mit dieser Aufschrift („Buchen“ kann mehrfach dastehen)
  final List<String> ids;

  /// Nummer desselben Knopfs auf der neu gelesenen Seite; null = weg oder nicht mehr eindeutig.
  String? again(SeenPage now, String id) {
    if (now.ids.isEmpty) return null;
    if (now.ids.length == 1) return now.ids.first;
    return now.ids.contains(id) && now.ids.length == ids.length ? id : null;
  }

  /// Was sich seither geändert hat – leer = die Freigabe gilt noch.
  List<String> changes(SeenPage now) {
    final out = <String>[];
    if (place != now.place) out.add('Es ist eine andere Seite offen: ${now.place}');
    final gone = [for (final f in facts) if (!now.facts.contains(f)) f];
    final fresh = [for (final f in now.facts) if (!facts.contains(f)) f];
    for (var i = 0; i < gone.length || i < fresh.length; i++) {
      if (i >= gone.length) {
        out.add('Neu: ${fresh[i]}');
      } else if (i >= fresh.length) {
        out.add('Nicht mehr da: ${gone[i]}');
      } else {
        out.add('Vorher: ${gone[i]} → jetzt: ${fresh[i]}');
      }
    }
    for (final a in now.agreed) {
      if (!agreed.contains(a)) out.add('Neu angekreuzt: $a');
    }
    // mehrere gleich beschriftete Knöpfe: Bei anderer Reihenfolge gehört die Nummer zu einem anderen Eintrag
    if (out.isEmpty && ids.length > 1 && facts.join('|') != now.facts.join('|')) out.add('Die Einträge stehen jetzt in einer anderen Reihenfolge');
    return out;
  }

  static String _place(String url) {
    final u = Uri.tryParse(url);
    return u == null ? url : '${u.host}${u.path}'.replaceFirst(RegExp(r'/$'), '');
  }

  static String _one(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Jedes Datum, jede Uhrzeit und jeder Preis mit den Worten davor – ohne laufende Uhren („noch 14:59“),
/// sonst wäre jede Seite „geändert“. Der Text der Seite kommt oft als eine einzige lange Zeile.
List<String> seenFacts(String text) {
  final t = text
      .replaceAll(RegExp(r'\b\d{1,2}:\d{2}:\d{2}\b'), ' ')
      .replaceAll(RegExp(r'\b\d{1,2}:\d{2}\s*(min|sek|sec)\w*', caseSensitive: false), ' ')
      .replaceAll(
          RegExp(r'\b(noch|verbleibend\w*|restzeit|läuft (in )?ab( in)?|abgelaufen in|expires( in)?|remaining|time left|countdown)\b\W{0,3}(für |etwa |ca\. |for )?\d{1,2}:\d{2}(?!\d|\s*(Uhr|h\b))',
              caseSensitive: false),
          ' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  final fact = RegExp(
      r'\b\d{1,2}\.\s?\d{1,2}\.(\d{2,4})?|\b\d{4}-\d{2}-\d{2}\b|\b\d{1,2}:\d{2}\b|(€|EUR|CHF|\$|£)\s?\d[\d.,]*\d|\d[\d.,]*\s?(€|EUR\b|CHF\b|\$|£)|'
      r'\b\d{1,2}\. (Jänner|Januar|Februar|März|April|Mai|Juni|Juli|August|September|Oktober|November|Dezember)\b',
      caseSensitive: false);
  final out = <String>[];
  var end = 0;
  for (final m in fact.allMatches(t)) {
    var before = t.substring(end, m.start);
    if (before.length > 32) before = before.substring(before.length - 32).replaceFirst(RegExp(r'^\S*\s'), '');
    out.add('$before${m.group(0)}'.replaceFirst(RegExp(r'^[^\p{L}\p{N}€$£]+', unicode: true), '').trim());
    end = m.end;
    if (out.length >= 24) break;
  }
  return out;
}

/// Merkt sich verbindliche Klicks eines Auftrags, damit nach einer Unterbrechung nichts zweimal ausgelöst wird.
class CommitLog {
  CommitLog({required this.before, required this.mark, this.lookOnly = false});

  /// Warnung für den Nutzer, wenn dieser Knopf hier schon einmal gedrückt wurde ('' = noch nie)
  final String Function(String label) before;

  /// Unmittelbar vor dem Klick – muss gespeichert sein, bevor geklickt wird
  final Future<void> Function(String label) mark;

  /// Nur nachsehen: Es wird nichts abgeschickt.
  final bool lookOnly;
}

String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

/// Steht [quote] wirklich im Text der Seite? [notJust]: Aufschriften, die allein nichts belegen –
/// ein Knopf „Termin buchen“ ist kein Beleg für eine Buchung.
bool proofOnPage(String page, String quote, {Iterable<String> notJust = const []}) {
  final q = _plain(quote);
  if (q.length < 3 || !' ${_plain(page)} '.contains(' $q ')) return false;
  return !notJust.any((l) => ' ${_plain(l)} '.contains(' $q '));
}

final _confirmed = RegExp(
    r'(vielen dank|danke)(?! für (ihr|dein|das|die) (interesse|verständnis|geduld|besuch|vertrauen))\b|erfolgreich (gebucht|gesendet|versendet|abgeschickt|übermittelt|abgeschlossen|angemeldet|gespeichert|erstellt|reserviert|registriert|storniert)|'
    r'(buchungs|bestell|auftrags|referenz|ticket|reservierungs|vorgangs|antrags|teilnahme)-?\s?(nummer|nr\.?|code|id)\W{0,3}((ist|lautet)\W{1,3})?(?=\S*\d)\S+|'
    r'\b(ist|wurde|wurden|sind) (\S+ ){0,4}(bestätigt|gebucht|gesendet|versendet|abgeschickt|übermittelt|reserviert|eingegangen|aufgenommen|gespeichert|angemeldet|storniert)\b|'
    r'thank you(?! for (visiting|your (interest|patience)))\b|(booking|order|reference|confirmation) (number|no\.?|id|code)\W{0,3}(is )?(?=\S*\d)\S+|'
    r'\b(is|has been|have been|was) (\S+ ){0,2}(confirmed|booked|sent|submitted|placed|received|cancelled)\b|successfully',
    caseSensitive: false);

/// Der Satz, mit dem die Seite den Abschluss bestätigt ('' = keiner).
String confirmationOn(String page) {
  final t = page.replaceAll(RegExp(r'[ \t]+'), ' ');
  var first = '';
  for (final m in _confirmed.allMatches(t)) {
    // Anfang des Satzes suchen, höchstens 60 Zeichen zurück
    final cut = t.substring(m.start < 60 ? 0 : m.start - 60, m.start);
    final before = cut.split(RegExp(r'[.!?\n|]\s?')).last;
    final rest = RegExp(r'^[^.!?\n|]{0,110}[.!?]?').firstMatch(t.substring(m.end))?.group(0) ?? '';
    final whole = '$before${m.group(0)}'.trim();
    // Verneinungen und Ankündigungen („sobald …“, „wenn …“) sind kein Beleg
    if (RegExp(r'\b(nicht|kein|keine|sobald|wenn|falls|nachdem|bevor|not|no|once|after|before|if|unless)\b', caseSensitive: false).hasMatch(whole)) continue;
    if (rest.trimRight().endsWith('?')) continue;
    final line = '$whole$rest'.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Eine Nummer sagt mehr als ein Dankeschön
    if (line.contains(RegExp(r'\d'))) return line;
    if (first.isEmpty) first = line;
  }
  return first;
}
