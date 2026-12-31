// Mitte: Streaming-Chat mit aufklappbarem Thought Log und Eingabefeld.

import '../state/answer_suggestions.dart';
import '../state/guide.dart';
import '../state/step_help.dart';
import '../state/online_services.dart';
import 'step_help_sheet.dart';
import 'gadget_edit_page.dart';
import 'mini_app_page.dart';
import '../state/agent_teams.dart' show AgentTeam, TeamRun;
import 'team_chat_view.dart';
import 'welcome_view.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:agent_engine/agent_engine.dart' show modelCatalog, cleanModelText, ImapAccount, OutputView, bundledQuestions, answerQuestions, hideLinks, describedPeople;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/menu_hint.dart';
import 'menu_hint.dart';
import 'tour.dart' show tourRun;
import 'team_page.dart' show CrewBadge, ReviewNotes;
import '../state/follow_ups.dart';
import '../state/goals.dart' show goalCoachChatPrompt;
import '../state/skills.dart';
import '../state/native_files.dart';
import '../state/smtp.dart';
import '../state/vault.dart';
import '../state/voice_service.dart';
import 'conversation_page.dart';
import 'file_views.dart';
import 'markdown_lite.dart';
import 'answer_views.dart';
import 'profile_picker.dart';
import 'skills_page.dart';
import 'internet_menu.dart';
import 'change_view.dart' show DraftDiff;
import 'first_task.dart' show FirstTaskGuide;
import 'nav.dart' show ShellControls;
import 'quick_nav.dart';
import 'job_panel.dart';
import 'transcribe_page.dart' show openTranscriber;
import 'scan.dart';
import 'theme.dart';
import 'junels_figure.dart';
import 'quick_menu.dart';
import 'today_view.dart';
import 'guide_stage.dart' show ChatDense;
import 'weather_card.dart';
import 'prompt_editor.dart';
import 'system_check.dart';
import '../l10n.dart';
import '../state/spell.dart';

class ChatView extends StatefulWidget {
  const ChatView({super.key});

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  // Design „Begleiter“: ältere Runden sind eingeklappt – hier stehen die aufgeklappten (Start-Index), je Sache
  final _openRounds = <int>{};
  String? _roundsFor;

  final _scroll = ScrollController();

  /// Folgt der Ansicht den neuen Zeilen? Nur der Nutzer schaltet das ab (nach oben scrollen)
  /// und wieder an (ganz nach unten scrollen oder Knopf „Zum Ende“).
  bool _stickToBottom = true;
  bool _userScrolling = false;
  final _inputKey = GlobalKey();

  bool _nearBottom() {
    if (!_scroll.hasClients) return true;
    final pos = _scroll.position;
    return pos.pixels >= pos.maxScrollExtent - 120;
  }

  bool _onScroll(ScrollNotification n) {
    if (n is UserScrollNotification) {
      if (n.direction == ScrollDirection.forward) {
        // nach oben: nicht mehr mitlaufen
        if (_stickToBottom) setState(() => _stickToBottom = false);
        _userScrolling = true;
      } else if (n.direction == ScrollDirection.idle) {
        _userScrolling = false;
        final near = _nearBottom();
        if (near != _stickToBottom) setState(() => _stickToBottom = near);
      } else {
        _userScrolling = true;
      }
    } else if (n is ScrollStartNotification && n.dragDetails != null) {
      _userScrolling = true;
    } else if (n is ScrollEndNotification) {
      _userScrolling = false;
      if (!_stickToBottom && _nearBottom()) setState(() => _stickToBottom = true);
    }
    return false;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool force = false}) {
    if (force) {
      _stickToBottom = true;
    } else if (!_stickToBottom || _userScrolling) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients || (_userScrolling && !force)) return;
      final pos = _scroll.position;
      if (pos.pixels < pos.maxScrollExtent) _scroll.jumpTo(pos.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final all = app.current?.entries ?? const <ChatEntry>[];
    final isFeed = app.current?.id == AppController.feedId;
    // Sammlung „Ergebnisse“: nach Herkunft filtern; Index bleibt der im Chat (für Wiederholen usw.)
    final filter = isFeed ? app.feedFilter.value : null;
    final idx = <int>[
      for (var i = 0; i < all.length; i++)
        if (filter == null || (all[i].originId ?? '').startsWith(filter)) i
    ];
    final entries = [for (final i in idx) all[i]];
    if (app.runningHere) _scrollToBottom();
    // Design „Begleiter“: Auftrag, Weg, Ergebnis – nur die aktuelle Runde ist offen
    final companion = !isFeed && app.roundLayout(app.current);
    if (_roundsFor != app.current?.id) {
      _roundsFor = app.current?.id;
      _openRounds.clear();
    }
    final starts = companion ? roundStarts(entries) : const <int>[];
    if (isFeed && app.feedUnread > 0) WidgetsBinding.instance.addPostFrameCallback((_) => app.markFeedSeen());

    // Privater Chat: erst nach Fingerabdruck / Gerätecode
    if (app.isLocked(app.current)) return _LockedChat(key: ValueKey(app.current!.id), conv: app.current!);

    // Sammlung „Ergebnisse“: Karten statt Chat-Verlauf, keine Eingabe (Nachfragen je Karte)
    if (isFeed) {
      final feed = Column(children: [
        _FeedFilterBar(app: app),
        Expanded(child: _FeedView(key: ValueKey(app.feedFilter.value), app: app)),
      ]);
      return feed; // Belvin schwebt global darüber (siehe QuickFabLayer)
    }

    // Begleiten: darüber stehen Schritte oder Seite – hier nur Stand, Entscheidung und Eingabe
    if (ChatDense.of(context)) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        const Flexible(
          child: SingleChildScrollView(
            reverse: true,
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [_DecisionSlot(), _LiveStatus()]),
          ),
        ),
        _InputBar(key: _inputKey, onSent: () => _scrollToBottom(force: true)),
      ]);
    }

    return Column(
      children: [
        Expanded(
          child: entries.isEmpty
              ? WelcomeView(app: app)
              : Stack(children: [
                  Positioned.fill(
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _onScroll,
                      child: SelectionArea(
                        child: ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                          itemCount: entries.length + 1,
                          itemBuilder: (context, i) {
                            if (i == entries.length) {
                              return Center(
                                child: ConstrainedBox(
                                    constraints: BoxConstraints(maxWidth: Ui.chatWidth(context)),
                                    child: const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_DecisionSlot(), _LiveStatus()])),
                              );
                            }
                            final e = entries[i];
                            final live = app.runningHere && idx[i] == all.length - 1;
                            // Nur eine Reaktion (👍) – sitzt schon an deiner Nachricht
                            if (e.role == 'assistant' && !live && e.reaction != null && e.text.trim().isEmpty && e.error == null && e.actions.isEmpty) {
                              return SizedBox.shrink(key: ObjectKey(e));
                            }
                            final showOrigin = isFeed && e.origin != null && (i == 0 || entries[i - 1].originId != e.originId);
                            var oldRound = -1; // > 0: aufgeklappte ältere Runde beginnt hier (Nummer)
                            if (companion && starts.length > 1) {
                              final r = starts.lastWhere((st) => st <= i);
                              if (r != starts.last) {
                                final no = starts.indexOf(r) + 1;
                                if (!_openRounds.contains(r)) {
                                  if (i != r) return SizedBox.shrink(key: ObjectKey(e));
                                  final end = starts[no] - 1;
                                  return Center(
                                    key: ObjectKey(e),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(maxWidth: Ui.chatWidth(context)),
                                      child: _RoundRow(no: no, first: e, last: entries[end], onTap: () => setState(() => _openRounds.add(r))),
                                    ),
                                  );
                                }
                                if (i == r) oldRound = no;
                              }
                            }
                            return Center(
                              key: ObjectKey(e),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: Ui.chatWidth(context)),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  if (oldRound > 0)
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton.icon(
                                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                        onPressed: () => setState(() => _openRounds.remove(starts[oldRound - 1])),
                                        icon: const Icon(Icons.expand_less, size: 18),
                                        label: Text('${tr('Runde')} $oldRound ${tr('zuklappen')}'),
                                      ),
                                    ),
                                  if (showOrigin) _OriginHeader(entry: e),
                                  e.role == 'user' ? _UserBubble(entry: e, index: idx[i]) : _AssistantMessage(entry: e, live: live, index: idx[i]),
                                ]),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  if (!_stickToBottom)
                    Positioned(
                      bottom: 10,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: FloatingActionButton.small(
                          heroTag: null,
                          tooltip: tr('Zum Ende'),
                          onPressed: () => setState(() {
                            _stickToBottom = true;
                            if (_scroll.hasClients) {
                              _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
                            }
                          }),
                          child: const Icon(Icons.arrow_downward_rounded),
                        ),
                      ),
                    ),
                ]),
        ),
        // bleibt über der Eingabe stehen, damit man es beim Lesen immer sieht (beim Tippen macht es Platz)
        if (MediaQuery.viewInsetsOf(context).bottom < 40)
          Center(heightFactor: 1, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: Ui.chatWidth(context)), child: const FirstTaskGuide())),
        _InputBar(key: _inputKey, onSent: () => _scrollToBottom(force: true)),
      ],
    );
  }
}

// ------------------------------------------------------ Sammlung „Ergebnisse“ als Karten

/// Ein Eintrag der Sammlung: Ergebnis eines Laufs oder ein ganzes Gespräch
class _FeedItem {
  _FeedItem(this.originId, this.origin);
  final String originId;
  final String origin;
  final List<ChatEntry> entries = [];
  ChatEntry? get answer => entries.where((e) => e.role == 'assistant').lastOrNull;
  DateTime get time => entries.last.time;
  bool get isVoice => originId.startsWith('voice:');
}

List<_FeedItem> _feedItems(List<ChatEntry> all, String? filter) {
  final items = <_FeedItem>[];
  final voice = <String, _FeedItem>{};
  ChatEntry? pendingQuestion;
  for (final e in all) {
    final id = e.originId ?? 'ohne';
    if (filter != null && !id.startsWith(filter)) continue;
    if (id.startsWith('voice:')) {
      final it = voice.putIfAbsent(id, () {
        final n = _FeedItem(id, e.origin ?? tr('🎙 Gespräch'));
        items.add(n);
        return n;
      });
      it.entries.add(e);
      continue;
    }
    if (e.role == 'user') {
      pendingQuestion = e;
      continue;
    }
    final it = _FeedItem(id, e.origin ?? tr('Ergebnis'));
    if (pendingQuestion != null && pendingQuestion.originId == e.originId) it.entries.add(pendingQuestion);
    pendingQuestion = null;
    it.entries.add(e);
    items.add(it);
  }
  items.sort((a, b) => b.time.compareTo(a.time));
  return items;
}

class _FeedView extends StatefulWidget {
  const _FeedView({super.key, required this.app});
  final AppController app;

  @override
  State<_FeedView> createState() => _FeedViewState();
}

class _FeedViewState extends State<_FeedView> {
  // Was vor dem Öffnen neu war, bleibt markiert, solange die Ansicht offen ist
  late final DateTime? _seen = widget.app.settings.feedSeen;
  final _open = <String>{};

  String _day(DateTime d) {
    final now = DateTime.now();
    final diff = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (diff == 0) return tr('Heute');
    if (diff == 1) return tr('Gestern');
    if (diff < 7) return [tr('Montag'), tr('Dienstag'), tr('Mittwoch'), tr('Donnerstag'), tr('Freitag'), tr('Samstag'), tr('Sonntag')][d.weekday - 1];
    return '${d.day}.${d.month}.${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final items = _feedItems(app.feed.entries, app.feedFilter.value);
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: EmptyHint(
            icon: Icons.inbox_outlined,
            title: app.feedFilter.value == null ? tr('Noch keine Ergebnisse') : tr('Nichts in dieser Auswahl'),
            text: tr('Hier landet alles, was von selbst läuft: geplante Aufgaben, Abläufe, Beobachtungen und Gespräche.'),
          ),
        ),
      );
    }
    final rows = <Widget>[];
    String? lastDay;
    for (final it in items) {
      final d = _day(it.time);
      if (d != lastDay) {
        rows.add(Padding(
          padding: EdgeInsets.fromLTRB(4, lastDay == null ? 4 : 18, 4, 8),
          child: Text(d, style: t.titleSmall?.copyWith(color: c.muted)),
        ));
        lastDay = d;
      }
      final key = '${it.originId}|${it.time.microsecondsSinceEpoch}';
      rows.add(_FeedCard(
        item: it,
        unread: _seen == null || it.time.isAfter(_seen),
        expanded: _open.contains(key),
        onToggle: () => setState(() => _open.contains(key) ? _open.remove(key) : _open.add(key)),
      ));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Ui.chatWidth(context)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
          ),
        ),
      ],
    );
  }
}

class _FeedCard extends StatelessWidget {
  const _FeedCard({required this.item, required this.unread, required this.expanded, required this.onToggle});
  final _FeedItem item;
  final bool unread;
  final bool expanded;
  final VoidCallback onToggle;

  static (IconData, String) _kind(String id) => switch (id) {
        _ when id.startsWith('flow:') => (Icons.account_tree_outlined, tr('Ablauf')),
        _ when id.startsWith('prompt:') => (Icons.schedule, tr('Geplant')),
        _ when id.startsWith('voice:') => (Icons.graphic_eq, tr('Gespräch')),
        _ when id.startsWith('watch:') => (Icons.radar, tr('Beobachtung')),
        'mcp' => (Icons.electrical_services, tr('Extern')),
        _ when id.startsWith('job:') => (Icons.explore_outlined, tr('Web-Job')),
        _ => (Icons.inbox_outlined, tr('Ergebnis')),
      };

  static String _title(String origin) => origin.replaceFirst(RegExp(r'^[^\p{L}\d]+', unicode: true), '').trim();

  /// Weiter im Chat: neuer Chat mit diesem Ergebnis als Zusammenhang
  void _continue(BuildContext context, AppController app) {
    final c = Conversation(id: newId(), title: 'Nachfrage: ${_title(item.origin)}');
    for (final e in item.entries) {
      c.entries.add(ChatEntry.fromJson(e.toJson()));
    }
    app.conversations.insert(0, c);
    app.current = c;
    app.refreshUi();
  }

  Future<void> _rerun(BuildContext context, AppController app) async {
    final id = item.originId;
    if (id.startsWith('flow:')) {
      final wf = app.flows.flows.where((f) => f.id == id.substring(5)).firstOrNull;
      if (wf != null) unawaited(app.flows.run(wf));
    } else if (id.startsWith('prompt:')) {
      final p = app.prompts.where((p) => p.id == id.substring(7)).firstOrNull;
      if (p != null) unawaited(app.runPrompt(p));
    } else if (id.startsWith('job:')) {
      final j = app.webJobs.byId(id.substring(4));
      if (j != null) {
        final skill = j.skillId == null ? null : app.skills.byId(j.skillId!);
        app.webJobs.start(goal: j.goal, title: j.title, skill: skill, output: j.output);
      }
    }
  }

  bool _canRerun(AppController app) {
    final id = item.originId;
    if (id.startsWith('flow:')) return app.flows.flows.any((f) => f.id == id.substring(5));
    if (id.startsWith('prompt:')) return app.prompts.any((p) => p.id == id.substring(7));
    if (id.startsWith('job:')) return app.webJobs.byId(id.substring(4))?.finished ?? false;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final (icon, kind) = _kind(item.originId);
    final a = item.answer;
    final live = app.running && app.runningConvId == AppController.feedId && a != null && identical(a, app.feed.entries.lastOrNull);
    final err = a?.error;
    final time = '${item.time.hour.toString().padLeft(2, '0')}:${item.time.minute.toString().padLeft(2, '0')}';
    final tint = err != null ? c.red : (item.isVoice ? c.violet : (item.originId.startsWith('flow:') ? c.amber : c.mint));
    final text = a == null ? '' : cleanModelText(a.text);
    final long = text.length > 280 || '\n'.allMatches(text.trim()).length >= 5 || (a?.cards.isNotEmpty ?? false) || (a?.steps.isNotEmpty ?? false) || (a?.actions.isNotEmpty ?? false);

    Widget body;
    if (item.isVoice) {
      // Gespräch: Frage und Antwort kompakt untereinander
      final pairs = item.entries.where((e) => e.text.trim().isNotEmpty || e.reaction != null).toList();
      final shown = expanded ? pairs : pairs.skip(pairs.length > 4 ? pairs.length - 4 : 0).toList();
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!expanded && pairs.length > 4)
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('… ${pairs.length - 4} frühere', style: t.bodySmall)),
        for (final e in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(e.role == 'user' ? Icons.mic_none : Icons.auto_awesome, size: 16, color: e.role == 'user' ? c.muted : tint),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  e.text.trim().isEmpty ? (e.reaction ?? '') : cleanModelText(e.text),
                  maxLines: expanded ? null : 3,
                  overflow: expanded ? null : TextOverflow.ellipsis,
                  style: e.role == 'user' ? t.bodyMedium?.copyWith(color: c.muted) : t.bodyMedium,
                ),
              ),
            ]),
          ),
      ]);
    } else if (expanded && a != null) {
      final i = app.feed.entries.indexOf(a);
      body = _AssistantMessage(entry: a, live: live, index: i);
    } else if (err != null) {
      body = Text(err, style: t.bodyMedium?.copyWith(color: c.red));
    } else if (live && text.isEmpty) {
      body = Row(children: [
        const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(width: 10),
        Text(tr('läuft …'), style: t.bodyMedium),
      ]);
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (item.entries.first.role == 'user' && item.entries.first.text.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('„${item.entries.first.text.trim()}“',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: c.muted)),
          ),
        // Vorschau: oben abgeschnitten, weich ausgeblendet
        ShaderMask(
          shaderCallback: (r) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Colors.white, long ? Colors.transparent : Colors.white],
            stops: const [0, 0.7, 1],
          ).createShader(r),
          blendMode: BlendMode.dstIn,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 150),
            child: ClipRect(
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: MarkdownLite(text, selectable: false),
              ),
            ),
          ),
        ),
        if ((a?.cards.isNotEmpty ?? false) || (a?.files.isNotEmpty ?? false) || (a?.sources.isNotEmpty ?? false))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              if (a!.cards.isNotEmpty) StatusChip('${a.cards.length} Treffer', color: c.blue, icon: Icons.view_carousel_outlined, dense: true),
              if (a.sources.isNotEmpty) StatusChip('${a.sources.length} ${tr(a.sources.length == 1 ? 'Quelle' : 'Quellen')}', color: c.muted, icon: Icons.public, dense: true),
              for (final f in a.files.take(3))
                StatusChip(f.split(RegExp(r'[/\\]')).last, color: c.muted, icon: Icons.insert_drive_file_outlined, dense: true),
            ]),
          ),
      ]);
    }

    // Web-Job: Fortschritt oben, Ergebnis (sobald da) darunter
    if (item.originId.startsWith('job:')) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        JobPanel(jobId: item.originId.substring(4)),
        if (text.isNotEmpty) ...[const SizedBox(height: 8), body],
      ]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
        borderColor: unread ? tint.withValues(alpha: 0.45) : null,
        onTap: expanded ? null : onToggle,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: tint.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 18, color: tint),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_title(item.origin), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                Text('$kind · $time${err != null ? ' · Fehler' : ''}', style: t.labelSmall?.copyWith(color: err != null ? c.red : c.faint)),
              ]),
            ),
            if (unread)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Container(width: 8, height: 8, decoration: BoxDecoration(color: tint, shape: BoxShape.circle)),
              ),
            PopupMenuButton<String>(
              tooltip: tr('Mehr'),
              icon: Icon(Icons.more_horiz, color: c.muted),
              onSelected: (v) async {
                switch (v) {
                  case 'chat':
                    _continue(context, app);
                  case 'again':
                    await _rerun(context, app);
                  case 'copy':
                    await Clipboard.setData(ClipboardData(
                        text: item.entries.map((e) => cleanModelText(e.text)).where((x) => x.trim().isNotEmpty).join('\n\n')));
                  case 'remove':
                    for (final e in item.entries) {
                      app.feed.entries.remove(e);
                    }
                    await app.storage.saveConversation(app.feed);
                    app.refreshUi();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'chat', child: ListTile(leading: Icon(Icons.forum_outlined), title: Text(tr('Im Chat weiterführen')))),
                if (_canRerun(app))
                  PopupMenuItem(value: 'again', child: ListTile(leading: Icon(Icons.replay), title: Text(tr('Nochmal ausführen')))),
                PopupMenuItem(value: 'copy', child: ListTile(leading: Icon(Icons.copy), title: Text(tr('Kopieren')))),
                PopupMenuItem(value: 'remove', child: ListTile(leading: Icon(Icons.delete_outline), title: Text(tr('Entfernen')))),
              ],
            ),
          ]),
          const SizedBox(height: 10),
          Padding(padding: const EdgeInsets.only(right: 8), child: body),
          Row(children: [
            if (long || item.isVoice && item.entries.length > 4 || expanded)
              TextButton.icon(
                onPressed: onToggle,
                icon: Icon(expanded ? Icons.expand_less : Icons.expand_more, size: 18),
                label: Text(expanded ? tr('Weniger') : tr('Ganz anzeigen')),
              ),
            const Spacer(),
            TextButton.icon(
              onPressed: () => _continue(context, app),
              icon: Icon(Icons.reply, size: 18, color: scheme.primary),
              label: Text(tr('Nachfragen')),
            ),
          ]),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------ Sammlung „Ergebnisse“ (Filter)

/// Herkunft eines Ergebnisses (Ablauf, geplante Aufgabe, Gespräch …) über dem Eintrag
class _OriginHeader extends StatelessWidget {
  const _OriginHeader({required this.entry});
  final ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final d = entry.time;
    String two(int v) => v.toString().padLeft(2, '0');
    final now = DateTime.now();
    final when = d.year == now.year && d.month == now.month && d.day == now.day
        ? '${two(d.hour)}:${two(d.minute)}'
        : '${d.day}.${d.month}. ${two(d.hour)}:${two(d.minute)}';
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 2),
      child: Row(children: [
        Expanded(child: Divider(color: c.border, height: 1)),
        const SizedBox(width: 8),
        Flexible(
          child: Text('${entry.origin} · $when',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelMedium?.copyWith(color: c.faint)),
        ),
        const SizedBox(width: 8),
        Expanded(child: Divider(color: c.border, height: 1)),
      ]),
    );
  }
}

/// Filter der Sammlung nach Herkunft
class _FeedFilterBar extends StatelessWidget {
  const _FeedFilterBar({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final entries = app.feed.entries;
    // Herkünfte in der Reihenfolge des letzten Auftretens (neueste zuerst)
    final seen = <String, String>{};
    for (final e in entries.reversed) {
      final id = e.originId;
      if (id == null || e.origin == null || seen.containsKey(id)) continue;
      seen[id] = e.origin!;
    }
    int count(String prefix) => entries.where((e) => e.role == 'assistant' && (e.originId ?? '').startsWith(prefix)).length;
    final kinds = <(String, String)>[
      ('job:', tr('🧭 Web-Jobs')),
      ('flow:', tr('⚙ Abläufe')),
      ('prompt:', tr('⏱ Geplant')),
      ('voice:', tr('🎙 Gespräche')),
      ('watch:', tr('👁 Beobachtungen')),
      ('mcp', tr('🔌 Extern')),
    ].where((k) => count(k.$1) > 0).toList();
    final f = app.feedFilter.value;
    Widget chip(String label, String? value) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            visualDensity: VisualDensity.compact,
            label: Text(label),
            selected: f == value,
            onSelected: (_) {
              app.feedFilter.value = value;
              app.refreshUi();
            },
          ),
        );
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
        children: [
          chip(tr('Alle'), null),
          for (final k in kinds) chip(k.$2, k.$1),
          // einzelne Abläufe/Aufgaben (die neuesten), wenn es mehrere gibt
          if (seen.length > 1)
            for (final e in seen.entries.where((e) => !e.key.startsWith('voice:')).take(8)) chip(e.value, e.key),
        ],
      ),
    );
  }
}

// ------------------------------------------------------ Ergebnis-Karussell

/// Web-Inhalte (Produkte, Meldungen, Treffer) als horizontal wischbare Karten:
/// Bild, Titel, Text, Preis, externer Link – mit „Weitere laden“.
class ResultCarousel extends StatefulWidget {
  const ResultCarousel({super.key, required this.cards, this.loadImages = true, this.onMore});
  final List<Map<String, String>> cards;
  final bool loadImages;
  final VoidCallback? onMore;

  @override
  State<ResultCarousel> createState() => _ResultCarouselState();
}

class _ResultCarouselState extends State<ResultCarousel> {
  static const _page = 10;
  int _shown = _page;
  String? _tag; // gewählte Kategorie (null = alle)

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    // Kategorien (Thema der Nachrichten, Suchbegriff …) in der Reihenfolge des Auftretens
    final tags = <String, int>{};
    for (final c in widget.cards) {
      final g = (c['tag'] ?? '').trim();
      if (g.isNotEmpty) tags[g] = (tags[g] ?? 0) + 1;
    }
    final cards = _tag == null ? widget.cards : widget.cards.where((c) => c['tag'] == _tag).toList();
    final visible = cards.take(_shown).toList();
    final rest = cards.length - visible.length;
    final extra = rest > 0 || widget.onMore != null ? 1 : 0;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (tags.length >= 2)
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text('Alle (${widget.cards.length})'),
                  selected: _tag == null,
                  onSelected: (_) => setState(() {
                    _tag = null;
                    _shown = _page;
                  }),
                ),
              ),
              for (final e in tags.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('${e.key} (${e.value})'),
                    selected: _tag == e.key,
                    onSelected: (_) => setState(() {
                      _tag = e.key;
                      _shown = _page;
                    }),
                  ),
                ),
            ]),
          ),
        if (tags.length >= 2) const SizedBox(height: 8),
        SizedBox(
          height: 300,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: visible.length + extra,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              if (i == visible.length) {
                // Ende: weitere Karten zeigen bzw. neu suchen lassen
                return SizedBox(
                  width: 140,
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: InkWell(
                      onTap: rest > 0 ? () => setState(() => _shown += _page) : widget.onMore,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(rest > 0 ? Icons.arrow_forward : Icons.search, color: scheme.primary, size: 32),
                        const SizedBox(height: 8),
                        Text(rest > 0 ? 'Weitere laden\n($rest)' : tr('Mehr suchen'),
                            textAlign: TextAlign.center, style: t.labelLarge?.copyWith(color: scheme.primary)),
                      ]),
                    ),
                  ),
                );
              }
              final c = visible[i];
              final link = c['link'] ?? '';
              final img = c['image'] ?? '';
              final host = Uri.tryParse(link)?.host.replaceFirst('www.', '') ?? '';
              final note = c['note'] ?? '';
              Widget placeholder() => host.isEmpty || !widget.loadImages
                  ? Icon(Icons.public, size: 40, color: scheme.outline)
                  : Image.network('https://$host/favicon.ico',
                      width: 40, height: 40, errorBuilder: (_, __, ___) => Icon(Icons.public, size: 40, color: scheme.outline));
              return SizedBox(
                width: 190,
                child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: link.isEmpty ? null : () => openExternalLink(context, link),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Container(
                        height: 112,
                        color: img.isEmpty ? scheme.surfaceContainerHighest : Colors.white,
                        alignment: Alignment.center,
                        child: img.isEmpty || !widget.loadImages
                            ? placeholder()
                            : img.startsWith('/') || img.startsWith('file://')
                            // lokale Bilder (z. B. erzeugt mit generate_image) direkt aus der Datei
                            ? Image.file(File(img.replaceFirst('file://', '')),
                                fit: BoxFit.cover, height: 112, width: 190, cacheWidth: 420, errorBuilder: (_, __, ___) => placeholder())
                            : Image.network(
                                img,
                                fit: BoxFit.cover,
                                height: 112,
                                width: 190,
                                cacheWidth: 420,
                                errorBuilder: (_, __, ___) => placeholder(),
                                loadingBuilder: (_, child, p) =>
                                    p == null ? child : const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
                              ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if ((c['tag'] ?? '').isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text(c['tag']!.toUpperCase(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.labelSmall?.copyWith(color: scheme.primary, letterSpacing: 0.8, fontWeight: FontWeight.w700)),
                              ),
                            Text(c['title'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                            if (note.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Expanded(
                                // Warnung (z. B. Zutat der Meide-Liste) rot und fett, Entwarnung grün
                                child: Text(note,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: note.startsWith('⚠')
                                        ? t.bodySmall?.copyWith(color: scheme.error, fontWeight: FontWeight.w700)
                                        : note.startsWith('✓')
                                            ? t.bodySmall?.copyWith(color: AppColors.of(context).mint, fontWeight: FontWeight.w600)
                                            : t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                              ),
                            ] else
                              const Spacer(),
                            if ((c['price'] ?? '').isNotEmpty)
                              Text(c['price']!, style: t.titleSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 6, 6),
                        child: Row(children: [
                          Expanded(
                            child: Text(host, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                          ),
                          if (link.isNotEmpty) Icon(Icons.open_in_new, size: 16, color: scheme.primary),
                        ]),
                      ),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// --------------------------------------------- Status unter der letzten Antwort

/// Zeigt unter der letzten Antwort, was gerade passiert und wie lange schon.
class _LiveStatus extends StatefulWidget {
  const _LiveStatus();

  @override
  State<_LiveStatus> createState() => _LiveStatusState();
}

class _LiveStatusState extends State<_LiveStatus> {
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final loading = app.status == EngineStatus.loading;
    final team = app.teamHere;
    final paused = app.pausedHere;
    final active = app.runningHere || loading || app.warming || team != null;
    if (!active) {
      _tick?.cancel();
      _tick = null;
      return const SizedBox(height: 8);
    }
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    final since = team?.started ?? (app.runningHere ? app.runStartedHere : (loading ? app.loadStarted : null));
    return ValueListenableBuilder<ChatDecision?>(
      valueListenable: app.pendingDecision,
      builder: (context, d, _) {
        final last = app.current?.entries.lastOrNull;
        final label = paused
            ? tr('Angehalten')
            : team != null
            ? tr('Das Team arbeitet')
            : loading
            ? tr('Modell wird geladen')
            : app.runningHere
                ? (last == null ? tr('Agent arbeitet') : _phase(last, d != null))
                : tr('Modell wird vorbereitet');
        final secs = since == null ? 0 : DateTime.now().difference(since).inSeconds;
        final c = AppColors.of(context);
        final t = Theme.of(context).textTheme;
        final slow = secs >= 10 || d != null;
        final col = slow ? c.amber : c.mint;
        return Container(
          margin: const EdgeInsets.only(top: 6, bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          decoration: BoxDecoration(
            color: AppColors.isSoft(context) ? Theme.of(context).colorScheme.surface : (slow ? c.amberSoft.withValues(alpha: 0.6) : c.panel),
            borderRadius: BorderRadius.circular(AppColors.isSoft(context) ? 24 : Ui.r),
            border: AppColors.isSoft(context) ? null : Border.all(color: slow ? c.amber.withValues(alpha: 0.35) : c.border),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            paused
                ? Icon(Icons.pause_circle_outline, size: 18, color: c.amber)
                : d != null
                ? Icon(Icons.front_hand_outlined, size: 16, color: col)
                : SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: col)),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: label, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  if (since != null && !paused) TextSpan(text: '  ${formatDuration(secs * 1000)}', style: t.labelSmall?.copyWith(color: c.muted, fontFamily: Ui.mono)),
                ]),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (app.canPauseHere && !paused && d == null)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface, minimumSize: const Size(0, 44)),
                onPressed: app.pauseHere,
                icon: const Icon(Icons.pause, size: 18),
                label: Text(tr('Anhalten')),
              ),
            // am Handy nur als Symbol, damit zu lesen bleibt, was gerade geschieht
            if ((app.runningHere || team != null) && !paused && app.canPauseHere && d == null && MediaQuery.sizeOf(context).width < 600)
              IconButton(tooltip: tr('Abbrechen'), onPressed: app.stop, icon: Icon(Icons.stop_circle_outlined, size: 22, color: c.red))
            else if (app.runningHere || team != null)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: c.red, minimumSize: const Size(0, 44)),
                onPressed: app.stop,
                icon: const Icon(Icons.stop_circle_outlined, size: 18),
                label: Text(tr('Abbrechen')),
              )
            else
              const SizedBox(height: 36),
          ]),
          // Angehalten: weiter wie bisher – oder mit einer neuen Vorgabe
          if (paused) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 8, 10),
              child: Text(tr('Soll es anders weitergehen? Schreib unten, was sich ändert. Was schon da ist, bleibt erhalten.'), style: t.bodyMedium?.copyWith(height: 1.35)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 8, 8),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.call, foregroundColor: AppColors.onCall, minimumSize: const Size(0, 46), shape: const StadiumBorder()),
                  onPressed: () => ShellControls.openInput?.call(),
                  icon: const Icon(Icons.alt_route, size: 18),
                  label: Text(tr('Umlenken')),
                ),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 46), shape: const StadiumBorder()),
                  onPressed: app.resumeHere,
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: Text(tr('Weiter wie bisher')),
                ),
              ]),
            ),
          ],
          ]),
        );
      },
    );
  }

  String _phase(ChatEntry e, bool deciding) {
    if (deciding) return tr('Wartet auf deine Freigabe');
    if (e.text.isNotEmpty) return tr('Schreibt die Antwort');
    final tool = e.steps.isEmpty ? null : e.steps.last.tool;
    final done = e.steps.isNotEmpty && e.steps.last.observation != null;
    if (tool == null) return e.steps.isEmpty ? tr('Versteht die Frage') : tr('Überlegt');
    final t = tool.toLowerCase();
    final what = t.contains('search')
        ? tr('Sucht im Web')
        : t.contains('fetch') || t.contains('read') || t.contains('browser')
            ? tr('Liest Webseiten')
            : t.contains('memory') || t.contains('recall')
                ? tr('Erinnert sich')
                : t.contains('skill')
                    ? tr('Nutzt einen Skill')
                    : t.contains('calc') || t.contains('python') || t.contains('code')
                        ? tr('Rechnet')
                        : t.contains('weather')
                            ? tr('Holt das Wetter')
                            : t.contains('calendar') || t.contains('kalender')
                                ? tr('Schaut in den Kalender')
                                : t.contains('mail')
                                    ? tr('Liest deine Mails')
                                    : t.contains('file') || t.contains('datei') || t.contains('doc')
                                        ? tr('Arbeitet mit Dateien')
                                        : '${tr('Nutzt')} ${tool.replaceAll('_', ' ')}';
    return done ? tr('Wertet aus') : what;
  }

}

// ------------------------------------------------------------------ Nachrichten

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.entry, required this.index});
  final ChatEntry entry;
  final int index;

  Future<void> _edit(BuildContext context) async {
    final app = AppScope.read(context);
    final ctrl = TextEditingController(text: entry.text);
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Nachricht bearbeiten')),
        content: SizedBox(
          width: 560,
          child: TextField(controller: ctrl, autofocus: true, minLines: 3, maxLines: 12),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(tr('Senden'))),
        ],
      ),
    );
    ctrl.dispose();
    if (text != null && text.trim().isNotEmpty) await app.resendFrom(index, newText: text);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final app = AppScope.of(context);
    final actions = Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        tooltip: tr('Bearbeiten und neu senden'),
        visualDensity: VisualDensity.compact,
        iconSize: 16,
        icon: const Icon(Icons.edit_outlined),
        onPressed: app.running ? null : () => _edit(context),
      ),
      IconButton(
        tooltip: tr('Wiederholen'),
        visualDensity: VisualDensity.compact,
        iconSize: 16,
        icon: const Icon(Icons.replay),
        onPressed: app.running ? null : () => app.resendFrom(index),
      ),
      IconButton(
        tooltip: tr('Kopieren'),
        visualDensity: VisualDensity.compact,
        iconSize: 16,
        icon: const Icon(Icons.copy),
        onPressed: () => Clipboard.setData(ClipboardData(text: entry.text)),
      ),
    ]);
    // Design „Begleiter“: dein Auftrag steht ruhig über dem Weg – keine Sprechblase
    if (app.roundLayout(app.current)) {
      final c = AppColors.of(context);
      return Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (entry.files.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Wrap(spacing: 6, runSpacing: 6, children: [for (final p in entry.files) ImagePreview(p, size: 96)]),
            ),
          if (entry.attachments.any((a) => !isImageFile(a)))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Wrap(spacing: 6, children: [
                for (final a in entry.attachments.where((a) => !isImageFile(a)))
                  Chip(visualDensity: VisualDensity.compact, avatar: const Icon(Icons.attach_file, size: 16), label: Text(a)),
              ]),
            ),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(width: 3, decoration: BoxDecoration(color: c.borderStrong, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    if (entry.viaVoice) Padding(padding: const EdgeInsets.only(right: 5), child: Icon(Icons.mic, size: 13, color: c.faint)),
                    if (AppColors.isSoft(context))
                      Text(tr('Dein Auftrag'), style: TextStyle(fontSize: 13, color: c.muted))
                    else
                      Text(tr('Dein Auftrag').toUpperCase(), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.7, color: c.faint)),
                    if (entry.reaction != null) Padding(padding: const EdgeInsets.only(left: 8), child: Text(entry.reaction!, style: const TextStyle(fontSize: 14))),
                  ]),
                  const SizedBox(height: 3),
                  Text(entry.shown ?? entry.text, style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.isSoft(context) ? scheme.onSurface : c.muted)),
                  if (app.isQueued(entry)) Text(tr('⏳ wartet auf die laufende Antwort'), style: TextStyle(fontSize: 12, color: c.faint)),
                ]),
              ),
              Align(alignment: Alignment.topRight, child: Opacity(opacity: 0.75, child: actions)),
            ]),
          ),
        ]),
      );
    }
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4, left: 48),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (entry.files.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.end, children: [
                  for (final p in entry.files) ImagePreview(p, size: 120),
                ]),
              ),
            if (entry.attachments.any((a) => !isImageFile(a)))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final a in entry.attachments.where((a) => !isImageFile(a)))
                      Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.attach_file, size: 16),
                        label: Text(a),
                      ),
                  ],
                ),
              ),
            Stack(clipBehavior: Clip.none, children: [
            Container(
              margin: EdgeInsets.only(bottom: entry.reaction == null ? 0 : 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.of(context).raised,
                border: Border.all(color: AppColors.of(context).border),
                borderRadius: BorderRadius.circular(AppColors.isSoft(context) ? 22 : 18).copyWith(bottomRight: const Radius.circular(6)),
              ),
              child: Text.rich(
                  TextSpan(children: [
                    if (entry.viaVoice)
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(Icons.mic, size: 14, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    TextSpan(text: entry.shown ?? entry.text),
                    if (app.isQueued(entry))
                      TextSpan(
                        text: tr('\n⏳ wartet auf die laufende Antwort'),
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                  ]),
                  style: Theme.of(context).textTheme.bodyLarge),
            ),
            if (entry.reaction != null)
              Positioned(
                left: -6,
                bottom: 0,
                child: Tooltip(
                  message: '${AppScope.of(context).settings.agentName} hat reagiert',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.of(context).border),
                    ),
                    child: Text(entry.reaction!, style: const TextStyle(fontSize: 15)),
                  ),
                ),
              ),
            ]),
            actions,
          ],
        ),
      ),
    );
  }
}

class _AssistantMessage extends StatelessWidget {
  const _AssistantMessage({required this.entry, required this.live, required this.index});
  final int index;
  final ChatEntry entry;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (entry.team == null && !(entry.skill ?? '').startsWith('Team ')) return _content(context, null);
    // Team-Antwort: zwischen Antwort und Team umschalten, auch während es läuft
    return ListenableBuilder(
      listenable: Listenable.merge([teamTabTick, app.teamBoard]),
      builder: (context, _) => _content(context, teamRunOf(app, app.current, entry)),
    );
  }

  Widget _content(BuildContext context, ({AgentTeam? team, TeamRun run})? team) {
    final onTeam = team != null && showsTeam(entry, live: live);
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final waiting = live && entry.text.isEmpty && entry.steps.isEmpty;
    final cleaned = entry.text.contains("channel|>") || RegExp(r"<(think|thinking|reasoning|thought|analysis)>").hasMatch(entry.text) ? cleanModelText(entry.text) : entry.text;
    final shaped = !live && entry.view != null && entry.view != OutputView.text;
    final companion = AppScope.of(context).current?.id != AppController.feedId && AppScope.of(context).roundLayout(AppScope.of(context).current);
    // Klassische Ansicht: statt der Antwort nur das Team
    if (onTeam && !companion) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TeamTabs(entry: entry, run: team.run, live: live),
          TeamRunView(run: team.run, team: team.team),
        ]),
      );
    }
    final inner = Padding(
      padding: EdgeInsets.only(top: companion ? 0 : 8, bottom: companion ? 0 : 8, right: companion ? 0 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (team != null && !companion) TeamTabs(entry: entry, run: team.run, live: live),
          // Denkschritte nur auf Wunsch: Einstellung „immer zeigen“ oder an dieser Antwort eingeblendet
          if (entry.steps.isNotEmpty && entry.report == null && !companion)
            ValueListenableBuilder<int>(
              valueListenable: _stepsRevealTick,
              builder: (context, _, __) => AppScope.of(context).settings.showSteps || (_stepsRevealed[entry] ?? false)
                  ? _ThoughtLog(steps: entry.steps, live: false, expanded: _stepsRevealed[entry] ?? false)
                  : const SizedBox.shrink(),
            ),
          // Web-Job: Fortschritt live (läuft unabhängig vom Chat weiter)
          if ((entry.originId ?? '').startsWith('job:'))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Panel(padding: const EdgeInsets.fromLTRB(12, 10, 8, 4), child: JobPanel(jobId: entry.originId!.substring(4))),
            ),
          if (entry.changes != null && entry.changes!.isNotEmpty && !live) _ChangesCard(entry: entry),
          if (entry.apps != null && entry.apps!.isNotEmpty) _MiniAppsCard(entry: entry),
          if (entry.weather != null)
            WeatherCard(
              key: ValueKey('w-${entry.weather!['fetched'] ?? entry.time.toIso8601String()}'),
              data: entry.weather!,
              fetchedAt: entry.time,
              // nur die jüngste Antwort im Chat frischt sich von selbst auf (ältere bleiben als Verlauf stehen)
              onRefresh: !live && index == (AppScope.of(context).current?.entries.length ?? 0) - 1 && ((entry.weather!['day'] as num?) ?? 0) == 0
                  ? () => AppScope.read(context).refreshWeatherEntry(entry)
                  : null,
            ),
          // Modellwechsel sichtbar: „Weiter mit … – Grund“
          if (entry.switchNote != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 2),
              child: Row(children: [
                Icon(Icons.swap_horiz, size: 14, color: AppColors.of(context).faint),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(entry.switchNote!,
                      style: TextStyle(fontSize: 12, color: AppColors.of(context).faint, fontStyle: FontStyle.italic)),
                ),
              ]),
            ),
          if (entry.text.isNotEmpty && shaped)
            AnswerBody(
              entry: entry,
              text: cleaned,
              networkImages: AppScope.of(context).current?.internetAllowed ?? false,
              loadImages: !(AppScope.of(context).current?.internetOff ?? false),
            )
          else if (entry.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              // Links erst zeigen, wenn sie geprüft sind
              child: MarkdownLite(live ? draftText(cleaned, looked: entry.steps.any((s) => (s.tool ?? '').isNotEmpty)) : cleaned, selectable: false, networkImages: AppScope.of(context).current?.internetAllowed ?? false),
            ),
          if (entry.report != null && entry.report!.isNotEmpty) _RunReport(rows: entry.report!),
          for (var i = 0; i < entry.actions.length; i++) ActionCard(entry: entry, index: i),
          // Team: Fachrolle und Urteil der Kontrolle; offene Hinweise gleich sichtbar (vor dem Freigeben)
          if (!live && (entry.crew != null || entry.review != null))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: CrewBadge(
                  entry: entry,
                  onTap: entry.review?['fixed'] == true ? () => _showReview(context, entry.review!) : null,
                ),
              ),
            ),
          if (!live && entry.review != null && entry.review!['ok'] != true && entry.review!['fixed'] != true) ReviewNotes(review: entry.review!),
          if (!live && entry.facts != null)
            FactBadge(
              facts: entry.facts!,
              onCheck: index == (AppScope.of(context).current?.entries.length ?? 0) - 1 && !AppScope.of(context).running && !(AppScope.of(context).current?.internetOff ?? false)
                  ? () => AppScope.read(context).recheckLast()
                  : null,
            ),
          // Gesammelte Rückfragen: gleich hier beantworten, alles auf einmal
          if (!live && index == (AppScope.of(context).current?.entries.length ?? 0) - 1)
            if (bundledQuestions(cleaned) case final qs when qs.isNotEmpty) _QuestionsForm(key: ValueKey('q-${entry.time.microsecondsSinceEpoch}'), questions: qs),
          if (entry.cards.isNotEmpty && !(shaped && (entry.view == OutputView.cards || entry.view == OutputView.table)))
            ResultCarousel(
              cards: entry.cards,
              loadImages: !(AppScope.of(context).current?.internetOff ?? false),
              onMore: () => AppScope.read(context).pendingInput.value = tr('Such bitte weitere Ergebnisse dazu.'),
            ),
          if (entry.error != null)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                border: AppColors.isSoft(context) ? null : Border.all(color: scheme.error.withValues(alpha: 0.35)),
                borderRadius: BorderRadius.circular(AppColors.isSoft(context) ? 22 : 12),
              ),
              child: Row(children: [
                Icon(Icons.error_outline, color: scheme.error, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(entry.error!, style: TextStyle(color: scheme.onErrorContainer))),
              ]),
            ),
          if (entry.files.isNotEmpty) FileGallery(entry.files),
          if (!live && entry.files.any(isImageFile)) _ImageVersionStrip(entry: entry),
          if (!live && entry.sources.isNotEmpty) _Sources(entry.sources),
          if (!live && entry.text.isNotEmpty && entry.error == null && index == (AppScope.of(context).current?.entries.length ?? 0) - 1)
            _FollowUps(entry: entry),
          if (!live &&
              entry.cloudOffer &&
              (entry.via == null || entry.via!.startsWith('Lokal')) &&
              AppScope.of(context).escalationProvider(AppScope.of(context).current) != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: AppScope.of(context).running ? null : () => AppScope.read(context).answerWithCloud(index),
                  icon: Icon(Icons.cloud_upload_outlined, size: 18, color: AppColors.of(context).blue),
                  label: Text('Mit ${AppScope.of(context).escalationProvider(AppScope.of(context).current)!.name} beantworten'),
                ),
              ),
            ),
          if (!live && (entry.text.isNotEmpty || entry.tokensPerSecond != null || entry.error != null))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Chips und Zeiten brechen auf schmalen Handys um, statt die Zeile zu sprengen
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (entry.skill != null) ...[
                          StatusChip('Skill: ${entry.skill}', color: AppColors.of(context).amber, icon: Icons.auto_awesome, dense: true),
                        ],
                        if (entry.via != null) ...[
                          StatusChip(entry.via!.startsWith('Lokal') ? entry.via!.substring(8) : entry.via!.split(' · ').take(2).join(' · '),
                              color: entry.via!.startsWith('Cloud')
                                  ? AppColors.of(context).blue
                                  : (entry.via!.startsWith('Lokal') ? AppColors.of(context).mint : AppColors.of(context).violet),
                              icon:
                                  entry.via!.startsWith('Cloud') ? Icons.cloud_outlined : (entry.via!.startsWith('Lokal') ? Icons.memory : Icons.dns_outlined),
                              dense: true),
                        ],
                        if (entry.durationMs != null || entry.tokensPerSecond != null)
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            if (entry.truncated) Text(tr('gekürzt · '), style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                            if (entry.durationMs != null) ...[
                              Icon(Icons.timer_outlined, size: 13, color: scheme.onSurfaceVariant),
                              const SizedBox(width: 3),
                              Text(formatDuration(entry.durationMs!), style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                              if (entry.tokensPerSecond != null) Text(' · ', style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                            ],
                            if (entry.tokensPerSecond != null)
                              Text('${entry.tokensPerSecond!.toStringAsFixed(1)} Tokens/s', style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                          ]),
                      ],
                    ),
                  ),
                  if (entry.text.isNotEmpty || entry.error != null) ...[
                    IconButton(
                      tooltip: tr('Gute Antwort'),
                      visualDensity: VisualDensity.compact,
                      iconSize: 16,
                      icon: Icon(entry.rating == 1 ? Icons.thumb_up : Icons.thumb_up_outlined, color: entry.rating == 1 ? scheme.primary : null),
                      onPressed: () => _rate(context, entry, 1),
                    ),
                    IconButton(
                      tooltip: tr('Schlechte Antwort'),
                      visualDensity: VisualDensity.compact,
                      iconSize: 16,
                      icon: Icon(entry.rating == -1 ? Icons.thumb_down : Icons.thumb_down_outlined, color: entry.rating == -1 ? scheme.error : null),
                      onPressed: () => _rate(context, entry, -1),
                    ),
                  ],
                  IconButton(
                    tooltip: tr('Neu generieren'),
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    icon: const Icon(Icons.refresh),
                    onPressed: AppScope.of(context).running ? null : () => AppScope.read(context).regenerate(index),
                  ),
                  if (entry.text.isNotEmpty) _SpeakButton(entry: entry),
                  if (entry.text.isNotEmpty)
                    PopupMenuButton<String>(
                      tooltip: tr('Mehr'),
                      iconSize: 16,
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.more_horiz),
                      onSelected: (v) {
                        if (v == 'copy') {
                          Clipboard.setData(ClipboardData(text: entry.text));
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Kopiert')), duration: Duration(seconds: 1)));
                        } else if (v == 'steps') {
                          _stepsRevealed[entry] = !(_stepsRevealed[entry] ?? false);
                          _stepsRevealTick.value++;
                        } else if (v == 'skill') {
                          _saveAsSkill(context, index);
                        } else if (v.startsWith('view:')) {
                          AppScope.read(context).reshapeAnswer(index, v.substring(5));
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'copy', child: ListTile(dense: true, leading: Icon(Icons.copy, size: 20), title: Text(tr('Antwort kopieren')))),
                        if (entry.steps.isNotEmpty && entry.report == null)
                          PopupMenuItem(
                              value: 'steps',
                              child: ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.account_tree_outlined, size: 20),
                                  title: Text((_stepsRevealed[entry] ?? false) ? tr('Denkschritte ausblenden') : tr('Denkschritte zeigen')))),
                        PopupMenuItem(
                            value: 'skill', child: ListTile(dense: true, leading: Icon(Icons.auto_awesome, size: 20), title: Text(tr('Als Skill speichern')))),
                        const PopupMenuDivider(),
                        for (final v in const [
                          OutputView.text,
                          OutputView.cards,
                          OutputView.table,
                          OutputView.list,
                          OutputView.steps,
                          OutputView.excel,
                          OutputView.word
                        ])
                          PopupMenuItem(
                            value: 'view:$v',
                            enabled: !(entry.view == v || (v == OutputView.text && entry.view == null)),
                            child: ListTile(
                                dense: true,
                                leading: Icon(outputViewIcon(v), size: 20),
                                title: Text(OutputView.isFile(v) ? 'Als ${OutputView.labels[v]}-Datei' : 'Als ${OutputView.labels[v]} zeigen')),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          if (!live && (entry.text.isNotEmpty || entry.files.isNotEmpty) && entry.error == null) AiNotice(images: entry.files.any(isImageFile)),
        ],
      ),
    );
    if (!companion) return inner;

    // Design „Begleiter“: Belvin sagt, was es tut – darunter der Weg – am Ende bleibt das Ergebnis als Karte
    final c = AppColors.of(context);
    final hasWay = entry.steps.isNotEmpty && entry.report == null;
    final pending = entry.actions.any(actionWaits);
    final hasBody = entry.text.isNotEmpty ||
        entry.error != null ||
        entry.actions.isNotEmpty ||
        entry.cards.isNotEmpty ||
        entry.files.isNotEmpty ||
        entry.weather != null ||
        (entry.report?.isNotEmpty ?? false) ||
        (entry.originId ?? '').startsWith('job:');
    final isLastEntry = index == (AppScope.of(context).current?.entries.length ?? 0) - 1;
    final (Color tone, String kicker) = entry.error != null
        ? (c.red, tr('Hinweis'))
        : pending || (!live && isLastEntry && cleaned.trimRight().endsWith('?'))
            ? (c.amber, tr('Braucht dich'))
            : live
                ? (c.mint, tr('Schreibt'))
                : (c.mint, tr('Ergebnis'));
    final say = live ? sayLine(entry) : '';
    // Handy: Die Antwort steht frei auf dem Grund. Nur was dich braucht, bekommt eine Zeile oder eine Karte.
    final soft = AppColors.isSoft(context);
    final showKicker = !soft || (tone != c.mint && !pending);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (say.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topLeft, children: [...prev, if (cur != null) cur]),
              child: Text(say, key: ValueKey(say), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w500, height: 1.35, letterSpacing: -0.2, color: scheme.onSurface)),
            ),
          ),
        if (team != null) TeamTabs(entry: entry, run: team.run, live: live),
        // das Team-Rad behält sein gewohntes Aussehen
        if (onTeam) KeepLook(child: TeamRunView(run: team.run, team: team.team)),
        if (hasWay && live && team == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: c.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                StepPath(
                  steps: [for (final st in entry.steps.length > 4 ? entry.steps.sublist(entry.steps.length - 4) : entry.steps) TodayPanel.stepName(st.tool)],
                  tone: c.mint,
                  figureSeat: true,
                ),
                if (stepDetail(entry.steps.last).isNotEmpty)
                  Text('${tr('Schritt')} ${entry.steps.length} · ${stepDetail(entry.steps.last)}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.muted)),
              ]),
            ),
          ),
        if (hasWay && !live && !onTeam)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ValueListenableBuilder<int>(
              valueListenable: _stepsRevealTick,
              builder: (context, _, __) {
                final open = _stepsRevealed[entry] ?? false;
                final pages = {for (final st in entry.steps) if (st.args?['url'] is String) Uri.tryParse(st.args!['url'] as String)?.host ?? ''}..remove('');
                return Material(
                  color: scheme.surface,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: c.border)),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      _stepsRevealed[entry] = !open;
                      _stepsRevealTick.value++;
                    },
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(children: [
                          Icon(Icons.route_outlined, size: 16, color: c.mint),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              [
                                '${entry.steps.length} ${entry.steps.length == 1 ? tr('Schritt') : tr('Schritte')}',
                                if (pages.isNotEmpty) '${pages.length} ${pages.length == 1 ? tr('Seite') : tr('Seiten')}',
                                if (entry.durationMs != null) formatDuration(entry.durationMs!),
                              ].join(' · '),
                              style: TextStyle(fontSize: 13, color: c.muted),
                            ),
                          ),
                          Text(open ? tr('Weg ausblenden') : tr('Weg zeigen'), style: TextStyle(fontSize: 12.5, color: c.faint)),
                          Icon(open ? Icons.expand_less : Icons.chevron_right, size: 18, color: c.faint),
                        ]),
                      ),
                      if (open) Padding(padding: const EdgeInsets.fromLTRB(0, 0, 0, 4), child: StepWay(steps: entry.steps, tone: c.mint, done: true, bare: true)),
                    ]),
                  ),
                );
              },
            ),
          ),
        if (hasBody && !onTeam)
          Appear(
            child: Container(
              padding: soft ? const EdgeInsets.symmetric(horizontal: 4) : const EdgeInsets.fromLTRB(16, 13, 14, 8),
              decoration: soft ? null : BoxDecoration(
                color: tone == c.mint ? scheme.surface : Color.alphaBlend(tone.withValues(alpha: 0.08), scheme.surface),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: tone.withValues(alpha: tone == c.mint ? 0.55 : 1)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (showKicker) Row(children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: tone, shape: BoxShape.circle)),
                  const SizedBox(width: 7),
                  Text(soft ? kicker : kicker.toUpperCase(),
                      style: TextStyle(fontSize: soft ? 13 : 11, fontWeight: soft ? FontWeight.w500 : FontWeight.w700, letterSpacing: soft ? 0 : 0.7, color: tone)),
                ]),
                inner,
              ]),
            ),
          ),
      ]),
    );
  }
}

void _showReview(BuildContext context, Map<String, dynamic> review) => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.verified_outlined),
        title: Text(tr('Kontrolle')),
        content: ReviewNotes(review: review),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Schließen')))],
      ),
    );

/// Gesammelte Rückfragen als Formular: je Frage ein Feld (Vorschlag als Hinweis), ein Knopf schickt alles zusammen.
class _QuestionsForm extends StatefulWidget {
  const _QuestionsForm({super.key, required this.questions});
  final List<(String, String)> questions;

  @override
  State<_QuestionsForm> createState() => _QuestionsFormState();
}

class _QuestionsFormState extends State<_QuestionsForm> {
  late final _ctl = [for (final _ in widget.questions) TextEditingController()];

  @override
  void dispose() {
    for (final c in _ctl) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: c.amber.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.amber.withValues(alpha: 0.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.quiz_outlined, size: 16, color: c.amber),
          const SizedBox(width: 6),
          Expanded(
            child: Text(tr('Rückfragen – alles auf einmal beantworten'),
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.amber)),
          ),
        ]),
        for (var i = 0; i < widget.questions.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: _ctl[i],
              minLines: 1,
              maxLines: 3,
              decoration: InputDecoration(
                isDense: true,
                labelText: widget.questions[i].$1,
                hintText: widget.questions[i].$2.isEmpty ? tr('leer lassen = Belvin entscheidet') : widget.questions[i].$2,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            icon: const Icon(Icons.send, size: 18),
            label: Text(tr('Antworten')),
            onPressed: () {
              final app = AppScope.read(context);
              if (app.running) return;
              app.send(answerQuestions(widget.questions, [for (final c in _ctl) c.text]));
            },
          ),
        ),
      ]),
    );
  }
}

class _Sources extends StatelessWidget {
  const _Sources(this.sources);
  final List<SourceRef> sources;

  static String _fit(String s) => s.length <= 48 ? s : '${s.substring(0, 26)}…${s.substring(s.length - 20)}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    IconData icon(String k) => switch (k) {
          'web' => Icons.public,
          'doc' => Icons.description_outlined,
          'tool' => Icons.calculate_outlined,
          _ => Icons.memory,
        };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(tr('Quellen'), style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
          for (final r in sources)
            Tooltip(
              message: r.hint,
              child: ActionChip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                avatar: Icon(icon(r.kind), size: 14),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  // Adressen in der Mitte kürzen: Anfang (Seite) und Ende (genaue Unterseite) bleiben lesbar
                  child: Text(_fit(r.display), overflow: TextOverflow.ellipsis, style: t.labelSmall),
                ),
                backgroundColor: r.kind == 'web' ? AppColors.of(context).blueSoft : null,
                side: r.kind == 'web' ? BorderSide(color: AppColors.of(context).blue.withValues(alpha: 0.3)) : null,
                onPressed: r.url == null
                    ? null
                    : () {
                        if (r.kind == 'web' && r.url!.startsWith('http')) {
                          NativeFiles.openUrl(r.url!);
                          return;
                        }
                        Clipboard.setData(ClipboardData(text: r.url!));
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('Adresse kopiert')}: ${r.url}'), duration: const Duration(seconds: 2)));
                      },
              ),
            ),
        ],
      ),
    );
  }
}

class _SpeakButton extends StatelessWidget {
  const _SpeakButton({required this.entry});
  final ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ValueListenableBuilder<Object?>(
      valueListenable: app.voice.speakingKey,
      builder: (context, key, _) {
        final speaking = identical(key, entry);
        return IconButton(
          tooltip: speaking ? tr('Vorlesen stoppen') : tr('Vorlesen'),
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          icon: Icon(speaking ? Icons.stop_circle_outlined : Icons.volume_up_outlined),
          onPressed: () async {
            if (speaking) {
              await app.voice.stopSpeaking();
              return;
            }
            final messenger = ScaffoldMessenger.of(context);
            try {
              await app.speakText(entry.text, key: entry);
            } catch (e) {
              messenger.showSnackBar(SnackBar(content: Text('$e')));
            }
          },
        );
      },
    );
  }
}

/// Bericht eines Begleiten-Laufs: Kurzfassung in der Kopfzeile, aufgeklappt jeder Schritt mit Begründung und Ergebnis.
/// Nur für Bilder/Tests: Bericht gleich aufgeklappt zeigen.
bool runReportExpanded = false;

class _RunReport extends StatelessWidget {
  const _RunReport({required this.rows});
  final List<Map<String, String>> rows;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final steps = rows.where((r) => r['art'] != 'du').length;
    final choices = rows.where((r) => r['art'] == 'wahl').length;
    final yours = rows.where((r) => r['art'] == 'du').length;
    final errors = rows.where((r) => r['art'] == 'fehler').length;
    (IconData, Color) look(String? art) => switch (art) {
          'du' => (Icons.person_outline, c.amber),
          'wahl' => (Icons.touch_app_outlined, c.mint),
          'fehler' => (Icons.error_outline, c.red),
          _ => (Icons.arrow_forward, c.muted),
        };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Card(
        color: c.panel,
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: ValueKey(runReportExpanded),
            initiallyExpanded: runReportExpanded,
            dense: true,
            tilePadding: const EdgeInsets.symmetric(horizontal: 12),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            leading: Icon(Icons.fact_check_outlined, color: Theme.of(context).colorScheme.primary, size: 20),
            title: Text(tr('Bericht: was Belvin getan und entschieden hat'), style: t.bodyMedium),
            subtitle: Text(
                '$steps ${tr('Schritte')} · $choices ${tr('selbst gewählt')} · $yours ${tr('mit dir abgestimmt')}${errors > 0 ? ' · $errors ${tr('ohne Erfolg')}' : ''}',
                style: t.bodySmall?.copyWith(color: c.muted)),
            children: [
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(look(r['art']).$1, size: 18, color: look(r['art']).$2),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${(r['n'] ?? '').isEmpty ? '' : '${r['n']}. '}${r['was'] ?? ''}', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                        if ((r['warum'] ?? '').isNotEmpty)
                          Text(r['art'] == 'du' ? r['warum']! : '${tr('Warum')}: ${r['warum']}', style: t.bodySmall?.copyWith(color: c.muted)),
                        if ((r['ergebnis'] ?? '').isNotEmpty)
                          Text('→ ${r['ergebnis']}', style: t.bodySmall?.copyWith(color: r['art'] == 'fehler' ? c.red : null)),
                      ]),
                    ),
                  ]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Antworten, deren Denkschritte gerade auf Wunsch eingeblendet sind (nur für diese Sitzung).
final _stepsRevealed = Expando<bool>();
final _stepsRevealTick = ValueNotifier<int>(0);

/// Aufklappbares Protokoll der Denkschritte (Thought → Action → Observation).
class _ThoughtLog extends StatelessWidget {
  const _ThoughtLog({required this.steps, required this.live, this.expanded = false});
  final List<StepLog> steps;
  final bool live;

  /// Auf Wunsch eingeblendet: gleich aufgeklappt zeigen.
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final tools = steps.where((s) => s.tool != null).length;
    return Card(
      color: AppColors.of(context).panel,
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          // eingeklappt; auf Wunsch eingeblendet gleich offen
          key: ValueKey(expanded),
          initiallyExpanded: expanded,
          maintainState: true,
          dense: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: live
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(Icons.account_tree_outlined, color: scheme.primary, size: 20),
          title: Text(
            live ? 'Denkt nach … Schritt ${steps.length}' : 'Denkschritte: ${steps.length} · $tools Tool-Aufruf${tools == 1 ? '' : 'e'}',
            style: t.bodyMedium,
          ),
          children: [
            for (final s in steps) _StepTile(step: s),
          ],
        ),
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.step});
  final StepLog step;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final mono = TextStyle(
      fontFamily: Ui.mono,
      fontFamilyFallback: const ['Menlo', 'Courier'],
      fontSize: 11.5,
      color: scheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: scheme.secondaryContainer,
            child: Text('${step.step}', style: t.labelSmall),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (step.thought.isNotEmpty) Text(step.thought, style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                if (step.tool != null) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      Chip(
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        avatar: const Icon(Icons.build_outlined, size: 14),
                        label: Text(step.tool!, style: t.labelSmall),
                      ),
                      if (step.args != null && step.args!.isNotEmpty) Text(_shortArgs(step.args!), style: mono),
                    ],
                  ),
                ],
                if (step.observation != null)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.all(8),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: step.isError ? scheme.errorContainer.withValues(alpha: 0.5) : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      step.observation!.length > 600 ? '${step.observation!.substring(0, 600)} …' : step.observation!,
                      style: mono,
                    ),
                  ),
                if (step.durationMs > 0) Text('${step.durationMs} ms', style: t.labelSmall?.copyWith(color: scheme.outline)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _shortArgs(Map<String, dynamic> a) {
    final s = jsonEncode(a);
    return s.length > 160 ? '${s.substring(0, 160)}…' : s;
  }
}

// --------------------------------------------------------------------- Eingabe

class _MicButton extends StatelessWidget {
  const _MicButton({required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<VoicePhase>(
      valueListenable: app.voice.phase,
      builder: (context, phase, _) {
        if (phase == VoicePhase.transcribing) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
          );
        }
        if (phase == VoicePhase.recording) {
          return ValueListenableBuilder<double>(
            valueListenable: app.voice.level,
            builder: (context, level, _) => Stack(
              alignment: Alignment.center,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 30 + level * 18,
                  height: 30 + level * 18,
                  decoration: BoxDecoration(color: scheme.error.withValues(alpha: 0.18), shape: BoxShape.circle),
                ),
                IconButton(
                  tooltip: tr('Aufnahme beenden'),
                  icon: Icon(Icons.stop_circle, color: scheme.error),
                  onPressed: onTap,
                ),
                Positioned(
                  bottom: 0,
                  child: ValueListenableBuilder<int>(
                    valueListenable: app.voice.recordSeconds,
                    builder: (context, s, _) => Text('0:${s.toString().padLeft(2, '0')}', style: Theme.of(context).textTheme.labelSmall),
                  ),
                ),
              ],
            ),
          );
        }
        return IconButton(
          tooltip: tr('Spracheingabe (Whisper)'),
          icon: const Icon(Icons.mic_none),
          onPressed: onTap,
        );
      },
    );
  }
}

class _InputBar extends StatefulWidget {
  const _InputBar({super.key, required this.onSent});
  final VoidCallback onSent;

  @override
  State<_InputBar> createState() => _InputBarState();
}

class _InputBarState extends State<_InputBar> {
  final _ctrl = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);
  ValueNotifier<String?>? _pending;
  String _lastHint = '';

  // Design „Begleiter“ am Handy: Solange nichts getippt wird, ist die Eingabe eine schmale Leiste.
  bool _open = false;

  void _afterSend() {
    _open = false;
    _into = null;
    widget.onSent();
  }

  // Dashboard: neue Sache, außer du wählst „Weiter in …“ (true)
  bool? _into;

  /// Die Sache, an der man vom Startbild aus weitermachen könnte (die zuletzt bewegte, nicht privat).
  Conversation? _lastSache(AppController app) {
    // Ein neuer Chat bleibt ein neuer Chat: „Weiter in …“ gibt es nur auf dem Dashboard
    if (!app.atDashboard) return null;
    if (app.settings.uiStyle != 'begleiter') return null;
    final cur = app.current;
    if (cur != null && (cur.entries.isNotEmpty || cur.private || cur.id == AppController.feedId)) return null; // man ist schon in einer Sache
    Conversation? best;
    for (final c in app.conversations) {
      if (c.private || c.entries.isEmpty || c.id == AppController.feedId || AppController.isRoutineChat(c)) continue;
      if (best == null || c.updated.isAfter(best.updated)) best = c;
    }
    return best;
  }

  /// Ein Feld für alles: Beim Tippen auf dem Startbild erscheinen passende frühere Sachen und Skills.
  /// Antippen = dort weitermachen bzw. Skill einsetzen; Senden = neue Sache.
  Widget _matches(BuildContext context, AppController app) {
    final q = _ctrl.text.trim().toLowerCase();
    if (q.length < 2 || q.startsWith('/')) return const SizedBox.shrink();
    final (convs, skills) = startMatches(
      q,
      [for (final c in app.conversations) if (!c.private && c.entries.isNotEmpty && c.id != AppController.feedId && !AppController.isRoutineChat(c)) c],
      app.skills.enabled,
    );
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    Widget row(IconData icon, String title, String trail, VoidCallback onTap) => InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(children: [
              Icon(icon, size: 17, color: c.muted),
              const SizedBox(width: 12),
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: scheme.onSurface))),
              if (trail.isNotEmpty) Text(trail, style: TextStyle(fontSize: 12, color: c.muted)),
            ]),
          ),
        );
    final rows = <Widget>[
      for (final x in convs)
        row(Icons.subdirectory_arrow_right, tr(x.title), TodayPanel.when(x.updated), () {
          _ctrl.clear();
          _afterSend();
          app.selectConversation(x);
        }),
      for (final s in skills)
        row(skillIcon(s.icon), s.name, '/${s.command}', () {
          final v = '/${s.command} ';
          _ctrl.value = TextEditingValue(text: v, selection: TextSelection.collapsed(offset: v.length));
        }),
      row(Icons.search, tr('Alle Sachen durchsuchen'), '', () {
        _ctrl.clear();
        _afterSend();
        ShellControls.openLeft?.call();
      }),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: c.border)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[if (i > 0) Divider(height: 1, color: c.border), rows[i]],
        ]),
      ),
    );
  }

  /// Zeile über dem Eingabefeld auf dem Startbild: „Neue Sache“ oder „Weiter in …“.
  Widget _target(BuildContext context, AppController app, Conversation last) {
    final c = AppColors.of(context);
    // Von selbst immer eine neue Sache; fortgesetzt wird nur, was du antippst
    final into = _into ?? false;
    Widget chip(String label, bool on, bool value, IconData icon) => Flexible(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            // „Weiter in …“ öffnet die Sache gleich (Getipptes bleibt im Feld); „Neue Sache“ wählt nur aus
            onTap: () {
              if (value) {
                setState(() => _into = null);
                AppScope.read(context).selectConversation(last);
              } else {
                setState(() => _into = false);
              }
            },
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: on ? c.mint.withValues(alpha: 0.18) : Colors.transparent,
                borderRadius: BorderRadius.circular(18),
                border: AppColors.isSoft(context) ? null : Border.all(color: on ? c.mint : c.border),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 15, color: on ? c.mint : c.muted),
                const SizedBox(width: 6),
                Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: on ? Theme.of(context).colorScheme.onSurface : c.muted))),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(children: [
        chip(tr('Neue Sache'), !into, false, Icons.add),
        const SizedBox(width: 8),
        chip('${tr('Weiter in')}: ${tr(last.title)}', into, true, Icons.subdirectory_arrow_right),
      ]),
    );
  }

  void _expand() {
    setState(() => _open = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  Timer? _hintCheck, _hintStep;

  /// Nur wenn wirklich nichts los ist: leeres Feld auf der Startseite, keine Arbeit, kein Mikrofon, keine Tour, kein Dialog.
  bool _hintFits(AppController app) =>
      app.settings.uiStyle == 'begleiter' &&
      app.settings.menuHint &&
      app.settings.junelsDock.isEmpty &&
      app.settings.tourVersion.isNotEmpty &&
      app.canChat &&
      !app.running &&
      !app.conversation.active &&
      app.voice.phase.value == VoicePhase.idle &&
      !JunelsSeat.away.value &&
      _ctrl.text.isEmpty &&
      // am Mac hat das leere Feld oft von selbst den Cursor – das ist noch kein Schreiben
      (!_focus.hasFocus || Platform.isMacOS) &&
      ShellControls.popup.value == 0 &&
      ShellControls.pages.value <= 1 &&
      tourRun.value == null &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      JunelsSeat.bar.currentContext != null;

  void _maybeHint() {
    if (!mounted || MenuHint.visible) return;
    final app = AppScope.read(context);
    if (!_hintFits(app)) return;
    final kind = menuHintDue(
        now: DateTime.now(), lastOpen: app.settings.menuOpenAt, lastShown: app.settings.menuHintAt, detour: MenuHint.detour != null, waiting: app.todoCount);
    if (kind == null) return;
    app.noteMenu();
    MenuHint.kind = kind;
    MenuHint.waiting = app.todoCount;
    MenuHint.phase.value = HintPhase.dots;
    _hintStep = Timer(const Duration(milliseconds: 750), () {
      if (!mounted || !MenuHint.visible) return;
      if (!_hintFits(app)) return _hintOff();
      MenuHint.phase.value = HintPhase.text;
      _hintStep = Timer(const Duration(milliseconds: 4200), () {
        MenuHint.detour = null;
        _hintOff();
      });
    });
  }

  void _hintOff() {
    _hintStep?.cancel();
    MenuHint.hide();
  }

  void _focusChanged() {
    if (!mounted) return;
    if (_focus.hasFocus) {
      if (!_open) setState(() => _open = true);
      return;
    }
    // Fokus weg und nichts getippt: wieder zur Leiste – aber nicht, solange ein Menü oder Dialog offen ist
    Future.delayed(const Duration(milliseconds: 300), () {
      if (!mounted || !_open || _focus.hasFocus || _ctrl.text.trim().isNotEmpty || ShellControls.popup.value > 0) return;
      setState(() => _open = false);
    });
  }

  Widget _dock(BuildContext context, AppController app) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final talk = app.status == EngineStatus.ready && !app.running;
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
          child: Container(
            height: 66,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: AppColors.isSoft(context) ? c.well : c.raised,
              borderRadius: BorderRadius.circular(33),
              border: AppColors.isSoft(context) ? null : Border.all(color: scheme.onSurface.withValues(alpha: 0.18)),
            ),
            child: Row(children: [
              // links: Belvin selbst – zeigt den Stand, Antippen öffnet das Schnellmenü
              JunelsButton(app: app, seat: true, tooltip: tr('Schnellmenü'), onTap: () => showQuickMenu(context)),
              const SizedBox(width: 2),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: _expand,
                  child: Container(
                    height: 48,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: ValueListenableBuilder<HintPhase>(
                      valueListenable: MenuHint.phase,
                      builder: (context, hint, child) => hint == HintPhase.none ? child! : MenuHintLine(phase: hint),
                      child: Text(app.canChat ? tr('Schreib oder sprich …') : (app.modelComing ? tr('Modell lädt … du kannst schon schreiben') : tr('Wähle ein Modell, um zu starten.')),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, color: c.muted)),
                    ),
                  ),
                ),
              ),
              // rechts: gleich sprechen
              IconButton(
                tooltip: tr('Gesprächsmodus'),
                style: IconButton.styleFrom(backgroundColor: c.mint, foregroundColor: scheme.onPrimary, fixedSize: const Size(48, 48)),
                icon: const Icon(Icons.graphic_eq),
                onPressed: talk
                    ? () => openConversation(context, inChat: app.current != null && app.current!.id != AppController.feedId && app.current!.entries.isNotEmpty)
                    : _expand,
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    ShellControls.openInput = _expand;
    // Komplexe Eingabe → passendes Modell schon beim Tippen vorbereiten
    _ctrl.addListener(() {
      if (_ctrl.text == _lastHint) return;
      _lastHint = _ctrl.text;
      if (mounted) AppScope.read(context).typingHint(_ctrl.text);
      _spellLater();
    });
    _focus.addListener(_focusChanged);
    _focus.addListener(_hintOff);
    _ctrl.addListener(_hintOff);
    ShellControls.popup.addListener(_hintOff);
    // Hinweis aufs Schnellmenü: kurz nach dem Start und dann ab und zu nachsehen, ob einer fällig ist
    if (!WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      _hintCheck = Timer.periodic(const Duration(seconds: 12), (_) => _maybeHint());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final p = AppScope.read(context).pendingInput;
    if (!identical(p, _pending)) {
      _pending?.removeListener(_takePending);
      _pending = p..addListener(_takePending);
      WidgetsBinding.instance.addPostFrameCallback((_) => _takePending());
    }
  }

  /// Text aus „Teilen an Belvin“ ins Eingabefeld übernehmen.
  void _takePending() {
    final t = _pending?.value;
    if (t == null || !mounted) return;
    _pending!.value = null;
    final existing = _ctrl.text.trim();
    _ctrl.text = existing.isEmpty ? t : '$existing\n$t';
    _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
    _expand();
  }

  Future<void> _photo() async {
    final app = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await app.deviceBridge.takePhoto();
      if (path == null) return;
      final err = await app.addAttachment(path, path.split('/').last);
      if (err != null) messenger.showSnackBar(SnackBar(content: Text(err)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Kamera: $e')));
    }
  }

  void _useSuggestion(String text) {
    _ctrl.text = text;
    _ctrl.selection = TextSelection.collapsed(offset: text.length);
    _expand();
  }

  // ---- Tippfehler: beim Tippen prüfen (kurz nach der letzten Taste), beim Senden korrigieren
  List<Typo> _typos = const [];
  Timer? _spellTimer;

  String get _spellLang => isEnglish ? 'en' : 'de';

  void _spellLater() {
    _spellTimer?.cancel();
    final app = AppScope.read(context);
    if (!app.settings.autoFixTypos) {
      if (_typos.isNotEmpty) setState(() => _typos = const []);
      return;
    }
    _spellTimer = Timer(const Duration(milliseconds: 650), () async {
      final text = _ctrl.text;
      final t = await findTypos(text, lang: _spellLang, ignore: app.settings.spellIgnore.toSet());
      if (!mounted || _ctrl.text != text) return;
      setState(() => _typos = t);
    });
  }

  void _fixOne(Typo t) {
    final fixed = applyTypos(_ctrl.text, [t]);
    _ctrl.value = TextEditingValue(text: fixed, selection: TextSelection.collapsed(offset: fixed.length));
    setState(() => _typos = [for (final x in _typos) if (x != t) x]);
  }

  Future<void> _ignoreWord(Typo t) async {
    final app = AppScope.read(context);
    app.settings.spellIgnore = {...app.settings.spellIgnore, t.word.toLowerCase()}.toList();
    await app.saveSettingsNow();
    setState(() => _typos = [for (final x in _typos) if (x.word != t.word) x]);
  }

  Widget _typoBar(AppColors c) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 2),
        child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Icon(Icons.spellcheck, size: 15, color: c.amber),
          for (final t in _typos.take(5))
            InputChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: Text('${t.word} → ${t.fix}', style: const TextStyle(fontSize: 12)),
              onPressed: () => _fixOne(t),
              deleteIcon: const Icon(Icons.close, size: 14),
              deleteButtonTooltipMessage: tr('Wort behalten (nie korrigieren)'),
              onDeleted: () => _ignoreWord(t),
            ),
          Text(tr('wird beim Senden korrigiert'), style: TextStyle(fontSize: 11, color: c.faint)),
        ]),
      );

  @override
  void dispose() {
    _hintCheck?.cancel();
    _hintStep?.cancel();
    ShellControls.popup.removeListener(_hintOff);
    _spellTimer?.cancel();
    _pending?.removeListener(_takePending);
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  // Enter sendet, Shift+Enter = neue Zeile (Hardware-Tastatur auf Mac/iPad).
  // Android ausgenommen: manche Bildschirmtastaturen senden Enter als Tastenereignis.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if ((Platform.isMacOS || Platform.isIOS) && e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.enter && !HardwareKeyboard.instance.isShiftPressed) {
      _send();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _send() async {
    final app = AppScope.read(context);
    if (!app.canChat && !app.modelComing) return;
    var text = _ctrl.text.trim();
    if (text.isEmpty) return;
    // Tippfehler vor dem Senden korrigieren – nicht mit Fehlern rausschicken
    if (app.settings.autoFixTypos) {
      _spellTimer?.cancel();
      final typos = await findTypos(text, lang: _spellLang, ignore: app.settings.spellIgnore.toSet());
      if (!mounted) return;
      if (typos.isNotEmpty) {
        text = applyTypos(text, typos);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 3),
          content: Text('${tr('Korrigiert')}: ${typos.take(4).join(', ')}'),
        ));
      }
      _typos = const [];
    }
    // Modell lädt noch: Nachricht wartet und geht raus, sobald es bereit ist
    if (!app.canChat) {
      _ctrl.clear();
      // Timer, Uhrzeit, Wetter …: geht ohne Modell, also gleich
      if (app.canInstant(text)) {
        _afterSend();
        if (await app.sendInstant(text)) return;
        app.queueSend(text);
        return;
      }
      app.queueSend(text);
      _afterSend();
      return;
    }
    // Läuft gerade eine Antwort hier, geht der Text als Kommentar an den Agenten
    if (app.runningHere && app.attachments.isNotEmpty) return;
    _ctrl.clear();
    // Startbild: je nach Wahl an der letzten Sache weitermachen statt eine neue zu beginnen
    final last = _lastSache(app);
    if (last != null && (_into ?? false)) app.selectConversation(last);
    app.send(text);
    _afterSend();
  }

  Future<void> _toggleVoice() async {
    final app = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final v = app.voice;
    if (v.phase.value == VoicePhase.recording) {
      try {
        final text = await app.finishVoiceInput();
        if (text.trim().isEmpty) {
          messenger.showSnackBar(SnackBar(content: Text(tr('Nichts verstanden – bitte nochmal.'))));
          return;
        }
        final existing = _ctrl.text.trim();
        _ctrl.text = existing.isEmpty ? text.trim() : '$existing ${text.trim()}';
        _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
        if (app.settings.sendAfterVoice) _send();
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text('$e')));
      }
      return;
    }
    if (v.phase.value != VoicePhase.idle) return;
    if (app.sttModelPath == null) {
      messenger.showSnackBar(SnackBar(
        content: Text(tr('Für Spracheingabe zuerst ein Whisper-Modell laden.')),
        action: SnackBarAction(label: tr('Systemcheck'), onPressed: () => openSystemCheck(context)),
      ));
      return;
    }
    try {
      await v.startRecording();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _attach() async {
    final app = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final res = await FilePicker.platform.pickFiles(allowMultiple: true, type: FileType.any);
    if (res == null) return;
    var image = false;
    for (final f in res.files) {
      if (f.path == null) continue;
      final err = await app.addAttachment(f.path!, f.name);
      if (err != null) messenger.showSnackBar(SnackBar(content: Text(err), duration: const Duration(seconds: 6)));
      if (err == null && isImageFile(f.name)) image = true;
    }
    if (image && !app.canSeeImages) {
      messenger.showSnackBar(SnackBar(
        content: Text(app.visionHint),
        duration: const Duration(seconds: 8),
        action: app.engine != null && app.modelSupportsVision
            ? SnackBarAction(
                label: tr('Laden'),
                onPressed: () {
                  final c = modelCatalog.where((e) => e.id == app.loadedModel?.catalogId).firstOrNull;
                  if (c != null) app.downloadVision(c);
                })
            : null,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    // Lädt das Modell noch, darf man schon tippen und senden – die Nachricht wartet
    final ready = app.canChat || app.modelComing;
    // Design „Begleiter“ am Handy: eingeklappt nur Kreis (sprechen), Text (tippen) und Plus
    if (app.settings.uiStyle == 'begleiter' &&
        MediaQuery.sizeOf(context).width < 900 &&
        !_open &&
        !_focus.hasFocus &&
        _ctrl.text.trim().isEmpty &&
        app.attachments.isEmpty &&
        !app.runningHere &&
        app.imageProgress == null &&
        app.voice.phase.value == VoicePhase.idle) {
      return _dock(context, app);
    }
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: Ui.chatWidth(context)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (app.imageProgress != null)
                    Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                        child: Row(children: [
                          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 10),
                          Expanded(child: Text(app.imageProgress!)),
                          TextButton(onPressed: app.cancelImage, child: Text(tr('Abbrechen'))),
                        ]),
                      ),
                    ),
                  // Startbild: neue Sache oder an der letzten weitermachen
                  if (_lastSache(app) != null) ValueListenableBuilder<TextEditingValue>(valueListenable: _ctrl, builder: (context, _, __) => _matches(context, app)),
                  if (_lastSache(app) case final last?) _target(context, app, last),
                  // Skills: „/“ tippen zeigt passende Skills
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _ctrl,
                    builder: (context, v, _) {
                      // „/“ am Anfang oder mitten im Satz (das Wort vor dem Cursor)
                      final before = v.selection.isValid ? v.text.substring(0, v.selection.baseOffset.clamp(0, v.text.length)) : v.text;
                      final m = RegExp(r'(?:^|\s)/([a-z0-9äöüß-]*)$', caseSensitive: false).firstMatch(before);
                      if (m == null) return const SizedBox.shrink();
                      final q = m.group(1)!.toLowerCase();
                      final hits = [
                        for (final s in app.skills.enabled)
                          if (s.command.startsWith(q) || s.name.toLowerCase().contains(q)) s
                      ];
                      if (hits.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: SizedBox(
                          height: 40,
                          child: ListView(scrollDirection: Axis.horizontal, children: [
                            for (final s in hits.take(12))
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ActionChip(
                                  avatar: Icon(skillIcon(s.icon), size: 16),
                                  label: Text('/${s.command} · ${s.name}'),
                                  onPressed: () {
                                    // nur das angefangene /wort ersetzen – der restliche Satz bleibt
                                    final start = before.length - m.group(1)!.length - 1;
                                    final t = '${v.text.substring(0, start)}/${s.command} ${v.text.substring(before.length).trimLeft()}';
                                    _ctrl.text = t;
                                    _ctrl.selection = TextSelection.collapsed(offset: start + s.command.length + 2);
                                    _focus.requestFocus();
                                  },
                                ),
                              ),
                          ]),
                        ),
                      );
                    },
                  ),
                  // Anhänge und Vorschläge in EINER wischbaren Zeile – sonst belegen sie den halben Bildschirm
                  if (app.attachments.isNotEmpty)
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _ctrl,
                      builder: (context, v, _) {
                        final suggest = app.attachments.any((a) => isImageFile(a.name)) && !app.running && v.text.trim().isEmpty;
                        String short(String n) => n.length > 22 ? '${n.substring(0, 12)}…${n.substring(n.length - 8)}' : n;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: SizedBox(
                            height: 40,
                            child: ListView(scrollDirection: Axis.horizontal, children: [
                              for (final a in app.attachments)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: InputChip(
                                    visualDensity: VisualDensity.compact,
                                    avatar: a.path != null && isImageFile(a.name)
                                        ? ClipRRect(
                                            borderRadius: BorderRadius.circular(4),
                                            child: Image.file(File(a.path!), width: 24, height: 24, fit: BoxFit.cover, cacheWidth: 64),
                                          )
                                        : Icon(a.name.toLowerCase().endsWith('.pdf') ? Icons.picture_as_pdf_outlined : Icons.description_outlined, size: 16),
                                    label: Text(short(a.name)),
                                    tooltip: a.name,
                                    onDeleted: app.runningHere ? null : () => app.removeAttachment(a),
                                  ),
                                ),
                              if (suggest) ...[
                                const VerticalDivider(width: 12, indent: 8, endIndent: 8),
                                for (final (label, text) in [
                                  (tr('Zusammenfassen'), tr('Was steht auf dem Bild? Fasse es kurz zusammen.')),
                                  (tr('Text abschreiben'), tr('Schreib den Text auf dem Bild vollständig ab.')),
                                  (tr('Termin anlegen'), tr('Lies Datum, Uhrzeit, Ort und Titel vom Bild und trag den Termin in meinen Kalender ein.')),
                                  (tr('Kassenbon'), tr('Lies den Kassenbon: Geschäft, Datum, Positionen und Gesamtbetrag als Tabelle.')),
                                ])
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      avatar: const Icon(Icons.auto_awesome, size: 16),
                                      label: Text(label),
                                      onPressed: () => _useSuggestion(text),
                                    ),
                                  ),
                              ],
                            ]),
                          ),
                        );
                      },
                    ),
                  // KI-Weiche, Internet und Schnellmenü direkt über der Eingabe
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(children: const [
                            AiModeMenu(),
                            SizedBox(width: 6),
                            InternetMenu(),
                            SizedBox(width: 6),
                            OutputViewMenu(),
                            SizedBox(width: 6),
                            ProfileChip(),
                          ]),
                        ),
                      ),
                      // Design „Begleiter“: Belvin sitzt immer links unten im Feld (am Mac steht das Schnellmenü als Leiste am Rand)
                      if (app.settings.uiStyle != 'begleiter') ...[
                        const SizedBox(width: 6),
                        PillIconButton(icon: Icons.apps_rounded, tooltip: tr('Schnellmenü'), onPressed: () => showQuickNav(context)),
                      ],
                    ]),
                  ),
                  LayoutBuilder(builder: (context, box) {
                    final tools = <Widget>[
                      // dieselbe Stelle wie in der eingeklappten Leiste: links unten
                      if (app.settings.uiStyle == 'begleiter')
                        JunelsButton(app: app, size: 42, seat: true, tooltip: tr('Schnellmenü'), onTap: () => showQuickMenu(context)),
                      if (Platform.isAndroid)
                        PopupMenuButton<String>(
                          tooltip: tr('Anhängen'),
                          icon: const Icon(Icons.attach_file),
                          enabled: !app.runningHere,
                          onSelected: (v) => v == 'photo'
                              ? _photo()
                              : v == 'scan'
                                  ? scanCodeAndAsk(context, newSache: false)
                                  : _attach(),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'photo',
                              child: ListTile(dense: true, leading: Icon(Icons.photo_camera_outlined), title: Text(tr('Foto aufnehmen'))),
                            ),
                            PopupMenuItem(
                              value: 'scan',
                              child: ListTile(dense: true, leading: Icon(Icons.qr_code_scanner), title: Text(tr('Code scannen'))),
                            ),
                            PopupMenuItem(
                              value: 'file',
                              child: ListTile(dense: true, leading: Icon(Icons.attach_file), title: Text(tr('Datei oder Bild wählen'))),
                            ),
                          ],
                        )
                      else
                        IconButton(
                          tooltip: tr('Datei anhängen (PDF, Bilder, TXT, MD, CSV, JSON)'),
                          icon: const Icon(Icons.attach_file),
                          onPressed: app.runningHere ? null : _attach,
                        ),
                      PopupMenuButton<String>(
                        tooltip: tr('Skills, Prompts & Vorlagen'),
                        icon: const Icon(Icons.bolt_outlined),
                        enabled: !app.runningHere,
                        onSelected: (v) {
                          if (v == '__save__') {
                            editPrompt(context, initialText: _ctrl.text);
                            return;
                          }
                          if (v == '__mitschrift__') {
                            openTranscriber(context);
                            return;
                          }
                          if (v.startsWith('__run__')) {
                            final p = app.prompts.where((x) => x.id == v.substring(7)).firstOrNull;
                            if (p != null) runSavedPrompt(context, app, p);
                            return;
                          }
                          _ctrl.text = v;
                          _ctrl.selection = TextSelection.collapsed(offset: v.length);
                          _focus.requestFocus();
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: '__mitschrift__',
                            child: ListTile(
                              dense: true,
                              leading: Icon(Icons.record_voice_over_outlined, size: 20),
                              title: Text(tr('Mitschrift starten')),
                              subtitle: Text(tr('Gespräch mitschreiben, danach auswerten')),
                            ),
                          ),
                          const PopupMenuDivider(),
                          for (final p in app.prompts)
                            PopupMenuItem(
                              value: '__run__${p.id}',
                              child: ListTile(
                                dense: true,
                                leading: const Icon(Icons.play_arrow, size: 20),
                                title: Text(p.title),
                                subtitle: p.schedule == ScheduleKind.off ? null : Text(p.scheduleLabel),
                              ),
                            ),
                          if (app.prompts.isNotEmpty) const PopupMenuDivider(),
                          for (final s in app.skills.enabled.take(10))
                            PopupMenuItem(
                              value: '/${s.command} ',
                              child: ListTile(
                                dense: true,
                                leading: Icon(skillIcon(s.icon), size: 20),
                                title: Text(s.name),
                                subtitle: Text('/${s.command}'),
                              ),
                            ),
                          const PopupMenuDivider(),
                          for (final (label, text) in promptPresets) PopupMenuItem(value: text, child: Text(label)),
                          const PopupMenuDivider(),
                          PopupMenuItem(
                            value: '__save__',
                            child: ListTile(dense: true, leading: Icon(Icons.bookmark_add_outlined, size: 20), title: Text(tr('Eingabe als Prompt speichern …'))),
                          ),
                        ],
                      ),
                      _MicButton(onTap: app.running ? null : _toggleVoice),
                      IconButton(
                        tooltip: (app.current?.entries.isNotEmpty ?? false) ? tr('Als Gespräch weiterführen') : tr('Gesprächsmodus – freihändig sprechen'),
                        icon: const Icon(Icons.record_voice_over_outlined),
                        // aus einem Chat heraus: im selben Chat mit Stimme weiter
                        onPressed: ready && !app.running
                            ? () => openConversation(context, inChat: app.current != null && app.current!.id != AppController.feedId && app.current!.entries.isNotEmpty)
                            : null,
                      ),
                    ];
                    final c = AppColors.of(context);
                    final field = TextField(
                      controller: _ctrl,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 8,
                      enabled: ready,
                      textInputAction: TextInputAction.newline,
                      autocorrect: true,
                      enableSuggestions: true,
                      spellCheckConfiguration: (Platform.isAndroid || Platform.isIOS) && app.settings.autoFixTypos ? const SpellCheckConfiguration() : null,
                      style: Theme.of(context).textTheme.bodyLarge,
                      decoration: InputDecoration(
                        hintText: !ready
                            ? tr('Zuerst ein Modell laden oder einen Anbieter einrichten')
                            : app.pausedHere
                                ? tr('Was soll Belvin anders machen?')
                            : app.runningHere || app.teamHere != null
                                ? (app.sideHere ? tr('Nächste Frage – wird nach dieser Antwort beantwortet …') : tr('Kommentar ergänzen – der Agent berücksichtigt ihn sofort …'))
                                : (!app.canChat || app.warming
                                    ? tr('Modell lädt … du kannst schon schreiben und senden')
                                    : tr('Frag Belvin oder gib einen Auftrag …')),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                      ),
                    );
                    final sendButton = SizedBox(
                      width: 40,
                      height: 40,
                      child: app.runningHere
                          ? ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _ctrl,
                              builder: (context, v, _) => v.text.trim().isEmpty
                                  ? IconButton.filledTonal(
                                      tooltip: tr('Stopp'),
                                      icon: const Icon(Icons.stop_rounded, size: 20),
                                      onPressed: app.stop,
                                    )
                                  : IconButton.filled(
                                      tooltip: tr('Kommentar an den laufenden Auftrag'),
                                      icon: const Icon(Icons.add_comment_outlined, size: 19),
                                      onPressed: _send,
                                    ),
                            )
                          : ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _ctrl,
                              builder: (context, v, _) => IconButton.filled(
                                tooltip: tr('Senden'),
                                icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                                onPressed: ready && (v.text.trim().isNotEmpty || app.attachments.isNotEmpty) ? _send : null,
                              ),
                            ),
                    );
                    final route = app.routingLabel;
                    final switching = app.modelSwitching;
                    final composer = AnimatedBuilder(
                      animation: _focus,
                      builder: (context, child) => Container(
                        decoration: BoxDecoration(
                          color: AppColors.isSoft(context) ? c.well : Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(AppColors.isSoft(context) ? 30 : 22),
                          border: AppColors.isSoft(context)
                              ? null
                              : Border.all(color: _focus.hasFocus ? c.mint.withValues(alpha: 0.55) : c.borderStrong, width: _focus.hasFocus ? 1.4 : 1),
                          boxShadow: AppColors.isSoft(context) ? null : [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.25 : 0.06),
                                blurRadius: 18,
                                offset: const Offset(0, 6)),
                          ],
                        ),
                        child: child,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ValueListenableBuilder<HintPhase>(
                            valueListenable: MenuHint.phase,
                            builder: (context, hint, child) => Stack(children: [
                              // der Platzhalter macht dem Hinweis Platz
                              Opacity(opacity: hint == HintPhase.none ? 1 : 0, child: child),
                              if (hint != HintPhase.none)
                                Positioned(left: 14, right: 14, top: 10, height: 28, child: IgnorePointer(child: MenuHintLine(phase: hint, fontSize: 14.5))),
                            ]),
                            child: field,
                          ),
                          if (_typos.isNotEmpty) _typoBar(c),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 0, 6, 6),
                            child: Row(children: [
                              for (final w in tools) IconTheme.merge(data: const IconThemeData(size: 21), child: w),
                              const Spacer(),
                              if (route != null && box.maxWidth >= 480)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: MonoText(route, size: 10.5, color: c.faint),
                                ),
                              sendButton,
                            ]),
                          ),
                        ],
                      ),
                    );
                    final waiting = app.pendingSends.isNotEmpty || (!app.canChat && app.modelComing);
                    if (switching == null && !waiting) return composer;
                    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (waiting)
                        _LoadingBanner(
                          app: app,
                          onEdit: () {
                            final t = app.takePending();
                            _ctrl.text = t;
                            _ctrl.selection = TextSelection.collapsed(offset: t.length);
                            _focus.requestFocus();
                          },
                        ),
                      if (switching != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                        child: Row(children: [
                          SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.6, color: c.mint)),
                          const SizedBox(width: 8),
                          Expanded(child: MonoText(switching, size: 11, color: c.muted)),
                        ]),
                      ),
                      composer,
                    ]);
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Freigabe-Karte: Entwurf (E-Mail, WhatsApp) mit „Senden“, „Bearbeiten“, „Verwerfen“.
class ActionCard extends StatefulWidget {
  const ActionCard({super.key, required this.entry, required this.index});
  final ChatEntry entry;
  final int index;

  @override
  State<ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends State<ActionCard> {
  bool _busy = false;
  bool _diff = false;
  bool _open = false;

  /// Niemand weiß, ob die Mail hinausging: Belvin sendet nicht von selbst nochmals, sondern fragt dich.
  Widget _unclear(BuildContext context, AppController app) {
    final c = AppColors.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 10),
      Text(tr('Beim Senden brach die Verbindung ab. Die E-Mail kann angekommen sein. Schau im Ordner „Gesendet“ nach oder frag kurz beim Empfänger. Belvin sendet sie nicht von selbst nochmals.'),
          style: TextStyle(fontSize: 14, height: 1.4, color: c.muted)),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.call, foregroundColor: AppColors.onCall, minimumSize: const Size(0, 48)),
          onPressed: () => app.updateAction(widget.entry, widget.index, {'status': 'sent', 'error': ''}),
          child: Text(tr('Ist hinausgegangen')),
        ),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: () => app.updateAction(widget.entry, widget.index, {'status': 'pending', 'error': ''}),
          child: Text(tr('Nicht gesendet')),
        ),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final a = widget.entry.actions[widget.index];
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final mail = a['type'] == 'email';
    final appAct = a['type'] == 'app';
    final who = (a['name'] ?? '').isNotEmpty ? a['name']! : ((a['to'] ?? '').isEmpty ? tr('Empfänger fehlt') : a['to']!);
    final status = a['status'] ?? 'pending';
    final pending = status == 'pending';
    final unclear = status == 'unklar';
    final direct = mail && app.settings.smtpReady && (a['to'] ?? '').contains('@');
    final body = a['body'] ?? '';
    final soft = AppColors.isSoft(context);
    // Hat Belvin den Entwurf überarbeitet? Dann lässt sich zeigen, was anders ist
    final old = pending && !appAct ? app.previousDraft(widget.entry, a) : null;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: soft ? scheme.surface : (pending ? scheme.secondaryContainer.withValues(alpha: 0.55) : scheme.surfaceContainerHigh),
        borderRadius: BorderRadius.circular(soft ? 26 : 16),
        border: soft ? null : Border.all(color: pending ? scheme.secondary.withValues(alpha: 0.5) : scheme.outlineVariant),
      ),
      padding: soft ? const EdgeInsets.fromLTRB(18, 16, 18, 14) : const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (soft && (pending || unclear))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.call, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text(tr(unclear ? 'Unklar, ob gesendet' : 'Wartet auf deine Freigabe'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.call)),
              ]),
            ),
          Row(children: [
            Icon(appAct ? Icons.apps : (mail ? Icons.mail_outline : Icons.chat_outlined), size: 20, color: scheme.onSecondaryContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(appAct ? 'App: ${a['app'] ?? ''}' : '${mail ? 'E-Mail' : 'WhatsApp'} an $who', style: t.titleSmall, overflow: TextOverflow.ellipsis),
            ),
            if (!pending && !(soft && unclear))
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(switch (status) {
                  'sent' => appAct ? tr('Ausgeführt ✓') : tr('Gesendet ✓'),
                  'opened' => mail ? tr('In Mail-App geöffnet') : tr('In WhatsApp geöffnet'),
                  'discarded' => tr('Verworfen'),
                  'sending' => tr('Wird gesendet'),
                  'unklar' => tr('Unklar, ob gesendet'),
                  _ => status,
                }),
              ),
          ]),
          if (mail && (a['subject'] ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Betreff: ${a['subject']}', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () => setState(() => _open = !_open),
            child: old != null && _diff
                ? DraftDiff(before: old, after: body)
                : Text(body, style: t.bodyMedium, maxLines: _open ? null : 4, overflow: _open ? null : TextOverflow.ellipsis),
          ),
          if (old != null)
            TextButton.icon(
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4), minimumSize: const Size(0, 40)),
              onPressed: () => setState(() => _diff = !_diff),
              icon: Icon(_diff ? Icons.notes : Icons.difference_outlined, size: 18),
              label: Text(_diff ? tr('Nur die neue Fassung') : tr('Was ist anders?')),
            ),
          // Was der Knopf auslöst – vor dem Tippen, nicht danach
          if (pending)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 1), child: Icon(direct ? Icons.outbox_outlined : Icons.info_outline, size: 16, color: soft ? AppColors.of(context).muted : scheme.onSurfaceVariant)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    appAct
                        ? tr('Belvin öffnet die App und führt das aus.')
                        : direct
                            ? tr('Geht sofort über dein Mail-Konto hinaus und lässt sich nicht zurückholen.')
                            : tr('Öffnet nur den fertigen Text. Abschicken tust du dort selbst.'),
                    style: t.bodySmall?.copyWith(color: soft ? AppColors.of(context).muted : null),
                  ),
                ),
              ]),
            ),
          if ((a['error'] ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(a['error']!, style: t.bodySmall?.copyWith(color: scheme.error)),
            ),
          if (unclear) _unclear(context, app),
          if (pending) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              FilledButton.icon(
                style: soft ? FilledButton.styleFrom(backgroundColor: AppColors.call, foregroundColor: AppColors.onCall, minimumSize: const Size(0, 48)) : null,
                onPressed: _busy
                    ? null
                    : () async {
                        // auf dem Dashboard ist die Karte danach weg – die Meldung kommt trotzdem
                        final messenger = ScaffoldMessenger.maybeOf(context);
                        setState(() => _busy = true);
                        final msg = await app.runAction(widget.entry, widget.index);
                        if (mounted) setState(() => _busy = false);
                        messenger?.showSnackBar(SnackBar(content: Text(msg)));
                      },
                icon: _busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(appAct ? Icons.play_arrow : (direct ? Icons.send : Icons.open_in_new), size: 18),
                label: Text(appAct ? tr('Ausführen') : (direct ? tr('Senden') : (mail ? tr('In Mail-App öffnen') : tr('In WhatsApp öffnen')))),
              ),
              if (!appAct) OutlinedButton(onPressed: _busy ? null : () => _edit(context, app, a), child: Text(tr('Bearbeiten'))),
              TextButton(
                onPressed: _busy ? null : () => app.updateAction(widget.entry, widget.index, {'status': 'discarded'}),
                child: Text(tr('Verwerfen')),
              ),
            ]),
            if (mail && !app.settings.smtpReady)
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                onPressed: () => showMailAccountDialog(context),
                child: Text(tr('Direkt aus Belvin senden einrichten')),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, AppController app, Map<String, String> a) async {
    final to = TextEditingController(text: a['to']);
    final subject = TextEditingController(text: a['subject']);
    final body = TextEditingController(text: a['body']);
    final mail = a['type'] == 'email';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(mail ? tr('E-Mail bearbeiten') : tr('Nachricht bearbeiten')),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: to, decoration: InputDecoration(labelText: mail ? tr('An (E-Mail-Adresse)') : tr('An (Nummer)'))),
              if (mail) TextField(controller: subject, decoration: InputDecoration(labelText: tr('Betreff'))),
              const SizedBox(height: 8),
              TextField(controller: body, maxLines: 10, minLines: 4, decoration: const InputDecoration(border: OutlineInputBorder())),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Übernehmen'))),
        ],
      ),
    );
    if (ok == true) {
      await app.updateAction(widget.entry, widget.index, {
        'to': to.text.trim(),
        if (to.text.trim() != (a['to'] ?? '')) 'name': '',
        'subject': subject.text,
        'body': body.text,
        'error': '',
        // andere Fassung = andere Nachricht, also neue Kennung
        'mid': '',
      });
    }
  }
}

/// Mail-Konto für den Direktversand einrichten. Das Passwort landet im Tresor.
Future<void> showMailAccountDialog(BuildContext context) async {
  final app = AppScope.read(context);
  final st = app.settings;
  final user = TextEditingController(text: st.smtpUser);
  final pw = TextEditingController();
  final host = TextEditingController(text: st.smtpHost);
  final port = TextEditingController(text: '${st.smtpPort}');
  final imapHost = TextEditingController(text: st.imapHost);
  final imapPort = TextEditingController(text: '${st.imapPort}');
  var imapOn = st.imapEnabled;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
      void guess(String v) {
        final g = SmtpAccount.guessServer(v);
        if (g != null && host.text.isEmpty) {
          host.text = g.$1;
          port.text = '${g.$2}';
        }
        if (imapHost.text.isEmpty || imapHost.text == ImapAccount.guessHost(st.smtpUser, smtpHost: st.smtpHost)) {
          imapHost.text = ImapAccount.guessHost(v, smtpHost: host.text) ?? '';
        }
      }

      return AlertDialog(
        title: Text(tr('Mail-Konto')),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text((tr('Mit deinem Mail-Konto schickt Belvin freigegebene E-Mails selbst ab – nur nach deinem Tipp auf „Senden“ – ') + tr('und kann auf Wunsch deinen Posteingang ansehen.'))),
              const SizedBox(height: 8),
              TextField(controller: user, decoration: InputDecoration(labelText: tr('Deine E-Mail-Adresse')), onChanged: guess),
              TextField(
                controller: pw,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: st.smtpUser.isEmpty ? tr('Passwort bzw. App-Passwort') : tr('Neues Passwort (leer = behalten)'),
                  helperText: tr('Gmail, iCloud, Yahoo: App-Passwort im Konto erstellen (bei 2-Faktor-Anmeldung nötig).'),
                  helperMaxLines: 2,
                ),
              ),
              Row(children: [
                Expanded(flex: 3, child: TextField(controller: host, decoration: InputDecoration(labelText: tr('Postausgang (SMTP)')))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: port, decoration: const InputDecoration(labelText: 'Port'), keyboardType: TextInputType.number)),
              ]),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Posteingang lesen')),
                subtitle: Text((tr('Nur Absender, Betreff, Datum und Status – für „Was ist liegengeblieben?“ und Fragen zu Mails. ') + tr('Belvin ändert nichts im Postfach.'))),
                value: imapOn,
                onChanged: (v) => setS(() {
                  imapOn = v;
                  if (v && imapHost.text.isEmpty) imapHost.text = ImapAccount.guessHost(user.text, smtpHost: host.text) ?? '';
                }),
              ),
              if (imapOn)
                Row(children: [
                  Expanded(flex: 3, child: TextField(controller: imapHost, decoration: InputDecoration(labelText: tr('Posteingang (IMAP)')))),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: imapPort, decoration: const InputDecoration(labelText: 'Port'), keyboardType: TextInputType.number)),
                ]),
              const SizedBox(height: 10),
              Row(children: [
                const Icon(Icons.lock_outline, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                      Vault.secure
                          ? (isEnglish
                              ? 'The password is stored encrypted in the device vault (${Platform.isMacOS ? 'Keychain' : 'Android Keystore'}). The agent cannot read it.'
                              : 'Das Passwort liegt verschlüsselt im Tresor des Geräts (${Platform.isMacOS ? 'Schlüsselbund' : 'Android-Keystore'}). '
                                  'Der Agent kann es nicht lesen.')
                          : tr('Auf diesem System gibt es keinen Tresor – das Passwort gilt nur bis zum Beenden.'),
                      style: Theme.of(ctx).textTheme.bodySmall),
                ),
              ]),
            ]),
          ),
        ),
        actions: [
          if (st.smtpReady)
            TextButton(
              onPressed: () async {
                await app.removeSmtp();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(tr('Entfernen')),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
          FilledButton(
            onPressed: () async {
              if (user.text.trim().isEmpty || host.text.trim().isEmpty) return;
              await app.saveSmtp(host: host.text, port: int.tryParse(port.text) ?? 465, user: user.text, password: pw.text, from: user.text);
              await app.saveImap(enabled: imapOn, host: imapHost.text, port: int.tryParse(imapPort.text) ?? 993);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(tr('Speichern')),
          ),
        ],
      );
    }),
  );
}

/// „Als Skill speichern“: aus Frage + benutzten Werkzeugen einen Skill-Entwurf machen und im Editor öffnen.
void _saveAsSkill(BuildContext context, int index) {
  final app = AppScope.read(context);
  final conv = app.current;
  if (conv == null || index <= 0 || index >= conv.entries.length) return;
  final answer = conv.entries[index];
  final question = conv.entries.take(index).lastWhere((e) => e.role == 'user', orElse: () => ChatEntry(role: 'user')).text.trim();
  final used = <String>[];
  for (final s in answer.steps) {
    final tool = s.tool;
    if (tool != null && tool.isNotEmpty && !used.contains(tool) && app.tools.any((t) => t.name == tool)) used.add(tool);
  }
  final titles = {for (final t in app.tools) t.name: t.title};
  final q = question.replaceFirst(RegExp(r'^/[a-z0-9äöüß-]+\s*', caseSensitive: false), '');
  final name = conv.title == 'Neuer Chat' ? (q.length > 30 ? q.substring(0, 30) : q) : conv.title.replaceAll('…', '');
  final steps = [
    for (var i = 0; i < used.length; i++) '${i + 1}. ${titles[used[i]] ?? used[i]} nutzen',
    '${used.length + 1}. Ergebnis so aufbereiten wie im Beispiel unten',
  ].join('\n');
  final created = answer.files.isNotEmpty || used.any((u) => u.startsWith('create_'));
  final draft = Skill(
    id: 'u-${DateTime.now().microsecondsSinceEpoch}',
    name: name.trim(),
    when: 'Wenn ich so etwas möchte wie: „${q.length > 120 ? '${q.substring(0, 120)}…' : q}“',
    instructions: steps,
    tools: used,
    requiredTool: created ? used.firstWhere((u) => u.startsWith('create_'), orElse: () => '') : '',
    knowledge: 'Beispiel-Frage: $q\n\nBeispiel-Ergebnis:\n${answer.text.length > 1200 ? '${answer.text.substring(0, 1200)}…' : answer.text}',
  );
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => SkillEditor(draft: draft)));
}

// ---------------------------------------------------------------- Statuszeile, Entscheidung, Nachfassen

/// Offene Frage an den Nutzer (Internet, Cloud) als Karte im Verlauf.
class _DecisionSlot extends StatelessWidget {
  const _DecisionSlot();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ValueListenableBuilder<ChatDecision?>(
      valueListenable: app.pendingDecision,
      builder: (context, d, _) {
        if (d == null || d.done.isCompleted) return const SizedBox.shrink();
        d.seen = true;
        final c = AppColors.of(context);
        final t = Theme.of(context).textTheme;
        final cloud = d.kind == 'cloud';
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.isSoft(context) ? Theme.of(context).colorScheme.surface : c.raised,
            borderRadius: BorderRadius.circular(AppColors.isSoft(context) ? 26 : Ui.r + 2),
            border: AppColors.isSoft(context) ? null : Border.all(color: c.amber.withValues(alpha: 0.55), width: 1.5),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: c.blueSoft, borderRadius: BorderRadius.circular(10)),
                child: Icon(cloud ? Icons.cloud_upload_outlined : Icons.public, color: c.blue, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(cloud ? tr('Cloud-Anbieter verwenden?') : tr('Darf Belvin ins Internet?'), style: t.titleMedium),
                  const SizedBox(height: 3),
                  Text(d.text, style: t.bodyMedium?.copyWith(color: c.muted)),
                  const SizedBox(height: 3),
                  Text(
                    cloud
                        ? tr('Dabei gehen deine Frage, der bisherige Chatverlauf und gefundene Inhalte an den Anbieter.')
                        : tr('Gesendet wird nur diese Anfrage – das Sprachmodell läuft weiter lokal.'),
                    style: t.bodySmall?.copyWith(color: c.faint),
                  ),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton(
                  style: AppColors.isSoft(context) ? FilledButton.styleFrom(backgroundColor: AppColors.call, foregroundColor: AppColors.onCall) : null,
                  onPressed: () => d.answer(NetworkChoice.once),
                  child: Text(tr('Einmal erlauben'))),
              OutlinedButton(onPressed: () => d.answer(NetworkChoice.chat), child: Text(tr('Für diesen Chat'))),
              if (!cloud && onlineServiceOf(d.text) != null)
                OutlinedButton.icon(
                  onPressed: () => d.answer(NetworkChoice.always),
                  icon: const Icon(Icons.verified_outlined, size: 18),
                  label: Text('${tr('Immer für')} ${tr(onlineServiceOf(d.text)!.label)}'),
                ),
              TextButton(onPressed: () => d.answer(NetworkChoice.deny), child: Text(cloud ? tr('Nein, lokal bleiben') : tr('Nein, nur lokal'))),
            ]),
          ]),
        );
      },
    );
  }
}

/// Nächste Schritte unter der letzten Antwort. Zuerst, was Belvin selbst übernehmen kann („Übernimm: …“ – startet
/// sofort), bei Zielen das Coaching (Schritt abhaken, nächsten vorarbeiten), danach Vorschläge fürs Eingabefeld.
class _FollowUps extends StatelessWidget {
  const _FollowUps({required this.entry});
  final ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final app = AppScope.of(context);
    // nach einem Scan: gleich den nächsten Code – landet im selben Scan-Chat
    if (entry.fast == 'produkt' && canScanCodes) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          ActionChip(
            avatar: Icon(Icons.qr_code_scanner, size: 16, color: c.mint),
            label: Text(tr('Nächsten Code scannen')),
            onPressed: () => scanWithApp(AppScope.read(context)),
          ),
          ActionChip(
            avatar: Icon(Icons.block, size: 16, color: c.mint),
            label: Text(tr('Meide-Liste')),
            onPressed: () => openAvoidList(context),
          ),
        ]),
      );
    }
    final conv = app.current;
    void run(String prompt) {
      if (app.running) {
        app.pendingInput.value = prompt;
      } else {
        app.send(prompt);
      }
    }

    // Aktionen: Belvin tut etwas (gelb umrandet, mit Funken)
    final actions = <(String, IconData, VoidCallback)>[];
    // Anleitung (z. B. vom Team): beim Umsetzen helfen – Belvin sucht die Seite und geht sie mit dir durch
    final guideText = entry.helpStep != null || !(Guide.of(conv)?.active ?? false) ? app.guideTextIn(conv) : null;
    if (guideText != null && conv != null && (identical(guideText.entry, entry) || entry.helpStep != null)) {
      final done = app.helpedSteps(conv);
      void help(HelpStep s) => AppScope.read(context).askStepHelp(s);
      final working = Guide.of(conv)?.active ?? false;
      final next = entry.helpStep == null || entry.helpStep == 0 || working ? null : guideText.steps.where((s) => s.nr > entry.helpStep! && !done.contains(s.nr)).firstOrNull;
      if (next != null) actions.add(('${tr('Weiter mit Schritt')} ${next.nr}', Icons.explore_outlined, () => help(next)));
      if (!working) {
        actions.add((
          entry.helpStep == null ? tr('Hilf mir beim Umsetzen') : (entry.helpStep == 0 ? tr('Schritt auswählen') : tr('Anderer Schritt')),
          entry.helpStep == null ? Icons.explore_outlined : Icons.format_list_numbered,
          () async {
            final s = await pickHelpStep(context, guideText.steps, done: done);
            if (s != null) help(s);
          },
        ));
      }
    }
    for (final it in offloadItems(entry.text, max: actions.isEmpty ? 2 : 1)) {
      actions.add(('${tr('Übernimm')}: ${it.title}', Icons.auto_awesome, () => run(offloadPrompt(it, english: isEnglish))));
    }
    // Ziel-Chat: Coaching – abhaken, nächsten Schritt vorarbeiten, Mini-Schritt für heute
    final goal = conv == null
        ? null
        : app.goals.goals.where((g) => g.open && (g.chatId == conv.id || g.steps.any((s) => s.chatId == conv.id))).firstOrNull;
    if (goal != null && conv != null) {
      final here = goal.steps.where((s) => s.chatId == conv.id && !s.done).firstOrNull;
      if (here != null) {
        actions.add((tr('Schritt erledigt'), Icons.check_circle_outline, () async {
          await app.goals.toggle(goal, here);
          app.refreshUi();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('✓ ${here.text} · ${goal.done}/${goal.steps.length} ${tr('erledigt')}')));
          }
        }));
      }
      final next = goal.steps.where((s) => !s.done && s != here && s.chatId == null).firstOrNull;
      if (next != null && actions.length < 4) {
        final t = next.text.replaceFirst(RegExp(r'^\[Belvin\]\s*'), '');
        actions.add(('${tr('Nächsten vorarbeiten')}: ${t.length > 40 ? '${t.substring(0, 38)}…' : t}', Icons.fast_forward_rounded,
            () => app.workOnStep(goal, next)));
      }
      if (actions.length < 4) {
        actions.add((tr('Was hält mich auf?'), Icons.psychology_alt_outlined, () => run(goalCoachChatPrompt(goal, DateTime.now()))));
      }
    }
    // Vorschläge nur mit erkennbarem Anlass (state/answer_suggestions.dart)
    final at = conv?.entries.indexOf(entry) ?? -1;
    final question = at > 0 && conv!.entries[at - 1].role == 'user' ? conv.entries[at - 1].text : '';
    final items = followUpsFor(question: question, text: entry.text, fast: entry.fast ?? '', web: entry.sources.any((r) => r.kind == 'web'))
        .take(actions.isEmpty ? 2 : (4 - actions.length).clamp(0, 2))
        .toList();
    if (actions.isEmpty && items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (label, icon, onTap) in actions.take(4))
          ActionChip(
            avatar: Icon(icon, size: 16, color: c.amber),
            side: AppColors.isSoft(context) ? BorderSide.none : BorderSide(color: c.amber.withValues(alpha: 0.6)),
            label: Text(label),
            tooltip: tr('Belvin erledigt das jetzt'),
            onPressed: onTap,
          ),
        for (final f in items)
          ActionChip(
            avatar: Icon(Icons.subdirectory_arrow_right, size: 16, color: c.mint),
            label: Text(f.text),
            onPressed: () => f.ask ? run(f.text) : AppScope.read(context).pendingInput.value = f.text,
          ),
      ]),
    );
  }
}

/// Fassungen eines weiterbearbeiteten Bildes: Tipp = Ausgangspunkt für die nächste Änderung, lang drücken = öffnen.
class _ImageVersionStrip extends StatelessWidget {
  const _ImageVersionStrip({required this.entry});
  final ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final img = entry.files.where(isImageFile).lastOrNull;
    final all = img == null ? const <String>[] : app.imageVersions.versionsOf(img);
    if (all.length < 2) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${tr('Fassungen')} · ${tr('Tipp = damit weiterarbeiten')}', style: t.labelSmall?.copyWith(color: c.muted)),
        const SizedBox(height: 6),
        SizedBox(
          height: 72,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: all.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (context, i) {
              final p = all[i];
              final on = app.imageVersions.isPicked(p);
              return GestureDetector(
                onTap: () async {
                  final m = ScaffoldMessenger.of(context);
                  await app.imageVersions.pick(p);
                  m.showSnackBar(SnackBar(content: Text('${tr('Fassung')} ${i + 1}: ${tr('die nächste Änderung geht von diesem Bild aus')}')));
                },
                onLongPress: () => NativeFiles.open(p),
                child: Stack(children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: on ? c.mint : c.border, width: on ? 3 : 1),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(File(p), width: 66, height: 66, fit: BoxFit.cover, cacheWidth: 160),
                    ),
                  ),
                  Positioned(
                    left: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                      child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 11)),
                    ),
                  ),
                ]),
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// Mini-Apps dieser Antwort – ein Tipp öffnet sie (abgeschottet, offline).
class _MiniAppsCard extends StatelessWidget {
  const _MiniAppsCard({required this.entry});
  final ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final apps = entry.apps!.map(app.miniApps.byId).nonNulls.toList();
    if (apps.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      for (final a in apps)
        Container(
          margin: const EdgeInsets.only(top: 10),
          decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.border)),
          child: ListTile(
            leading: Icon(Icons.widgets_outlined, color: c.mint),
            title: Text(a.title, style: t.titleSmall),
            subtitle: Text(a.custom
                ? '${tr('Gadget')} · ${tr('Fassung')} ${a.version}'
                : '${tr('Mini-App')} · ${a.entries.length} ${tr('Einträge')} · ${tr('Fassung')} ${a.version}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: tr('Bearbeiten'), icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => openGadgetEdit(context, a.id)),
              FilledButton.tonal(onPressed: () => openMiniApp(context, a.id), child: Text(tr('Öffnen'))),
            ]),
            onTap: () => openMiniApp(context, a.id),
          ),
        ),
    ]);
  }
}

/// „Was ich geändert habe“: jede Datei-Änderung dieser Antwort in Worten – mit Öffnen und Rückgängig.
class _ChangesCard extends StatelessWidget {
  const _ChangesCard({required this.entry});
  final ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final list = entry.changes!;
    final files = <String>[for (final ch in list) ch['file']!].toSet().toList();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
      decoration: BoxDecoration(
        color: c.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.difference_outlined, size: 18, color: c.mint),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('Was ich geändert habe'), style: t.titleSmall)),
        ]),
        for (final f in files) ...[
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: Text(f.split(Platform.pathSeparator).last,
                  overflow: TextOverflow.ellipsis, style: t.labelLarge?.copyWith(color: c.muted)),
            ),
            TextButton(onPressed: () => NativeFiles.open(f), child: Text(tr('Öffnen'))),
          ]),
          for (var i = 0; i < list.length; i++)
            if (list[i]['file'] == f)
              Row(children: [
                Icon(list[i]['undone'] == 'true' ? Icons.undo : Icons.edit_outlined, size: 15, color: c.faint),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(list[i]['what'] ?? '',
                      style: t.bodyMedium?.copyWith(
                          decoration: list[i]['undone'] == 'true' ? TextDecoration.lineThrough : null,
                          color: list[i]['undone'] == 'true' ? c.faint : null)),
                ),
                if (list[i]['undone'] != 'true')
                  TextButton(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final msg = await app.undoChange(entry, i);
                      messenger.showSnackBar(SnackBar(content: Text(msg)));
                    },
                    child: Text(tr('Rückgängig')),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    child: Text(tr('zurückgenommen'), style: t.labelSmall?.copyWith(color: c.faint)),
                  ),
              ]),
        ],
      ]),
    );
  }
}

// ---------------------------------------------------------------- Privater Chat (gesperrt)

class _LockedChat extends StatefulWidget {
  const _LockedChat({super.key, required this.conv});
  final Conversation conv;

  @override
  State<_LockedChat> createState() => _LockedChatState();
}

class _LockedChatState extends State<_LockedChat> {
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // beim Öffnen gleich nach Fingerabdruck / Code fragen
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    final err = await AppScope.read(context).unlockChat(widget.conv);
    if (mounted) setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: c.violetSoft, shape: BoxShape.circle),
              child: Icon(Icons.lock_outline, size: 34, color: c.violet),
            ),
            const SizedBox(height: 16),
            Text(tr('Privater Chat'), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(tr('Zum Öffnen und Weiterschreiben mit Fingerabdruck oder Gerätecode bestätigen.'),
                textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: c.muted)),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: c.red)),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _busy ? null : _unlock,
              icon: const Icon(Icons.fingerprint),
              label: Text(tr('Entsperren')),
            ),
          ]),
        ),
      ),
    );
  }
}


/// Antwort bewerten: Daumen hoch zählt sofort; Daumen runter (oder erneutes Tippen) öffnet Gründe und Kommentar.
Future<void> _rate(BuildContext context, ChatEntry entry, int rating) async {
  final app = AppScope.read(context);
  final conv = app.current;
  if (conv == null) return;
  final messenger = ScaffoldMessenger.of(context);
  if (rating == 1 && entry.rating != 1) {
    await app.rateAnswer(conv, entry, 1);
    messenger.showSnackBar(SnackBar(
      content: Text(tr('Danke für die Bewertung.')),
      duration: const Duration(seconds: 3),
      action: SnackBarAction(label: tr('Kommentar'), onPressed: () => _rateDialog(context, app, conv, entry, 1)),
    ));
    return;
  }
  await _rateDialog(context, app, conv, entry, rating);
}

Future<void> _rateDialog(BuildContext context, AppController app, Conversation conv, ChatEntry entry, int rating) async {
  final same = entry.rating == rating;
  final text = TextEditingController(text: same ? (entry.feedback ?? '') : '');
  final tags = <String>{if (same) ...entry.feedbackTags};
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(rating > 0 ? tr('Was war gut?') : tr('Was war nicht gut?')),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (rating < 0)
              Wrap(spacing: 6, runSpacing: 2, children: [
                for (final g in AppController.feedbackReasons)
                  FilterChip(label: Text(tr(g)), selected: tags.contains(g), onSelected: (v) => setState(() => v ? tags.add(g) : tags.remove(g))),
              ]),
            const SizedBox(height: 10),
            TextField(
              controller: text,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(hintText: tr('Kommentar (optional) – was hättest du erwartet?'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            Text(app.sync.config.shareFeedback
                ? tr('Geht mit Frage und Antwort-Auszug an deinen Admin-Bereich (in Auswertung → Feedback abschaltbar).')
                : tr('Bleibt auf diesem Gerät. Du findest alle Bewertungen unter Auswertung → Feedback und kannst sie dort exportieren.'),
                style: Theme.of(ctx).textTheme.bodySmall),
          ]),
        ),
        actions: [
          if (entry.rating != null) TextButton(onPressed: () => Navigator.pop(ctx, 'remove'), child: Text(tr('Bewertung entfernen'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text(tr('Speichern'))),
        ],
      ),
    ),
  );
  if (r == 'remove') await app.rateAnswer(conv, entry, null);
  if (r == 'save') {
    await app.rateAnswer(conv, entry, rating, comment: text.text, tags: tags.toList());
    // „Falsch“ an der letzten Antwort: gleich mit Quellen neu beantworten
    if (rating < 0 && tags.contains('Falsch') && identical(app.current, conv) && conv.entries.isNotEmpty && identical(conv.entries.last, entry) &&
        !conv.internetOff && (entry.facts != null || AppController.needsSource(conv.entries.reversed.where((e) => e.role == 'user').firstOrNull?.text ?? ''))) {
      await app.recheckLast(wrong: true, comment: text.text);
    }
  }
}

/// Fakten-Check unter der Antwort: abgeglichen, teils nicht bestätigt oder nur aus dem Gedächtnis des Modells.
class FactBadge extends StatelessWidget {
  const FactBadge({super.key, required this.facts, this.onCheck});
  final Map<String, dynamic> facts;

  /// Jetzt mit Quellen nachprüfen (null = nicht möglich)
  final VoidCallback? onCheck;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final open = [for (final o in facts['open'] as List? ?? const []) '$o'];
    final (icon, color, label) = switch (facts['state']) {
      'ok' => (Icons.fact_check_outlined, c.mint, tr('Titel, Namen und Zahlen in den Quellen gefunden')),
      'open' => (Icons.report_outlined, c.amber, '${tr('Nicht bestätigt')}: ${open.join(', ')}'),
      _ => (Icons.psychology_outlined, c.amber, tr('Aus dem Gedächtnis des Modells, ungeprüft')),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600))),
        ]),
        if (facts['state'] != 'ok' && onCheck != null)
          TextButton.icon(
            onPressed: onCheck,
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8)),
            icon: const Icon(Icons.travel_explore, size: 16),
            label: Text(tr('Nachprüfen')),
          ),
      ]),
    );
  }
}

/// Eingeklappte ältere Runde: Nummer, dein Auftrag in einer Zeile, Uhrzeit. Antippen klappt sie auf.
class _RoundRow extends StatelessWidget {
  const _RoundRow({required this.no, required this.first, required this.last, required this.onTap});
  final int no;
  final ChatEntry first, last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final src = first.text.trim().isNotEmpty ? first.text : last.text;
    final line = src.replaceAll(RegExp(r'[*_#>`|]'), '').split('\n').map((l) => l.trim()).firstWhere((l) => l.isNotEmpty, orElse: () => tr('Runde'));
    final extra = [
      if (last.files.isNotEmpty) '${last.files.length} ${last.files.length == 1 ? tr('Datei') : tr('Dateien')}',
      if (last.error != null) tr('Hinweis'),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppColors.isSoft(context) ? 23 : 16), side: BorderSide(color: c.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.raised, shape: BoxShape.circle),
                child: Text('$no', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: scheme.onSurface)),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: scheme.onSurface))),
              const SizedBox(width: 8),
              Text([if (extra.isNotEmpty) extra, TodayPanel.when(last.time)].join(' · '), style: TextStyle(fontSize: 12, color: c.muted)),
              Icon(Icons.chevron_right, size: 18, color: c.faint),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Der Weg von oben nach unten: erledigte Schritte mit dem, was dabei herauskam; der aktuelle pulsiert –
/// dort steht die Figur, solange Belvin arbeitet.
class StepWay extends StatelessWidget {
  const StepWay({super.key, required this.steps, required this.tone, this.done = false, this.bare = false});
  final List<StepLog> steps;
  final Color tone;

  /// Alles erledigt (nachträglich aufgeklappter Weg).
  final bool done;

  /// Ohne eigene Karte (steht schon in einer).
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    const maxShown = 6;
    final hidden = done || steps.length <= maxShown ? 0 : steps.length - maxShown;
    final shown = steps.sublist(hidden);
    final rows = <Widget>[
      if (hidden > 0)
        Padding(
          padding: const EdgeInsets.only(left: 58, bottom: 8),
          child: Text('… $hidden ${tr('frühere Schritte')}', style: TextStyle(fontSize: 12, color: c.faint)),
        ),
      for (final (i, st) in shown.indexed)
        _WayRow(
          name: TodayPanel.stepName(st.tool),
          detail: stepDetail(st),
          ms: st.durationMs,
          now: !done && i == shown.length - 1,
          error: st.isError,
          first: i == 0,
          last: i == shown.length - 1,
          tone: tone,
        ),
    ];
    final col = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
    if (bare) return col;
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 12, 12, 6),
      decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: c.border)),
      child: col,
    );
  }
}

class _WayRow extends StatelessWidget {
  const _WayRow({required this.name, required this.detail, required this.ms, required this.now, required this.error, required this.first, required this.last, required this.tone});
  final String name, detail;
  final int ms;
  final bool now, error, first, last;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final dot = error ? c.red : tone;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Platz der Figur neben dem aktuellen Schritt
        SizedBox(width: 38, child: now ? Align(alignment: Alignment.topRight, child: SizedBox(key: JunelsSeat.card, width: 32, height: 32)) : null),
        SizedBox(
          width: 22,
          child: Stack(alignment: Alignment.topCenter, children: [
            Positioned(top: first ? 9 : 0, bottom: last ? null : 0, height: last ? 9 : null, child: Container(width: 3, color: now ? c.raised : dot.withValues(alpha: 0.9))),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: now
                  ? Pulse(color: tone, child: Container(width: 16, height: 16, decoration: BoxDecoration(color: scheme.onSurface, shape: BoxShape.circle, border: Border.all(color: scheme.surface, width: 2))))
                  : Container(width: 14, height: 14, decoration: BoxDecoration(color: dot, shape: BoxShape.circle, border: Border.all(color: scheme.surface, width: 2))),
            ),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: scheme.onSurface)),
              if (detail.isNotEmpty || (!now && ms > 0))
                Text([if (detail.isNotEmpty) detail, if (!now && ms > 0) formatDuration(ms)].join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.muted)),
            ]),
          ),
        ),
      ]),
    );
  }
}


/// Modell lädt: Fortschritt und wartende Nachricht („geht gleich raus“).
class _LoadingBanner extends StatefulWidget {
  const _LoadingBanner({required this.app, required this.onEdit});
  final AppController app;
  final VoidCallback onEdit;

  @override
  State<_LoadingBanner> createState() => _LoadingBannerState();
}

class _LoadingBannerState extends State<_LoadingBanner> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // nur dieser Balken wird neu gezeichnet, nicht der ganze Chat
    _tick = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final c = AppColors.of(context);
    final n = app.pendingSends.length;
    final failed = n > 0 && !app.canChat && !app.modelComing;
    final p = app.loadProgress;
    final t0 = app.loadStarted;
    final secs = t0 == null || app.status != EngineStatus.loading ? null : DateTime.now().difference(t0).inSeconds;
    final what = (app.statusMessage ?? '').isNotEmpty && app.status == EngineStatus.loading ? app.statusMessage! : tr('Modell wird geladen …');
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(failed ? Icons.error_outline : Icons.hourglass_top, size: 14, color: failed ? c.red : c.mint),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              failed
                  ? tr('Modell konnte nicht geladen werden – deine Nachricht ist nicht gesendet.')
                  : n > 0
                      ? '$what${secs == null ? '' : ' $secs s'} · ${n == 1 ? tr('deine Nachricht geht gleich raus') : '$n ${tr('Nachrichten gehen gleich raus')}'}'
                      : '$what${secs == null ? '' : ' $secs s'}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: c.muted),
            ),
          ),
          if (n > 0) TextButton(onPressed: widget.onEdit, child: Text(tr('Bearbeiten'))),
        ]),
        if (!failed)
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: p, minHeight: 4, backgroundColor: c.border, color: c.mint),
          ),
      ]),
    );
  }
}


/// Anzeige, solange die Antwort noch entsteht: keine ungeprüften Links, keine Behauptungen über Personen aus dem Gedächtnis.
String draftText(String text, {required bool looked}) =>
    !looked && describedPeople(text).isNotEmpty ? '_${tr('Prüfe Angaben zur Person …')}_' : hideLinks(text);
