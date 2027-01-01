// Mitschrift im Chat: oben die Zusammenfassung, darunter Todos zum Übernehmen und das Original zum Nachlesen.
// Übernommene Todos stehen im Zeitlauf (mit Frist als Erinnerung); das Häkchen gilt an beiden Stellen.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/meeting_notes.dart';
import '../state/timeline.dart' show whenText;
import 'file_views.dart';
import 'markdown_lite.dart';
import 'theme.dart';
import 'transcript_view.dart' show TranscriptViewerPage;
import 'ask_delete.dart';

/// Ist diese Antwort eine Mitschrift (mit Original)?
bool isMeeting(ChatEntry e) => e.skill == 'Mitschrift' && e.role == 'assistant' && (e.meeting != null || e.files.any((f) => f.endsWith('.mitschrift.json')));

class MeetingCard extends StatefulWidget {
  const MeetingCard({super.key, required this.entry});
  final ChatEntry entry;

  @override
  State<MeetingCard> createState() => _MeetingCardState();
}

class _MeetingCardState extends State<MeetingCard> {
  static const _preview = 3, _page = 80;
  bool _full = false;
  int _limit = _page;
  String _jump = ''; // hervorgehobene Zeitmarke
  final _jumpKey = GlobalKey();

  List<OriginalBlock>? _blocks;
  String? _blocksOf;

  Conversation? _conv(AppController app) => app.conversations.where((c) => c.entries.any((e) => identical(e, widget.entry))).firstOrNull;

  /// Zur Stelle im Original, aus der das Todo stammt
  void _show(String stamp, List<OriginalBlock> blocks) {
    final i = blocks.indexWhere((b) => b.stamp == stamp);
    if (i < 0) return;
    setState(() {
      _full = true;
      if (i >= _limit) _limit = i + 10;
      _jump = stamp;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = _jumpKey.currentContext;
      if (at != null) Scrollable.ensureVisible(at, alignment: 0.25, duration: const Duration(milliseconds: 300));
    });
  }

  Future<void> _edit(AppController app, Conversation conv, MeetingTodo t, {bool fresh = false}) async {
    final r = await showDialog<Object>(context: context, builder: (_) => _TodoDialog(todo: t, fresh: fresh));
    if (r == null) return;
    if (r is! MeetingTodo) {
      if (!mounted || !await askDelete(context, t.text)) return;
      app.notifier.removeTodo(t.id);
      await app.editMeeting(conv, widget.entry, (n) => n.todos.removeWhere((x) => x.id == t.id));
      return;
    }
    if (r.added || fresh) return _take(app, conv, r);
    await app.editMeeting(conv, widget.entry, (n) {
      final i = n.todos.indexWhere((x) => x.id == r.id);
      if (i >= 0) n.todos[i] = r;
    });
  }

  Future<void> _take(AppController app, Conversation conv, MeetingTodo t) async {
    await app.takeTodo(conv, widget.entry, t);
    _said(t.due != null && t.due!.isAfter(DateTime.now()) ? '${tr('Im Zeitlauf, ich erinnere dich:')} ${whenText(t.due!, DateTime.now())}' : tr('Steht im Zeitlauf'));
  }

  void _said(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _addInfo(AppController app, Conversation conv) async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Angaben ergänzen')),
        content: TextField(controller: c, autofocus: true, minLines: 2, maxLines: 6, decoration: InputDecoration(hintText: tr('z. B. Sprecher 1 ist Anna, Max macht das Angebot'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(tr('Neu auswerten'))),
        ],
      ),
    );
    if (r != null && r.isNotEmpty) await app.analyseMeeting(conv, widget.entry, extra: r);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final conv = _conv(app);
    final e = widget.entry;
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final n = MeetingNotes.fromJson(e.meeting);
    final running = conv == null ? null : app.meetingRuns[conv.id];
    if (_blocksOf != e.text) {
      _blocksOf = e.text;
      _blocks = originalBlocks(meetingOriginal(e.text));
    }
    final blocks = _blocks!;
    final json = e.files.where((f) => f.endsWith('.mitschrift.json')).firstOrNull;
    final free = [for (final t in n.todos) if (!t.added) t];

    Widget title(String s, {Widget? end}) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Row(children: [
              Expanded(child: Text(s, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
              if (end != null) end,
            ]),
          ),
        );
    ButtonStyle quiet() => TextButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 10));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(top: 6), child: MarkdownLite(meetingHead(e.text), selectable: false)),

      // Zusammenfassung
      title(tr('Zusammenfassung')),
      if (running != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 12),
            Expanded(child: Text(running.isEmpty ? tr('Wird gleich ausgewertet …') : running, style: TextStyle(fontSize: 15, color: c.muted))),
          ]),
        ),
      if (n.summary.isNotEmpty) MarkdownLite(n.summary, selectable: false),
      if (running == null && n.summary.isEmpty) ...[
        Text(n.error.isEmpty ? tr('Noch nicht ausgewertet.') : '${tr('Die Auswertung hat nicht geklappt:')} ${n.error}', style: TextStyle(fontSize: 15, height: 1.4, color: c.muted)),
        const SizedBox(height: 10),
        if (conv != null)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => app.analyseMeeting(conv, e),
              icon: const Icon(Icons.auto_awesome_outlined, size: 19),
              label: Text(tr('Zusammenfassung und Todos erstellen')),
            ),
          ),
      ] else if (running == null && n.error.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('${tr('Die Auswertung hat nicht geklappt:')} ${n.error}', style: TextStyle(fontSize: 14, color: c.muted))),
      if (n.questions.isNotEmpty && running == null) ...[
        const SizedBox(height: 12),
        Text(tr('Offen geblieben'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        for (final q in n.questions) Padding(padding: const EdgeInsets.only(top: 3), child: Text('• $q', style: const TextStyle(fontSize: 15, height: 1.4))),
        if (conv != null) Align(alignment: Alignment.centerLeft, child: TextButton(style: quiet().copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.only(right: 10))), onPressed: () => _addInfo(app, conv), child: Text(tr('Angaben ergänzen')))),
      ],

      // Todos
      if (conv != null && (n.summary.isNotEmpty || n.todos.isNotEmpty)) ...[
        title(tr('Todos'),
            end: free.length > 1
                ? TextButton(
                    style: quiet(),
                    onPressed: () async {
                      for (final t in free) {
                        await app.takeTodo(conv, e, t);
                      }
                      _said('${free.length} ${tr('Todos stehen im Zeitlauf')}');
                    },
                    child: Text(tr('Alle übernehmen')))
                : null),
        for (final t in n.todos) _todo(context, app, conv, t, blocks),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: quiet(),
            onPressed: () => _edit(app, conv, MeetingTodo(id: 'own-${newId()}', text: ''), fresh: true),
            icon: const Icon(Icons.add, size: 20),
            label: Text(tr('Eigenes Todo')),
          ),
        ),
      ],

      // Original
      if (blocks.isNotEmpty) ...[
        title(tr('Original'),
            end: json == null
                ? null
                : TextButton(
                    style: quiet(),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TranscriptViewerPage(path: json))),
                    child: Text(tr('Anhören und korrigieren')))),
        for (final b in blocks.take(_full ? _limit : _preview)) _block(context, app, conv, b, scheme, c),
        Wrap(spacing: 4, children: [
          if (_full && blocks.length > _limit) TextButton(style: quiet(), onPressed: () => setState(() => _limit += _page), child: Text('${tr('Weiterlesen')} (${blocks.length - _limit})')),
          if (blocks.length > _preview)
            TextButton.icon(
              style: quiet(),
              onPressed: () => setState(() {
                _full = !_full;
                _limit = _page;
                _jump = '';
              }),
              icon: Icon(_full ? Icons.expand_less : Icons.expand_more, size: 20),
              label: Text(tr(_full ? 'Einklappen' : 'Ganzes Original lesen')),
            ),
        ]),
        if (_full && e.files.any((f) => !f.endsWith('.mitschrift.json'))) FileGallery([for (final f in e.files) if (!f.endsWith('.mitschrift.json')) f]),
      ],
      if (n.summary.isNotEmpty && running == null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 46), shape: const StadiumBorder()),
              onPressed: app.runningHere ? null : () => app.send('/mitschrift ${tr('als Word-Protokoll ablegen')}'),
              icon: const Icon(Icons.description_outlined, size: 19),
              label: Text(tr('Als Word-Protokoll')),
            ),
          ),
        ),
    ]);
  }

  Widget _todo(BuildContext context, AppController app, Conversation conv, MeetingTodo t, List<OriginalBlock> blocks) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final item = app.notifier.todo(t.id);
    // Übernommen und im Zeitlauf nicht mehr da: dort gelöscht oder längst erledigt
    final done = t.added && (item == null || item.done);
    final sub = [
      if (t.who.isNotEmpty) t.who,
      if (t.due != null) whenText(t.due!, DateTime.now()) else if (t.when.isNotEmpty) t.when,
      if (t.added && !done) tr('im Zeitlauf'),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.surface.withValues(alpha: done ? 0.5 : 1),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _edit(app, conv, t),
          child: Padding(
            padding: EdgeInsets.fromLTRB(t.added ? 4 : 16, 6, 6, 6),
            child: Row(children: [
              if (t.added)
                SizedBox(
                  width: 46,
                  height: 46,
                  child: Checkbox(
                    value: done,
                    shape: const CircleBorder(),
                    semanticLabel: '${tr('Erledigt')}: ${t.text}',
                    onChanged: item == null ? null : (v) => v == true ? app.notifier.markDone(item) : app.notifier.reopen(item),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.text,
                        style: TextStyle(fontSize: 15.5, height: 1.35, fontWeight: FontWeight.w500, color: done ? c.muted : null, decoration: done ? TextDecoration.lineThrough : null)),
                    if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub, style: TextStyle(fontSize: 14, color: c.muted))),
                  ]),
                ),
              ),
              if (t.stamp.isNotEmpty)
                IconButton(tooltip: '${tr('Im Original zeigen')} (${t.stamp})', icon: Icon(Icons.format_quote, size: 20, color: c.muted), onPressed: () => _show(t.stamp, blocks)),
              if (!t.added)
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 10)),
                  onPressed: () => _take(app, conv, t),
                  child: Text(tr('Übernehmen')),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _block(BuildContext context, AppController app, Conversation? conv, OriginalBlock b, ColorScheme scheme, AppColors c) {
    final on = _jump.isNotEmpty && b.stamp == _jump;
    return Container(
      key: on ? _jumpKey : null,
      margin: const EdgeInsets.only(bottom: 4),
      padding: EdgeInsets.fromLTRB(on ? 10 : 0, 4, 0, 4),
      decoration: on ? BoxDecoration(color: scheme.onSurface.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)) : null,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (b.stamp.isNotEmpty || b.who.isNotEmpty)
              Text.rich(TextSpan(children: [
                if (b.who.isNotEmpty) TextSpan(text: '${b.who}  ', style: const TextStyle(fontWeight: FontWeight.w600)),
                TextSpan(text: b.stamp, style: TextStyle(color: c.muted)),
              ]), style: const TextStyle(fontSize: 13.5)),
            Text(b.text, style: const TextStyle(fontSize: 15, height: 1.45)),
          ]),
        ),
        if (conv != null && b.stamp.isNotEmpty)
          IconButton(
            tooltip: tr('Todo daraus machen'),
            icon: Icon(Icons.add_task, size: 19, color: c.muted),
            onPressed: () => _edit(app, conv, MeetingTodo(id: 'own-${newId()}', text: b.text.length > 160 ? '${b.text.substring(0, 160)}…' : b.text, who: '', stamp: b.stamp), fresh: true),
          ),
      ]),
    );
  }
}

/// Todo bearbeiten: Text, zuständig, Frist. Ergebnis: MeetingTodo = speichern, false = löschen.
class _TodoDialog extends StatefulWidget {
  const _TodoDialog({required this.todo, required this.fresh});
  final MeetingTodo todo;
  final bool fresh;

  @override
  State<_TodoDialog> createState() => _TodoDialogState();
}

class _TodoDialogState extends State<_TodoDialog> {
  late final _text = TextEditingController(text: widget.todo.text);
  late final _who = TextEditingController(text: widget.todo.who);
  late DateTime? _due = widget.todo.due;

  @override
  void dispose() {
    _text.dispose();
    _who.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _due != null && _due!.isAfter(now) ? _due! : now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: _due == null ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay.fromDateTime(_due!));
    if (!mounted) return;
    setState(() => _due = DateTime(d.year, d.month, d.day, t?.hour ?? 9, t?.minute ?? 0));
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    DateTime at(int days) => DateTime(now.year, now.month, now.day + days, 9);
    final quick = [(tr('Morgen'), at(1)), (tr('Nächste Woche'), at(8 - now.weekday))];
    return AlertDialog(
      title: Text(tr(widget.fresh ? 'Neues Todo' : 'Todo')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: _text, autofocus: widget.fresh, minLines: 1, maxLines: 5, decoration: InputDecoration(labelText: tr('Was ist zu tun?')), onChanged: (_) => setState(() {})),
            const SizedBox(height: 12),
            TextField(controller: _who, decoration: InputDecoration(labelText: tr('Wer?'))),
            const SizedBox(height: 16),
            Text(_due == null ? tr('Ohne Termin') : '${tr('Erinnern:')} ${whenText(_due!, now)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (label, d) in quick) ActionChip(label: Text(label), onPressed: () => setState(() => _due = d)),
              ActionChip(avatar: const Icon(Icons.event, size: 18), label: Text(tr('Datum wählen')), onPressed: _pick),
              if (_due != null) ActionChip(label: Text(tr('Ohne Termin')), onPressed: () => setState(() => _due = null)),
            ]),
          ]),
        ),
      ),
      actions: [
        if (!widget.fresh) TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Löschen'))),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Abbrechen'))),
        FilledButton(
          onPressed: _text.text.trim().isEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  MeetingTodo(
                      id: widget.todo.id,
                      text: _text.text.trim(),
                      who: _who.text.trim(),
                      when: _due == widget.todo.due ? widget.todo.when : '',
                      due: _due,
                      stamp: widget.todo.stamp,
                      added: widget.todo.added)),
          child: Text(tr(widget.fresh ? 'Übernehmen' : 'Speichern')),
        ),
      ],
    );
  }
}
