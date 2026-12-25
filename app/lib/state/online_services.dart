// Feste Online-Dienste: immer dieselbe bekannte Adresse, kaum Daten (beim Wetter nur der Ort). Für sie darf man
// „Immer erlauben“ wählen – dann fragt Belvin nicht mehr nach, auch nicht in geplanten Aufgaben.
// Websuche und beliebige Seiten gehören bewusst nicht dazu: Ziel und Inhalt wechseln, Freigabe bleibt je Chat.

class OnlineService {
  const OnlineService(this.id, this.label, this.hosts, this.sends, this.match);
  final String id;

  /// Anzeigename („Wetter (Open-Meteo)“)
  final String label;
  final List<String> hosts;

  /// Was übertragen wird – für die Einstellungen
  final String sends;
  final String match;
}

const onlineServices = <OnlineService>[
  OnlineService('open-meteo', 'Wetter (Open-Meteo)', ['api.open-meteo.com', 'geocoding-api.open-meteo.com'], 'Ortsname bzw. Koordinaten', r'Open-Meteo'),
  OnlineService('yahoo-finance', 'Börsenkurse (Yahoo Finance)', ['query1.finance.yahoo.com', 'query2.finance.yahoo.com'], 'Name bzw. Kürzel der Aktie',
      r'Yahoo Finance'),
  OnlineService('open-food-facts', 'Produkt-Scan (Open Food Facts)', ['world.openfoodfacts.org'], 'Strichcode des Produkts', r'Open Food Facts'),
  OnlineService('news', 'Nachrichten-Feeds (ORF, Standard, tagesschau …)', ['rss.orf.at', 'www.derstandard.at', 'www.tagesschau.de', 'futurezone.at', 'www.heise.de', 'rss.golem.de'],
      'nichts außer dem Abruf des Feeds', r'^Nachrichten\b.* abrufen$'),
];

/// Welcher feste Dienst steckt hinter einer Internet-Anfrage? (null = keiner – dann gilt die Freigabe je Chat)
OnlineService? onlineServiceOf(String purpose) {
  for (final s in onlineServices) {
    if (RegExp(s.match, multiLine: true).hasMatch(purpose.trim())) return s;
  }
  return null;
}
