// Startbild im Design „Begleiter“: keine leere Unterhaltung, sondern die Sachen, die Belvin für dich in Arbeit hat.
// Oben der Himmel von heute, dann die Karten (wartet, arbeitet, neu) und darunter alle Sachen:
// Suche, Themen als Reiter (Alle, Angeheftet, Ordner) und die Liste – früher zwei Seiten, jetzt eine.

import 'dart:async';

import 'package:agent_engine/agent_engine.dart' show ModelKind;
import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'chat_style.dart';
import 'guardrails_page.dart';
import 'floating_junels.dart' show junelsFloating;
import 'junels_figure.dart';
import 'nav.dart';
import 'sidebar.dart';
import 'system_check.dart';
import 'h_scroll.dart';
import 'theme.dart';
import 'weather_card.dart';
import 'web_settings.dart';

class TodayPanel extends StatelessWidget {
  const TodayPanel({super.key, required this.app, required this.greet, this.compact = false, this.recent = 6, this.onAll});
  final AppController app;
  final String greet;

  /// Schmale Spalte (Seitenleiste am Mac): kleinere Schrift.
  final bool compact;

  /// So viele Sachen stehen unter „Zuletzt“; der Rest liegt hinter „Alle zeigen“.
  final int recent;

  /// „Alle zeigen“: die ganze Liste mit Suche und Ordnern öffnen.
  final VoidCallback? onAll;

  /// Die Uhr des Startbilds (in Tests stellbar).
  static DateTime Function() clock = DateTime.now;

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// Wann etwas als Nächstes läuft: „heute 18:00“, „morgen 07:00“, sonst der Wochentag.
  static String whenNext(DateTime at, {DateTime? now}) {
    final n = now ?? clock();
    final days = DateTime(at.year, at.month, at.day).difference(DateTime(n.year, n.month, n.day)).inDays;
    final t = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    if (days <= 0) return '${tr('heute')} $t';
    if (days == 1) return '${tr('morgen')} $t';
    return '${tr(_days[at.weekday - 1])} $t';
  }

  /// Sachen, in denen heute eine Antwort ohne Fehler fertig wurde (neueste zuerst).
  static List<Conversation> doneToday(Iterable<Conversation> convs, {DateTime? now}) {
    final n = now ?? clock();
    final out = [
      for (final c in convs)
        if (!c.private && c.entries.any((e) => e.role == 'assistant' && e.error == null && e.text.trim().isNotEmpty && _sameDay(e.time, n))) c,
    ]..sort((a, b) => b.updated.compareTo(a.updated));
    return out;
  }

  /// Erste Zeile eines Textes ohne Formatierung, gekürzt.
  static String firstLine(String text, {int max = 120}) {
    final line = text.replaceAll(RegExp(r'[*_#>`|]'), '').split('\n').map((l) => l.trim()).firstWhere((l) => l.isNotEmpty, orElse: () => '');
    return line.length > max ? '${line.substring(0, max).trimRight()} …' : line;
  }

  /// Kurzer Auszug der letzten Antwort (eine Zeile, ohne Formatierung).
  static String snippet(Conversation c, {int max = 110}) {
    final last = c.entries.lastOrNull;
    if (last == null) return '';
    final t = (last.error ?? last.text).replaceAll(RegExp(r'[*_#>`|]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length <= max ? t : '${t.substring(0, max).trimRight()} …';
  }

  /// Der Satz, mit dem sich Belvin meldet: Teile mit ihrer Art (answer | running | action).
  static List<(String, ChatHint)> sentence({required int fresh, required int running, required int need}) => [
        if (need > 0) (need == 1 ? tr('eine Sache wartet auf dich') : '$need ${tr('Sachen warten auf dich')}', ChatHint.action),
        if (running > 0) (running == 1 ? tr('an einer arbeite ich gerade') : '${tr('ich arbeite gerade an')} $running ${tr('Sachen')}', ChatHint.running),
        if (fresh > 0) (fresh == 1 ? tr('eine Antwort ist fertig') : '$fresh ${tr('Antworten sind fertig')}', ChatHint.answer),
      ];

  /// Wann zuletzt etwas geschah: heute die Uhrzeit, sonst „gestern“ oder das Datum.
  static String when(DateTime t, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final days = DateTime(n.year, n.month, n.day).difference(DateTime(t.year, t.month, t.day)).inDays;
    String two(int v) => v.toString().padLeft(2, '0');
    if (days <= 0) return '${two(t.hour)}:${two(t.minute)}';
    if (days == 1) return tr('gestern');
    return '${two(t.day)}.${two(t.month)}.';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final need = <Conversation>[], rest = <Conversation>[];
    int running, fresh;
    final work = <Conversation>[], news = <Conversation>[];
    for (final x in app.conversations) {
      if (AppController.isRoutineChat(x)) continue;
      final h = app.hintFor(x);
      if (h == ChatHint.action || h == ChatHint.question || h == ChatHint.error) {
        need.add(x);
      } else if (h == ChatHint.running || h == ChatHint.queued) {
        work.add(x);
      } else if (h == ChatHint.answer) {
        news.add(x);
      } else if (x.entries.isNotEmpty || x.private) {
        rest.add(x);
      }
    }
    running = work.length;
    fresh = news.length;
    for (final l in [need, work, news, rest]) {
      l.sort((a, b) => b.updated.compareTo(a.updated));
    }
    final soft = AppColors.isSoft(context);
    // was eine Antwort braucht, steht vor dem, was nur schiefging
    if (soft) {
      final errors = need.where((x) => app.hintFor(x) == ChatHint.error).toList();
      need.removeWhere(errors.contains);
      need.addAll(errors);
    }
    // Karten zeigen höchstens drei je Art – der Rest steht unter „Früher“
    rest.insertAll(0, [...need.skip(3), ...work.skip(3), ...news.skip(3)]);
    final waiting = app.notifier.visible.where((i) => i.waiting).length + app.memory.pending.length;
    void open(Conversation x) {
      app.selectConversation(x);
      // Mac: falls gerade ein anderer Bereich offen ist, zurück zur Sache
      context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
    }

    final total = need.length + work.length + news.length + rest.length;
    final cards = <Widget>[
      for (final (i, x) in need.take(3).indexed) _swipe(context, x, _needCard(context, x, () => open(x), hero: soft && i == 0)),
      if (waiting > 0)
        SacheCard(
          tone: c.amber,
          kicker: tr('Braucht dich'),
          title: waiting == 1 ? tr('Eine Mitteilung wartet') : '$waiting ${tr('Mitteilungen warten')}',
          sub: tr('Erinnerungen, Freigaben und Gedächtnis-Einträge'),
          action: tr('Ansehen'),
          strong: true,
          hero: soft && need.isEmpty,
          compact: compact,
          onTap: () => openSection(context, AppSection.inbox),
        ),
      for (final (i, x) in work.take(3).indexed)
        SacheCard(
          figureSeat: i == 0,
          path: app.isLocked(x) ? const [] : stepPath(x),
          sites: app.isLocked(x) ? const [] : stepSites(x),
          tone: c.mint,
          kicker: app.hintFor(x) == ChatHint.queued ? tr('Wartet') : tr('Arbeitet'),
          title: app.isLocked(x) ? tr('Privater Chat') : tr(x.title),
          sub: app.isLocked(x) ? '' : stepLine(x),
          busy: app.hintFor(x) == ChatHint.running && stepPath(x).isEmpty,
          compact: compact,
          selected: app.current?.id == x.id,
          onTap: () => open(x),
        ),
      for (final x in news.take(3))
        _swipe(
          context,
          x,
          SacheCard(
            check: true,
            tone: c.violet,
            kicker: tr('Neu für dich'),
            title: app.isLocked(x) ? tr('Privater Chat') : tr(x.title),
            sub: app.isLocked(x) ? '' : snippet(x, max: compact ? 70 : 120),
            compact: compact,
            selected: app.current?.id == x.id,
            onTap: () => open(x),
          ),
        ),
    ];
    final now = clock();
    final feedConv = app.conversations.where((x) => x.id == AppController.feedId).firstOrNull;
    ChatEntry? briefing;
    var suggested = false;
    if (now.hour >= 5 && now.hour < 11) {
      // Morgens: die Morgen-Übersicht von heute ganz oben – oder einmal der Vorschlag, sie einzurichten
      final p = app.prompts.where((p) => p.title == 'Morgen-Übersicht').firstOrNull;
      if (p != null) {
        briefing = feedConv?.entries.where((e) => e.role == 'assistant' && e.originId == 'prompt:${p.id}' && e.error == null && _sameDay(e.time, now)).lastOrNull;
        if (briefing != null) {
          void show() {
            app.openFeed();
            context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
          }

          cards.insert(
            0,
            SacheCard(
              tone: c.violet,
              kicker: tr('Dein Morgen'),
              title: '${tr('Deine Morgen-Übersicht ist da')} · ${when(briefing.time, now: now)}',
              sub: firstLine(briefing.text, max: compact ? 70 : 120),
              action: tr('Lesen'),
              strong: true,
              compact: compact,
              onTap: show,
            ),
          );
        }
      } else if (app.settings.tips && app.canChat && !app.settings.tipsDismissed.split(',').contains('morning')) {
        suggested = true;
        cards.add(SacheCard(
          tone: c.violet,
          kicker: tr('Vorschlag'),
          title: tr('Soll ich dir jeden Morgen Termine, Wetter und Nachrichten zusammenstellen?'),
          sub: tr('Die Morgen-Übersicht läuft dann von selbst und liegt hier für dich bereit.'),
          strong: true,
          compact: compact,
          actions: [
            (tr('Einrichten'), () => openSection(context, AppSection.tasks)),
            (tr('Nein'), () => app.dismissTip('morning')),
          ],
          onTap: () => openSection(context, AppSection.tasks),
        ));
      }
    } else if (now.hour >= 18) {
      // Abends: was heute fertig wurde – nur gezählt, was wirklich in deinen Sachen steht
      final done = [
        for (final x in doneToday(app.conversations.where((x) => !AppController.isRoutineChat(x)), now: now))
          if (!app.isLocked(x) && !need.contains(x) && !work.contains(x)) x,
      ];
      final auto = feedConv == null ? 0 : feedConv.entries.where((e) => e.role == 'assistant' && e.error == null && _sameDay(e.time, now)).length;
      if (done.isNotEmpty || auto > 0) {
        final names = [for (final x in done.take(3)) tr(x.title)];
        cards.insert(need.take(3).length + (waiting > 0 ? 1 : 0), SacheCard(
          check: true,
          tone: c.mint,
          kicker: tr('Dein Tag'),
          title: done.isEmpty
              ? (auto == 1 ? tr('Heute lief eine Aufgabe von selbst') : '${tr('Heute liefen')} $auto ${tr('Aufgaben von selbst')}')
              : (done.length == 1 ? tr('Heute habe ich eine Sache für dich erledigt') : '${tr('Heute habe ich')} ${done.length} ${tr('Sachen für dich erledigt')}'),
          sub: [
            ...names,
            if (done.length > 3) '+${done.length - 3}',
            if (done.isNotEmpty && auto > 0) '$auto ${tr('von selbst')}',
          ].join(' · '),
          compact: compact,
          onTap: done.isEmpty
              ? () {
                  app.openFeed();
                  context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
                }
              : (done.length == 1 ? () => open(done.first) : (onAll ?? () => open(done.first))),
        ));
      }
    }
    // höchstens ein Vorschlag auf einmal; die Morgen-Übersicht steht nicht doppelt da
    final tip = suggested ? null : _tip(context, skip: briefing);
    if (tip != null) cards.add(tip);
    // Sehr knappes Werkzeug-Budget: sagen, warum Aufträge abbrechen
    final tight = app.tightBudget;
    if (tight != null) {
      cards.insert(
          0,
          SacheCard(
            tone: c.amber,
            kicker: tr('Hinweis'),
            title: '${tr('Dein Werkzeug-Budget steht auf')} $tight ${tr(tight == 1 ? 'Aufruf je Auftrag' : 'Aufrufe je Auftrag')}',
            sub: tr('Damit bricht Belvin die meisten Aufträge ab. Üblich sind 10 bis 25.'),
            compact: compact,
            actions: [
              (tr('Ändern'), () => openGuardrails(context)),
              (tr('So lassen'), () => app.dismissTip('budget')),
            ],
            onTap: () => openGuardrails(context),
          ));
    }
    // Erste Schritte, solange noch etwas offen ist
    final first = app.firstSteps;
    if (first.isNotEmpty) {
      // Handy: Läuft schon ein Modell, steht die eine gelbe Sache davor
      final hero = cards.isNotEmpty && need.length + waiting > 0 && !first.any((s) => s.$1 == 'model' && !s.$2);
      final at = soft && hero ? need.take(3).length + (waiting > 0 ? 1 : 0) : 0;
      cards.insert(at.clamp(0, cards.length), FirstStepsCard(app: app, steps: first));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _header(context, need.length + waiting, running, fresh),
      if (!app.canChat && !first.any((s) => s.$1 == 'model')) ...[
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () => openSystemCheck(context),
            icon: const Icon(Icons.speed_outlined, size: 18),
            label: Text(tr('Systemcheck & Modell laden')),
          ),
        ),
      ],
      if (cards.isNotEmpty) const SizedBox(height: 14),
      for (final (i, w) in cards.indexed) Padding(padding: const EdgeInsets.only(bottom: 10), child: Appear(delay: i * 70, child: w)),
      // Alle Sachen auf derselben Seite: Suche, Themen-Reiter, Liste (ohne die Karten oben noch einmal)
      if (total > 0 || app.conversations.isNotEmpty) ...[
        const SizedBox(height: 10),
        SachenBrowser(app: app, shown: {for (final x in [...need.take(3), ...work.take(3), ...news.take(3)]) x.id}, row: _row),
      ],
    ]);
  }

  /// Termin-Titel zum Anzeigen: ein bloßer Link (z. B. Besprechungs-Link als Titel) wird zu „Termin · codenote.app“.
  static String eventLabel(String title) {
    final t = title.trim();
    final url = RegExp(r'^(https?://|www\.)\S+$', caseSensitive: false);
    if (url.hasMatch(t)) {
      final host = Uri.tryParse(t.startsWith('http') ? t : 'https://$t')?.host.replaceFirst(RegExp(r'^www\.'), '') ?? '';
      return host.isEmpty ? tr('Termin') : '${tr('Termin')} · $host';
    }
    // Links mitten im Titel weglassen
    final clean = t.replaceAll(RegExp(r'\s*https?://\S+'), '').trim();
    return clean.isEmpty ? tr('Termin') : clean;
  }

  static const _days = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];
  static const _months = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];

  /// Das jüngste Wetter aus deinen Sachen (höchstens sechs Stunden alt) – samt der Sache, aus der es stammt.
  static (Map<String, dynamic>, DateTime, Conversation)? latestWeather(Iterable<Conversation> convs, {DateTime? now, Duration maxAge = const Duration(hours: 6)}) {
    final n = now ?? DateTime.now();
    (Map<String, dynamic>, DateTime, Conversation)? best;
    for (final c in convs) {
      if (c.private) continue;
      for (final e in c.entries.reversed) {
        if (e.weather == null) continue;
        // nichts aus der Zukunft (verstellte Uhr) und nichts, das älter ist als [maxAge]
        if (!e.time.isAfter(n.add(const Duration(minutes: 2))) && n.difference(e.time) <= maxAge && (best == null || e.time.isAfter(best.$2))) best = (e.weather!, e.time, c);
        break;
      }
    }
    return best;
  }

  /// Kopf des Startbilds: der Himmel von heute (Wetter, falls du es heute schon geholt hast – sonst nur die Tageszeit),
  /// Datum und drei Zähler statt eines Begrüßungssatzes.
  Widget _header(BuildContext context, int need, int running, int fresh) {
    final c = AppColors.of(context);
    final now = clock();
    var w = latestWeather(app.conversations, now: now);
    // Wetter für den Standort (von selbst geholt), wenn es frischer ist als die letzte Wetter-Antwort
    final sky = app.skyWeather, skyAt = app.skyWeatherAt;
    final own = sky != null && skyAt != null && now.difference(skyAt) <= const Duration(hours: 6) && (w == null || skyAt.isAfter(w.$2));
    if (own) w = (sky, skyAt, Conversation(id: '', title: ''));
    final days = w == null ? const <Map<String, dynamic>>[] : [for (final d in (w.$1['days'] as List? ?? const [])) (d as Map).cast<String, dynamic>()];
    final day = days.isEmpty ? null : days.first;
    final temp = w == null ? null : ((w.$1['now'] as num?) ?? (day?['max'] as num?))?.round();
    final kind = w == null ? null : '${w.$1['nowKind'] ?? day?['kind'] ?? 'cloud'}';
    final date = '${tr(_days[now.weekday - 1])}, ${now.day}${isEnglish ? '' : '.'} ${tr(_months[now.month - 1])}';
    const ink = Colors.white;
    final soft = Colors.white.withValues(alpha: 0.82);
    Widget count(int n, String one, String many, Color col, IconData icon) => AppColors.isSoft(context)
        ? Padding(
            padding: const EdgeInsets.fromLTRB(4, 3, 8, 3),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
              const SizedBox(width: 7),
              Text('$n ${n == 1 ? one : many}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ]),
          )
        : Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: col.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(18), border: Border.all(color: col.withValues(alpha: 0.7))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 15, color: col),
            const SizedBox(width: 6),
            Text('$n ${n == 1 ? one : many}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: col)),
          ]),
        );
    final night = now.hour < 6 || now.hour >= 20;
    final ev = app.nextEvent;
    final event = ev == null || !ev.end.isAfter(now) || !_sameDay(ev.begin, now) ? null : ev;
    final auto = app.nextAutomatic(now);
    Widget eventLine() => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.event_outlined, size: 15, color: ink),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                '${event!.begin.isAfter(now) ? '${event.begin.hour.toString().padLeft(2, '0')}:${event.begin.minute.toString().padLeft(2, '0')}' : tr('Jetzt')} ${eventLabel(event.title)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink),
              ),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SkyScene(
        kind: kind,
        hour: now.hour + now.minute / 60,
        // Belvin steht selbst im Himmel – gekleidet nach Wetter, Jahreszeit und Festtag. Schwebt die Figur frei
        // (vom Nutzer verschoben), gibt es sie schon – dann keine zweite im Himmel (sie trägt dieselbe Aufmachung).
        corner: junelsFloating.value && app.settings.junelsDock.isNotEmpty ? null : JunelsFigure(mood: JunelsMood.idle, size: compact ? 48 : 58, playful: true, greet: true, look: JunelsLook.of(kind, now, night: night, wind: w?.$1['wind'] as num?)),
        onTap: w == null
            ? null
            : () {
                if (own) {
                  app.send(tr('Wie wird das Wetter heute?'));
                  return;
                }
                app.selectConversation(w!.$3);
                context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
              },
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(w != null && temp != null ? date : '${now.day}${isEnglish ? '' : '.'} ${tr(_months[now.month - 1])}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: soft)),
          if (w != null && temp != null) ...[
            Text('$temp°', style: TextStyle(fontSize: compact ? 34 : 42, fontWeight: FontWeight.w700, height: 1.1, color: ink)),
            Text(
              [
                if ('${day?['text'] ?? ''}'.isNotEmpty) '${day!['text']}'.replaceFirstMapped(RegExp(r'^.'), (m) => m.group(0)!.toUpperCase()),
                if ('${w.$1['place'] ?? ''}'.isNotEmpty) '${w.$1['place']}',
                '${tr('Stand')} ${when(w.$2, now: now)}',
              ].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, height: 1.35, color: soft),
            ),
            if (event != null) eventLine(),
          ] else ...[
            Text(tr(_days[now.weekday - 1]), style: TextStyle(fontSize: compact ? 26 : 32, fontWeight: FontWeight.w700, height: 1.2, letterSpacing: -0.3, color: ink)),
            const SizedBox(height: 6),
            if (app.canChat)
              InkWell(
                borderRadius: BorderRadius.circular(16),
                // einmal tippen: ab dann holt Belvin das Wetter für deinen Standort von selbst
                onTap: () async {
                  if (app.settings.autoWeather) {
                    app.send(tr('Wie wird das Wetter heute?'));
                    return;
                  }
                  final messenger = ScaffoldMessenger.of(context);
                  final err = await app.setAutoWeather(true);
                  messenger.showSnackBar(SnackBar(
                      content: Text(err == null
                          ? tr('Ab jetzt holt Belvin das Wetter für deinen Standort von selbst. Abschalten: Einstellungen.')
                          : '${tr('Wetter für den Standort eingeschaltet, aber')}: ${tr(err)}')));
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(16)),
                  child: Text(tr(app.settings.autoWeather ? 'Wetter für heute holen' : 'Wetter für meinen Standort'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ink)),
                ),
              ),
            if (event != null) eventLine(),
          ],
        ]),
      ),
      const SizedBox(height: 12),
      if (need + running + fresh == 0)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(tr('Alles erledigt. Sag oder schreib, was du brauchst.'), style: TextStyle(fontSize: 15, color: c.muted)),
        )
      else
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (need > 0) count(need, tr('wartet auf dich'), tr('warten auf dich'), c.amber, Icons.front_hand_outlined),
          if (running > 0) count(running, tr('läuft'), tr('laufen'), c.mint, Icons.autorenew),
          if (fresh > 0) count(fresh, tr('neu'), tr('neu'), c.violet, Icons.mark_chat_unread_outlined),
        ]),
      if (auto != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => openSection(context, AppSection.tasks),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(children: [
                Icon(Icons.schedule, size: 15, color: c.muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '${tr('Als Nächstes von selbst')}: '),
                      TextSpan(text: '${whenNext(auto.$2, now: now)} · ${tr(auto.$1)}', style: TextStyle(fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: c.muted),
                  ),
                ),
              ]),
            ),
          ),
        ),
    ]);
  }

  /// Belvin meldet sich von selbst – höchstens ein Vorschlag, aus echten Daten:
  /// ein neues Ergebnis aus Beobachtungen/geplanten Aufgaben oder ein Auftrag, den du immer wieder gibst.
  Widget? _tip(BuildContext context, {ChatEntry? skip}) {
    if (!app.settings.tips) return null;
    final c = AppColors.of(context);
    final gone = app.settings.tipsDismissed.split(',').toSet();
    if (app.feedUnread > 0) {
      final seen = app.settings.feedSeen;
      final e = app.feed.entries.lastWhere((e) => e.role == 'assistant' && (seen == null || e.time.isAfter(seen)));
      final line = e.text.replaceAll(RegExp(r'[*_#>`|]'), '').split('\n').map((l) => l.trim()).firstWhere((l) => l.isNotEmpty, orElse: () => '');
      if (identical(e, skip) && app.feedUnread == 1) return null;
      return SacheCard(
        tone: c.violet,
        kicker: tr('Ist mir aufgefallen'),
        title: line.isEmpty ? tr('Es gibt ein neues Ergebnis.') : (line.length > 90 ? '${line.substring(0, 90)} …' : line),
        sub: app.feedUnread == 1 ? tr('Aus deinen Beobachtungen und geplanten Aufgaben') : '${app.feedUnread} ${tr('neue Ergebnisse aus Beobachtungen und geplanten Aufgaben')}',
        strong: true,
        compact: compact,
        actions: [
          (tr('Ansehen'), () {
            app.openFeed();
            context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
          }),
          (tr('Später'), app.markFeedSeen),
        ],
        onTap: () {
          app.openFeed();
          context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
        },
      );
    }
    final cmd = repeatedCommand(app.conversations.where((x) => !x.private && !AppController.isRoutineChat(x)));
    if (cmd != null && !gone.contains('cmd:$cmd')) {
      return SacheCard(
        tone: c.violet,
        kicker: tr('Ist mir aufgefallen'),
        title: '${tr('Du fragst oft nach')} /$cmd.',
        sub: tr('Soll ich das künftig von selbst erledigen, zum Beispiel jeden Morgen?'),
        strong: true,
        compact: compact,
        actions: [
          (tr('Einrichten'), () => openSection(context, AppSection.tasks)),
          (tr('Nein'), () => app.dismissTip('cmd:$cmd')),
        ],
        onTap: () => openSection(context, AppSection.tasks),
      );
    }
    return null;
  }

  /// Der Weg der laufenden Arbeit: die letzten Schritte als Punkte (der letzte ist der aktuelle).
  static List<String> stepPath(Conversation x) {
    final steps = x.entries.lastOrNull?.steps ?? const <StepLog>[];
    return [
      for (final st in steps.length > 4 ? steps.sublist(steps.length - 4) : steps) stepName(st.tool),
    ];
  }

  /// Kurzer Name eines Werkzeugs für den Weg („web_search“ → „Suchen“).
  static String stepName(String? tool) {
    final t = (tool ?? '').toLowerCase();
    if (t.isEmpty) return tr('Denken');
    if (t.contains('search') || t.contains('such')) return tr('Suchen');
    if (t.contains('calendar') || t.contains('kalender')) return tr('Kalender');
    if (t.contains('mail')) return tr('Mail');
    if (t.contains('browser') || t.contains('web') || t.contains('fetch') || t.contains('page') || t.contains('open')) return tr('Lesen');
    if (t.contains('file') || t.contains('doc') || t.contains('write') || t.contains('datei')) return tr('Schreiben');
    if (t.contains('memory') || t.contains('wissen')) return tr('Merken');
    final n = t.replaceAll('_', ' ');
    return n.length > 10 ? '${n[0].toUpperCase()}${n.substring(1, 9)}…' : '${n[0].toUpperCase()}${n.substring(1)}';
  }

  /// Seiten, die Belvin dafür schon besucht hat (höchstens drei, zuletzt zuerst).
  static List<String> stepSites(Conversation x) {
    final out = <String>[];
    for (final st in (x.entries.lastOrNull?.steps ?? const <StepLog>[]).reversed) {
      final u = st.args?['url'];
      final host = u is String ? (Uri.tryParse(u)?.host ?? '') : '';
      final h = host.startsWith('www.') ? host.substring(4) : host;
      if (h.isNotEmpty && !out.contains(h)) out.add(h);
      if (out.length == 3) break;
    }
    return out;
  }

  /// Woran Belvin in dieser Sache gerade sitzt: „Schritt 4 · sucht im Web“.
  static String stepLine(Conversation x) {
    final st = x.entries.lastOrNull?.steps.lastOrNull;
    if (st == null) return tr('denkt nach …');
    final what = (st.tool ?? '').isEmpty ? tr('denkt nach …') : st.tool!.replaceAll('_', ' ');
    return '${tr('Schritt')} ${st.step} · $what';
  }

  /// Karte zum Wischen: nach rechts = archivieren (unter „Früher“), nach links = verschieben, archivieren oder löschen.
  /// Lange drücken öffnet dieselbe Auswahl.
  Widget _swipe(BuildContext context, Conversation x, Widget card) {
    final c = AppColors.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    void archive() {
      final undo = app.archiveFromBoard(x);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(
        content: Text('${tr('Archiviert')}: ${tr(x.title)}'),
        action: SnackBarAction(label: tr('Rückgängig'), onPressed: undo),
      ));
    }

    void delete() {
      final undo = app.deleteConversationUndoable(x);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(
        content: Text('${tr('Gelöscht')}: ${tr(x.title)}'),
        action: SnackBarAction(label: tr('Rückgängig'), onPressed: undo),
      ));
    }

    Future<bool> menu() async {
      final r = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(tr(x.title), maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(ctx).textTheme.titleMedium),
            ),
            ListTile(leading: const Icon(Icons.drive_file_move_outline), title: Text(tr('In Ordner verschieben')), onTap: () => Navigator.pop(ctx, 'move')),
            ListTile(leading: const Icon(Icons.archive_outlined), title: Text(tr('Archivieren')), subtitle: Text(tr('Als gelesen – steht dann unter „Früher“')), onTap: () => Navigator.pop(ctx, 'archive')),
            ListTile(
              leading: Icon(Icons.delete_outline, color: c.red),
              title: Text(tr('Löschen'), style: TextStyle(color: c.red)),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ]),
        ),
      );
      if (!context.mounted) return false;
      switch (r) {
        case 'move':
          final f = await pickChatFolder(context, app.chatFolders, x.folder);
          if (f != null) {
            await app.setFolder(x, f == '-' ? null : f);
            app.archiveFromBoard(x);
            messenger?.showSnackBar(SnackBar(content: Text(f == '-' ? tr('Aus dem Ordner genommen') : '${tr('Verschoben nach')} ${AppController.folderName(f)}')));
          }
        case 'archive':
          archive();
        case 'delete':
          delete();
      }
      return false;
    }

    Widget bg(Alignment a, Color color, IconData icon, String label) => Container(
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(Ui.r)),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          alignment: a,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          ]),
        );

    return Dismissible(
      key: ValueKey('board-${x.id}'),
      background: bg(Alignment.centerLeft, c.mint, Icons.archive_outlined, tr('Archivieren')),
      secondaryBackground: bg(Alignment.centerRight, c.blue, Icons.more_horiz, tr('Verschieben · Löschen')),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          archive();
          return false; // Karte verschwindet über den neuen Zustand, nicht über das Wischen
        }
        return menu();
      },
      child: GestureDetector(onLongPress: menu, child: card),
    );
  }

  Widget _needCard(BuildContext context, Conversation x, VoidCallback open, {bool hero = false}) {
    final c = AppColors.of(context);
    final h = app.hintFor(x);
    final locked = app.isLocked(x);
    final pending = x.entries.expand((e) => e.actions).where((a) => a['status'] == 'pending').firstOrNull;
    final who = pending == null ? '' : ((pending['name'] ?? '').isNotEmpty ? pending['name']! : (pending['to'] ?? ''));
    final err = h == ChatHint.error;
    final entry = pending == null ? null : x.entries.firstWhere((e) => e.actions.contains(pending));
    final body = (pending?['body'] ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    final lastText = x.entries.lastOrNull?.text ?? '';
    final messenger = ScaffoldMessenger.maybeOf(context);
    void answer(String text) {
      // gleich hier antworten – Belvin arbeitet in der Sache weiter, du bleibst auf dem Startbild
      app.send(text, target: x);
    }

    return SacheCard(
      tone: err ? c.red : c.amber,
      kicker: err ? tr('Hinweis') : tr('Braucht dich'),
      title: locked ? tr('Privater Chat') : tr(x.title),
      sub: locked
          ? ''
          : pending != null
              ? [
                  tr('Freigabe'),
                  if (who.isNotEmpty) '${tr('an')} $who',
                  if ((pending['subject'] ?? '').isNotEmpty) pending['subject']!,
                  if (body.isNotEmpty && !compact) body.length > 90 ? '${body.substring(0, 90)} …' : body,
                ].join(' · ')
              : snippet(x, max: compact ? 70 : 120),
      actions: [
        if (!locked && pending != null && entry != null)
          (
            tr('Freigeben'),
            () async {
              final msg = await app.runAction(entry, entry.actions.indexOf(pending), approval: 'Du hast auf dem Startbild „Freigeben“ getippt');
              messenger?.showSnackBar(SnackBar(content: Text(tr(msg))));
            }
          ),
        if (!locked && pending == null && h == ChatHint.question && app.canChat && yesNoQuestion(lastText)) ...[
          (tr('Ja'), () => answer(tr('Ja'))),
          (tr('Nein'), () => answer(tr('Nein'))),
        ],
      ],
      action: err || pending != null ? tr('Ansehen') : tr('Antworten'),
      strong: true,
      hero: hero,
      compact: compact,
      selected: app.current?.id == x.id,
      onTap: open,
    );
  }

  Widget _row(BuildContext context, Conversation x) {
    final c = AppColors.of(context);
    final h = app.hintFor(x);
    final locked = app.isLocked(x);
    final pending = x.entries.expand((e) => e.actions).where((a) => a['status'] == 'pending').firstOrNull;
    final who = pending == null ? '' : ((pending['name'] ?? '').isNotEmpty ? pending['name']! : (pending['to'] ?? ''));
    final (Color tone, IconData icon, String state) = switch (h) {
      ChatHint.action => (c.amber, Icons.touch_app_outlined, pending != null ? tr('Freigabe') : tr('braucht dich')),
      ChatHint.question => (c.amber, Icons.help_outline, tr('Rückfrage')),
      ChatHint.error => (c.red, Icons.error_outline, tr('Fehler')),
      ChatHint.running => (c.mint, Icons.autorenew, tr('läuft')),
      ChatHint.queued => (c.mint, Icons.hourglass_empty, tr('wartet')),
      ChatHint.answer => (c.violet, Icons.mark_chat_unread_outlined, tr('neue Antwort')),
      ChatHint.none => (c.muted, locked ? Icons.lock_outline : Icons.chat_bubble_outline, ''),
    };
    final detail = locked
        ? ''
        : pending != null
            ? [if (who.isNotEmpty) '${tr('an')} $who', if ((pending['subject'] ?? '').isNotEmpty) pending['subject']!].join(' · ')
            : (h == ChatHint.question || h == ChatHint.error ? snippet(x, max: 70) : when(x.updated));
    final mark = h != ChatHint.none || x.private ? null : styleMark(context, icon: x.icon, color: x.color, size: 18);
    return _SacheRow(
      icon: icon,
      mark: mark,
      tone: tone,
      title: locked ? tr('Privater Chat') : tr(x.title),
      sub: [if (state.isNotEmpty) state, if (detail.isNotEmpty) detail].join(' · '),
      busy: h == ChatHint.running,
      pinned: x.pinned,
      selected: app.current?.id == x.id,
      onLongPress: () => showChatMenu(context, x),
      onTap: () {
        app.selectConversation(x);
        // Mac: falls gerade ein anderer Bereich offen ist, zurück zur Sache
        context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
      },
    );
  }
}

class _SacheRow extends StatelessWidget {
  const _SacheRow(
      {required this.icon, required this.tone, required this.title, required this.sub, required this.onTap, this.onLongPress, this.mark, this.busy = false, this.pinned = false, this.selected = false});
  final IconData icon;
  final Widget? mark;
  final Color tone;
  final String title, sub;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool busy, pinned, selected;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      onSecondaryTap: onLongPress,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        color: selected ? c.mint.withValues(alpha: 0.14) : null,
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Row(children: [
          SizedBox(width: 24, child: mark ?? Icon(icon, size: 19, color: tone)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: scheme.onSurface)),
              if (sub.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.muted)),
              ],
            ]),
          ),
          if (busy) ...[
            const SizedBox(width: 10),
            const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)),
          ] else if (pinned) ...[
            const SizedBox(width: 10),
            Icon(Icons.push_pin, size: 14, color: c.faint),
          ],
        ]),
      ),
    );
  }
}

/// Eine Sache als Karte: Zustand oben (Farbe wie die Figur), Titel, eine Zeile dazu – und höchstens ein Knopf.
/// „Drei Schritte, dann arbeite ich für dich“ – die Figur führt durch Modell, Meine Daten und den ersten Auftrag.
class FirstStepsCard extends StatelessWidget {
  const FirstStepsCard({super.key, required this.app, required this.steps});
  final AppController app;
  final List<(String, bool)> steps;

  /// Beschriftung eines Schritts: (Titel, Erklärung).
  static (String, String) textOf(String id) => switch (id) {
        'model' => ('Modell laden', 'Der Systemcheck schlägt eines vor, das zu diesem Gerät passt.'),
        'data' => ('Meine Daten hinterlegen', 'Name, E-Mail, Adresse – dann füllt Belvin Formulare selbst aus. Bleibt verschlüsselt auf diesem Gerät.'),
        _ => ('Ersten Auftrag geben', 'Zum Beispiel: „Such mir die drei besten Angebote für …“'),
      };

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final open = steps.where((s) => !s.$2).length;
    void go(String id) {
      switch (id) {
        case 'model':
          openSystemCheck(context);
        case 'data':
          openMyData(context);
        default:
          ShellControls.openInput?.call();
      }
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
      decoration: BoxDecoration(color: AppColors.isSoft(context) ? scheme.surface : c.panel, borderRadius: BorderRadius.circular(AppColors.isSoft(context) ? 26 : Ui.rCard), border: AppColors.isSoft(context) ? null : Border.all(color: c.mint.withValues(alpha: 0.75))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const JunelsFigure(mood: JunelsMood.idle, size: 40, greet: true, playful: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (!AppColors.isSoft(context)) Text(tr('LOS GEHT’S'), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: c.mint)),
              const SizedBox(height: 2),
              Text(open == 1 ? tr('Noch ein Schritt, dann arbeite ich für dich') : '${tr('Noch')} $open ${tr('Schritte, dann arbeite ich für dich')}',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: scheme.onSurface)),
            ]),
          ),
        ]),
        const SizedBox(height: 8),
        // ist nur noch einer offen, bleibt die Karte klein: Erledigtes wird dann nicht mehr aufgezählt
        for (final (i, s) in steps.indexed)
          if (s.$1 == 'model' && !s.$2)
            _ModelStep(app: app, number: i + 1)
          else if (open > 1 || !s.$2)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: s.$2 ? null : () => go(s.$1),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                s.$2
                    ? Icon(Icons.check_circle, size: 22, color: c.mint)
                    : Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.borderStrong, width: 1.5)),
                        child: Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.muted)),
                      ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr(textOf(s.$1).$1),
                        style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: s.$2 ? c.faint : scheme.onSurface,
                            decoration: s.$2 ? TextDecoration.lineThrough : null)),
                    if (!s.$2) Text(tr(textOf(s.$1).$2), style: TextStyle(fontSize: 12.5, height: 1.35, color: c.muted)),
                  ]),
                ),
                if (!s.$2) Icon(Icons.chevron_right, size: 20, color: c.muted),
              ]),
            ),
          ),
        // „Später“ erst, wenn ein Modell läuft – ohne Modell kann Belvin nichts tun
        if (steps.every((s) => s.$1 != 'model' || s.$2))
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: () => app.dismissTip('start'), child: Text(tr('Später'))),
          )
        else
          const SizedBox(height: 6),
      ]),
    );
  }
}

/// Schritt „Modell“: zeigt, was gerade passiert – auswählen, herunterladen, laden, bereit – als kleiner Zeitstrahl.
/// Ist schon ein Modell auf dem Gerät, reicht ein Tipp (oder Belvin lädt es beim Start ohnehin von selbst).
class _ModelStep extends StatefulWidget {
  const _ModelStep({required this.app, required this.number});
  final AppController app;
  final int number;

  @override
  State<_ModelStep> createState() => _ModelStepState();
}

class _ModelStepState extends State<_ModelStep> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Ladefortschritt ist eine Schätzung über die Zeit – regelmäßig neu zeichnen
    _tick = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (mounted && (widget.app.status == EngineStatus.loading || _download != null)) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  DownloadState? get _download =>
      widget.app.downloads.values.where((d) => d.active && d.entry.kind == ModelKind.llm).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final dl = _download;
    final suggested = app.suggestedModel;
    final loading = app.status == EngineStatus.loading || (app.modelComing && app.status != EngineStatus.error);
    final failed = app.status == EngineStatus.error;
    final name = dl?.entry.name ?? (loading ? (app.loadedModel ?? suggested)?.displayName : suggested?.displayName);

    // Zeitstrahl: 0 auswählen · 1 herunterladen · 2 laden · 3 bereit
    final int stage;
    final String title;
    final String sub;
    double? progress;
    if (dl != null) {
      stage = 1;
      title = '${tr('Lädt herunter')}: ${dl.entry.name}';
      final f = dl.progress?.fraction;
      progress = f;
      final eta = dl.progress?.eta;
      sub = dl.extracting
          ? tr('Wird entpackt …')
          : '${f == null ? '' : '${(f * 100).round()} %'}${eta == null ? '' : ' · ${tr('noch etwa')} ${eta.inMinutes > 0 ? '${eta.inMinutes} min' : '${eta.inSeconds} s'}'}';
    } else if (loading) {
      stage = 2;
      title = '${tr('Lädt')}: ${name ?? tr('Sprachmodell')}';
      progress = app.loadProgress;
      sub = progress == null ? tr('Gleich bereit – du kannst schon schreiben.') : '${(progress * 100).round()} % · ${tr('du kannst schon schreiben')}';
    } else if (failed) {
      stage = 2;
      title = tr('Laden hat nicht geklappt');
      sub = app.statusMessage ?? '';
    } else if (suggested != null) {
      stage = 0;
      title = '${tr('Bereit zum Laden')}: ${suggested.displayName}';
      sub = tr('Liegt schon auf dem Gerät – ein Tipp, und es geht los.');
    } else {
      stage = 0;
      title = tr('Modell auswählen');
      sub = tr('Der Systemcheck schlägt eines vor, das zu diesem Gerät passt, und lädt es herunter.');
    }

    final labels = [tr('Auswählen'), tr('Herunterladen'), tr('Laden'), tr('Bereit')];
    Widget dot(int i) {
      final done = i < stage || (i == 1 && stage >= 2 && dl == null);
      final now = i == stage;
      final col = failed && now ? c.red : (done || now ? c.mint : c.borderStrong);
      return Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? col : Colors.transparent,
            border: Border.all(color: col, width: 2),
          ),
          child: done
              ? Icon(Icons.check, size: 12, color: scheme.surface)
              : now
                  ? Center(child: Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: col)))
                  : null,
        ),
        const SizedBox(height: 4),
        Text(labels[i], style: TextStyle(fontSize: 11, color: now ? scheme.onSurface : c.muted, fontWeight: now ? FontWeight.w600 : FontWeight.w400)),
      ]);
    }

    Widget line(int i) => Expanded(
          child: Container(
            height: 2,
            margin: const EdgeInsets.only(bottom: 18),
            color: i < stage ? c.mint : c.border,
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 8, 8, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [dot(0), line(0), dot(1), line(1), dot(2), line(2), dot(3)]),
        const SizedBox(height: 12),
        Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: failed ? c.red : scheme.onSurface)),
        if (sub.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(sub, maxLines: failed ? 4 : 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.35, color: c.muted)),
        ],
        if (dl != null || loading) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: progress, minHeight: 6, color: c.mint, backgroundColor: c.border),
          ),
        ],
        if (dl == null && !loading) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 6, children: [
            if (suggested != null)
              FilledButton.icon(
                onPressed: () => app.loadModel(suggested),
                icon: Icon(failed ? Icons.refresh : Icons.play_arrow_rounded, size: 18),
                label: Text(failed ? tr('Nochmal versuchen') : tr('Jetzt laden')),
              ),
            suggested == null
                ? FilledButton.icon(
                    onPressed: () => openSystemCheck(context),
                    icon: const Icon(Icons.speed_outlined, size: 18),
                    label: Text(tr('Systemcheck starten')),
                  )
                : TextButton(onPressed: () => openSystemCheck(context), child: Text(tr('Anderes Modell'))),
          ]),
        ],
      ]),
    );
  }
}

class SacheCard extends StatelessWidget {
  const SacheCard({
    super.key,
    required this.tone,
    required this.kicker,
    required this.title,
    required this.onTap,
    this.sub = '',
    this.action,
    this.actions = const [],
    this.figureSeat = false,
    this.path = const [],
    this.sites = const [],
    this.check = false,
    this.strong = false,
    this.hero = false,
    this.busy = false,
    this.compact = false,
    this.selected = false,
  });
  final Color tone;
  final String kicker, title, sub;
  final String? action;

  /// Antworten mit einem Tipp: der erste Knopf ist der Hauptknopf.
  final List<(String, VoidCallback)> actions;

  /// Hier nimmt die Figur Platz, solange sie an dieser Sache arbeitet.
  final bool figureSeat;

  /// Weg der Arbeit: Schritte als Punkte, der letzte ist der aktuelle.
  final List<String> path;

  /// Besuchte Seiten.
  final List<String> sites;

  /// Fertig: Haken vor dem Titel.
  final bool check;

  /// Hervorgehoben (Rand in der Zustandsfarbe): Belvin braucht dich.
  final bool strong;

  /// Handy: die eine gelbe Karte – wie im Schnellmenü.
  final bool hero;

  /// Laufender Balken: Belvin arbeitet gerade daran.
  final bool busy;
  final bool compact, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final soft = AppColors.isSoft(context);
    final ink = hero ? AppColors.onCall : scheme.onSurface;
    return Material(
      color: hero ? AppColors.call : strong && !soft ? Color.alphaBlend(tone.withValues(alpha: 0.10), scheme.surface) : (selected ? Color.alphaBlend(c.mint.withValues(alpha: 0.12), scheme.surface) : scheme.surface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(soft ? 26 : 22), side: soft ? BorderSide.none : BorderSide(color: strong ? tone : c.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, compact ? 11 : 14, 16, compact ? 12 : 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (!hero) ...[
                Container(width: 7, height: 7, decoration: BoxDecoration(color: tone, shape: BoxShape.circle)),
                const SizedBox(width: 7),
              ],
              if (soft)
                Text(kicker, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: ink))
              else
                Text(kicker.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.7, color: tone)),
              // ohne Weg (noch kein Schritt): die Figur setzt sich oben rechts auf die Karte
              if (figureSeat && path.isEmpty) ...[const Spacer(), SizedBox(key: JunelsSeat.card, width: 34, height: 34)],
            ]),
            SizedBox(height: figureSeat && path.isEmpty ? 0 : 6),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (check)
                Padding(
                  padding: const EdgeInsets.only(right: 8, top: 1),
                  child: Appear(pop: true, delay: 250, child: Icon(Icons.check_rounded, size: 21, color: tone)),
                ),
              Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: compact ? 14.5 : (hero ? 19 : 16.5), fontWeight: FontWeight.w600, height: 1.3, color: ink))),
            ]),
            if (path.isNotEmpty) StepPath(steps: path, tone: tone, figureSeat: figureSeat),
            if (sites.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final (i, h) in sites.reversed.indexed)
                    Appear(
                      delay: 120 * i,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(12)),
                        child: Text(h, style: TextStyle(fontFamily: Ui.mono, fontSize: 11, color: scheme.onSurface)),
                      ),
                    ),
                ]),
              ),
            if (busy) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(minHeight: 4, color: tone, backgroundColor: c.raised),
              ),
            ],
            if (sub.isNotEmpty) ...[
              SizedBox(height: busy ? 8 : 4),
              Text(sub, maxLines: compact ? 1 : 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: compact ? 12.5 : 13.5, height: 1.4, color: hero ? ink : c.muted)),
            ],
            if (action != null || actions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (i, a) in [...actions, if (action != null) (action!, onTap)].indexed)
                  Material(
                    color: soft ? (hero && i == 0 ? ink : ink.withValues(alpha: hero ? 0.12 : 0.16)) : (i == 0 ? tone : Colors.transparent),
                    shape: StadiumBorder(side: soft ? BorderSide.none : BorderSide(color: i == 0 ? tone : c.borderStrong)),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: a.$2,
                      child: Container(
                        height: soft ? 46 : 40,
                        constraints: const BoxConstraints(minWidth: 64),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Center(
                          widthFactor: 1,
                          child: Text(a.$1, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: soft ? (hero && i == 0 ? Colors.white : ink) : (i == 0 ? const Color(0xFF2A2208) : scheme.onSurface))),
                        ),
                      ),
                    ),
                  ),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Der Weg der Arbeit: erledigte Schritte als kleine Punkte, der aktuelle groß und pulsierend – dort sitzt die Figur.
class StepPath extends StatelessWidget {
  const StepPath({super.key, required this.steps, required this.tone, this.figureSeat = false});
  final List<String> steps;
  final Color tone;
  final bool figureSeat;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    // immer ein offener Punkt hinter dem aktuellen: Es geht noch weiter
    final n = steps.length + 1;
    return Padding(
      padding: const EdgeInsets.only(top: 40, bottom: 6),
      child: LayoutBuilder(builder: (context, box) {
        final gap = n == 1 ? 0.0 : (box.maxWidth - 30) / (n - 1);
        final now = steps.length - 1;
        return SizedBox(
          height: 52,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(left: 15, right: 15, top: 13.5, child: Container(height: 3, decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(2)))),
            Positioned(
              left: 15,
              top: 13.5,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeInOutCubic,
                width: gap * now,
                height: 3,
                decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            for (var i = 0; i < n; i++)
              Positioned(
                left: gap * i - 20,
                top: 0,
                width: 70,
                child: Column(children: [
                  SizedBox(
                    height: 30,
                    child: Center(
                      child: i == now
                          ? Pulse(color: tone, child: Container(width: 26, height: 26, decoration: BoxDecoration(color: scheme.onSurface, shape: BoxShape.circle, border: Border.all(color: c.canvas, width: 2))))
                          : AnimatedContainer(
                              duration: const Duration(milliseconds: 400),
                              width: i < now ? 16 : 22,
                              height: i < now ? 16 : 22,
                              decoration: BoxDecoration(color: i < now ? tone : c.raised, shape: BoxShape.circle, border: Border.all(color: c.canvas, width: 2)),
                            ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(i < steps.length ? steps[i] : '…', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: c.muted)),
                ]),
              ),
            // Platz der Figur: über dem aktuellen Schritt
            if (figureSeat) Positioned(left: gap * now - 3, top: -36, child: SizedBox(key: JunelsSeat.card, width: 36, height: 36)),
          ]),
        );
      }),
    );
  }
}

/// Pulsierender Ring um den aktuellen Schritt.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.child, required this.color});
  final Widget child;
  final Color color;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    if (!WidgetsBinding.instance.runtimeType.toString().contains('Test')) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.35 * (1 - _c.value)), spreadRadius: 10 * _c.value)]),
          child: child,
        ),
      );
}

/// Sanftes Erscheinen: Karten gleiten von unten herein; mit [pop] federt das Element kurz auf (Haken).
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.delay = 0, this.pop = false});
  final Widget child;
  final int delay;
  final bool pop;

  @override
  Widget build(BuildContext context) {
    if (WidgetsBinding.instance.runtimeType.toString().contains('Test') || (MediaQuery.maybeOf(context)?.disableAnimations ?? false)) return child;
    final total = 420 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      child: child,
      builder: (context, v, child) {
        final t = ((v * total - delay) / 420).clamp(0.0, 1.0);
        final e = pop ? Curves.elasticOut.transform(t) : Curves.easeOutCubic.transform(t);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: pop ? Transform.scale(scale: e, child: child) : Transform.translate(offset: Offset(0, 18 * (1 - e)), child: child),
        );
      },
    );
  }
}

/// Alle Sachen auf dem Startbild: Suche oben, darunter die Themen als Reiter (Alle, Angeheftet, Ordner),
/// dann die Liste. Ersetzt die eigene Seite „Alle Sachen“ und den Block „Früher“.
class SachenBrowser extends StatefulWidget {
  const SachenBrowser({super.key, required this.app, required this.shown, required this.row});
  final AppController app;

  /// Sachen, die oben schon als Karte stehen – unter „Alle“ ohne Suche nicht doppelt zeigen.
  final Set<String> shown;

  /// Zeile einer Sache (wie auf dem Startbild).
  final Widget Function(BuildContext context, Conversation x) row;

  /// Gewählter Ordner-Reiter, für die Sitzung gemerkt: '' = Alle, '#pin' = Angeheftet, sonst Ordnerpfad.
  /// Die Ordner-Leiste steht oben unter den Chat-Reitern (FolderBar) und setzt das hier.
  static final tabSel = ValueNotifier<String>('');
  static String get tab => tabSel.value;
  static set tab(String v) => tabSel.value = v;

  /// Hochzählen = Suche aufs Startbild holen und Tastatur öffnen (z. B. „Alle Sachen durchsuchen“).
  static final focusRequest = ValueNotifier<int>(0);

  /// Die Suche steht oben in der Kopfzeile (statt „Belvin“) – Text und Fokus liegen hier.
  static final search = TextEditingController();
  static final searchFocus = FocusNode();

  @override
  State<SachenBrowser> createState() => _SachenBrowserState();
}

class _SachenBrowserState extends State<SachenBrowser> {
  final _listKey = GlobalKey();
  String get _q => SachenBrowser.search.text;
  int _limit = 8;

  @override
  void initState() {
    super.initState();
    SachenBrowser.focusRequest.addListener(_onFocusRequest);
    SachenBrowser.search.addListener(_onQuery);
    SachenBrowser.tabSel.addListener(_onQuery);
  }

  @override
  void dispose() {
    SachenBrowser.focusRequest.removeListener(_onFocusRequest);
    SachenBrowser.search.removeListener(_onQuery);
    SachenBrowser.tabSel.removeListener(_onQuery);
    super.dispose();
  }

  void _onQuery() {
    if (!mounted) return;
    setState(() => _limit = 8);
    // Ergebnisse sichtbar machen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _listKey.currentContext;
      if (mounted && ctx != null && (_q.trim().isNotEmpty || SachenBrowser.tab.isNotEmpty)) {
        Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic, alignment: 0.02);
      }
    });
  }

  void _onFocusRequest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) SachenBrowser.searchFocus.requestFocus();
    });
  }

  void _select(String t) => setState(() {
        SachenBrowser.tab = t;
        _limit = 8;
      });

  bool _matches(Conversation x, String q) {
    final app = widget.app;
    if (x.private) return !app.isLocked(x) && x.title.toLowerCase().contains(q);
    return x.title.toLowerCase().contains(q) || x.entries.any((e) => e.text.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final desk = MediaQuery.sizeOf(context).width >= 1100;
    final normal = app.conversations.where((x) => !AppController.isRoutineChat(x)).toList();
    final routines = app.conversations.any(AppController.isRoutineChat);
    final pinned = normal.where((x) => x.pinned).toList();
    final folders = app.chatFolders;
    final top = [
      ...folders.where((f) => !f.contains('/') && app.folderPinned(f)),
      ...folders.where((f) => !f.contains('/') && !app.folderPinned(f)),
    ];
    var tab = SachenBrowser.tab;
    // Reiter, den es nicht mehr gibt (Ordner aufgelöst, nichts mehr angeheftet): zurück zu „Alle“
    if ((tab == '#pin' && pinned.isEmpty) || (tab.isNotEmpty && !tab.startsWith('#') && !folders.contains(tab))) tab = SachenBrowser.tab = '';
    final q = _q.trim().toLowerCase();
    final folderTab = tab.isNotEmpty && !tab.startsWith('#');

    // ---- Liste des Reiters
    var list = switch (tab) {
      // „Alle“ ohne Suche: keine Liste – die letzten Sachen stehen oben als Reiter
      '' => q.isEmpty ? <Conversation>[] : app.conversations.toList(),
      '#pin' => pinned,
      _ => normal.where((x) => AppController.inFolder(x.folder, tab)).toList(),
    };
    if (q.isNotEmpty) list = list.where((x) => _matches(x, q)).toList();
    list.sort((a, b) {
      if (q.isEmpty && tab == '' && a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.updated.compareTo(a.updated);
    });
    final subs = folderTab && q.isEmpty ? folders.where((f) => AppController.folderParent(f) == tab).toList() : const <String>[];
    // im Ordner nur die Chats direkt darin; Unterordner stehen als eigene Zeilen oben
    if (folderTab && q.isEmpty) list = list.where((x) => x.folder == tab).toList();

    Widget folderLead(String f, {double size = 16}) => FolderBar.lead(context, app, f, size: size);

    Widget block(List<Widget> rows) => Material(
          color: scheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: c.border)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[if (i > 0) Divider(height: 1, color: c.border), rows[i]],
          ]),
        );

    Widget item(Conversation x) {
      final r = widget.row(context, x);
      if (!desk) return r;
      return Draggable<String>(
        data: x.id,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: Material(
          color: scheme.surface,
          elevation: 6,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text(app.isLocked(x) ? tr('Privater Chat') : tr(x.title), style: TextStyle(fontSize: 14, color: scheme.onSurface)),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.4, child: r),
        child: r,
      );
    }

    Widget folderRow(String f, {bool back = false}) => InkWell(
          onTap: () => _select(f),
          onLongPress: back ? null : () => showFolderMenu(context, f),
          onSecondaryTap: back ? null : () => showFolderMenu(context, f),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(children: [
              SizedBox(width: 24, child: back ? Icon(Icons.arrow_back, size: 19, color: c.muted) : folderLead(f, size: 19)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(back ? AppController.folderName(f) : AppController.folderName(f),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: scheme.onSurface)),
              ),
              if (!back) Text('${normal.where((x) => AppController.inFolder(x.folder, f)).length}', style: TextStyle(fontFamily: Ui.mono, fontSize: 11, color: c.faint)),
              Icon(back ? Icons.expand_less : Icons.chevron_right, size: 18, color: c.faint),
            ]),
          ),
        );

    final parent = folderTab ? AppController.folderParent(tab) : null;
    final rows = <Widget>[
      if (parent != null && q.isEmpty) folderRow(parent, back: true),
      for (final f in subs) folderRow(f),
      for (final x in list.take(_limit)) item(x),
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // ---- Themen als Reiter
      if (folderTab)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 0, 6),
          child: Row(children: [
            Expanded(
              child: Text(tab.replaceAll('/', ' › '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.4, color: c.muted)),
            ),
            IconButton(
              tooltip: tr('Ordner-Menü'),
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              icon: Icon(Icons.more_horiz, color: c.muted),
              onPressed: () => showFolderMenu(context, tab),
            ),
          ]),
        ),
      AnimatedSwitcher(
        key: _listKey,
        duration: const Duration(milliseconds: 200),
        child: KeyedSubtree(
          key: ValueKey('$tab|$q'),
          child: rows.isEmpty && tab == '' && q.isEmpty
              ? const SizedBox.shrink()
              : rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(q.isNotEmpty ? tr('Nichts gefunden.') : tr('Noch nichts hier.'),
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: c.muted)),
                )
              : block(rows),
        ),
      ),
      if (list.length > _limit)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: TextButton(onPressed: () => setState(() => _limit += 20), child: Text('${tr('Mehr zeigen')} (${list.length - _limit})')),
        ),
    ]);
  }
}


/// Suche oben in der Kopfzeile des Startbilds (statt „Belvin“): durchsucht alle Sachen.
class HomeSearchField extends StatelessWidget {
  const HomeSearchField({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: SizedBox(
        height: 40,
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: SachenBrowser.search,
          builder: (context, v, _) => TextField(
            controller: SachenBrowser.search,
            focusNode: SachenBrowser.searchFocus,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 15),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: AppColors.isSoft(context) ? c.well : scheme.surface,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              prefixIcon: Icon(Icons.search, size: 20, color: c.muted),
              hintText: tr('Sachen durchsuchen …'),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: c.border)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: c.border)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: c.mint, width: 1.5)),
              suffixIcon: v.text.isEmpty
                  ? null
                  : IconButton(tooltip: tr('Leeren'), icon: const Icon(Icons.close, size: 18), onPressed: SachenBrowser.search.clear),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ordner-Leiste unter den Chat-Reitern – immer erreichbar, egal welcher Reiter offen ist.
/// Ein Ordner zeigt seinen Inhalt auf der Übersicht; am Mac lassen sich Sachen auf einen Ordner ziehen.
class FolderBar extends StatelessWidget {
  const FolderBar({super.key, required this.home});

  /// Die Übersicht ist offen (dann ist der gewählte Ordner markiert).
  final bool home;

  static Widget lead(BuildContext context, AppController app, String f, {double size = 16}) {
    final c = AppColors.of(context);
    final meta = app.folderMeta(f);
    final tint = tagColor(meta['color'] as String?);
    return styleMark(context, icon: meta['icon'] as String?, color: meta['color'] as String?, size: size) ??
        Icon(Icons.folder_outlined, size: size, color: tint ?? c.muted);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final desk = MediaQuery.sizeOf(context).width >= 700;
    final normal = app.conversations.where((x) => !AppController.isRoutineChat(x)).toList();
    final routines = app.conversations.any(AppController.isRoutineChat);
    final pinned = normal.where((x) => x.pinned).toList();
    final folders = app.chatFolders;
    final top = [
      ...folders.where((f) => !f.contains('/') && app.folderPinned(f)),
      ...folders.where((f) => !f.contains('/') && !app.folderPinned(f)),
    ];
    return ValueListenableBuilder<String>(
      valueListenable: SachenBrowser.tabSel,
      builder: (context, tab, _) {
        final folderTab = tab.isNotEmpty && !tab.startsWith('#');
        void select(String t) {
          SachenBrowser.tab = t;
          if (!home) app.goHome();
        }

        Widget chip({required String label, required bool on, Widget? lead, String? count, VoidCallback? onTap, VoidCallback? onMenu, String? dropFolder, bool dropTop = false}) {
          Widget pill(bool hot) => Material(
                color: hot ? c.mint.withValues(alpha: 0.28) : (on ? c.mint.withValues(alpha: 0.18) : Colors.transparent),
                shape: StadiumBorder(
                    side: AppColors.isSoft(context) ? BorderSide.none : BorderSide(color: on || hot ? c.mint.withValues(alpha: 0.7) : c.border.withValues(alpha: 0.7))),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  onLongPress: onMenu,
                  onSecondaryTap: onMenu,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (lead != null) ...[lead, const SizedBox(width: 6)],
                      Text(label, style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? c.mint : scheme.onSurface)),
                      if (count != null) ...[const SizedBox(width: 5), Text(count, style: TextStyle(fontFamily: Ui.mono, fontSize: 10.5, color: c.faint))],
                    ]),
                  ),
                ),
              );
          final w = SizedBox(height: 30, child: (!desk || (dropFolder == null && !dropTop))
              ? pill(false)
              : DragTarget<String>(
                  onWillAcceptWithDetails: (d) => app.conversations.any((x) => x.id == d.data && x.folder != dropFolder),
                  onAcceptWithDetails: (d) async {
                    final x = app.conversations.where((x) => x.id == d.data).firstOrNull;
                    if (x != null) await app.setFolder(x, dropFolder);
                  },
                  builder: (context, cand, _) => pill(cand.isNotEmpty),
                ));
          return Padding(padding: const EdgeInsets.only(right: 6), child: w);
        }

        final chips = <Widget>[
          chip(label: tr('Alle'), on: home && tab == '', count: '${normal.length}', onTap: () => select(''), dropTop: true),
          if (pinned.isNotEmpty)
            chip(
                label: tr('Angeheftet'),
                on: home && tab == '#pin',
                lead: Icon(Icons.push_pin, size: 13, color: home && tab == '#pin' ? c.mint : c.muted),
                count: '${pinned.length}',
                onTap: () => select('#pin')),
          for (final f in top)
            chip(
              label: AppController.folderName(f),
              on: home && (tab == f || (folderTab && tab.startsWith('$f/'))),
              lead: lead(context, app, f, size: 15),
              count: '${normal.where((x) => AppController.inFolder(x.folder, f)).length}',
              onTap: () => select(f),
              onMenu: () => showFolderMenu(context, f),
              dropFolder: f,
            ),
          if (routines)
            chip(
              label: tr('Ergebnisse'),
              on: false,
              lead: Icon(Icons.inbox_outlined, size: 15, color: c.muted),
              count: app.feedUnread > 0 ? '${app.feedUnread}' : null,
              onTap: () {
                app.openFeed();
                context.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
              },
            ),
          chip(
            label: tr('Ordner'),
            on: false,
            lead: Icon(Icons.add, size: 15, color: c.muted),
            onTap: () async {
              final f = await createFolderDialog(context);
              if (f != null) select(f);
            },
          ),
        ];
        return Align(alignment: Alignment.centerLeft, child: HScroll(padding: const EdgeInsets.fromLTRB(12, 6, 12, 2), children: chips));
      },
    );
  }
}
