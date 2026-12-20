// „Behalte das im Blick“ (Mac): Junels beobachtet das Fenster einer freigegebenen App und meldet sich von selbst,
// wenn eintritt, was du gesagt hast („sag mir, wenn der Build fertig ist“, „wenn sich die Zahl ändert“).
//
// Günstig zuerst: In Abständen liest Junels den Fenstertext über die Bedienungshilfen (ohne das Fenster nach vorne
// zu holen) und vergleicht ihn mit dem letzten Stand. Erst bei einer Änderung prüft das Sprachmodell die Bedingung.
// Hat das Fenster keinen lesbaren Text, nimmt Junels ein Bildschirmfoto, vergleicht ein kleines Vorschaubild und
// fragt nur bei sichtbarer Änderung das Bildmodell. Aufnahmen bleiben nur im Speicher bzw. werden sofort gelöscht –
// nur das Foto des Treffers bleibt (zum Nachsehen).
// Beobachtungen gelten für diese Sitzung (nach einem Neustart sind sie weg) und enden spätestens nach der Dauer.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/foundation.dart';

class ScreenWatch {
  ScreenWatch({required this.id, required this.appId, required this.appName, required this.condition, required this.interval, required this.until});
  final String id;
  final String appId;
  final String appName;

  /// Bedingung in Worten („Build fertig“) – leer = jede Änderung
  final String condition;
  final Duration interval;
  final DateTime until;
  final DateTime started = DateTime.now();

  /// text | bild
  String mode = 'text';
  String status = 'beobachtet';
  int checks = 0;
  int changes = 0;
  DateTime? lastCheck;
  String? lastNote;

  /// Treffer: Grund + (bei Bild-Modus) Foto
  String? hit;
  String? hitImage;
  bool get active => hit == null && status != 'beendet';

  String? _lastText;
  Uint8List? _lastThumb;
  int _emptyReads = 0;
  DateTime? _lastJudge;
  Timer? _timer;
  bool _busy = false;

  /// „jede Änderung“?
  bool get anyChange =>
      condition.trim().isEmpty ||
      RegExp(r'^(wenn )?(sich )?(irgend)?(was|etwas)?\s*(ändert|änderung|anders|neu(e|es)?|tut|bewegt)', caseSensitive: false).hasMatch(condition.trim()) ||
      RegExp(r'\b(sobald|wenn) sich (was|etwas|die zahl|der wert|der text|das) (ändert|tut)\b', caseSensitive: false).hasMatch(condition);
}

/// Zeilen ohne Element-Nummern („[12] Knopf: OK“ → „Knopf: OK“), leere weg
List<String> normalizeWindowText(String t) => [
      for (final l in t.split('\n'))
        if (l.trim().isNotEmpty) l.replaceFirst(RegExp(r'^\s*\[\d+\]\s*'), '').trim(),
    ];

/// Neue oder geänderte Zeilen gegenüber vorher
List<String> changedLines(String before, String after) {
  final old = normalizeWindowText(before).toSet();
  return [for (final l in normalizeWindowText(after)) if (!old.contains(l)) l];
}

/// Graustufen-Vorschau 32×32 aus einem RGB-Bild – zum günstigen Vergleich
Uint8List thumb32(RasterImage img) {
  final out = Uint8List(32 * 32);
  for (var y = 0; y < 32; y++) {
    for (var x = 0; x < 32; x++) {
      final sx = (x * img.width / 32).floor(), sy = (y * img.height / 32).floor();
      final i = (sy * img.width + sx) * 3;
      out[y * 32 + x] = ((img.rgb[i] * 3 + img.rgb[i + 1] * 6 + img.rgb[i + 2]) / 10).round();
    }
  }
  return out;
}

/// mittlerer Unterschied 0..255
double thumbDiff(Uint8List a, Uint8List b) {
  var s = 0;
  for (var i = 0; i < a.length && i < b.length; i++) {
    s += (a[i] - b[i]).abs();
  }
  return s / a.length;
}

class ScreenWatchService extends ChangeNotifier {
  ScreenWatchService({
    required this.readWindow,
    required this.screenshot,
    required this.judgeText,
    required this.judgeImage,
    required this.report,
    required this.keepImage,
  });

  /// Fenstertext der App (ohne nach vorne zu holen)
  final Future<String> Function(String appId) readWindow;

  /// Bildschirmfoto des App-Fensters → Pfad (PNG)
  final Future<String> Function(String appId) screenshot;

  /// Sprachmodell: ist die Bedingung erfüllt? (ja, Grund)
  final Future<(bool, String)> Function(String condition, String changed, String whole) judgeText;

  /// Bildmodell: ist die Bedingung auf dem Bild erfüllt?
  final Future<(bool, String)> Function(String condition, String path) judgeImage;

  /// Melden (Benachrichtigung, im Gespräch auch Stimme)
  final Future<void> Function(ScreenWatch w, String text) report;

  /// Treffer-Foto behalten → neuer Pfad
  final Future<String> Function(String path) keepImage;

  final List<ScreenWatch> watches = [];

  List<ScreenWatch> get active => watches.where((w) => w.active).toList();

  ScreenWatch start({required String appId, required String appName, required String condition, int intervalSec = 30, int minutes = 120}) {
    final w = ScreenWatch(
      id: 'sw-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
      appId: appId,
      appName: appName,
      condition: condition.trim(),
      interval: Duration(seconds: intervalSec.clamp(10, 600)),
      until: DateTime.now().add(Duration(minutes: minutes.clamp(1, 720))),
    );
    watches.insert(0, w);
    if (watches.length > 20) watches.removeLast();
    w._timer = Timer.periodic(w.interval, (_) => unawaited(tick(w)));
    unawaited(tick(w)); // Ausgangsstand gleich merken
    notifyListeners();
    return w;
  }

  void stop(ScreenWatch w, [String? note]) {
    w._timer?.cancel();
    w._timer = null;
    if (w.hit == null) w.status = 'beendet';
    if (note != null) w.lastNote = note;
    notifyListeners();
  }

  /// Beendete/gemeldete Beobachtung aus der Liste nehmen
  void remove(ScreenWatch w) {
    stop(w);
    watches.remove(w);
    notifyListeners();
  }

  void stopAll() {
    for (final w in active) {
      stop(w);
    }
  }

  Future<void> tick(ScreenWatch w) async {
    if (!w.active || w._busy) return;
    if (DateTime.now().isAfter(w.until)) {
      stop(w, 'Zeit abgelaufen – nichts gemeldet');
      return;
    }
    w._busy = true;
    try {
      w.checks++;
      w.lastCheck = DateTime.now();
      if (w.mode == 'text') {
        await _tickText(w);
      } else {
        await _tickImage(w);
      }
      w.status = w.hit != null ? 'gemeldet' : 'beobachtet';
    } catch (e) {
      w.lastNote = '$e';
      // Fenster weg / App beendet: nach mehreren Fehlschlägen aufhören
      if (w.checks > 3 && '$e'.contains(RegExp('nicht (gefunden|offen|geöffnet)|läuft nicht', caseSensitive: false))) stop(w);
    } finally {
      w._busy = false;
      notifyListeners();
    }
  }

  Future<void> _tickText(ScreenWatch w) async {
    final text = await readWindow(w.appId);
    if (normalizeWindowText(text).isEmpty) {
      if (++w._emptyReads >= 2) w.mode = 'bild'; // nichts lesbar → Bild-Vergleich
      return;
    }
    final before = w._lastText;
    w._lastText = text;
    if (before == null) return; // Ausgangsstand
    final changed = changedLines(before, text);
    if (changed.isEmpty) return;
    w.changes++;
    if (w.anyChange) {
      await _hit(w, 'Geändert: ${changed.take(4).join(' · ')}');
      return;
    }
    // Wort in Anführungszeichen: direkt prüfen, ohne Modell
    final quoted = RegExp(r'[„"“]([^„"“”]{2,60})[“"”]').firstMatch(w.condition)?.group(1);
    if (quoted != null) {
      final m = changed.where((l) => l.toLowerCase().contains(quoted.toLowerCase())).firstOrNull;
      if (m != null) await _hit(w, m);
      return;
    }
    // Modell höchstens alle 20 s
    if (w._lastJudge != null && DateTime.now().difference(w._lastJudge!) < const Duration(seconds: 20)) return;
    w._lastJudge = DateTime.now();
    final whole = normalizeWindowText(text).join('\n');
    final (yes, why) = await judgeText(w.condition, changed.take(40).join('\n'), whole.length > 3000 ? whole.substring(0, 3000) : whole);
    if (yes) await _hit(w, why);
  }

  Future<void> _tickImage(ScreenWatch w) async {
    final path = await screenshot(w.appId);
    var keep = false;
    try {
      final img = decodePng(await File(path).readAsBytes());
      final th = thumb32(img);
      final before = w._lastThumb;
      w._lastThumb = th;
      if (before == null || thumbDiff(before, th) < 3) return;
      w.changes++;
      if (w.anyChange) {
        keep = true;
        await _hit(w, 'Das Fenster hat sich sichtbar verändert.', image: path);
        return;
      }
      if (w._lastJudge != null && DateTime.now().difference(w._lastJudge!) < const Duration(seconds: 30)) return;
      w._lastJudge = DateTime.now();
      final (yes, why) = await judgeImage(w.condition, path);
      if (yes) {
        keep = true;
        await _hit(w, why, image: path);
      }
    } finally {
      if (!keep) unawaited(File(path).delete().then((_) {}, onError: (_) {}));
    }
  }

  Future<void> _hit(ScreenWatch w, String why, {String? image}) async {
    w.hit = why.trim().isEmpty ? 'Bedingung erfüllt' : why.trim();
    if (image != null) {
      try {
        w.hitImage = await keepImage(image);
      } catch (_) {}
    }
    w._timer?.cancel();
    w._timer = null;
    w.status = 'gemeldet';
    notifyListeners();
    await report(w, w.condition.isEmpty ? w.hit! : '${w.condition}: ${w.hit}');
  }
}

/// Werkzeug „im_blick“: Fenster einer freigegebenen Mac-App beobachten.
class ScreenWatchTool extends AgentTool {
  ScreenWatchTool(this.service, {required this.apps});
  final ScreenWatchService service;

  /// freigegebene Apps (Name, Bundle-ID)
  final List<(String, String)> Function() apps;

  @override
  String get name => 'im_blick';
  @override
  String get title => 'Im Blick behalten';
  @override
  String get keywords => 'beobachten im blick behalten bescheid sagen wenn fertig fenster bildschirm build download warten melden';
  @override
  String get description =>
      'Mac: beobachtet das Fenster einer freigegebenen App und meldet sich von selbst, wenn die Bedingung eintritt '
      '(„Build fertig“, „Download abgeschlossen“, leer = jede Änderung; Text in Anführungszeichen = genau dieser Text erscheint). '
      'aktion=starten mit app und bedingung (intervall Sekunden, dauer Minuten optional), liste, stoppen (app oder alle). '
      'Freigegeben: ${apps().isEmpty ? '(keine – Einstellungen → Erweiterungen → Apps steuern → „Bildschirm bedienen“)' : apps().map((a) => a.$1).join(', ')}.';
  @override
  List<ToolParam> get params => const [
        ToolParam('aktion', ParamType.enumeration, 'was tun', values: ['starten', 'liste', 'stoppen']),
        ToolParam('app', ParamType.string, 'App-Name'),
        ToolParam('bedingung', ParamType.string, 'Wann melden, in Worten (leer = jede Änderung)'),
        ToolParam('intervall', ParamType.integer, 'Prüfabstand in Sekunden (Standard 30)'),
        ToolParam('dauer', ParamType.integer, 'Höchstens so viele Minuten beobachten (Standard 120)'),
      ];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    if (!Platform.isMacOS) throw ToolException('Bildschirm beobachten gibt es nur am Mac.');
    final action = '${args['aktion'] ?? 'liste'}';
    final appName = '${args['app'] ?? ''}'.trim();
    if (action == 'liste') {
      final a = service.active;
      return a.isEmpty
          ? 'Gerade wird nichts beobachtet.'
          : a.map((w) => '- ${w.appName}: ${w.condition.isEmpty ? 'jede Änderung' : w.condition} (alle ${w.interval.inSeconds} s, bis ${w.until.hour}:${w.until.minute.toString().padLeft(2, '0')})').join('\n');
    }
    if (action == 'stoppen') {
      final hit = service.active.where((w) => appName.isEmpty || appName == 'alle' || w.appName.toLowerCase().contains(appName.toLowerCase())).toList();
      for (final w in hit) {
        service.stop(w);
      }
      return hit.isEmpty ? 'Es lief keine passende Beobachtung.' : '${hit.length} Beobachtung(en) beendet.';
    }
    final list = apps();
    final n = appName.toLowerCase();
    final app = list.where((a) => a.$1.toLowerCase() == n || a.$2.toLowerCase() == n).firstOrNull ??
        (n.isEmpty ? null : list.where((a) => a.$1.toLowerCase().contains(n) || n.contains(a.$1.toLowerCase())).firstOrNull);
    if (app == null) {
      throw ToolException('„$appName“ ist nicht freigegeben. Freigegeben: ${list.isEmpty ? 'keine' : list.map((a) => a.$1).join(', ')}. '
          'Hinweis für den Nutzer: Einstellungen → Erweiterungen → Apps steuern → „Bildschirm bedienen“ einschalten.');
    }
    final w = service.start(
      appId: app.$2,
      appName: app.$1,
      condition: '${args['bedingung'] ?? ''}',
      intervalSec: int.tryParse('${args['intervall'] ?? ''}') ?? 30,
      minutes: int.tryParse('${args['dauer'] ?? ''}') ?? 120,
    );
    return 'Ich behalte „${w.appName}“ im Blick (${w.condition.isEmpty ? 'jede Änderung' : w.condition}), prüfe alle ${w.interval.inSeconds} s '
        'bis ${w.until.hour}:${w.until.minute.toString().padLeft(2, '0')} und melde mich von selbst. Beenden: Skills & Abläufe → Beobachtet → Im Blick, '
        'oder „hör auf zu beobachten“.';
  }
}
