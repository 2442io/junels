// Geführte Tour: Belvin selbst führt durch die App – läuft von Station zu Station, erklärt in einer Sprechblase
// und zieht sich dafür das passende Kostüm an. Beim ersten Start die ganze Tour; nach Updates auf Wunsch nur das Neue.

import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../version.dart';
import 'info_pages.dart' show changelog;
import 'junels_figure.dart';
import 'nav.dart';
import 'targets.dart';
import 'theme.dart';

/// Station der Tour. [since] = seit welcher Version es das gibt (für „nur Neues“).
class TourStep {
  const TourStep(this.title, this.text, {this.anchor = TourAnchor.center, this.wear, this.mood = JunelsMood.idle, this.since = '0', this.go});
  final String title, text;

  /// Bereich, in den Belvin bei dieser Station springt (siehe appTargets) – null = Startseite
  final String? go;
  final TourAnchor anchor;
  final JunelsWear? wear;
  final JunelsMood mood;
  final String since;
}

enum TourAnchor { center, seat, top, left }

const tourSteps = <TourStep>[
  TourStep('Hallo, ich bin Belvin', 'Ich bin dein Begleiter: Ich denke mit, erledige Dinge selbst und frage nur, wenn ich dich wirklich brauche. Ich zeig dir kurz, wie wir zusammenarbeiten.',
      wear: JunelsWear.astronaut, mood: JunelsMood.done),
  TourStep('Hier sprichst du mit mir', 'Schreib oder sprich einfach – das Mikrofon rechts nimmt dich auf. Ein Auftrag reicht: „Such mir drei E-Bikes unter 2.000 €“. Darüber wählst du, ob ich nur lokal arbeite oder auch online darf.',
      anchor: TourAnchor.seat, mood: JunelsMood.listening),
  TourStep('Meine Farben', 'Grün: alles gut oder fertig. Gelb: ich brauche dich (Freigabe, Rückfrage). Violett: ich habe eine Info für dich. Rot: Achtung, etwas ging schief oder ist riskant. Tipp mich an für das Schnellmenü – oder zieh mich, wohin du willst.',
      mood: JunelsMood.ask),
  TourStep('Dein Dashboard', 'Oben steht, was auf dich wartet. Darunter je eine Karte für Chat, Voice und Agent mit dem letzten Stand, rechts oder darunter „Dein Tag“ zum Einklappen. Antworten, freigeben oder verschieben kannst du direkt auf der Karte.',
      anchor: TourAnchor.top, mood: JunelsMood.info, since: '1.267.0', go: 'start'),
  TourStep('Ergebnisse und Benachrichtigungen', 'Was ich von selbst erledige – Morgen-Übersicht, Beobachtungen, geplante Aufgaben – landet hier und nie mitten in deinen Chats. Oben das, was auf dich wartet; jedes Ergebnis öffnest du als eigenen Chat.',
      wear: JunelsWear.detective, mood: JunelsMood.info, since: '1.203.0', go: 'inbox'),
  TourStep('Alles finden', 'Unter den Karten suchst du in allen Sachen, die Reiter darunter sortieren nach Themen und Ordnern. Im Verlauf findest du wirklich alles: Chats, Gespräche, Mitschriften, was ich automatisch erledigt habe und was mir aufgefallen ist.',
      anchor: TourAnchor.left, wear: JunelsWear.detective, since: '1.148.0', go: 'history'),
  TourStep('Skills und Automatik', 'Skills sind meine Fähigkeiten – mit /befehl auch mitten im Satz. Ich kann Dinge regelmäßig selbst erledigen (z. B. die Morgen-Übersicht) und Seiten für dich im Blick behalten.',
      anchor: TourAnchor.left, wear: JunelsWear.wizard, go: 'skills'),
  TourStep('Dokumente und Mini-Apps', 'Alles, was in Chats entsteht – Texte, Tabellen, Bilder samt Fassungen, Mini-Apps – sammle ich hier. Oben rechts geht’s zu den Gadgets mit fertigen Mini-Apps.',
      wear: JunelsWear.professor, mood: JunelsMood.info, since: '1.208.0', go: 'documents'),
  TourStep('Chat, Voice und Agent', 'Das Menü hat drei Bereiche: Chat zum Fragen und Schreiben, Voice zum Reden und Mitschreiben, Agent für alles, was ich für dich erledige. Am Handy tippst du auf mich und schaltest oben um, am Mac stehen sie links. Einstellungen und Hilfe liegen unter „Mehr“.',
      anchor: TourAnchor.left, wear: JunelsWear.explorer, mood: JunelsMood.info, since: '1.266.0'),
  TourStep('Extensions', 'Skills, Gadgets und Code scannen an einem Ort. Ein Skill ist eine Anweisung, die du immer wieder brauchst – mit Eingaben wie einer Webseite, die ich beim Start abfrage, auf Wunsch auch geplant oder beobachtend. Gadgets sind kleine Werkzeuge wie ein Trainings-Tracker.',
      wear: JunelsWear.explorer, mood: JunelsMood.done, since: '1.219.0', go: 'extensions'),
  TourStep('Gadgets bearbeiten', 'Jedes Gadget hat jetzt ✏️ Bearbeiten: Änderung in einem Satz, den Code selbst ansehen und ändern (wird vor dem Speichern getestet) und alle Fassungen – ansehen oder zurückholen, nichts geht verloren.',
      wear: JunelsWear.wizard, mood: JunelsMood.done, since: '1.222.0', go: 'extensions'),
  TourStep('Dein Team', 'Du sprichst nur mit mir – im Hintergrund arbeiten Fachrollen wie Büro, Finanzen oder Recherche, und die Kontrolle prüft jedes Ergebnis, bevor du es siehst. Fehlt mir etwas, frage ich alles auf einmal. Unter „Team & Freigaben“ siehst du, was läuft und was auf dein OK wartet – nichts geht raus ohne dich.',
      wear: JunelsWear.detective, mood: JunelsMood.done, since: '1.217.0', go: 'team'),
  TourStep('Reden wie mit einem Menschen', 'Im Gespräch hörst du mich und unterbrichst mich einfach. Ich schreibe Meetings mit und fasse sie zusammen – alles auf deinem Gerät.',
      wear: JunelsWear.rockstar, mood: JunelsMood.listening),
  TourStep('Dein Wissensnetz', 'Erzähl mir von deinen Projekten – ich trage sie ins Wissensnetz ein und zeige dir, was du doppelt baust, wo Lücken sind und was zusammenpasst.',
      anchor: TourAnchor.left, wear: JunelsWear.professor, since: '1.147.0', go: 'graph'),
  TourStep('Code scannen', 'Halte mich auf einen Barcode: Ich schlage das Produkt nach und warne dich vor Zutaten auf deiner Meide-Liste – z. B. Magermilchpulver.',
      wear: JunelsWear.explorer, mood: JunelsMood.warn, since: '1.145.0'),
  TourStep('Zieh mich an', 'Ich hab einen ganzen Faschingskoffer: Professor, Zauberer, Detektiv, Ritter, Ninja, Wikinger, Clown, Rockstar, Superheld, Cowboy, Forscher und mehr. Such dir in den Einstellungen unter Darstellung eins aus – oder ich ziehe mich nach Jahreszeit und Wetter an.',
      wear: JunelsWear.clown, since: '1.150.0', go: 'settings:app'),
  TourStep('Deine Daten bleiben bei dir', 'Ich rechne auf deinem Gerät. Ins Internet oder in die Cloud gehe ich nur, wenn du es erlaubst – je Frage oder für einen ganzen Chat. Modell und Einstellungen findest du im Schnellmenü.',
      wear: JunelsWear.knight, mood: JunelsMood.info),
  TourStep('Los geht’s', 'Die Tour findest du jederzeit wieder im Schnellmenü unter Einstellungen. Und jetzt: Was darf ich für dich tun?', mood: JunelsMood.done),
];

int _vnum(String v) {
  final p = v.split('.').map((x) => int.tryParse(x) ?? 0).toList();
  while (p.length < 3) {
    p.add(0);
  }
  return p[0] * 1000000 + p[1] * 1000 + p[2];
}

/// Stationen, die seit [seen] dazugekommen sind.
List<TourStep> tourNewSince(String seen) => [for (final s in tourSteps) if (s.since != '0' && _vnum(s.since) > _vnum(seen)) s];

/// Neuigkeiten aus „Was ist neu“ als Stationen – so ist jede Version automatisch in der Tour, ohne Pflege.
/// Wenige Punkte: eine Station je Punkt. Viele (mehrere Versionen): eine Station je Version mit den ersten Punkten.
List<TourStep> tourVersionSteps(List<(String, List<String>)> versions) {
  const wears = [JunelsWear.professor, JunelsWear.wizard, JunelsWear.explorer, JunelsWear.detective, JunelsWear.astronaut, JunelsWear.rockstar];
  final total = versions.fold<int>(0, (n, v) => n + v.$2.length);
  final out = <TourStep>[];
  var k = 0;
  String clip(String t, int max) {
    if (t.length <= max) return t;
    final cut = t.lastIndexOf(RegExp(r'[.;–]'), max);
    return '${t.substring(0, cut > max ~/ 2 ? cut : max).trimRight()} …';
  }

  (String, String) split(String b) {
    final i = b.indexOf(':');
    if (i > 3 && i <= 70) return (b.substring(0, i).trim(), b.substring(i + 1).trim());
    final words = b.split(' ');
    return (words.take(5).join(' ') + (words.length > 5 ? ' …' : ''), b);
  }

  for (final (ver, bullets) in versions) {
    if (bullets.isEmpty) continue;
    if (total <= 10) {
      for (var j = 0; j < bullets.length; j++) {
        final (title, text) = split(tr(bullets[j]));
        out.add(TourStep('${tr('Neu in')} $ver · $title', clip(text, 300),
            anchor: TourAnchor.center, wear: wears[k++ % wears.length], mood: JunelsMood.info, since: ver, go: tourTargetFor(bullets[j])));
      }
    } else {
      final heads = [for (final b in bullets.take(3)) '• ${clip(split(tr(b)).$1, 70)}'];
      out.add(TourStep('${tr('Neu in')} $ver', '${heads.join('\n')}${bullets.length > 3 ? '\n… ${tr('und')} ${bullets.length - 3} ${tr('weitere')}' : ''}',
          anchor: TourAnchor.center, wear: wears[k++ % wears.length], mood: JunelsMood.info, since: ver, go: tourTargetFor(bullets.first)));
    }
  }
  return out;
}

/// Versionen aus „Was ist neu“, die neuer als [seen] sind (neueste zuerst, höchstens [max]).
List<(String, List<String>)> versionsSince(String seen, {int max = 12}) =>
    [for (final v in changelog) if (_vnum(v.$1) > _vnum(seen)) v].take(max).toList();

/// Ganze Tour: alle Stationen, vor dem Abschluss die Neuigkeiten der aktuellen Version.
List<TourStep> fullTour() {
  final news = changelog.isEmpty ? const <TourStep>[] : tourVersionSteps([changelog.first]);
  return [...tourSteps.take(tourSteps.length - 1), ...news, tourSteps.last];
}

/// Aus dem Menü: ganze Tour oder nur die Neuigkeiten (letzte Version / seit der letzten Tour).
Future<void> chooseTour(BuildContext context, AppController app) async {
  final latest = changelog.isEmpty ? appVersion : changelog.first.$1;
  final seen = app.settings.tourVersion;
  final since = seen.isEmpty ? const <(String, List<String>)>[] : versionsSince(seen);
  final pick = await showDialog<String>(
    context: context,
    builder: (c) => SimpleDialog(
      title: Text(tr('Geführte Tour')),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(c, 'all'),
          child: ListTile(
              leading: const Icon(Icons.tour_outlined),
              title: Text(tr('Gesamte Tour')),
              subtitle: Text('${tr('Alles von Anfang an, mit dem Neuen in')} $latest')),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(c, 'latest'),
          child: ListTile(
              leading: const Icon(Icons.new_releases_outlined), title: Text('${tr('Nur letzte Version')} ($latest)'), subtitle: Text(tr('Was zuletzt neu dazugekommen ist'))),
        ),
        if (since.length > 1)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, 'since'),
            child: ListTile(
                leading: const Icon(Icons.history),
                title: Text(tr('Seit meiner letzten Tour')),
                subtitle: Text('${since.length} ${tr('Versionen')} (${since.last.$1} – ${since.first.$1})')),
          ),
      ],
    ),
  );
  if (!context.mounted || pick == null) return;
  final steps = switch (pick) {
    'latest' => tourVersionSteps([changelog.first]),
    'since' => tourVersionSteps(since),
    _ => fullTour(),
  };
  await showTour(context, app, [
    ...steps,
    if (pick != 'all') const TourStep('Das war’s', 'Alle Neuigkeiten findest du auch unter Hilfe → Was ist neu. Die Tour startest du jederzeit wieder im Schnellmenü.', mood: JunelsMood.done),
  ]);
}

/// Beim Start: zum ersten Mal → ganze Tour; nach einem Update mit Neuem → fragen (nur Neues, alles, überspringen).
Future<void> maybeStartTour(BuildContext context, AppController app, {bool firstRun = false}) async {
  if (app.settings.uiStyle != 'begleiter') return;
  if (WidgetsBinding.instance.runtimeType.toString().contains('Test')) return; // nicht in Bildschirm-Tests
  var seen = app.settings.tourVersion;
  if (seen.isEmpty && firstRun) {
    await showTour(context, app, fullTour());
    return;
  }
  // schon länger dabei, aber die Tour gab es noch nicht: „Neues“ = das Neue der letzten Versionen
  if (seen.isEmpty) seen = '1.144.0';
  // Neues = eigene Tour-Stationen seit damals + was in „Was ist neu“ seit der letzten Tour steht
  final fresh = [...tourNewSince(seen), ...tourVersionSteps(versionsSince(seen))];
  if (fresh.isEmpty) {
    if (seen != appVersion) app.setTourVersion(appVersion);
    return;
  }
  final pick = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      // Center: der Dialog streckt das Symbol sonst auf volle Breite (Figur riesig hinter dem Text)
      icon: const Center(child: SizedBox(width: 72, height: 72, child: JunelsFigure(mood: JunelsMood.info, size: 72, look: JunelsLook(wear: JunelsWear.professor)))),
      title: Text('${tr('Neu in')} $appVersion'),
      content: Text('${tr('Seit deiner letzten Tour ist einiges dazugekommen')}: '
          '${fresh.take(6).map((s) => tr(s.title).replaceFirst(RegExp('^${tr('Neu in')} [0-9.]+ · '), '')).join(', ')}${fresh.length > 6 ? ' …' : ''}.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, 'skip'), child: Text(tr('Überspringen'))),
        TextButton(onPressed: () => Navigator.pop(c, 'all'), child: Text(tr('Ganze Tour'))),
        FilledButton(onPressed: () => Navigator.pop(c, 'new'), child: Text(tr('Nur Neues zeigen'))),
      ],
    ),
  );
  if (!context.mounted) return;
  if (pick == 'new') {
    await showTour(context, app, fresh);
  } else if (pick == 'all') {
    await showTour(context, app, fullTour());
  } else {
    app.setTourVersion(appVersion);
  }
}

/// Laufende Tour (eine zur Zeit). Sie liegt als eigene Schicht über allen Seiten (TourLayer im App-Gerüst),
/// damit Belvin die echten Bereiche öffnen kann und die Sprechblase dabei stehen bleibt.
class TourRun {
  TourRun(this.steps);
  final List<TourStep> steps;
  final done = Completer<void>();
}

final tourRun = ValueNotifier<TourRun?>(null);

Future<void> showTour(BuildContext context, AppController app, List<TourStep> steps) async {
  if (steps.isEmpty || tourRun.value != null) return;
  final run = TourRun(steps);
  tourRun.value = run;
  await run.done.future;
  app.setTourVersion(appVersion);
}

/// Neuigkeit → passender Bereich (für „Neu in …“-Stationen)
String? tourTargetFor(String text) {
  final t = text.toLowerCase();
  const map = [
    (r'extensions', 'extensions'),
    (r'kontrolle|fachrolle|freigabe|rückfrage', 'team'),
    (r'galerie|gadget|mini-app', 'gallery'),
    (r'dokumente|fassungen', 'documents'),
    (r'gespräch|unterbrech', 'start'),
    (r'im blick|beobacht', 'skills'),
    (r'benachrichtigung|posteingang|ergebnisse', 'inbox'),
    (r'geplante aufgabe|aufgaben über|morgen-übersicht', 'tasks'),
    (r'skill|plugin', 'skills'),
    (r'wissensnetz', 'graph'),
    (r'\bziele?\b', 'goals'),
    (r'verlauf', 'history'),
    (r'kostenlimit|anbieter|cloud-modell', 'settings:ki'),
    (r'darstellung|figur|kostüm', 'settings:app'),
  ];
  for (final (re, target) in map) {
    if (RegExp(re).hasMatch(t)) return target;
  }
  return null;
}

/// Schicht für die Tour – im App-Gerüst über dem Navigator.
class TourLayer extends StatelessWidget {
  const TourLayer({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TourRun?>(
        valueListenable: tourRun,
        builder: (context, run, _) => run == null ? const SizedBox.shrink() : _TourView(key: ObjectKey(run), run: run),
      );
}

class _TourView extends StatefulWidget {
  const _TourView({super.key, required this.run});
  final TourRun run;
  @override
  State<_TourView> createState() => _TourViewState();
}

class _TourViewState extends State<_TourView> {
  int _i = 0;
  String? _at; // gerade geöffneter Bereich

  List<TourStep> get _steps => widget.run.steps;

  // die schwebende Figur tritt zurück – jetzt führt diese hier
  @override
  void initState() {
    super.initState();
    ShellControls.popup.value++;
    WidgetsBinding.instance.addPostFrameCallback((_) => _goto(0));
  }

  @override
  void dispose() {
    ShellControls.popup.value--;
    super.dispose();
  }

  /// Belvin springt in den Bereich der Station (oder zurück zur Startseite)
  void _goto(int i) {
    setState(() => _i = i);
    final go = _steps[i].go;
    if (go == _at) return;
    _at = go;
    if (go == null || go == 'start') {
      popToStart();
    } else {
      openTarget(go);
    }
  }

  void _finish() {
    popToStart();
    tourRun.value = null;
    if (!widget.run.done.isCompleted) widget.run.done.complete();
  }

  Rect _figureRect(TourStep s, Size size, EdgeInsets pad) {
    const f = 96.0;
    if (s.go != null && s.go != 'start') return Rect.fromLTWH(16, size.height - pad.bottom - 300, 72, 72); // im Bereich: unten links
    switch (s.anchor) {
      case TourAnchor.seat:
        final box = JunelsSeat.bar.currentContext?.findRenderObject();
        final me = context.findRenderObject();
        if (box is RenderBox && box.attached && box.hasSize && me is RenderBox && me.hasSize) {
          final o = box.localToGlobal(Offset.zero, ancestor: me);
          return Rect.fromLTWH((o.dx - 8).clamp(12, size.width - f - 12), (o.dy - f - 8).clamp(pad.top + 12, size.height - f - 12), f, f);
        }
        return Rect.fromLTWH(20, size.height - f - 120 - pad.bottom, f, f);
      case TourAnchor.top:
        return Rect.fromLTWH(size.width - f - 24, pad.top + 80, f, f);
      case TourAnchor.left:
        return Rect.fromLTWH(24, pad.top + 120, f, f);
      case TourAnchor.center:
        return Rect.fromLTWH((size.width - f) / 2, size.height * 0.24, f, f);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final mq = MediaQuery.of(context);
    final s = _steps[_i];
    final last = _i == _steps.length - 1;
    // In einem Bereich: kaum abdunkeln und die Seite bedienbar lassen (ansehen, scrollen, antippen)
    final inPage = s.go != null && s.go != 'start';
    return LayoutBuilder(builder: (context, box) {
      final r = _figureRect(s, box.biggest, mq.padding);
      final bubbleW = (box.maxWidth - 32).clamp(240.0, 420.0);
      final below = !inPage && r.center.dy < box.maxHeight * 0.55;
      final bubbleLeft = inPage ? (box.maxWidth - bubbleW) / 2 : (r.center.dx - bubbleW / 2).clamp(16.0, box.maxWidth - bubbleW - 16);
      final target = s.go == null ? null : appTargets[s.go!]?.$1;
      return Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            ignoring: inPage,
            child: AnimatedContainer(duration: const Duration(milliseconds: 300), color: Colors.black.withValues(alpha: inPage ? 0.12 : 0.55)),
          ),
        ),
        // Belvin läuft von Station zu Station
        AnimatedPositioned(
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeInOutCubic,
          left: r.left,
          top: r.top,
          width: r.width,
          height: r.height,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: JunelsFigure(key: ValueKey(_i), mood: s.mood, size: r.width, greet: true, look: JunelsLook(wear: s.wear ?? JunelsWear.none)),
            ),
          ),
        ),
        AnimatedPositioned(
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeInOutCubic,
          left: bubbleLeft,
          top: inPage ? null : (below ? r.bottom + 12 : null),
          bottom: inPage ? mq.padding.bottom + 16 : (below ? null : box.maxHeight - r.top + 12),
          width: bubbleW,
          child: Material(
            color: scheme.surface,
            elevation: 8,
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (target != null && inPage)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Icon(Icons.place_outlined, size: 14, color: c.mint),
                      const SizedBox(width: 4),
                      Flexible(child: Text('${tr('Du bist hier')}: ${tr(target)}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.mint))),
                    ]),
                  ),
                Text(tr(s.title), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.3),
                  child: SingleChildScrollView(
                    child: Text(tr(s.text), style: TextStyle(fontSize: 15, height: 1.35, color: scheme.onSurface.withValues(alpha: 0.88))),
                  ),
                ),
                const SizedBox(height: 10),
                // Fortschritt
                Wrap(spacing: 4, runSpacing: 4, children: [
                  for (var k = 0; k < _steps.length; k++)
                    Container(
                      width: k == _i ? 14 : 6,
                      height: 6,
                      decoration: BoxDecoration(color: k == _i ? c.mint : c.border, borderRadius: BorderRadius.circular(3)),
                    ),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  if (inPage) Flexible(child: Text(tr('Schau dich ruhig um.'), style: TextStyle(fontSize: 12, color: c.muted))),
                  const Spacer(),
                  if (!last) TextButton(onPressed: _finish, child: Text(tr('Beenden'))),
                  if (_i > 0) TextButton(onPressed: () => _goto(_i - 1), child: const Icon(Icons.chevron_left)),
                  FilledButton(
                    onPressed: () => last ? _finish() : _goto(_i + 1),
                    child: Text(last ? tr('Fertig') : tr('Weiter')),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      ]);
    });
  }
}
