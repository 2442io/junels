// Vorschläge unter der letzten Antwort. Regel: Es steht nur etwas da, wenn es einen erkennbaren Anlass gibt –
// lieber nichts als eine Floskel („Gib mir ein Beispiel“ unter dem Wetter).

import '../l10n.dart';

/// Ein Vorschlag. [ask] = gleich schicken; sonst kommt er zum Ändern ins Eingabefeld.
class FollowUp {
  const FollowUp(this.text, {this.ask = false});
  final String text;
  final bool ask;
}

final _priceWord = RegExp(r'\d+[.,]?\d*\s?€|€\s?\d|EUR\b|\bPreis', caseSensitive: false);
final _weatherWord = RegExp(r'\b(wetter|regnet|regnen|schneit|temperatur|weather|forecast)', caseSensitive: false);

/// Vorschläge zur Antwort [text] auf [question]. [fast] = Art der Sofort-Antwort (Wetter, Kurs, Uhrzeit …).
List<FollowUp> followUpsFor({required String question, required String text, String fast = '', bool web = false}) {
  final out = <FollowUp>[];
  final q = question.toLowerCase();
  if (fast == 'wetter' || (_weatherWord.hasMatch(q) && question.length < 90)) {
    // Fragt Belvin nach dem Ort, antwortet man selbst
    if (text.contains('?')) return out;
    if (!RegExp(r'morgen|tomorrow').hasMatch(q)) out.add(FollowUp(tr('Und morgen?'), ask: true));
    if (!RegExp(r'wochenende|samstag|sonntag|weekend|saturday|sunday').hasMatch(q)) out.add(FollowUp(tr('Und am Wochenende?'), ask: true));
    return out;
  }
  // Uhrzeit, Kurs, Rechnen, Ziele …: fertig beantwortet
  if (fast.isNotEmpty) return out;
  if (web && _priceWord.hasMatch(text)) out.add(FollowUp(tr('Sag mir Bescheid, wenn der Preis fällt.')));
  if (text.contains('|') && text.contains('---')) out.add(FollowUp(tr('Mach daraus ein Dokument zum Herunterladen.')));
  if (text.length > 1200) out.add(FollowUp(tr('Fass das in drei Sätzen zusammen.'), ask: true));
  if (web && text.length > 200 && !text.trimRight().endsWith('?')) out.add(FollowUp(tr('Such noch genauer dazu.')));
  return out;
}
