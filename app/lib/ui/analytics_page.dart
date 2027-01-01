// Auswertung: Nutzung, Themen, Funktionen, Tokens, Zeit – und geschätzte Ersparnis an Arbeitsstunden.

import 'package:agent_engine/agent_engine.dart' show findIssues;
import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/native_files.dart';
import '../state/sync_service.dart';
import '../state/usage_stats.dart';
import 'theme.dart';
import '../l10n.dart';
import 'ask_delete.dart';

class AnalyticsPage extends StatelessWidget {
  const AnalyticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = UsageStats.compute(app);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final sync = app.sync;
    Widget kpi(String v, String label, Color color, IconData icon) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: c.panel, border: Border.all(color: c.border), borderRadius: BorderRadius.circular(Ui.rLg)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 8),
            Text(v, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            Text(label, style: t.bodySmall?.copyWith(color: c.muted)),
          ]),
        );
    final local = s.local + s.cloud == 0 ? 0 : (s.local * 100 / (s.local + s.cloud)).round();
    return Scaffold(
      appBar: AppBar(title: Text(tr('Auswertung'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Text('Berechnet auf diesem Gerät aus deinen Chats${s.first != null ? ' seit ${s.first!.day}.${s.first!.month}.${s.first!.year}' : ''}.',
            style: t.bodySmall?.copyWith(color: c.muted)),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, box) {
          final cols = box.maxWidth > 700 ? 4 : 2;
          return GridView.count(
            crossAxisCount: cols,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.55,
            children: [
              kpi(UsageStats.fmtHours(s.savedHours), tr('Arbeitszeit gespart (geschätzt)'), c.mint, Icons.savings_outlined),
              kpi(UsageStats.fmtHours(s.usageHours), tr('Nutzungszeit'), c.blue, Icons.schedule),
              kpi(UsageStats.fmtNum(s.messages), 'Anfragen in ${s.chats} Chats', c.violet, Icons.forum_outlined),
              kpi(UsageStats.fmtNum(s.tokens), tr('Tokens (ca.)'), c.amber, Icons.token_outlined),
              kpi('${s.activeDays}', tr('aktive Tage'), c.blue, Icons.calendar_today_outlined),
              kpi(UsageStats.fmtHours(s.agentHours), tr('Rechenzeit der KI'), c.violet, Icons.memory),
              kpi('${s.docs}', tr('Dokumente erstellt'), c.amber, Icons.description_outlined),
              kpi('$local %', tr('auf dem Gerät beantwortet'), c.mint, Icons.phone_android),
            ],
          );
        }),
        _Section(tr('Verlauf (12 Wochen)'), child: _Weeks(s.lastWeeks)),
        _Section(tr('Themengebiete'), child: _Bars(s.topTopics, c.violet)),
        _Section(tr('Funktionen'), child: _Bars(s.topFeatures, c.blue)),
        _Section(tr('Gesparte Zeit nach Art'), child: _Bars(s.topSaved, c.mint, hours: true)),
        if (s.topSkills.isNotEmpty) _Section('Skills', child: _Bars(s.topSkills, c.amber)),
        _Section(tr('Qualität der Antworten (7 Tage)'), child: _Quality(app: app)),
        _Section(tr('Feedback'), child: _Feedback(app: app)),
        _Section(tr('Gedächtnis & Schnellantworten'), child: _MemoryFast(app: app, s: s)),
        if (sync.config.serverUrl.isNotEmpty) _Section(tr('Alle Geräte (Agent-API)'), child: _ServerStats(sync: sync)),
        _Section(tr('Tageszeit'), child: _Hours(s.hours)),
        const SizedBox(height: 8),
        Text((tr('Ersparnis: grobe Schätzung je Antwort (z. B. Web-Recherche 8 min, Word-Dokument 25 min, Präsentation 40 min, ') + tr('Mitschrift 1,5 × Gesprächsdauer, einfache Antwort 2 min). Tokens aus Tempo × Dauer.')),
            style: t.bodySmall?.copyWith(color: c.faint)),
        const Divider(height: 32),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Im Admin-Bereich anzeigen')),
          subtitle: Text(tr('Beim Abgleich nur diese Zahlen an deine Agent-API senden – keine Inhalte, keine Chat-Titel.')),
          value: sync.config.shareStats,
          onChanged: (v) async {
            sync.config.shareStats = v;
            await sync.saveConfig();
            app.refreshUi();
            if (v) await sync.uploadStats();
          },
        ),
        if (sync.config.serverUrl.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () async {
                await sync.uploadStats();
                await NativeFiles.openUrl('${sync.accountPage}#analytics');
              },
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(tr('Admin-Bereich öffnen')),
            ),
          ),
      ]),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, {required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: t.titleMedium),
        const SizedBox(height: 10),
        child,
      ]),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars(this.items, this.color, {this.hours = false});
  final List<MapEntry<String, num>> items;
  final Color color;
  final bool hours;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    if (items.isEmpty) return Text(tr('Noch keine Daten.'), style: t.bodySmall?.copyWith(color: c.muted));
    final max = items.map((e) => e.value).fold<num>(0, (a, b) => b > a ? b : a);
    return Column(children: [
      for (final e in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            SizedBox(width: 150, child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyMedium)),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: max == 0 ? 0 : e.value / max, minHeight: 10, color: color, backgroundColor: c.raised),
              ),
            ),
            SizedBox(
              width: 64,
              child: Text(hours ? UsageStats.fmtHours(e.value.toDouble()) : '${e.value}', textAlign: TextAlign.right, style: t.bodySmall),
            ),
          ]),
        ),
    ]);
  }
}

class _Weeks extends StatelessWidget {
  const _Weeks(this.weeks);
  final List<(String, int, double)> weeks;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final max = weeks.fold<int>(1, (a, w) => w.$2 > a ? w.$2 : a);
    return SizedBox(
      height: 150,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final w in weeks)
          Expanded(
            child: Tooltip(
              message: '${w.$1}: ${w.$2} Anfragen · ${UsageStats.fmtHours(w.$3)} gespart',
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (w.$2 > 0) Text('${w.$2}', style: t.labelSmall?.copyWith(color: c.muted)),
                  const SizedBox(height: 2),
                  Container(
                    height: 110 * w.$2 / max + 2,
                    decoration: BoxDecoration(color: c.blue, borderRadius: BorderRadius.circular(4)),
                  ),
                  const SizedBox(height: 4),
                  Text(w.$1.split('-W').last, style: t.labelSmall?.copyWith(color: c.faint)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

class _Hours extends StatelessWidget {
  const _Hours(this.hours);
  final List<int> hours;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final max = hours.fold<int>(1, (a, b) => b > a ? b : a);
    return SizedBox(
      height: 90,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var h = 0; h < 24; h++)
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Container(
                height: 60 * hours[h] / max + 2,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(color: c.violet.withValues(alpha: 0.35 + 0.65 * hours[h] / max), borderRadius: BorderRadius.circular(3)),
              ),
              const SizedBox(height: 4),
              Text(h % 6 == 0 ? '$h' : '', style: t.labelSmall?.copyWith(color: c.faint)),
            ]),
          ),
      ]),
    );
  }
}

/// Gedächtnis (Bestand, Nachschlagen, gesparter Platz im Systemprompt) und Schnellantworten (Anzahl, Tempo).
class _MemoryFast extends StatelessWidget {
  const _MemoryFast({required this.app, required this.s});
  final AppController app;
  final UsageStats s;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final m = app.memory;
    final all = m.confirmedNotes;
    final core = m.core();
    final pinned = all.where((n) => n.pinned).length;
    final newChars = core.fold<int>(0, (a, n) => a + n.text.length + 3);
    final oldChars = m.legacyPromptChars();
    final savedTok = ((oldChars - newChars) / 3.5).round();
    final recent = all.where((n) => DateTime.now().difference(n.created).inDays < 28).length;
    String secs(int ms) => ms < 10000 ? '${(ms / 1000).toStringAsFixed(1).replaceAll('.', ',')} s' : '${(ms / 1000).round()} s';
    Widget line(IconData i, String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 18, color: c.muted),
            const SizedBox(width: 10),
            Expanded(child: Text(a, style: t.bodyMedium)),
            const SizedBox(width: 8),
            Text(b, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          ]),
        );
    final fastTotal = s.fast.values.fold<int>(0, (a, v) => a + v.$1);
    final slowAvg = s.slowCount == 0 ? 0 : s.slowMs ~/ s.slowCount;
    final rows = s.fast.entries.toList()..sort((a, b) => b.value.$1.compareTo(a.value.$1));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('Gedächtnis'), style: t.titleSmall),
      line(Icons.bookmark_border, tr('Erinnerungen gespeichert'), '${all.length}'),
      line(Icons.article_outlined, tr('davon im Systemprompt'), '${core.length}${pinned > 0 ? ' (${tr('angeheftet')}: $pinned)' : ''}'),
      line(Icons.fiber_new_outlined, tr('neu in den letzten 4 Wochen'), '$recent'),
      line(Icons.manage_search, tr('vom Agenten nachgeschlagen'),
          m.recalls == 0 ? '0' : '${m.recalls}× · ${(m.recallHits * 100 / m.recalls).round()} % ${tr('gefunden')}'),
      if (oldChars > 0)
        line(Icons.compress, tr('Systemprompt kürzer (je Antwort)'), savedTok > 0 ? '−$savedTok Tokens' : tr('gleich')),
      const SizedBox(height: 14),
      Text(tr('Schnellantworten'), style: t.titleSmall),
      if (fastTotal == 0)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(tr('Noch keine – Wetter, Börsenkurse und kurze Nachschlagefragen werden direkt beantwortet.'),
              style: t.bodySmall?.copyWith(color: c.muted)),
        )
      else ...[
        for (final e in rows)
          line(
              switch (e.key) {
                'wetter' => Icons.wb_sunny_outlined,
                'kurs' => Icons.show_chart,
                'sofort' => Icons.bolt,
                'kalender' => Icons.event_outlined,
                'nachrichten' => Icons.newspaper,
                _ => Icons.travel_explore,
              },
              tr(UsageStats.fastLabels[e.key] ?? e.key),
              '${e.value.$1}× · Ø ${secs(e.value.$2 ~/ e.value.$1)}'),
        if (slowAvg > 0) line(Icons.hourglass_bottom, tr('zum Vergleich: normale Antworten'), 'Ø ${secs(slowAvg)}'),
      ],
    ]);
  }
}

/// Was der Admin-Bereich am Server zeigt, auch hier: Summe aller Geräte, Geräte, gespeicherte Daten.
class _ServerStats extends StatefulWidget {
  const _ServerStats({required this.sync});
  final SyncService sync;

  @override
  State<_ServerStats> createState() => _ServerStatsState();
}

class _ServerStatsState extends State<_ServerStats> {
  late Future<Map<String, dynamic>?> _f = widget.sync.serverOverview();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    Widget row(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(a, style: t.bodyMedium)),
            Text(b, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          ]),
        );
    String size(num b) => b >= 1 << 20 ? '${(b / (1 << 20)).toStringAsFixed(1).replaceAll('.', ',')} MB' : '${(b / 1024).ceil()} KB';
    String when(num ts) {
      if (ts <= 0) return '–';
      final d = DateTime.fromMillisecondsSinceEpoch(ts.toInt() * 1000);
      return '${d.day}.${d.month}. ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }

    return FutureBuilder<Map<String, dynamic>?>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator());
        }
        final o = snap.data;
        if (o == null) {
          return Text(tr('Server nicht erreichbar oder nicht angemeldet.'), style: t.bodySmall?.copyWith(color: c.muted));
        }
        final st = o['stats'] as Map<String, dynamic>?;
        final k = (st?['kpi'] as Map?) ?? const {};
        final devices = (o['devices'] as List?) ?? const [];
        final perDev = (st?['devices'] as List?) ?? const [];
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (st == null)
            Text(tr('Noch keine Auswertung am Server – „Im Admin-Bereich anzeigen“ unten einschalten.'),
                style: t.bodySmall?.copyWith(color: c.muted))
          else ...[
            row(tr('Arbeitszeit gespart (alle Geräte)'), UsageStats.fmtHours(((k['savedHours'] ?? 0) as num).toDouble())),
            row(tr('Anfragen (alle Geräte)'), UsageStats.fmtNum(((k['messages'] ?? 0) as num).toInt())),
            row(tr('Tokens (alle Geräte, ca.)'), UsageStats.fmtNum(((k['tokens'] ?? 0) as num).toInt())),
            for (final d in perDev)
              row('  · ${(d as Map)['n']}', '${UsageStats.fmtNum(((d['messages'] ?? 0) as num).toInt())} · ${UsageStats.fmtHours(((d['savedHours'] ?? 0) as num).toDouble())}'),
          ],
          const SizedBox(height: 8),
          row(tr('Geräte'), '${devices.length}'),
          for (final d in devices.take(6))
            row('  · ${(d as Map)['name'] ?? '?'}', '${tr('Abgleich')} ${when((d['last'] ?? 0) as num)}'),
          row(tr('Verschlüsselt gespeichert'), size(((o['bytes'] ?? 0) as num))),
          row(tr('Letzte Änderung'), when(((o['lastChange'] ?? 0) as num))),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => setState(() => _f = widget.sync.serverOverview()),
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(tr('Aktualisieren')),
            ),
          ),
        ]);
      },
    );
  }
}


/// Bewertungen der Antworten (Daumen hoch/runter): Zahlen, Gründe, letzte Kritik und Export.
class _Feedback extends StatelessWidget {
  const _Feedback({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final items = app.feedbackItems();
    if (items.isEmpty) {
      return Text(tr('Noch keine Bewertungen. Unter jeder Antwort kannst du mit Daumen hoch oder runter bewerten und einen Kommentar dazuschreiben.'),
          style: t.bodySmall?.copyWith(color: c.muted));
    }
    final up = items.where((i) => i['wertung'] == 'gut').length, down = items.length - up;
    final reasons = <String, num>{};
    final byModel = <String, num>{};
    for (final i in items.where((i) => i['wertung'] == 'schlecht')) {
      for (final g in i['gruende']!.split(', ').where((g) => g.isNotEmpty)) {
        reasons[g] = (reasons[g] ?? 0) + 1;
      }
      final m = (i['modell'] ?? '').isEmpty ? tr('unbekannt') : i['modell']!;
      byModel[m] = (byModel[m] ?? 0) + 1;
    }
    List<MapEntry<String, num>> top(Map<String, num> m) => (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(6).toList();
    final bad = items.where((i) => i['wertung'] == 'schlecht').take(5).toList();
    Future<void> export(bool md) async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        final f = await app.exportFeedback(markdown: md);
        await NativeFiles.share(f.path);
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text('${tr('Export fehlgeschlagen')}: $e')));
      }
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.thumb_up, size: 18, color: c.mint),
        const SizedBox(width: 6),
        Text('$up', style: t.titleMedium),
        const SizedBox(width: 18),
        Icon(Icons.thumb_down, size: 18, color: c.red),
        const SizedBox(width: 6),
        Text('$down', style: t.titleMedium),
        const SizedBox(width: 18),
        Text('${(up * 100 / items.length).round()} % ${tr('positiv')}', style: t.bodySmall?.copyWith(color: c.muted)),
      ]),
      if (reasons.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(tr('Gründe für Daumen runter'), style: t.labelMedium),
        const SizedBox(height: 6),
        _Bars(top(reasons), c.red),
      ],
      if (byModel.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(tr('Daumen runter nach Modell'), style: t.labelMedium),
        const SizedBox(height: 6),
        _Bars(top(byModel), c.amber),
      ],
      if (bad.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(tr('Letzte Kritik'), style: t.labelMedium),
        for (final i in bad)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${i['datum']} · ${i['chat']}${i['gruende']!.isEmpty ? '' : ' · ${i['gruende']}'}', style: t.bodySmall?.copyWith(color: c.muted)),
              if (i['kommentar']!.isNotEmpty) Text(i['kommentar']!, style: t.bodyMedium),
              if (i['frage']!.isNotEmpty) Text('${tr('Frage')}: ${i['frage']}', style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
            ]),
          ),
      ],
      if (app.sync.config.serverUrl.isNotEmpty)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Mit Inhalt an den Admin-Bereich senden')),
          subtitle: Text(tr('Schickt Wertung, Gründe, Kommentar, Frage und Antwort-Auszug unverschlüsselt an deine Agent-API – dort lesbar und exportierbar. Private Chats ohne Inhalt. Ausschalten löscht den Stand dieses Geräts am Server.')),
          value: app.sync.config.shareFeedback,
          onChanged: (v) async {
            final messenger = ScaffoldMessenger.of(context);
            app.sync.config.shareFeedback = v;
            await app.sync.saveConfig();
            app.refreshUi();
            final err = await app.sync.uploadFeedback(clear: !v);
            messenger.showSnackBar(SnackBar(
                content: Text(err != null
                    ? '${tr('Übertragen fehlgeschlagen')}: $err'
                    : (v ? tr('Feedback an den Admin-Bereich gesendet.') : tr('Feedback dieses Geräts am Server gelöscht.')))));
          },
        ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, children: [
        OutlinedButton.icon(icon: const Icon(Icons.table_chart_outlined, size: 18), label: Text(tr('Als CSV exportieren')), onPressed: () => export(false)),
        OutlinedButton.icon(icon: const Icon(Icons.description_outlined, size: 18), label: Text(tr('Als Markdown (für Tickets)')), onPressed: () => export(true)),
      ]),
    ]);
  }
}


/// Wöchentlicher Qualitätsbericht: was nicht beantwortet werden konnte – zum Weitergeben.
class _Quality extends StatefulWidget {
  const _Quality({required this.app});
  final AppController app;

  @override
  State<_Quality> createState() => _QualityState();
}

class _QualityState extends State<_Quality> {
  bool _busy = false;

  Future<void> _make() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final f = await widget.app.buildQualityReport();
      await NativeFiles.share(f.path);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${tr('Export fehlgeschlagen')}: $e')));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final turns = app.qualityTurns();
    final issues = findIssues(turns);
    final kinds = <String, num>{};
    for (final i in issues) {
      for (final k in i.kinds) {
        kinds[k] = (kinds[k] ?? 0) + 1;
      }
    }
    final top = (kinds.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(6).toList();
    final reports = app.qualityReports();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
          turns.isEmpty
              ? tr('Diese Woche noch keine Fragen.')
              : '${issues.length} ${tr('von')} ${turns.length} ${tr('Antworten mit Problem (Absage, Fehler, abgeschnitten, Daumen runter, Frage wiederholt …)')}',
          style: t.bodyMedium),
      if (top.isNotEmpty) ...[const SizedBox(height: 8), _Bars(top, c.red)],
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(tr('Wöchentlicher Qualitätsbericht')),
        subtitle: Text(tr('Belvin prüft einmal pro Woche Chats und Protokoll: was nicht beantwortet werden konnte, welche Modelle und Werkzeuge haken. Daraus lernt Belvin Erfahrungen (unten, abschaltbar) und schlägt neue Funktionen vor. Private Chats bleiben außen vor, Passwörter und Kontonummern werden geschwärzt.')),
        value: app.settings.qualityWeekly,
        onChanged: (v) async {
          app.settings.qualityWeekly = v;
          await app.saveSettingsNow();
          setState(() {});
        },
      ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.tonalIcon(
          onPressed: _busy ? null : _make,
          icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.summarize_outlined, size: 18),
          label: Text(tr('Selbstdiagnose jetzt – Bericht teilen')),
        ),
        if (reports.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final err = await app.mailQualityReport(reports.first);
              messenger.showSnackBar(SnackBar(content: Text(err ?? tr('Bericht an deine Mail-Adresse geschickt.'))));
            },
            icon: const Icon(Icons.mail_outline, size: 16),
            label: Text(tr('Per Mail an mich')),
          ),
        for (final f in reports.take(3))
          OutlinedButton.icon(
            onPressed: () => NativeFiles.share(f.path),
            icon: const Icon(Icons.ios_share, size: 16),
            label: Text(f.uri.pathSegments.last.replaceAll('Belvin-Qualitaetsbericht ', '').replaceAll('.md', '')),
          ),
      ]),
      const SizedBox(height: 14),
      Text(tr('Was Belvin gelernt hat'), style: t.titleSmall),
      const SizedBox(height: 4),
      if (app.lessons.isEmpty)
        Text(tr('Noch nichts – nach der ersten Selbstdiagnose stehen hier Erfahrungen, die Belvin künftig beachtet.'), style: t.bodySmall)
      else
        for (final l in app.lessons)
          Row(children: [
            Expanded(child: Text(l.text, style: t.bodySmall?.copyWith(color: l.active ? null : c.faint))),
            Switch(value: l.active, onChanged: (v) => app.setLessonActive(l, v)),
            IconButton(
              tooltip: tr('Vergessen'),
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: () async {
                if (await askDelete(context, l.text, verb: 'Vergessen')) app.removeLesson(l);
              },
            ),
          ]),
    ]);
  }
}
