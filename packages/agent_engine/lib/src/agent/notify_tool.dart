// Push-Nachricht an den Nutzer – sofort oder zu einem Zeitpunkt (Erinnerung).

import 'tool.dart';

/// Liest Zeitangaben wie "", "jetzt", "in 30 Minuten", "in 2 h", "15:00",
/// "morgen 8:30", "2026-12-24 18:00". Liefert null für "sofort".
/// Wirft [FormatException], wenn nichts erkannt wird.
DateTime? parseWhen(String raw, DateTime now) {
  var s = raw.trim().toLowerCase().replaceAll('uhr', '').replaceAll(RegExp(r'^["„“]+|["„“]+$'), '').trim();
  // Kleine Modelle schreiben die Erklärung („leer = sofort“) gern wörtlich hin
  if (s.isEmpty || const {'jetzt', 'sofort', 'now', 'leer', 'empty', 'none', 'null', '-', 'gleich', 'asap'}.contains(s)) return null;
  // Zahlwörter: „in einer Stunde“, „in zwei Minuten“, „in einer halben Stunde“
  s = s
      .replaceAll(RegExp(r'\bin einer halben stunde\b'), 'in 30 min')
      .replaceAll(RegExp(r'\bin einer viertelstunde\b'), 'in 15 min')
      .replaceAllMapped(RegExp(r'\b(eine[rnm]?|ein|zwei|drei|vier|fünf|zehn|zwanzig|dreißig)\b'),
          (m) => const {'ein': '1', 'eine': '1', 'einer': '1', 'einen': '1', 'einem': '1', 'zwei': '2', 'drei': '3', 'vier': '4',
                'fünf': '5', 'zehn': '10', 'zwanzig': '20', 'dreißig': '30'}[m.group(1)!] ?? m.group(0)!);
  final rel = RegExp(r'^in\s+(\d+(?:[.,]\d+)?)\s*(s|sek\w*|sec\w*|m|min\w*|h|std\w*|stunde\w*|hour\w*|t|tag\w*|d|day\w*)$').firstMatch(s);
  if (rel != null) {
    final v = double.parse(rel.group(1)!.replaceAll(',', '.'));
    final u = rel.group(2)!;
    final secs = u.startsWith('s')
        ? v
        : (u.startsWith('h') || u.startsWith('std') || u.startsWith('stunde'))
            ? v * 3600
            : (u.startsWith('t') || u.startsWith('d'))
                ? v * 86400
                : v * 60;
    return now.add(Duration(seconds: secs.round()));
  }
  final iso = DateTime.tryParse(s.replaceFirst(' ', 'T'));
  if (iso != null) return iso;
  final de = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{2,4})?\s*(\d{1,2})[:.](\d{2})$').firstMatch(s);
  if (de != null) {
    var y = de.group(3) == null ? now.year : int.parse(de.group(3)!);
    if (y < 100) y += 2000;
    return DateTime(y, int.parse(de.group(2)!), int.parse(de.group(1)!), int.parse(de.group(4)!), int.parse(de.group(5)!));
  }
  final t = RegExp(r'^(heute|morgen|übermorgen)?\s*(?:um\s*)?(\d{1,2})(?:[:.](\d{2}))?$').firstMatch(s);
  if (t != null) {
    final day = switch (t.group(1)) { 'morgen' => 1, 'übermorgen' => 2, _ => 0 };
    var d = DateTime(now.year, now.month, now.day + day, int.parse(t.group(2)!), int.parse(t.group(3) ?? '0'));
    if (t.group(1) == null && !d.isAfter(now)) d = d.add(const Duration(days: 1));
    return d;
  }
  throw FormatException('Zeitangabe nicht verstanden: "$raw"');
}

/// [kind]: aktion | warnung | erinnerung | ergebnis | info (leer = automatisch).
typedef NotifySender = Future<void> Function(String title, String text, DateTime? at, String kind, bool calendar);

class NotifyTool extends AgentTool {
  NotifyTool(this.send, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final NotifySender send;
  final DateTime Function() _clock;

  @override
  String get name => 'send_notification';
  @override
  String get keywords => 'erinnere erinnerung erinnern benachrichtigung push mitteilung später wecker uhr';
  @override
  String get title => 'Push-Nachricht senden';
  @override
  String get description =>
      'Schickt dem Nutzer eine Push-Benachrichtigung aufs Gerät – sofort oder als Erinnerung zu einer Zeit. '
      'when: leer = sofort, sonst z. B. "in 30 Minuten", "15:00", "morgen 8:30". '
      'art: erinnerung (Zeitpunkt, den der Nutzer will), aktion (NUR wenn er etwas tun muss, damit es weitergeht), '
      'warnung (NUR bei Fehler oder überschrittener Grenze, mit Zahl), ergebnis (etwas ist fertig), info (sonst). '
      'Titel ≤ 40 Zeichen sagt was, Text sagt was jetzt zu tun ist – konkrete Zahlen, keine Emojis. '
      'kalender: ja = zusätzlich als Termin in den Kalender eintragen (wenn der Nutzer das möchte oder „Termin“ sagt). '
      'Erinnerungen haben in der Meldung „Schlummern“ und „Erledigt“.';
  @override
  List<ToolParam> get params => const [
        ToolParam('title', ParamType.string, 'Kurzer Titel'),
        ToolParam('text', ParamType.string, 'Nachrichtentext'),
        ToolParam('when', ParamType.string, 'Zeitpunkt, z. B. "in 30 Minuten", "15:00", "morgen 8:30" – für sofort: ""'),
        ToolParam('art', ParamType.enumeration, 'Art der Meldung',
            values: ['erinnerung', 'aktion', 'warnung', 'ergebnis', 'info']),
        ToolParam('kalender', ParamType.enumeration, 'Auch als Kalendertermin eintragen', values: ['nein', 'ja']),
      ];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final title = (args['title'] ?? '').toString().trim();
    final text = (args['text'] ?? '').toString().trim();
    if (title.isEmpty && text.isEmpty) throw ToolException('title und text sind leer');
    final now = _clock();
    DateTime? at;
    try {
      at = parseWhen((args['when'] ?? '').toString(), now);
    } on FormatException catch (e) {
      throw ToolException('${e.message}. Beispiele: "in 30 Minuten", "15:00", "morgen 8:30".');
    }
    if (at != null && !at.isAfter(now)) at = null;
    final cal = '${args['kalender'] ?? ''}'.trim().toLowerCase() == 'ja';
    if (cal && at == null) throw ToolException('Für einen Kalendertermin braucht es eine Zeit (when).');
    await send(title.isEmpty ? 'Belvin' : title, text, at, (args['art'] ?? '').toString().trim(), cal);
    if (at == null) return 'Push-Nachricht gesendet.';
    final hh = at.hour.toString().padLeft(2, '0'), mm = at.minute.toString().padLeft(2, '0');
    final sameDay = at.year == now.year && at.month == now.month && at.day == now.day;
    return 'Erinnerung geplant für ${sameDay ? 'heute' : '${at.day}.${at.month}.${at.year}'} um $hh:$mm Uhr'
        '${cal ? ' und als Termin in den Kalender eingetragen' : ''}. In der Meldung gibt es „Schlummern“ und „Erledigt“.';
  }
}
