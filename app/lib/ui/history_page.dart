// Verlauf: alles an einem Ort, durchsuchbar – Chats, Gespräche (Voice), Mitschriften, was automatisch lief,
// was Belvin selbst erledigt hat, was ihm aufgefallen ist, Vorschläge und was er sich gemerkt hat.

import 'package:flutter/material.dart';
import 'inbox_page.dart' show InboxHub, HubTabs;

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'nav.dart';
import 'quick_nav.dart';
import 'sidebar.dart' show showChatMenu;
import 'theme.dart';

/// Verlauf: zweiter Reiter unter der Glocke (Benachrichtigungen & Verlauf).
Future<void> openHistory(BuildContext context, {String? kind}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => InboxHub(tab: 1, historyKind: kind)));

/// Arten im Verlauf (Reihenfolge = Reiter).
const historyKinds = <String, (String, IconData)>{
  'chat': ('Chats', Icons.chat_bubble_outline),
  'voice': ('Gespräche', Icons.graphic_eq),
  'mitschrift': ('Mitschriften', Icons.mic_none),
  'auto': ('Automatisch', Icons.schedule),
  'erledigt': ('Erledigt', Icons.task_alt),
  'aufgefallen': ('Aufgefallen', Icons.visibility_outlined),
  'vorschlag': ('Vorschläge', Icons.lightbulb_outline),
  'gemerkt': ('Gemerkt', Icons.bookmark_border),
};

class HistoryItem {
  HistoryItem(this.kind, this.title, this.sub, this.time, this.search, this.open, {this.conv});
  final String kind, title, sub;
  final Conversation? conv; // bei Chats: lange drücken = Menü (Umbenennen …)
  final DateTime time;
  final String search; // kleingeschrieben, für die Suche
  final void Function(BuildContext context) open;
}

String _snip(String s, [int n = 140]) {
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length > n ? '${t.substring(0, n)}…' : t;
}

/// Alles einsammeln – jüngstes zuerst.
List<HistoryItem> collectHistory(AppController app) {
  final out = <HistoryItem>[];
  void toChat(BuildContext c, Conversation x) {
    Navigator.of(c).popUntil((r) => r.isFirst);
    app.selectConversation(x);
    c.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
  }

  for (final x in app.conversations) {
    if (x.id == AppController.feedId || x.entries.isEmpty) continue;
    final locked = app.isLocked(x);
    final routine = AppController.isRoutineChat(x);
    final mitschrift = x.icon == 'post' || x.title.startsWith('Mitschrift');
    final voice = x.entries.any((e) => e.viaVoice);
    final kind = routine ? 'auto' : (mitschrift ? 'mitschrift' : (voice ? 'voice' : 'chat'));
    final last = x.entries.lastWhere((e) => e.text.trim().isNotEmpty, orElse: () => x.entries.last);
    out.add(HistoryItem(
      kind,
      locked ? tr('Privater Chat') : tr(x.title),
      locked ? '' : _snip(last.text),
      x.updated,
      locked ? '' : '${x.title} ${x.entries.map((e) => e.text).join(' ')}'.toLowerCase(),
      (c) => toChat(c, x),
      conv: locked ? null : x,
    ));
  }
  // Ergebnisse (alles, was von selbst lief)
  for (final e in app.feed.entries) {
    if (e.role != 'assistant' || e.text.trim().isEmpty) continue;
    out.add(HistoryItem('auto', e.origin ?? tr('Ergebnis'), _snip(e.text), e.time, '${e.origin ?? ''} ${e.text}'.toLowerCase(), (c) {
      Navigator.of(c).popUntil((r) => r.isFirst);
      app.openFeed();
      c.getInheritedWidgetOfExactType<ShellNav>()?.go(AppSection.chat);
    }));
  }
  // Was Belvin selbst erledigt hat
  for (final a in app.activity.items) {
    out.add(HistoryItem('erledigt', a.title, _snip([a.detail, a.approval].where((s) => s.isNotEmpty).join(' · ')), a.time,
        '${a.title} ${a.detail} ${a.approval}'.toLowerCase(), (c) {
      final conv = a.conversationId == null ? null : app.conversations.where((x) => x.id == a.conversationId).firstOrNull;
      if (conv != null) {
        toChat(c, conv);
      } else {
        openSection(c, AppSection.activity);
      }
    }));
  }
  // Mitteilungen: Aufgefallenes und Vorschläge
  for (final i in app.notifier.items) {
    final hint = '${i.source} ${i.title}'.toLowerCase();
    final kind = hint.contains('vorschlag') || hint.contains('tipp') || hint.contains('idee') ? 'vorschlag' : 'aufgefallen';
    out.add(HistoryItem(kind, i.title, _snip(i.body), i.at, '${i.title} ${i.body} ${i.source}'.toLowerCase(), (c) => openSection(c, AppSection.inbox)));
  }
  // Gedächtnis
  for (final n in app.memory.notes) {
    out.add(HistoryItem('gemerkt', _snip(n.text, 80), n.confirmed ? tr('im Gedächtnis') : tr('wartet auf deine Bestätigung'), n.created, n.text.toLowerCase(),
        (c) => openSection(c, AppSection.knowledge)));
  }
  out.sort((a, b) => b.time.compareTo(a.time));
  return out;
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, this.kind, this.inHub = false});
  final String? kind;
  final bool inHub;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final _search = TextEditingController();
  String _q = '';
  late String _kind = widget.kind ?? '';
  int _limit = 60;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _day(DateTime t) {
    final now = DateTime.now();
    final d = DateTime(t.year, t.month, t.day);
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return tr('Heute');
    if (diff == 1) return tr('Gestern');
    if (diff < 7) return [tr('Montag'), tr('Dienstag'), tr('Mittwoch'), tr('Donnerstag'), tr('Freitag'), tr('Samstag'), tr('Sonntag')][t.weekday - 1];
    return '${t.day}.${t.month}.${t.year == now.year ? '' : t.year}';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final all = collectHistory(app);
    final words = _q.trim().toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final found = [for (final i in all) if (words.every((w) => i.search.contains(w) || i.title.toLowerCase().contains(w))) i];
    final counts = <String, int>{};
    for (final i in found) {
      counts[i.kind] = (counts[i.kind] ?? 0) + 1;
    }
    final shown = [for (final i in found) if (_kind.isEmpty || i.kind == _kind) i];

    Widget chip(String key, String label, IconData? icon, int n) {
      final on = _kind == key;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: FilterChip(
          showCheckmark: false,
          selected: on,
          avatar: icon == null ? null : Icon(icon, size: 16, color: on ? c.mint : c.muted),
          label: Text('$label${n > 0 ? '  $n' : ''}'),
          onSelected: (_) => setState(() {
            _kind = on ? '' : key;
            _limit = 60;
          }),
        ),
      );
    }

    final rows = <Widget>[];
    String? lastDay;
    for (final i in shown.take(_limit)) {
      final d = _day(i.time);
      if (d != lastDay) {
        lastDay = d;
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
          child: Text(AppColors.isSoft(context) ? d : d.toUpperCase(), style: TextStyle(fontSize: AppColors.isSoft(context) ? 14 : 12, letterSpacing: AppColors.isSoft(context) ? 0 : 0.8, fontWeight: FontWeight.w600, color: c.muted)),
        ));
      }
      final (label, icon) = historyKinds[i.kind]!;
      rows.add(ListTile(
        leading: Icon(icon, color: c.muted, size: 21),
        title: Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: i.sub.isEmpty ? Text(tr(label), style: TextStyle(color: c.faint, fontSize: 12)) : Text(i.sub, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Text('${i.time.hour.toString().padLeft(2, '0')}:${i.time.minute.toString().padLeft(2, '0')}', style: TextStyle(fontFamily: Ui.mono, fontSize: 11, color: c.faint)),
        onTap: () => i.open(context),
        onLongPress: i.conv == null ? null : () => showChatMenu(context, i.conv!),
      ));
    }

    return Scaffold(
      appBar: JAppBar(
        title: Text(widget.inHub ? tr('Benachrichtigungen & Verlauf') : tr('Verlauf')),
        bottom: widget.inHub ? const HubTabs() : null,
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (v) => setState(() {
              _q = v;
              _limit = 60;
            }),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: scheme.surface,
              prefixIcon: const Icon(Icons.search, size: 20),
              hintText: tr('Über alles suchen – Chats, Gespräche, Mitschriften, Automatik …'),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: c.border)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: c.border)),
              suffixIcon: _q.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() {
                        _search.clear();
                        _q = '';
                      })),
            ),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(padding: const EdgeInsets.symmetric(horizontal: 16), scrollDirection: Axis.horizontal, children: [
            chip('', tr('Alles'), null, found.length),
            for (final k in historyKinds.entries)
              if ((counts[k.key] ?? 0) > 0 || _kind == k.key) chip(k.key, tr(k.value.$1), k.value.$2, counts[k.key] ?? 0),
          ]),
        ),
        Expanded(
          child: shown.isEmpty
              ? Center(child: Text(_q.isEmpty ? tr('Noch nichts hier.') : tr('Nichts gefunden.'), style: TextStyle(color: c.muted)))
              : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
                  ...rows,
                  if (shown.length > _limit)
                    Center(child: TextButton(onPressed: () => setState(() => _limit += 100), child: Text('${tr('Mehr zeigen')} (${shown.length - _limit})'))),
                ]),
        ),
      ]),
    );
  }
}
