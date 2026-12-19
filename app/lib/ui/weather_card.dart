// Animierte Wetterkarte: zeigt die Wetter-Schnellantwort grafisch – bewegtes Symbol (Sonne, Wolken, Regen, Schnee,
// Gewitter, Nebel), Temperatur, Spanne, Regenrisiko und die nächsten Tage. Die Daten kommen fertig aus der Antwort.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n.dart';

class WeatherCard extends StatefulWidget {
  const WeatherCard({super.key, required this.data, this.onRefresh, this.fetchedAt});
  final Map<String, dynamic> data;

  /// Frische Daten holen. Gesetzt = die Karte frischt sich von selbst auf, wenn sie älter als 30 Minuten ist
  /// (beim Anzeigen und dann alle 30 Minuten), und zeigt „Stand … ↻“ zum Antippen.
  final Future<void> Function()? onRefresh;

  /// Wann die Daten geholt wurden (ältere Karten ohne Zeitstempel: Zeit der Antwort).
  final DateTime? fetchedAt;

  @override
  State<WeatherCard> createState() => _WeatherCardState();
}

class _WeatherCardState extends State<WeatherCard> with TickerProviderStateMixin {
  // läuft dauernd: Bewegung der Symbole
  late final _loop = AnimationController(vsync: this, duration: const Duration(seconds: 6));
  // einmalig: Einblenden, Hochzählen
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  bool _started = false;
  bool _refreshing = false;
  Timer? _auto;

  DateTime? get _fetched => DateTime.tryParse('${widget.data['fetched'] ?? ''}') ?? widget.fetchedAt;

  bool get _stale {
    final f = _fetched;
    return f == null || DateTime.now().difference(f) > const Duration(minutes: 30);
  }

  Future<void> _refresh() async {
    final r = widget.onRefresh;
    if (r == null || _refreshing) return;
    setState(() => _refreshing = true);
    try {
      await r();
    } catch (_) {
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.onRefresh != null) {
      // veraltet → gleich auffrischen; solange die Karte zu sehen ist, alle 30 Minuten
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _stale) unawaited(_refresh());
      });
      _auto = Timer.periodic(const Duration(minutes: 30), (_) {
        if (mounted && _stale) unawaited(_refresh());
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _intro.value = 1;
      _loop.value = 0.35;
    } else {
      _intro.forward();
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _auto?.cancel();
    _loop.dispose();
    _intro.dispose();
    super.dispose();
  }

  static String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// Nachts wird aus Sonne der Mond (Wolken, Regen, Nebel bleiben).
  static String _iconFor(String kind, bool night) => night && (kind == 'sun' || kind == 'partly') ? 'moon' : kind;

  static const _wd = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

  String _dayLabel(int i, String date) {
    if (i == 0) return tr('Heute');
    if (i == 1) return tr('Morgen');
    final dt = DateTime.tryParse(date);
    return dt == null ? '' : tr(_wd[dt.weekday - 1]);
  }

  static List<Color> _sky(String kind, bool dark) => switch (kind) {
        'sun' => dark ? const [Color(0xFF1E4D8C), Color(0xFF3F7FC4)] : const [Color(0xFF4A9BE8), Color(0xFF8CC8F5)],
        'partly' => dark ? const [Color(0xFF2A4A75), Color(0xFF55779E)] : const [Color(0xFF5C9FD9), Color(0xFFA9CDEA)],
        'rain' => dark ? const [Color(0xFF25313F), Color(0xFF3F5468)] : const [Color(0xFF56708A), Color(0xFF8FA6BA)],
        'storm' => dark ? const [Color(0xFF1D1F33), Color(0xFF3A3F5C)] : const [Color(0xFF454B6B), Color(0xFF7C83A3)],
        'snow' => dark ? const [Color(0xFF33475C), Color(0xFF6C8499)] : const [Color(0xFF7FA3C2), Color(0xFFC4D8E8)],
        'fog' => dark ? const [Color(0xFF3A4048), Color(0xFF636B75)] : const [Color(0xFF8A96A3), Color(0xFFBCC5CE)],
        _ => dark ? const [Color(0xFF2E3B4A), Color(0xFF55667A)] : const [Color(0xFF6E8AA6), Color(0xFFA9BCCD)],
      };

  @override
  Widget build(BuildContext context) {
    final days = [for (final d in (widget.data['days'] as List? ?? const [])) (d as Map).cast<String, dynamic>()];
    if (days.isEmpty) return const SizedBox.shrink();
    final sel = ((widget.data['day'] as num?)?.toInt() ?? 0).clamp(0, days.length - 1);
    final day = days[sel];
    final now = sel == 0 ? (widget.data['now'] as num?)?.toInt() : null;
    final kind = sel == 0 && widget.data['nowKind'] != null ? '${widget.data['nowKind']}' : '${day['kind'] ?? 'cloud'}';
    // Jetzt-Ansicht: Tag oder Nacht aus den Daten (sonst aus der Uhrzeit des Abrufs)
    final at = DateTime.tryParse('${widget.data['at'] ?? ''}') ?? _fetched;
    final night = sel == 0 &&
        (widget.data['isDay'] is bool ? widget.data['isDay'] == false : (at != null && (at.hour < 6 || at.hour >= 18)));
    final icon = sel == 0 ? _iconFor(kind, night) : kind;
    final nowText = sel == 0 ? '${widget.data['nowText'] ?? ''}' : '';
    final hours = sel != 0 ? const <Map<String, dynamic>>[] : [for (final h in (widget.data['hours'] as List? ?? const [])) (h as Map).cast<String, dynamic>()];
    final min = (day['min'] as num?)?.toInt(), max = (day['max'] as num?)?.toInt();
    final rain = ((day['rain'] as num?)?.toInt() ?? 0).clamp(0, 100);
    final big = now ?? max ?? 0;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final t = Theme.of(context).textTheme;
    const ink = Colors.white;
    final soft = Colors.white.withValues(alpha: 0.82);
    final rest = [for (var i = 0; i < days.length; i++) if (i != sel) i].take(5).toList();
    final ease = CurvedAnimation(parent: _intro, curve: Curves.easeOutCubic);

    return Semantics(
      label: '${widget.data['place']}, ${_dayLabel(sel, '${day['date']}')}: ${day['text']}, $min bis $max Grad, Regenrisiko $rain Prozent',
      child: Container(
        margin: const EdgeInsets.only(top: 6, bottom: 8),
        constraints: const BoxConstraints(maxWidth: 520),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: night ? const [Color(0xFF232B45), Color(0xFF3B4668)] : _sky(kind, dark)),
        ),
        child: Stack(children: [
          // Niederschlag / Nebel über die ganze Karte
          Positioned.fill(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _loop,
                builder: (_, __) => CustomPaint(painter: _BackdropPainter(kind, _loop.value)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                SizedBox(
                  width: 96,
                  height: 96,
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_loop, _intro]),
                      builder: (_, __) => Transform.scale(
                        scale: 0.6 + 0.4 * ease.value,
                        child: Opacity(opacity: ease.value.clamp(0, 1), child: CustomPaint(painter: _IconPainter(icon, _loop.value))),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('${widget.data['place']} · ${sel == 0 && at != null ? '${tr('Jetzt')} ${_hm(at)}' : _dayLabel(sel, '${day['date']}')}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelLarge?.copyWith(color: soft, fontWeight: FontWeight.w600)),
                    AnimatedBuilder(
                      animation: ease,
                      builder: (_, __) => Text('${(big * ease.value).round()}°',
                          style: t.displayMedium?.copyWith(color: ink, fontWeight: FontWeight.w700, height: 1.05)),
                    ),
                    Text((nowText.isNotEmpty ? nowText : '${day['text'] ?? ''}').replaceFirstMapped(RegExp(r'^.'), (m) => m.group(0)!.toUpperCase()),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(color: ink)),
                    // heute: der Ausblick für den Tag unter dem Jetzt
                    if (nowText.isNotEmpty)
                      Text('${tr('Heute')}: ${day['text'] ?? ''}${min != null && max != null ? ' · $min–$max°' : ''}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelMedium?.copyWith(color: soft)),
                  ]),
                ),
                // Regenrisiko als Ring
                AnimatedBuilder(
                  animation: ease,
                  builder: (_, __) => SizedBox(
                    width: 64,
                    height: 64,
                    child: CustomPaint(
                      painter: _RingPainter(rain / 100 * ease.value),
                      child: Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text('${(rain * ease.value).round()}%', style: t.titleSmall?.copyWith(color: ink, fontWeight: FontWeight.w700)),
                          Text(tr('Regen'), style: t.labelSmall?.copyWith(color: soft, fontSize: 10)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ]),
              if (min != null && max != null) ...[
                const SizedBox(height: 10),
                // Temperaturspanne des Tages
                Row(children: [
                  Text('$min°', style: t.labelLarge?.copyWith(color: soft)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AnimatedBuilder(
                      animation: ease,
                      builder: (_, __) => ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Stack(children: [
                          Container(height: 6, color: Colors.white.withValues(alpha: 0.22)),
                          FractionallySizedBox(
                            widthFactor: ease.value.clamp(0.02, 1),
                            child: Container(
                              height: 6,
                              decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF9FD8FF), Color(0xFFFFE08A), Color(0xFFFFA36B)])),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('$max°', style: t.labelLarge?.copyWith(color: ink, fontWeight: FontWeight.w700)),
                ]),
              ],
              if (hours.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(tr('Im Lauf des Tages'), style: t.labelSmall?.copyWith(color: soft)),
                const SizedBox(height: 4),
                Row(children: [
                  for (var k = 0; k < hours.length; k++)
                    Expanded(
                      child: Builder(builder: (context) {
                        final hh = hours[k];
                        final ht = DateTime.tryParse('${hh['time']}');
                        final hNight = hh['isDay'] is bool ? hh['isDay'] == false : (ht != null && (ht.hour < 6 || ht.hour >= 18));
                        final r = (hh['rain'] as num?)?.toInt() ?? 0;
                        return Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(ht == null ? '' : '${ht.hour.toString().padLeft(2, '0')} ${tr('Uhr')}', style: t.labelSmall?.copyWith(color: soft)),
                          SizedBox(
                            width: 30,
                            height: 30,
                            child: AnimatedBuilder(
                              animation: _loop,
                              builder: (_, __) => CustomPaint(painter: _IconPainter(_iconFor('${hh['kind']}', hNight), (_loop.value + k * 0.13) % 1)),
                            ),
                          ),
                          Text('${hh['temp'] ?? '–'}°', style: t.labelMedium?.copyWith(color: ink, fontWeight: FontWeight.w700)),
                          Text(r >= 20 ? '💧$r %' : ' ', style: t.labelSmall?.copyWith(color: soft, fontSize: 10)),
                        ]);
                      }),
                    ),
                ]),
              ],
              if (rest.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(children: [
                  for (var k = 0; k < rest.length; k++)
                    Expanded(
                      child: AnimatedBuilder(
                        animation: _intro,
                        builder: (_, child) {
                          // nacheinander von unten einblenden
                          final v = Curves.easeOut.transform(((_intro.value - 0.25 - k * 0.1) / 0.4).clamp(0.0, 1.0));
                          return Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 10 * (1 - v)), child: child));
                        },
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(_dayLabel(rest[k], '${days[rest[k]]['date']}'), style: t.labelSmall?.copyWith(color: soft)),
                          SizedBox(
                            width: 34,
                            height: 34,
                            child: AnimatedBuilder(
                              animation: _loop,
                              builder: (_, __) => CustomPaint(painter: _IconPainter('${days[rest[k]]['kind']}', (_loop.value + k * 0.17) % 1)),
                            ),
                          ),
                          Text('${days[rest[k]]['max'] ?? '–'}°', style: t.labelMedium?.copyWith(color: ink, fontWeight: FontWeight.w700)),
                          Text('${days[rest[k]]['min'] ?? '–'}°', style: t.labelSmall?.copyWith(color: soft)),
                        ]),
                      ),
                    ),
                ]),
              ],
              if (widget.onRefresh != null && _fetched != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _refresh,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 2, 0),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('${tr('Stand')} ${_hm(_fetched!)}', style: t.labelSmall?.copyWith(color: soft)),
                        const SizedBox(width: 4),
                        _refreshing
                            ? SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5, color: soft))
                            : Icon(Icons.refresh, size: 14, color: soft),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Wetter-Symbol, gezeichnet und bewegt. [t] läuft 0…1 in einer Schleife.
class _IconPainter extends CustomPainter {
  _IconPainter(this.kind, this.t);
  final String kind;
  final double t;

  void _sun(Canvas c, Offset o, double r) {
    final glow = Paint()..color = const Color(0x55FFE27A);
    c.drawCircle(o, r * (1.35 + 0.08 * math.sin(t * 2 * math.pi)), glow);
    final ray = Paint()
      ..color = const Color(0xFFFFD75E)
      ..strokeWidth = r * 0.16
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = t * 2 * math.pi / 2 + i * math.pi / 4;
      final len = r * (0.32 + 0.1 * math.sin(t * 4 * math.pi + i));
      c.drawLine(o + Offset(math.cos(a), math.sin(a)) * (r * 1.3), o + Offset(math.cos(a), math.sin(a)) * (r * 1.3 + len), ray);
    }
    c.drawCircle(o, r, Paint()..color = const Color(0xFFFFC93C));
  }

  void _cloud(Canvas c, Offset o, double w, Color color) {
    final p = Paint()..color = color;
    final h = w * 0.34;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o + Offset(0, h * 0.35), width: w, height: h), Radius.circular(h / 2)), p);
    c.drawCircle(o + Offset(-w * 0.2, 0), w * 0.2, p);
    c.drawCircle(o + Offset(w * 0.1, -h * 0.25), w * 0.27, p);
  }

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final drift = math.sin(t * 2 * math.pi) * w * 0.04;
    const white = Color(0xFFF7FAFD), grey = Color(0xFFD5DEE8), dark = Color(0xFF8D99A8);
    switch (kind) {
      case 'moon':
        // Mond: Sichel mit zwei funkelnden Sternen
        final o = Offset(w * 0.5, h * 0.5), r = w * 0.24;
        final full = Path()..addOval(Rect.fromCircle(center: o, radius: r));
        final cut = Path()..addOval(Rect.fromCircle(center: o + Offset(r * 0.5, -r * 0.3), radius: r * 0.9));
        c.drawCircle(o, r * (1.3 + 0.06 * math.sin(t * 2 * math.pi)), Paint()..color = const Color(0x33FFF3C4));
        c.drawPath(Path.combine(PathOperation.difference, full, cut), Paint()..color = const Color(0xFFFFF3C4));
        for (final (i, p) in [Offset(w * 0.82, h * 0.26), Offset(w * 0.7, h * 0.72)].indexed) {
          c.drawCircle(p, w * 0.022 * (1 + 0.5 * math.sin(t * 4 * math.pi + i * 2)), Paint()..color = Colors.white.withValues(alpha: 0.9));
        }
      case 'sun':
        _sun(c, Offset(w / 2, h / 2), w * 0.22);
      case 'partly':
        _sun(c, Offset(w * 0.36, h * 0.38), w * 0.17);
        _cloud(c, Offset(w * 0.56 + drift, h * 0.6), w * 0.62, white);
      case 'fog':
        _cloud(c, Offset(w * 0.5 + drift, h * 0.36), w * 0.66, grey);
        final line = Paint()
          ..color = white.withValues(alpha: 0.85)
          ..strokeWidth = h * 0.05
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 3; i++) {
          final dx = math.sin(t * 2 * math.pi + i * 1.3) * w * 0.07;
          c.drawLine(Offset(w * 0.2 + dx, h * (0.66 + i * 0.1)), Offset(w * 0.8 + dx, h * (0.66 + i * 0.1)), line);
        }
      case 'rain' || 'storm' || 'snow':
        _cloud(c, Offset(w * 0.5 + drift, h * 0.36), w * 0.7, kind == 'storm' ? dark : (kind == 'snow' ? white : grey));
        for (var i = 0; i < 4; i++) {
          final ph = (t * 2 + i * 0.27) % 1;
          final x = w * (0.28 + i * 0.15) + drift;
          final y = h * (0.56 + ph * 0.36);
          final a = (1 - ph).clamp(0.0, 1.0);
          if (kind == 'snow') {
            c.drawCircle(Offset(x + math.sin(ph * 6 + i) * w * 0.03, y), w * 0.03, Paint()..color = Colors.white.withValues(alpha: a));
          } else {
            c.drawLine(
                Offset(x, y),
                Offset(x - w * 0.03, y + h * 0.09),
                Paint()
                  ..color = const Color(0xFFBEE3FF).withValues(alpha: a)
                  ..strokeWidth = w * 0.035
                  ..strokeCap = StrokeCap.round);
          }
        }
        if (kind == 'storm') {
          // Blitz: zuckt kurz zweimal je Umlauf
          final f = (t * 2) % 1;
          if (f < 0.12 || (f > 0.2 && f < 0.26)) {
            final b = Path()
              ..moveTo(w * 0.54, h * 0.5)
              ..lineTo(w * 0.42, h * 0.72)
              ..lineTo(w * 0.52, h * 0.72)
              ..lineTo(w * 0.44, h * 0.94)
              ..lineTo(w * 0.66, h * 0.64)
              ..lineTo(w * 0.55, h * 0.64)
              ..close();
            c.drawPath(b, Paint()..color = const Color(0xFFFFE066));
          }
        }
      default:
        _cloud(c, Offset(w * 0.6 - drift, h * 0.36), w * 0.5, grey);
        _cloud(c, Offset(w * 0.45 + drift, h * 0.56), w * 0.72, white);
    }
  }

  @override
  bool shouldRepaint(_IconPainter o) => o.t != t || o.kind != kind;
}

/// Hintergrund der Karte: fallender Regen/Schnee, ziehende Wolkenschleier.
class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.kind, this.t);
  final String kind;
  final double t;

  @override
  void paint(Canvas c, Size s) {
    final rnd = math.Random(7);
    if (kind == 'rain' || kind == 'storm' || kind == 'snow') {
      final snow = kind == 'snow';
      for (var i = 0; i < (snow ? 26 : 34); i++) {
        final x0 = rnd.nextDouble(), sp = 0.6 + rnd.nextDouble() * 0.8, ph = rnd.nextDouble();
        final y = ((t * (snow ? 1 : 3) * sp + ph) % 1) * (s.height + 20) - 10;
        final x = x0 * s.width + (snow ? math.sin((t + ph) * 2 * math.pi) * 8 : -y * 0.12);
        final p = Paint()..color = Colors.white.withValues(alpha: snow ? 0.55 : 0.22);
        if (snow) {
          c.drawCircle(Offset(x, y), 1.4 + rnd.nextDouble() * 1.6, p);
        } else {
          c.drawLine(Offset(x, y), Offset(x - 2, y + 11), p..strokeWidth = 1.3);
        }
      }
      if (kind == 'storm') {
        final f = (t * 2) % 1;
        if (f < 0.05) c.drawRect(Offset.zero & s, Paint()..color = Colors.white.withValues(alpha: 0.18));
      }
    } else {
      // weiche Schleier, die langsam ziehen
      final n = kind == 'sun' ? 2 : 4;
      for (var i = 0; i < n; i++) {
        final y = s.height * (0.15 + rnd.nextDouble() * 0.7);
        final w = s.width * (0.35 + rnd.nextDouble() * 0.3);
        final x = ((t * (0.5 + i * 0.15) + rnd.nextDouble()) % 1) * (s.width + w) - w;
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, 16), const Radius.circular(8)),
            Paint()..color = Colors.white.withValues(alpha: kind == 'sun' ? 0.07 : 0.1));
      }
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter o) => o.t != t || o.kind != kind;
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v);
  final double v;

  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromLTWH(4, 4, s.width - 8, s.height - 8);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = Colors.white.withValues(alpha: 0.25);
    c.drawArc(r, 0, 2 * math.pi, false, base);
    c.drawArc(
        r,
        -math.pi / 2,
        2 * math.pi * v.clamp(0, 1),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF9FD8FF));
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v;
}

/// Himmel als Bühne (Startbild): Farbverlauf, bewegtes Wettersymbol und Niederschlag wie in der Wetterkarte.
/// [kind] wie dort (sun, partly, cloud, rain, storm, snow, fog); ohne Wetterdaten zeigt [kind] = null nur die Tageszeit
/// (Sonnenbogen bei Tag, Mond bei Nacht) – kein erfundenes Wetter.
class SkyScene extends StatefulWidget {
  const SkyScene({super.key, required this.kind, required this.hour, required this.child, this.radius = 26, this.onTap, this.corner});
  final String? kind;

  /// Stunde des Tages (0–23) – bestimmt Tag/Nacht und den Stand am Sonnenbogen.
  final double hour;
  final Widget child;
  final double radius;
  final VoidCallback? onTap;

  /// Steht unten rechts im Himmel (die Figur).
  final Widget? corner;

  @override
  State<SkyScene> createState() => _SkySceneState();
}

class _SkySceneState extends State<SkyScene> with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(vsync: this, duration: const Duration(seconds: 6));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final still = WidgetsBinding.instance.runtimeType.toString().contains('Test') || (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (still) {
      _loop.value = 0.35;
    } else {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.hour;
    final night = h < 6 || h >= 20;
    final dusk = !night && (h < 8 || h >= 17);
    final known = widget.kind != null;
    // bei Nacht wird aus Sonne der Mond; Wolken, Regen usw. bleiben
    final icon = !known ? (night ? 'moon' : 'arc') : (night && (widget.kind == 'sun' || widget.kind == 'partly') ? 'moon' : widget.kind!);
    final colors = night
        ? const [Color(0xFF232B45), Color(0xFF3B4668)]
        : known
            ? _WeatherCardState._sky(widget.kind!, true)
            : dusk
                ? const [Color(0xFF4B4A72), Color(0xFFB07A6E)]
                : const [Color(0xFF3D6C9E), Color(0xFF7FA6C9)];
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(widget.radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Ink(
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors)),
          child: Stack(children: [
            if (known)
              Positioned.fill(
                child: RepaintBoundary(
                  child: AnimatedBuilder(animation: _loop, builder: (_, __) => CustomPaint(painter: _BackdropPainter(widget.kind!, _loop.value))),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
              child: Row(children: [
                SizedBox(
                  width: 84,
                  height: 84,
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _loop,
                      builder: (_, __) => CustomPaint(painter: icon == 'arc' ? _ArcPainter(h, _loop.value) : _IconPainter(icon, _loop.value)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: widget.child),
                if (widget.corner != null) const SizedBox(width: 58),
              ]),
            ),
            if (widget.corner != null) Positioned(right: 10, bottom: 6, child: widget.corner!),
          ]),
        ),
      ),
    );
  }
}

/// Tageszeit ohne Wetter: der Bogen der Sonne von 6 bis 20 Uhr, mit ihr an der Stelle von jetzt.
class _ArcPainter extends CustomPainter {
  _ArcPainter(this.hour, this.t);
  final double hour, t;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final base = h * 0.72, rx = w * 0.42, ry = h * 0.46;
    final track = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.03
      ..strokeCap = StrokeCap.round;
    final rect = Rect.fromCenter(center: Offset(w / 2, base), width: rx * 2, height: ry * 2);
    c.drawArc(rect, math.pi, math.pi, false, track);
    c.drawLine(Offset(w * 0.04, base), Offset(w * 0.96, base), track..strokeWidth = w * 0.02);
    final p = ((hour - 6) / 14).clamp(0.0, 1.0);
    final a = math.pi + math.pi * p;
    final o = Offset(w / 2 + rx * math.cos(a), base + ry * math.sin(a));
    c.drawCircle(o, w * (0.17 + 0.012 * math.sin(t * 2 * math.pi)), Paint()..color = const Color(0x55FFE27A));
    c.drawCircle(o, w * 0.105, Paint()..color = const Color(0xFFFFC93C));
  }

  @override
  bool shouldRepaint(_ArcPainter o) => o.t != t || o.hour != hour;
}
