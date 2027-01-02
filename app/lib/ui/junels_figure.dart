import 'dart:async';
// Belvin als Figur: ein weiches Kissen mit Gesicht, kleinem Haken links unten und einem schwebenden Punkt.
// Grundfarbe Grün; die Farbe wechselt mit dem Anlass: Violett = Information, Gelb = Rückfrage, Rot = Warnung.
// Jede Bewegung zeigt einen echten Zustand – die Figur ist keine Verzierung.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:flutter/scheduler.dart';

import '../data/agent_face.dart';
import '../data/models.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../l10n.dart';
import '../state/voice_service.dart' show VoicePhase;
import 'floating_junels.dart' show junelsFloating;
import 'agent_head.dart';
import 'theme.dart';

/// Was Belvin gerade tut bzw. von dir braucht.
enum JunelsMood { idle, listening, working, info, ask, warn, done }

/// Zustand der Figur aus dem Stand aller Sachen: Arbeitet Belvin, sieht man das zuerst (dann ist die Figur bei der Arbeit –
/// was auf dich wartet, zeigen die Karten). Sonst: Warnung vor Rückfrage vor Information.
JunelsMood moodFromHints(Iterable<ChatHint> hints, {bool news = false}) {
  var ask = false, work = false, fresh = false;
  var warn = false;
  for (final h in hints) {
    if (h == ChatHint.error) warn = true;
    if (h == ChatHint.action || h == ChatHint.question) ask = true;
    if (h == ChatHint.running || h == ChatHint.queued) work = true;
    if (h == ChatHint.answer) fresh = true;
  }
  if (work) return JunelsMood.working;
  if (warn) return JunelsMood.warn;
  if (ask) return JunelsMood.ask;
  if (fresh || news) return JunelsMood.info;
  return JunelsMood.idle;
}

/// Zustand der Figur für die ganze App.
JunelsMood moodOf(AppController app) => moodFromHints(
      [
        for (final c in app.conversations)
          if (!AppController.isRoutineChat(c) && !app.convSnoozed(c)) app.hintFor(c),
        // Mitteilungen, die auf dich warten (Freigaben, Erinnerungen), zählen wie eine Rückfrage – so wie auf dem Startbild
        if (app.todoCount > 0) ChatHint.action,
      ],
      news: app.feedUnread > 0,
    );

/// Was die Figur auf dem Kopf trägt (nur im Himmel des Startbilds).
enum JunelsWear { none, umbrella, hat, santa, bunny, straw, inventor, astronaut, chef, dj, scholar, pirate, crown, professor, wizard, detective, knight, ninja, viking, clown, rockstar, hero, cowboy, explorer }

/// Kostüme, die man Belvin selbst anziehen kann (Einstellungen → Darstellung). Gelten überall statt der
/// Jahreszeit-Mütze; nur der Regenschirm geht vor.
const junelsCostumes = <String, (String, JunelsWear)>{
  'erfinder': ('Tüftler', JunelsWear.inventor),
  'astronaut': ('Astronaut', JunelsWear.astronaut),
  'koch': ('Koch', JunelsWear.chef),
  'dj': ('DJ', JunelsWear.dj),
  'professor': ('Professor', JunelsWear.professor),
  'gelehrter': ('Gelehrter', JunelsWear.scholar),
  'pirat': ('Pirat', JunelsWear.pirate),
  'krone': ('König', JunelsWear.crown),
  'zauberer': ('Zauberer', JunelsWear.wizard),
  'detektiv': ('Detektiv', JunelsWear.detective),
  'ritter': ('Ritter', JunelsWear.knight),
  'ninja': ('Ninja', JunelsWear.ninja),
  'wikinger': ('Wikinger', JunelsWear.viking),
  'clown': ('Clown', JunelsWear.clown),
  'rockstar': ('Rockstar', JunelsWear.rockstar),
  'held': ('Superheld', JunelsWear.hero),
  'cowboy': ('Cowboy', JunelsWear.cowboy),
  'forscher': ('Forscher', JunelsWear.explorer),
};

/// Das gewählte Kostüm (aus den Einstellungen), null = Jahreszeit und Wetter entscheiden.
final junelsCostume = ValueNotifier<JunelsWear?>(null);

/// Kostüm passend zur laufenden Anfrage (Kochen → Koch, Reise → Forscher …); geht vor dem gewählten.
final junelsTaskCostume = ValueNotifier<JunelsWear?>(null);

/// Welches Kostüm zu einer Anfrage passt – oder null. Erste passende Regel gewinnt.
JunelsWear? costumeForRequest(String text) {
  final t = text.toLowerCase();
  const rules = <(String, JunelsWear)>[
    (r'wissensnetz|doppelt gebaut|joint venture|statistik|analysier|forschung|studie|experiment|chemie|physik|formel|berechne|knowledge web|research|analy[sz]e', JunelsWear.professor),
    (r'automatisier|jeden (tag|morgen|abend|montag)|täglich|wöchentlich|zeitplan|routine|von selbst|automat|every (day|morning)|schedule', JunelsWear.wizard),
    (r'barcode|zutat|inhaltsstoff|rezept|kochen|koch |backen|essen|mittagessen|abendessen|frühstück|recipe|cook|bake|ingredient', JunelsWear.chef),
    (r'weltraum|planet|rakete|mond|sterne|galaxie|nasa|space|rocket|astronom', JunelsWear.astronaut),
    (r'reise|urlaub|flug|hotel|wandern|ausflug|sehenswürdig|route|trip|travel|flight|hike|vacation', JunelsWear.explorer),
    (r'passwort|sicherheit|datenschutz|privatsphäre|verschlüssel|virus|hack|password|security|privacy', JunelsWear.knight),
    (r'wikinger|skandinav|norweg|island|viking', JunelsWear.viking),
    (r'pirat|schatz|segel|boot|insel|meer|treasure|sail', JunelsWear.pirate),
    (r'cowboy|western|pferd|ranch|horse', JunelsWear.cowboy),
    (r'witz|lustig|fasching|karneval|party|geburtstag|scherz|joke|funny|birthday', JunelsWear.clown),
    (r'gitarre|konzert|band|rock|festival|guitar|concert', JunelsWear.rockstar),
    (r'musik|song|lied|playlist|spotify|podcast|music', JunelsWear.dj),
    (r'notfall|hilf mir schnell|rette|dringend|emergency|urgent|rescue', JunelsWear.hero),
    (r'schnell erledig|kurz und knapp|still und leise|heimlich|ninja|quietly', JunelsWear.ninja),
    (r'code|programmier|bug|fehler im|script|skript|flutter|php|python|api|repo|github|bastel|baue mir|erfinde|invent|program', JunelsWear.inventor),
    (r'such|finde|recherch|vergleich|herausfinden|wer ist|was kostet|preis|search|find|compare|look up', JunelsWear.detective),
    (r'lern|prüfung|studium|uni|schule|hausaufgabe|vokabel|erklär|zusammenfass|übersetz|learn|exam|study|explain|summar|translat', JunelsWear.scholar),
    (r'strategie|business|verkauf|umsatz|firma|unternehmen|führung|könig|strategy|sales|revenue|company', JunelsWear.crown),
  ];
  for (final (re, wear) in rules) {
    if (RegExp(re).hasMatch(t)) return wear;
  }
  return null;
}

/// Wie die Figur im Himmel aussieht – nach Wetter, Jahreszeit und Festtag.
class JunelsLook {
  const JunelsLook({this.wear = JunelsWear.none, this.shades = false, this.windy = false, this.pointing = false});
  final JunelsWear wear;

  /// Sonnenbrille (Sonne am Tag).
  final bool shades;

  /// Der Wind zerrt an ihr.
  final bool windy;

  /// Hinweis aufs Schnellmenü: Ihr Punkt (oder die Bommel) ist gerade unterwegs, sie schaut hinterher.
  final bool pointing;
  JunelsLook point(bool on) => on == pointing ? this : JunelsLook(wear: wear, shades: shades, windy: windy, pointing: on);

  /// Festtage und Jahreszeit berücksichtigen (für die zeitlosen Bilder der Webseite abschaltbar).
  static bool seasonal = true;

  /// Ab dieser Windstärke (km/h) wird die Figur verblasen.
  static const windFrom = 30;

  /// Ostersonntag eines Jahres (gregorianisch).
  static DateTime easter(int year) {
    final a = year % 19, b = year ~/ 100, c = year % 100;
    final d = b ~/ 4, e = b % 4, f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3;
    final h = (19 * a + b - d - g + 15) % 30;
    final i = c ~/ 4, k = c % 4;
    final l = (32 + 2 * e + 2 * i - h - k) % 7;
    final m = (a + 11 * h + 22 * l) ~/ 451;
    final month = (h + l - 7 * m + 114) ~/ 31, day = (h + l - 7 * m + 114) % 31 + 1;
    return DateTime(year, month, day);
  }

  /// Regen und Gewitter: Schirm (geht immer vor) · Advent bis Stefanitag: rote Weihnachtsmütze ·
  /// Karfreitag bis Ostermontag: Hasenohren · Schnee oder Winter (Dez–Feb): Mütze · Sonne am Tag: Strohhut und
  /// Sonnenbrille (im Winter Mütze und Sonnenbrille) · starker Wind: sie wird verblasen.
  static JunelsLook of(String? kind, DateTime day, {bool night = false, num? wind}) {
    final e = easter(day.year);
    final d = DateTime(day.year, day.month, day.day);
    final xmas = seasonal && day.month == 12 && day.day <= 26;
    final eastertide = seasonal && !d.isBefore(e.subtract(const Duration(days: 2))) && !d.isAfter(e.add(const Duration(days: 1)));
    final winter = seasonal && (day.month == 12 || day.month <= 2);
    final sunny = kind == 'sun' && !night;
    final wear = kind == 'rain' || kind == 'storm'
        ? JunelsWear.umbrella
        : xmas
            ? JunelsWear.santa
            : eastertide
                ? JunelsWear.bunny
                : kind == 'snow' || winter
                    ? JunelsWear.hat
                    : sunny
                        ? JunelsWear.straw
                        : JunelsWear.none;
    return JunelsLook(wear: wear, shades: sunny, windy: (wind ?? 0) >= windFrom);
  }
}

/// Kleine Gesten der Figur – einmal abgespielt, über ihrer Grundbewegung.
enum JunelsGesture {
  /// winkt mit dem Ärmchen
  wave(1700),

  /// der Ball blinkt dreimal
  blinkDot(1500),

  /// der Ball kreist einmal um sie herum
  orbit(1900),

  /// ein kleiner Hüpfer
  hop(700),

  /// schaut nach links und rechts
  look(1700),

  /// dreht sich einmal um sich selbst
  spin(900),

  /// nickt zweimal
  nod(900);

  const JunelsGesture(this.ms);
  final int ms;

  /// Geste, mit der die Figur einen neuen Zustand ankündigt (null: keine).
  static JunelsGesture? onEnter(JunelsMood from, JunelsMood to) => switch (to) {
        _ when from == to => null,
        JunelsMood.ask => JunelsGesture.wave,
        JunelsMood.info => JunelsGesture.blinkDot,
        JunelsMood.done => JunelsGesture.hop,
        JunelsMood.idle when from == JunelsMood.working => JunelsGesture.hop,
        JunelsMood.idle when from == JunelsMood.listening => JunelsGesture.nod,
        _ => null,
      };

  /// Mit Schirm, Mütze & Co. gibt es keinen freien Ball – dann hüpft sie statt ihn blinken oder kreisen zu lassen.
  static JunelsGesture fit(JunelsGesture g, JunelsWear wear) => wear != JunelsWear.none && (g == blinkDot || g == orbit) ? hop : g;

  /// Was sie von sich aus tut, wenn nichts los ist – der Reihe nach, damit es nicht eintönig wird.
  static const idle = [look, blinkDot, orbit, wave, spin, look, orbit, nod];
}

/// Farbe zum Zustand: Agents bleiben in ihrer Farbe, nur „braucht dich“ und „Fehler“ färben auch sie um.
Color agentTone(JunelsMood m, AppColors c, AgentFace? face) =>
    face == null || m == JunelsMood.ask || m == JunelsMood.warn ? JunelsFigure.colorOf(m, c) : Color(face.color);

class JunelsFigure extends StatefulWidget {
  const JunelsFigure({super.key, required this.mood, this.size = 44, this.look = const JunelsLook(), this.playful = false, this.greet = false, this.face, this.calm = false});

  /// Ein Agent statt Belvin: eigene Farbe, Kopfform und Haare, sonst alles wie bei Belvin.
  final AgentFace? face;

  /// Für Listen mit vielen Figuren: In Ruhe wird nicht ständig neu gezeichnet, sie blinzelt und rührt sich nur ab und zu.
  final bool calm;
  final JunelsMood mood;
  final double size;
  final JunelsLook look;

  /// Tippen spielt die nächste Geste ab (die Figur im Himmel).
  final bool playful;

  /// Winkt einmal zur Begrüßung, wenn sie erscheint.
  final bool greet;

  /// Farbe zum Zustand.
  static Color colorOf(JunelsMood m, AppColors c) => switch (m) {
        JunelsMood.info => c.violet,
        JunelsMood.ask => c.amber,
        JunelsMood.warn => c.red,
        _ => c.mint,
      };

  @override
  State<JunelsFigure> createState() => _JunelsFigureState();
}

class _JunelsFigureState extends State<JunelsFigure> with TickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: const Duration(seconds: 12));
  late final _g = AnimationController(vsync: this);
  JunelsGesture? _gesture;
  Timer? _fidget, _blink;
  int _next = 0;

  bool get _still => WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _next = identityHashCode(this) % JunelsGesture.idle.length;
    _g.addStatusListener((st) {
      if (st == AnimationStatus.completed && mounted) setState(() => _gesture = null);
    });
    _sync();
    if (widget.greet) WidgetsBinding.instance.addPostFrameCallback((_) => play(JunelsGesture.wave));
    _plan();
  }

  @override
  void didUpdateWidget(JunelsFigure old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood || old.calm != widget.calm) {
      _blink?.cancel();
      if (!_still) _t.stop();
      _sync();
    }
    final g = JunelsGesture.onEnter(old.mood, widget.mood);
    if (g != null) play(g);
  }

  /// Eine Geste abspielen (nicht in Tests, nicht bei „Bewegung reduzieren“).
  void play(JunelsGesture g) {
    if (!mounted || _still || (MediaQuery.maybeOf(context)?.disableAnimations ?? false)) return;
    g = JunelsGesture.fit(g, widget.look.wear);
    setState(() => _gesture = g);
    _g
      ..duration = Duration(milliseconds: g.ms)
      ..forward(from: 0);
  }

  /// Ist nichts los, rührt sie sich alle 12 bis 26 Sekunden von selbst.
  void _plan() {
    if (_still) return;
    _fidget?.cancel();
    _fidget = Timer(Duration(seconds: 12 + (identityHashCode(this) + _next * 5) % 15), () {
      if (!mounted) return;
      if (_gesture == null && (widget.mood == JunelsMood.idle || widget.mood == JunelsMood.done)) {
        play(JunelsGesture.idle[_next++ % JunelsGesture.idle.length]);
      }
      _plan();
    });
  }

  /// In Tests und bei „Bewegung reduzieren“ steht die Figur still.
  bool get _rests => widget.calm && (widget.mood == JunelsMood.idle || widget.mood == JunelsMood.done);

  void _sync() {
    if (_still) {
      _t.value = 0.1;
    } else if (_rests) {
      _t.stop();
      _blink?.cancel();
      _blink = Timer.periodic(Duration(milliseconds: 4200 + identityHashCode(this) % 2600), (_) {
        if (!mounted || (MediaQuery.maybeOf(context)?.disableAnimations ?? false)) return;
        // einmal durch das Blinzeln (siehe Maler: kurz vor 4,2 s)
        _t.value = 3.9 / 12;
        _t.animateTo(4.4 / 12, duration: const Duration(milliseconds: 500));
      });
    } else if (!_t.isAnimating) {
      _t.repeat();
    }
  }

  @override
  void dispose() {
    _fidget?.cancel();
    _blink?.cancel();
    _g.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce && _t.isAnimating) _t.stop();
    final figure = TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: agentTone(widget.mood, c, widget.face)),
      duration: const Duration(milliseconds: 400),
      builder: (context, color, _) => AnimatedBuilder(
        animation: Listenable.merge([_t, _g]),
        builder: (context, _) => CustomPaint(
          size: Size.square(widget.size),
          painter: _FigurePainter(
            mood: widget.mood,
            color: color ?? c.mint,
            t: _t.value * 12,
            eye: const Color(0xFF16261F),
            look: widget.look,
            face: widget.face,
            gesture: _gesture,
            g: _gesture == null ? 0 : _g.value,
          ),
        ),
      ),
    );
    if (!widget.playful) return figure;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => play(JunelsGesture.idle[_next++ % JunelsGesture.idle.length]),
      child: figure,
    );
  }
}

/// Die Figur in einer festen Haltung (ein Standbild einer Geste) – für Übersichten und Tests.
class JunelsPose extends StatelessWidget {
  const JunelsPose({super.key, this.mood = JunelsMood.idle, this.gesture, this.g = 0, this.t = 0.1, this.size = 60, this.look = const JunelsLook(), this.face});
  final AgentFace? face;
  final JunelsMood mood;
  final JunelsGesture? gesture;
  final double g, t, size;
  final JunelsLook look;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _FigurePainter(mood: mood, color: agentTone(mood, AppColors.of(context), face), t: t, eye: const Color(0xFF16261F), look: look, face: face, gesture: gesture, g: g),
      );
}

/// Die Figur als PNG (Symbol über anderen Apps, Menüleiste), randlos zugeschnitten – mit Mütze ist sie höher als ohne.
Future<Uint8List?> figurePng(JunelsLook look, AppColors colors, {int size = 256}) async {
  Future<ui.Image> draw(void Function(Canvas c) f) {
    final rec = ui.PictureRecorder();
    f(Canvas(rec));
    return rec.endRecording().toImage(size, size);
  }

  final s = size.toDouble();
  final raw = await draw((c) {
    c.translate(s * .2, s * .25);
    c.scale(.6);
    _FigurePainter(mood: JunelsMood.idle, color: JunelsFigure.colorOf(JunelsMood.idle, colors), t: .1, eye: const Color(0xFF16261F), look: look).paint(c, Size.square(s));
  });
  final px = await raw.toByteData();
  if (px == null) return null;
  var l = size, t = size, r = 0, b = 0;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      if (px.getUint8((y * size + x) * 4 + 3) < 40) continue;
      l = math.min(l, x);
      r = math.max(r, x + 1);
      t = math.min(t, y);
      b = math.max(b, y + 1);
    }
  }
  if (r <= l || b <= t) return null;
  final k = s * .96 / math.max(r - l, b - t);
  final img = await draw((c) => c.drawImageRect(raw, Rect.fromLTRB(l * 1.0, t * 1.0, r * 1.0, b * 1.0),
      Rect.fromCenter(center: Offset(s / 2, s / 2), width: (r - l) * k, height: (b - t) * k), Paint()..filterQuality = FilterQuality.high));
  return (await img.toByteData(format: ui.ImageByteFormat.png))?.buffer.asUint8List();
}

class _FigurePainter extends CustomPainter {
  _FigurePainter({required this.mood, required this.color, required this.t, required this.eye, this.look = const JunelsLook(), this.face, this.gesture, this.g = 0});
  final JunelsMood mood;
  final JunelsLook look;
  final AgentFace? face;

  /// Laufende Geste und ihr Fortschritt 0…1.
  final JunelsGesture? gesture;
  final double g;
  // Vorschau mit festem Kostüm > passend zur Anfrage > Regenschirm > gewähltes Kostüm > Jahreszeit
  // Agents tragen nie ein Kostüm: an ihren Haaren erkennst du sie
  JunelsWear get wear => face != null ? JunelsWear.none : look.wear.index >= JunelsWear.inventor.index
      ? look.wear
      : junelsTaskCostume.value ?? (look.wear == JunelsWear.umbrella ? look.wear : (junelsCostume.value ?? look.wear));
  final Color color, eye;

  /// Sekunden (läuft 0…12 im Kreis).
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 60; // gezeichnet auf 60 × 60
    canvas.scale(s);
    // mit Schirm oder Mütze etwas kleiner, damit alles ins Feld passt (um den Fußpunkt)
    final k = switch (wear) { JunelsWear.umbrella => 0.8, JunelsWear.astronaut => 0.84, JunelsWear.bunny => 0.84, JunelsWear.wizard => 0.8, JunelsWear.viking => 0.86, JunelsWear.clown => 0.86, JunelsWear.none => 1.0, _ => 0.9 };
    if (k != 1.0) {
      canvas.translate(30, 58);
      canvas.scale(k);
      canvas.translate(-30, -58);
    }
    final fill = Paint()..color = color;
    double wave(double period, [double phase = 0]) => math.sin((t / period + phase) * 2 * math.pi);

    // Körperbewegung je Zustand (um den Fußpunkt)
    var dx = 0.0, dy = 0.0, rot = 0.0, sx = 1.0, sy = 1.0;
    switch (mood) {
      case JunelsMood.idle || JunelsMood.done:
        final b = wave(3.4);
        sx = 1 + 0.035 * b;
        sy = 1 - 0.035 * b;
      case JunelsMood.listening:
        break;
      case JunelsMood.working:
        final w = wave(0.9);
        dx = 2.5 * w;
        dy = -2 * (1 + w);
        rot = 0.07 * w;
      case JunelsMood.info:
        rot = 0.06 * (1 + wave(2.6));
      case JunelsMood.ask:
        final n = (1 + wave(1.2)) / 2;
        rot = -0.12 * n;
        dy = -3 * n;
      case JunelsMood.warn:
        dx = 2.2 * wave(0.5);
    }

    // Gesten: liegen über der Grundbewegung
    final ease = Curves.easeInOut.transform(g);
    final arc = math.sin(g * math.pi); // 0 → 1 → 0
    var armUp = 0.0, armSwing = 0.0, lookX = 0.0;
    switch (gesture) {
      case JunelsGesture.wave:
        armUp = (g < 0.15 ? g / 0.15 : g > 0.85 ? (1 - g) / 0.15 : 1.0);
        armSwing = math.sin(g * math.pi * 7) * armUp;
        rot += 0.07 * armUp;
      case JunelsGesture.hop:
        dy -= 10 * arc;
        sx *= 1 - 0.07 * math.sin(g * math.pi * 2);
        sy *= 1 + 0.09 * math.sin(g * math.pi * 2);
      case JunelsGesture.spin:
        // dreht sich um die eigene Achse: einmal schmal werden, gespiegelt zurück
        sx *= math.cos(ease * math.pi * 2).abs().clamp(0.08, 1.0);
        dy -= 2 * arc;
      case JunelsGesture.nod:
        rot += 0.13 * math.sin(g * math.pi * 4) * arc;
      case JunelsGesture.look:
        lookX = 3.6 * math.sin(g * math.pi * 2);
      default:
        break;
    }

    if (look.pointing) {
      rot += 0.08;
      lookX = 3;
    }
    if (look.windy) {
      // Wind von links: sie lehnt sich dagegen und wird ein Stück verblasen, Luftstriche ziehen vorbei
      rot += 0.15 + 0.05 * wave(0.7);
      dx += 1.5 + 1.2 * wave(1.1);
      final air = Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      for (final (i, y) in [24.0, 35.0, 46.0].indexed) {
        final x = ((t * 26 + i * 9) % 22) - 8;
        canvas.drawLine(Offset(x, y), Offset(x + 7 + i * 2, y), air);
      }
    }
    canvas.save();
    canvas.translate(30 + dx, 55 + dy);
    canvas.rotate(rot);
    canvas.scale(sx, sy);
    canvas.translate(-30, -55);
    final head = face == null ? null : AgentHead.of(face!);
    head?.behind(canvas);
    // Haken links unten – beim Winken hebt er sich und schwingt
    canvas.save();
    if (armUp > 0) {
      canvas.translate(9, 51 - 8 * armUp);
      canvas.rotate((-0.1 + 0.45 * armSwing) * armUp);
      canvas.scale(1 + 0.25 * armUp);
      canvas.translate(-9, -51);
    }
    canvas.drawPath(
      Path()
        ..moveTo(9, 51)
        ..quadraticBezierTo(4, 50, 5, 44),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
    // Kissen
    canvas.drawRRect(head?.body ?? RRect.fromRectAndRadius(const Rect.fromLTWH(9, 19, 42, 36), const Radius.circular(15)), fill);
    head?.front(canvas);
    // Augen
    final eyeAt = head?.eyeY ?? 36.0;
    final e = Paint()..color = eye;
    var ex = 0.0, ey = 0.0, ry = 5.0;
    final blink = (t % 4.2) > 4.05; // kurzes Blinzeln
    switch (mood) {
      case JunelsMood.listening:
        ry = 1.3;
      case JunelsMood.working:
        ex = 3;
        ey = 1;
      case JunelsMood.info:
        ex = 2;
        ey = -2;
      case JunelsMood.done:
        ry = 2.4;
      default:
        break;
    }
    if (blink && mood != JunelsMood.listening && mood != JunelsMood.warn) ry = 0.8;
    if (face?.glasses ?? false) ry *= 0.74; // passt ins Glas
    ex += lookX;
    if (gesture == JunelsGesture.wave || gesture == JunelsGesture.hop) ry = math.min(ry, 3.4); // freut sich
    if (mood == JunelsMood.warn) {
      for (final x in [22.5, 37.5]) {
        canvas.drawCircle(Offset(x, eyeAt), 5, e);
        canvas.drawCircle(Offset(x + 1.5, eyeAt - 1.5), 1.6, Paint()..color = Colors.white);
      }
    } else {
      for (final x in [22.5, 37.5]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x + ex, eyeAt + ey), width: 6.4, height: ry * 2), e);
      }
    }
    head?.over(canvas, e.color);
    // Was sie trägt – bewegt sich mit dem Körper; der Punkt wird zum Knauf bzw. zur Bommel
    if (look.shades) {
      for (final x in [15.5, 31.5]) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 31, 13, 9.5), const Radius.circular(4)), e);
        canvas.drawLine(Offset(x + 3, 33.5), Offset(x + 6, 33.5), Paint()
          ..color = Colors.white.withValues(alpha: 0.7)
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round);
      }
      canvas.drawLine(const Offset(28, 34.5), const Offset(32, 34.5), Paint()
        ..color = eye
        ..strokeWidth = 2);
    }
    const cream = Color(0xFFF5F6F8), straw = Color(0xFFF2D595);
    switch (wear) {
      case JunelsWear.none:
        break;
      case JunelsWear.hat:
        canvas.drawPath(
          Path()
            ..moveTo(11, 25)
            ..cubicTo(11, 5, 49, 5, 49, 25)
            ..close(),
          Paint()..color = cream,
        );
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(8.5, 20, 43, 8), const Radius.circular(4)), Paint()..color = straw);
        if (!look.pointing) canvas.drawCircle(const Offset(30, 8), 5, fill);
      case JunelsWear.santa:
        // rote Zipfelmütze, der Zipfel fällt nach rechts; weißer Rand und weiße Bommel
        canvas.drawPath(
          Path()
            ..moveTo(11, 23)
            ..cubicTo(12, 3, 34, -3, 44, 7)
            ..quadraticBezierTo(52, 13, 52, 21)
            ..quadraticBezierTo(48, 14, 45, 15)
            ..lineTo(48, 23)
            ..close(),
          Paint()..color = const Color(0xFFD9423B),
        );
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(8, 19.5, 44, 8.5), const Radius.circular(4.2)), Paint()..color = cream);
        if (!look.pointing) canvas.drawCircle(const Offset(52.5, 22.5), 4.4, Paint()..color = cream);
      case JunelsWear.bunny:
        for (final (x, a) in [(20.0, -0.16), (40.0, 0.16)]) {
          canvas.save();
          canvas.translate(x, 21);
          canvas.rotate(a);
          canvas.drawOval(const Rect.fromLTWH(-5, -24, 10, 27), fill);
          canvas.drawOval(const Rect.fromLTWH(-2.3, -20, 4.6, 16), Paint()..color = const Color(0xFFFFB4B4));
          canvas.restore();
        }
      case JunelsWear.straw:
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(17, 8, 26, 14), const Radius.circular(7)), Paint()..color = straw);
        canvas.drawRect(const Rect.fromLTWH(17, 15.5, 26, 3.4), Paint()..color = const Color(0xFFE07A5F));
        canvas.drawOval(const Rect.fromLTWH(4, 16.5, 52, 9), Paint()..color = straw);
      case JunelsWear.inventor:
        // Schutzbrille auf der Stirn und eine Fliege
        canvas.drawRect(const Rect.fromLTWH(10, 19, 40, 3.6), Paint()..color = const Color(0xFF3A3F4B));
        for (final x in [23.0, 37.0]) {
          canvas.drawCircle(Offset(x, 20.8), 6.2, Paint()..color = const Color(0xFFC9A15A));
          canvas.drawCircle(Offset(x, 20.8), 4.4, Paint()..color = const Color(0xFFBFE6FF));
          canvas.drawCircle(Offset(x - 1.6, 19.2), 1.2, Paint()..color = Colors.white);
        }
        canvas.drawPath(
            Path()
              ..moveTo(30, 50)
              ..lineTo(23, 46)
              ..lineTo(23, 54)
              ..close()
              ..moveTo(30, 50)
              ..lineTo(37, 46)
              ..lineTo(37, 54)
              ..close(),
            Paint()..color = const Color(0xFFD9423B));
        canvas.drawCircle(const Offset(30, 50), 2, Paint()..color = const Color(0xFFB0322C));
      case JunelsWear.astronaut:
        // Helmkugel mit Glanz und Antenne
        canvas.drawCircle(const Offset(30, 33), 27, Paint()..color = Colors.white.withValues(alpha: 0.13));
        canvas.drawCircle(
            const Offset(30, 33),
            27,
            Paint()
              ..color = cream
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.6);
        canvas.drawArc(
            Rect.fromCircle(center: const Offset(30, 33), radius: 21),
            3.6,
            0.9,
            false,
            Paint()
              ..color = Colors.white.withValues(alpha: 0.8)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.2
              ..strokeCap = StrokeCap.round);
        canvas.drawLine(const Offset(30, 6), const Offset(30, 0), Paint()
          ..color = cream
          ..strokeWidth = 2);
        canvas.drawCircle(const Offset(30, -1), 2.6, fill);
      case JunelsWear.chef:
        // hohe Kochmütze
        for (final (x, y, r) in [(21.0, 11.0, 7.5), (30.0, 6.5, 9.0), (39.0, 11.0, 7.5)]) {
          canvas.drawCircle(Offset(x, y), r, Paint()..color = cream);
        }
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(17, 10, 26, 15), const Radius.circular(3)), Paint()..color = cream);
        canvas.drawLine(const Offset(19, 21), const Offset(41, 21), Paint()
          ..color = const Color(0xFFD5D8DE)
          ..strokeWidth = 1.2);
      case JunelsWear.dj:
        // Kopfhörer; die Muscheln in der Farbe des Zustands
        canvas.drawPath(
            Path()
              ..moveTo(9, 32)
              ..cubicTo(9, 2, 51, 2, 51, 32),
            Paint()
              ..color = const Color(0xFF2B2F3A)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4.2
              ..strokeCap = StrokeCap.round);
        for (final x in [4.5, 46.5]) {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 25, 9, 16), const Radius.circular(4.5)), Paint()..color = const Color(0xFF2B2F3A));
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + 2, 28, 5, 10), const Radius.circular(2.5)), fill);
        }
      case JunelsWear.scholar:
        // Doktorhut mit Quaste
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(17, 13, 26, 11), const Radius.circular(3)), Paint()..color = const Color(0xFF2B2F3A));
        canvas.drawPath(
            Path()
              ..moveTo(6, 13)
              ..lineTo(30, 4)
              ..lineTo(54, 13)
              ..lineTo(30, 21)
              ..close(),
            Paint()..color = const Color(0xFF353A47));
        canvas.drawPath(
            Path()
              ..moveTo(30, 12.5)
              ..lineTo(47, 15)
              ..lineTo(47, 27),
            Paint()
              ..color = const Color(0xFFF2C84B)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6);
        canvas.drawCircle(const Offset(47, 28), 2.2, Paint()..color = const Color(0xFFF2C84B));
      case JunelsWear.pirate:
        // Kopftuch mit Knoten und Augenklappe
        canvas.drawPath(
            Path()
              ..moveTo(11, 25)
              ..cubicTo(11, 6, 49, 6, 49, 25)
              ..close(),
            Paint()..color = const Color(0xFFC0392B));
        for (final (x, y) in [(20.0, 15.0), (30.0, 12.0), (40.0, 16.0)]) {
          canvas.drawCircle(Offset(x, y), 1.5, Paint()..color = cream);
        }
        canvas.drawPath(
            Path()
              ..moveTo(48, 21)
              ..lineTo(57, 27)
              ..lineTo(53, 29)
              ..close()
              ..moveTo(48, 22)
              ..lineTo(55, 33)
              ..lineTo(51, 34)
              ..close(),
            Paint()..color = const Color(0xFFC0392B));
        canvas.drawLine(const Offset(13, 29), const Offset(47, 33), Paint()
          ..color = const Color(0xFF1C1F26)
          ..strokeWidth = 1.4);
        canvas.drawOval(Rect.fromCenter(center: const Offset(22.5, 36), width: 10, height: 9), Paint()..color = const Color(0xFF1C1F26));
      case JunelsWear.crown:
        // goldene Krone mit Steinen
        canvas.drawPath(
            Path()
              ..moveTo(13, 24)
              ..lineTo(13, 10)
              ..lineTo(21, 17)
              ..lineTo(30, 6)
              ..lineTo(39, 17)
              ..lineTo(47, 10)
              ..lineTo(47, 24)
              ..close(),
            Paint()..color = const Color(0xFFF2C84B));
        canvas.drawRect(const Rect.fromLTWH(13, 20, 34, 4), Paint()..color = const Color(0xFFD9A93A));
        for (final (x, col) in [(21.0, const Color(0xFFD9423B)), (30.0, const Color(0xFF4FA3E0)), (39.0, const Color(0xFF3FBF7F))]) {
          canvas.drawCircle(Offset(x, 22), 1.7, Paint()..color = col);
        }
        for (final x in [13.0, 30.0, 47.0]) {
          canvas.drawCircle(Offset(x, x == 30 ? 6 : 10), 1.8, Paint()..color = const Color(0xFFFFE9A3));
        }
      case JunelsWear.professor:
        // Laborkittel-Kragen, runde Brille, blubbernder Kolben in der Hand
        final coat = Paint()..color = cream;
        canvas.drawPath(Path()..moveTo(9, 46)..lineTo(24, 55)..lineTo(9, 55)..close(), coat);
        canvas.drawPath(Path()..moveTo(51, 46)..lineTo(36, 55)..lineTo(51, 55)..close(), coat);
        final rim = Paint()
          ..color = const Color(0xFF2B2F3A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
        for (final x in [22.5, 37.5]) {
          canvas.drawCircle(Offset(x, 36), 6.6, rim);
        }
        canvas.drawLine(const Offset(29.1, 35.5), const Offset(30.9, 35.5), rim);
        // Kolben
        canvas.drawPath(
            Path()
              ..moveTo(52, 36)
              ..lineTo(52, 42)
              ..lineTo(47, 52)
              ..quadraticBezierTo(46, 55, 49, 55)
              ..lineTo(59, 55)
              ..quadraticBezierTo(62, 55, 61, 52)
              ..lineTo(56, 42)
              ..lineTo(56, 36)
              ..close(),
            Paint()..color = Colors.white.withValues(alpha: 0.85));
        canvas.drawPath(
            Path()
              ..moveTo(49.6, 47)
              ..lineTo(58.4, 47)
              ..lineTo(60.4, 52.4)
              ..quadraticBezierTo(60.8, 54, 59, 54)
              ..lineTo(49, 54)
              ..quadraticBezierTo(47.2, 54, 47.6, 52.4)
              ..close(),
            Paint()..color = const Color(0xFF6EE7A8));
        for (var i = 0; i < 3; i++) {
          final k = ((t * 0.9 + i / 3) % 1.0);
          canvas.drawCircle(Offset(54 + 2.2 * math.sin((k + i) * 6), 46 - 16 * k), 1.1 + 0.9 * k, Paint()..color = const Color(0xFF6EE7A8).withValues(alpha: 1 - k));
        }
      case JunelsWear.wizard:
        // hoher Zauberhut mit Sternen, die Spitze knickt ab
        final blue = Paint()..color = const Color(0xFF3B4FB8);
        canvas.drawPath(
            Path()
              ..moveTo(14, 23)
              ..lineTo(27, -2)
              ..quadraticBezierTo(33, -6, 38, -1)
              ..quadraticBezierTo(34, -2, 32, 2)
              ..lineTo(46, 23)
              ..close(),
            blue);
        canvas.drawOval(const Rect.fromLTWH(5, 18.5, 50, 9), blue);
        for (final (x, y, r) in [(25.0, 12.0, 2.4), (34.0, 7.0, 1.7), (36.0, 17.0, 1.9)]) {
          final tw = 0.75 + 0.25 * wave(1.6, x / 10);
          _star(canvas, Offset(x, y), r * tw, const Color(0xFFF2C84B));
        }
      case JunelsWear.detective:
        // Schiebermütze und Lupe
        final tweed = Paint()..color = const Color(0xFF8A6A4A);
        canvas.drawPath(
            Path()
              ..moveTo(12, 24)
              ..cubicTo(12, 9, 46, 6, 50, 19)
              ..quadraticBezierTo(57, 21, 55, 25)
              ..close(),
            tweed);
        canvas.drawCircle(const Offset(30, 11), 2, Paint()..color = const Color(0xFF6E5238));
        canvas.drawLine(const Offset(16, 20), const Offset(46, 18), Paint()
          ..color = const Color(0xFF6E5238)
          ..strokeWidth = 1);
        canvas.drawLine(const Offset(55, 54), const Offset(50, 47), Paint()
          ..color = const Color(0xFF5A3E28)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
        canvas.drawCircle(const Offset(47, 43), 6, Paint()..color = const Color(0xFFBFE6FF).withValues(alpha: 0.55));
        canvas.drawCircle(
            const Offset(47, 43),
            6,
            Paint()
              ..color = const Color(0xFFC9A15A)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      case JunelsWear.knight:
        // Helm mit Nasenschutz und Federbusch
        final steel = Paint()..color = const Color(0xFFB8C0CC);
        canvas.drawPath(Path()..moveTo(10, 27)..cubicTo(10, 6, 50, 6, 50, 27)..close(), steel);
        canvas.drawRect(const Rect.fromLTWH(10, 24, 40, 3.5), Paint()..color = const Color(0xFF8C95A3));
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(28, 24, 4, 14), const Radius.circular(2)), steel);
        for (var i = 0; i < 4; i++) {
          canvas.drawOval(Rect.fromCenter(center: Offset(30 + i * 2.0 + 1.5 * wave(1.8, i * 0.2), 9 - i * 3.2), width: 8.0 - i, height: 6), Paint()..color = const Color(0xFFD9423B));
        }
      case JunelsWear.ninja:
        // Stirnband mit flatternden Enden und Maske unter den Augen
        final cloth = Paint()..color = const Color(0xFF23262E);
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(9, 22, 42, 6), const Radius.circular(3)), cloth);
        canvas.drawRect(const Rect.fromLTWH(24, 23.2, 12, 3.6), Paint()..color = const Color(0xFFB8C0CC));
        final f = 2 * wave(0.8);
        canvas.drawPath(Path()..moveTo(50, 24)..quadraticBezierTo(56, 22 + f, 60, 26 + f)..lineTo(58, 29 + f)..quadraticBezierTo(55, 26, 50, 27)..close(), cloth);
        canvas.drawPath(Path()..moveTo(50, 26)..quadraticBezierTo(55, 30 - f, 57, 35 - f)..lineTo(54.5, 35.5 - f)..quadraticBezierTo(53, 31, 50, 28)..close(), cloth);
        canvas.drawPath(
            Path()
              ..moveTo(9, 42)
              ..lineTo(51, 42)
              ..lineTo(51, 52)
              ..quadraticBezierTo(30, 56, 9, 52)
              ..close(),
            cloth);
      case JunelsWear.viking:
        // Helm mit Hörnern
        for (final m in [1.0, -1.0]) {
          canvas.save();
          canvas.translate(30, 0);
          canvas.scale(m, 1);
          canvas.drawPath(
              Path()
                ..moveTo(15, 20)
                ..quadraticBezierTo(26, 18, 27, 4)
                ..quadraticBezierTo(22, 14, 13, 14)
                ..close(),
              Paint()..color = cream);
          canvas.restore();
        }
        canvas.drawPath(Path()..moveTo(12, 25)..cubicTo(12, 9, 48, 9, 48, 25)..close(), Paint()..color = const Color(0xFF9AA3B0));
        canvas.drawRect(const Rect.fromLTWH(12, 21.5, 36, 3.5), Paint()..color = const Color(0xFFC9A15A));
        canvas.drawRect(const Rect.fromLTWH(28.5, 11, 3, 11), Paint()..color = const Color(0xFFC9A15A));
      case JunelsWear.clown:
        // bunte Haarbüschel, kleiner Hut, rote Nase
        for (final (x, y, c) in [(10.0, 24.0, 0xFFF26B5B), (7.0, 30.0, 0xFFF2C84B), (50.0, 24.0, 0xFF5BB8F2), (53.0, 30.0, 0xFF6EE7A8)]) {
          canvas.drawCircle(Offset(x, y), 5, Paint()..color = Color(c));
        }
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(23, 7, 14, 13), const Radius.circular(2)), Paint()..color = const Color(0xFF2B2F3A));
        canvas.drawRect(const Rect.fromLTWH(23, 15, 14, 2.6), Paint()..color = const Color(0xFFF26B5B));
        canvas.drawOval(const Rect.fromLTWH(18, 18.5, 24, 4.5), Paint()..color = const Color(0xFF2B2F3A));
        canvas.drawCircle(const Offset(30, 42.5), 3.6, Paint()..color = const Color(0xFFE5392F));
        canvas.drawCircle(const Offset(29, 41.3), 1, Paint()..color = Colors.white.withValues(alpha: 0.8));
      case JunelsWear.rockstar:
        // Stirnband mit Blitz und E-Gitarre
        canvas.drawRect(const Rect.fromLTWH(9, 22, 42, 4.2), Paint()..color = const Color(0xFF9B59D0));
        canvas.drawPath(Path()..moveTo(31, 21)..lineTo(27, 25)..lineTo(30, 25)..lineTo(28, 28.5)..lineTo(33, 23.5)..lineTo(30, 23.5)..close(), Paint()..color = const Color(0xFFF2C84B));
        canvas.save();
        canvas.translate(48, 48);
        canvas.rotate(-0.6 + 0.08 * wave(0.6));
        canvas.drawRect(const Rect.fromLTWH(-1.2, -20, 2.4, 16), Paint()..color = const Color(0xFF5A3E28));
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-2.5, -23, 5, 4), const Radius.circular(1)), Paint()..color = const Color(0xFF23262E));
        canvas.drawPath(
            Path()
              ..moveTo(0, -5)
              ..cubicTo(6, -6, 7, 0, 5, 2)
              ..cubicTo(8, 5, 5, 10, 0, 9)
              ..cubicTo(-5, 10, -8, 5, -5, 2)
              ..cubicTo(-7, 0, -6, -6, 0, -5)
              ..close(),
            Paint()..color = const Color(0xFFD9423B));
        canvas.drawCircle(const Offset(0, 3), 1.6, Paint()..color = const Color(0xFF23262E));
        canvas.restore();
      case JunelsWear.hero:
        // Augenmaske (Augen bleiben frei) und eigenes Zeichen auf der Brust
        final mask = Path()
          ..fillType = PathFillType.evenOdd
          ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(12, 30, 36, 12), const Radius.circular(6)))
          ..addOval(Rect.fromCenter(center: const Offset(22.5, 36), width: 9, height: 9))
          ..addOval(Rect.fromCenter(center: const Offset(37.5, 36), width: 9, height: 9));
        canvas.drawPath(mask, Paint()..color = const Color(0xFF3B4FB8));
        canvas.drawPath(Path()..moveTo(12, 34)..lineTo(5, 31 + 2 * wave(0.7))..lineTo(6, 37 + 2 * wave(0.7))..lineTo(12, 38)..close(), Paint()..color = const Color(0xFF3B4FB8));
        canvas.drawCircle(const Offset(30, 49), 4.6, Paint()..color = const Color(0xFFF2C84B));
        _star(canvas, const Offset(30, 49), 3.2, const Color(0xFFD9423B));
      case JunelsWear.cowboy:
        // Hut mit hochgebogener Krempe
        final hat = Paint()..color = const Color(0xFFA0703F);
        canvas.drawPath(Path()..moveTo(18, 22)..cubicTo(17, 6, 24, 7, 30, 11)..cubicTo(36, 7, 43, 6, 42, 22)..close(), hat);
        canvas.drawPath(
            Path()
              ..moveTo(2, 15)
              ..quadraticBezierTo(8, 25, 30, 25)
              ..quadraticBezierTo(52, 25, 58, 15)
              ..quadraticBezierTo(52, 20, 30, 20)
              ..quadraticBezierTo(8, 20, 2, 15)
              ..close(),
            hat);
        canvas.drawRect(const Rect.fromLTWH(18, 17.5, 24, 2.8), Paint()..color = const Color(0xFF5A3E28));
      case JunelsWear.explorer:
        // Tropenhelm und Fernglas um den Hals
        final khaki = Paint()..color = const Color(0xFFD9C79A);
        canvas.drawPath(Path()..moveTo(14, 23)..cubicTo(14, 5, 46, 5, 46, 23)..close(), khaki);
        canvas.drawOval(const Rect.fromLTWH(6, 19.5, 48, 7), khaki);
        canvas.drawRect(const Rect.fromLTWH(14, 18.5, 32, 3), Paint()..color = const Color(0xFF8A6A4A));
        canvas.drawCircle(const Offset(30, 7.5), 1.8, Paint()..color = const Color(0xFFBFAE80));
        for (final x in [25.5, 34.5]) {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 3.5, 46, 7, 9), const Radius.circular(2.5)), Paint()..color = const Color(0xFF2B2F3A));
          canvas.drawCircle(Offset(x, 53), 2, Paint()..color = const Color(0xFF6B8CAE));
        }
      case JunelsWear.umbrella:
        canvas.drawLine(const Offset(30, 19), const Offset(30, 4), Paint()
          ..color = cream
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round);
        canvas.drawPath(
          Path()
            ..moveTo(2, 8)
            ..cubicTo(2, -14, 58, -14, 58, 8)
            ..quadraticBezierTo(48.7, 2, 39.3, 8)
            ..quadraticBezierTo(30, 2, 20.7, 8)
            ..quadraticBezierTo(11.3, 2, 2, 8)
            ..close(),
          Paint()..color = straw,
        );
        canvas.drawCircle(const Offset(30, -10), 3.2, fill);
    }
    canvas.restore();
    // mit Kopfbedeckung gibt es keinen frei schwebenden Punkt
    if (wear != JunelsWear.none || look.pointing) return;

    // Der schwebende Punkt spielt mit
    var px = 42.0, py = 8.0, pr = 4.5;
    if (look.windy) px += 5 + 2 * wave(0.7);
    switch (mood) {
      case JunelsMood.idle || JunelsMood.done:
        py -= 1.5 * (1 + wave(3.4));
      case JunelsMood.listening:
        final k = (t % 1.4) / 1.4;
        canvas.drawCircle(
          Offset(px, py),
          5 + 11 * k,
          Paint()
            ..color = color.withValues(alpha: 0.8 * (1 - k))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      case JunelsMood.working:
        // beim Arbeiten kreist der Ball um sie herum
        final a = -1.138 + (t % 1.8) / 1.8 * 2 * math.pi;
        px = 30 + 28.6 * math.cos(a);
        py = 34 + 28.6 * math.sin(a);
      case JunelsMood.info || JunelsMood.ask:
        final n = (1 + wave(1.2)) / 2;
        py -= 6 * n;
        pr += 1.1 * n;
      case JunelsMood.warn:
        px += 2 * wave(0.25);
    }
    var dot = color;
    switch (gesture) {
      case JunelsGesture.orbit:
        // eine Runde um den Körper, Start und Ende am gewohnten Platz
        final a = -1.138 + ease * 2 * math.pi;
        px = 30 + 28.6 * math.cos(a);
        py = 34 + 28.6 * math.sin(a);
      case JunelsGesture.blinkDot:
        final k = math.sin(g * math.pi * 3).abs() * arc.clamp(0.0, 1.0);
        canvas.drawCircle(Offset(px, py), pr + 2 + 6 * k, Paint()..color = color.withValues(alpha: 0.35 * k));
        pr += 1.6 * k;
        dot = Color.lerp(color, Colors.white, 0.75 * k)!;
      case JunelsGesture.hop:
        py -= 13 * arc;
      case JunelsGesture.spin:
        py -= 4 * arc;
      default:
        break;
    }
    canvas.drawCircle(Offset(px, py), pr, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_FigurePainter old) => old.t != t || old.g != g || old.gesture != gesture || old.mood != mood || old.color != color || old.face != face || old.look.wear != look.wear || old.look.shades != look.shades || old.look.windy != look.windy || old.look.pointing != look.pointing;
}

/// Die Plätze der Figur: ihr Sitz in der Eingabe und – solange sie arbeitet – der aktuelle Schritt auf der Karte.
class JunelsSeat {
  static final bar = GlobalKey(debugLabel: 'junels-sitz');
  static final card = GlobalKey(debugLabel: 'junels-karte');

  /// Sitzt Belvin im Eingabefeld? Auch, wenn er früher links unten stand: Dort liegt heute das Feld, er würde es verdecken.
  static bool docked(AppSettings s) {
    if (s.junelsDock.isEmpty) return true;
    final p = s.junelsDock.split(',');
    final x = p.length == 2 ? double.tryParse(p[0]) : null, y = p.length == 2 ? double.tryParse(p[1]) : null;
    return (x ?? 0) < 0.5 && (y ?? 1) > 0.8;
  }

  /// Sitz im Feld einer Bereichsseite (Chat, Voice, Agent) – sie liegt über der Startseite, darum ein eigener Platz.
  /// Beim Wechsel sind kurz zwei Bereichsseiten offen; es zählt immer die zuletzt geöffnete.
  static final _areas = <GlobalKey>[];
  static GlobalKey? get page => _areas.lastOrNull;
  static void enter(GlobalKey k) => _areas.add(k);
  static void leave(GlobalKey k) => _areas.remove(k);

  /// Steht Belvin frei rechts unten, wo sonst die Knöpfe der Eingabe sitzen?
  static bool bottomRight(AppSettings s) {
    final p = s.junelsDock.split(',');
    return p.length == 2 && (double.tryParse(p[0]) ?? 0) >= 0.5 && (double.tryParse(p[1]) ?? 0) > 0.8;
  }

  /// So viele Seiten waren offen, als die Bereichsseite aufging; liegt mehr darüber, ist ihr Sitz verdeckt.
  static int pageDepth = 0;

  /// Die Figur ist unterwegs (bei der Arbeit auf einer Karte oder vorn beim Zuhören) – der Sitz bleibt solange leer.
  static final away = ValueNotifier<bool>(false);
}

/// Zustand samt Zuhören: Nimmt das Mikrofon auf, hört Belvin zu – das geht vor.
JunelsMood liveMood(AppController app) => switch (app.voice.phase.value) {
      VoicePhase.recording => JunelsMood.listening,
      VoicePhase.transcribing => JunelsMood.working,
      VoicePhase.idle => moodOf(app),
    };

/// Bühne über der Startseite: Belvin ist EINE Figur. Sie sitzt links unten im Feld. Arbeitet sie an einer Sache,
/// die auf dem Startbild zu sehen ist, läuft sie zum aktuellen Schritt auf deren Karte; hört sie zu, kommt sie groß nach vorn.
class JunelsStage extends StatefulWidget {
  const JunelsStage({super.key, required this.child});
  final Widget child;

  @override
  State<JunelsStage> createState() => _JunelsStageState();
}

class _JunelsStageState extends State<JunelsStage> with SingleTickerProviderStateMixin {
  final _pos = ValueNotifier<Rect?>(null);
  Rect? _scrim; // beim Zuhören: die Fläche über dem Eingabefeld tritt zurück
  Ticker? _ticker;
  late final bool _still = WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    if (!_still) _ticker = createTicker((_) => _follow())..start();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _pos.dispose();
    // nie mit leerem Sitz zurücklassen
    WidgetsBinding.instance.addPostFrameCallback((_) => JunelsSeat.away.value = false);
    super.dispose();
  }

  Rect? _rectOf(GlobalKey key, RenderBox stage) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: stage) & box.size;
  }

  /// Wohin die Figur gerade unterwegs ist – null: Sie sitzt auf ihrem Platz.
  (Rect? want, Rect? bar) _targets() {
    final stage = context.findRenderObject();
    if (stage is! RenderBox || !stage.hasSize) return (null, null);
    final app = AppScope.read(context);
    final bar = _rectOf(JunelsSeat.bar, stage);
    final mood = liveMood(app);
    _scrim = null;
    if (mood == JunelsMood.listening && bar != null) {
      // Zuhören: groß in die Mitte über dem Feld
      final area = Rect.fromLTRB(0, 0, stage.size.width, bar.top - 16);
      _scrim = area;
      return (Rect.fromCenter(center: area.center.translate(0, -20), width: 120, height: 120), bar);
    }
    if (mood == JunelsMood.working) {
      final card = _rectOf(JunelsSeat.card, stage);
      // nur hinlaufen, wenn der Platz auf der Karte wirklich zu sehen ist (nicht aus dem Faden hinausgescrollt)
      final cardCtx = JunelsSeat.card.currentContext;
      final view = cardCtx == null ? null : Scrollable.maybeOf(cardCtx)?.context.findRenderObject();
      final port = view is RenderBox && view.attached && view.hasSize ? view.localToGlobal(Offset.zero, ancestor: stage) & view.size : Offset.zero & stage.size;
      if (card != null && card.top >= port.top && card.bottom <= port.bottom) return (card, bar);
    }
    return (null, bar);
  }

  void _follow({bool snap = false}) {
    if (!mounted) return;
    try {
      final (want, bar) = _targets();
      final at = _pos.value;
      if (want != null) {
        JunelsSeat.away.value = true;
        final from = at ?? bar ?? want;
        _pos.value = snap ? want : _step(from, want);
      } else if (at != null && bar != null && !snap && (at.center - bar.center).distance > 1.5) {
        _pos.value = _step(at, bar); // zurück auf den Platz
      } else {
        _pos.value = null;
        JunelsSeat.away.value = false;
      }
    } catch (_) {
      // Geometrie nicht lesbar (Seite wird gerade umgebaut): Figur bleibt auf ihrem Platz
      _pos.value = null;
      JunelsSeat.away.value = false;
    }
  }

  /// Weich nachziehen: folgt auch beim Scrollen und wenn die Tastatur das Feld hebt.
  Rect _step(Rect from, Rect to) {
    final next = Rect.lerp(from, to, 0.14)!;
    return (next.center - to.center).distance < 0.4 ? to : next;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (app.settings.uiStyle != 'begleiter') return widget.child;
    if (_still) WidgetsBinding.instance.addPostFrameCallback((_) => _follow(snap: true));
    final c = AppColors.of(context);
    return Stack(children: [
      widget.child,
      ValueListenableBuilder<Rect?>(
        valueListenable: _pos,
        builder: (context, r, _) {
          if (r == null) return const SizedBox.shrink();
          final mood = liveMood(app);
          final listening = mood == JunelsMood.listening && _scrim != null;
          return Stack(children: [
            if (listening)
              Positioned.fromRect(
                rect: _scrim!,
                child: IgnorePointer(
                  child: Container(
                    color: c.canvas.withValues(alpha: 0.86),
                    alignment: const Alignment(0, 0.42),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(tr('Ich höre zu …'), style: TextStyle(fontSize: 21, fontWeight: FontWeight.w500, color: Theme.of(context).colorScheme.onSurface, decoration: TextDecoration.none)),
                      const SizedBox(height: 14),
                      ValueListenableBuilder<double>(valueListenable: app.voice.level, builder: (context, lv, _) => LevelWave(level: lv, color: c.mint)),
                    ]),
                  ),
                ),
              ),
            Positioned.fromRect(
              rect: r,
              child: IgnorePointer(child: Center(child: JunelsFigure(mood: mood, size: math.min(r.width, r.height) * 0.92))),
            ),
          ]);
        },
      ),
    ]);
  }
}

/// Schallwelle aus dem echten Mikrofonpegel (0…1).
class LevelWave extends StatelessWidget {
  const LevelWave({super.key, required this.level, required this.color});
  final double level;
  final Color color;
  static const _shape = [0.3, 0.55, 0.8, 0.5, 1.0, 0.7, 0.9, 0.45, 0.65, 0.35, 0.25];

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 56,
        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          for (final f in _shape)
            AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              width: 5,
              height: 8 + 48 * f * level.clamp(0.0, 1.0),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
            ),
        ]),
      );
}

/// Aufmachung des Tages (Wetter, Jahreszeit, Festtag) – dieselbe wie im Himmel der Startseite.
JunelsLook todayLook(AppController app) {
  final now = DateTime.now();
  final w = app.skyWeather;
  final kind = w == null ? null : '${w['nowKind'] ?? 'cloud'}';
  return JunelsLook.of(kind, now, night: now.hour < 6 || now.hour >= 20, wind: w?['wind'] as num?);
}

/// Die Figur als Knopf – immer links in der Eingabe; Antippen öffnet das Schnellmenü.
class JunelsButton extends StatelessWidget {
  const JunelsButton({super.key, required this.app, required this.onTap, this.size = 48, this.tooltip, this.seat = false, this.pageSeat, this.pointing = false});

  /// Eigener Sitz einer Bereichsseite; null = Sitz im Feld der Startseite und des Chats.
  final GlobalKey? pageSeat;

  /// Zeigt gerade auf das Schnellmenü (siehe menu_hint.dart).
  final bool pointing;
  final AppController app;
  final VoidCallback onTap;
  final double size;
  final String? tooltip;

  /// Der Sitz der Figur im Eingabefeld: Von hier läuft sie los und hierher kommt sie zurück.
  final bool seat;

  @override
  Widget build(BuildContext context) {
    // Die schwebende Figur (über allem) sitzt auf diesem Platz – hier nur der Platz selbst
    if (seat && app.settings.uiStyle == 'begleiter') {
      return ValueListenableBuilder<bool>(
        valueListenable: junelsFloating,
        builder: (context, floating, _) => floating
            ? SizedBox(key: pageSeat ?? JunelsSeat.bar, width: JunelsSeat.docked(app.settings) ? size : 0, height: size)
            : _button(context),
      );
    }
    return _button(context);
  }

  Widget _button(BuildContext context) => Tooltip(
        message: tooltip ?? 'Belvin',
        child: InkResponse(
          onTap: onTap,
          radius: size * 0.6,
          child: SizedBox(
            key: seat ? (pageSeat ?? JunelsSeat.bar) : null,
            width: size,
            height: size,
            // Der Sitz zeichnet die Figur selbst; nur wenn sie unterwegs ist, bleibt er leer
            child: seat
                ? ValueListenableBuilder<bool>(
                    valueListenable: JunelsSeat.away,
                    builder: (context, away, _) => AnimatedOpacity(
                      opacity: away ? 0 : 1,
                      duration: const Duration(milliseconds: 120),
                      child: Center(child: JunelsFigure(mood: moodOf(app), size: size * 0.92, look: todayLook(app).point(pointing))),
                    ),
                  )
                : Center(child: JunelsFigure(mood: moodOf(app), size: size * 0.92, look: todayLook(app).point(pointing))),
          ),
        ),
      );
}

/// Fünfzackiger Stern (Zauberhut, Heldenzeichen).
void _star(Canvas canvas, Offset c, double r, Color color) {
  final p = Path();
  for (var i = 0; i < 10; i++) {
    final rr = i.isEven ? r : r * 0.45;
    final a = -math.pi / 2 + i * math.pi / 5;
    final o = Offset(c.dx + rr * math.cos(a), c.dy + rr * math.sin(a));
    i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
  }
  canvas.drawPath(p..close(), Paint()..color = color);
}
