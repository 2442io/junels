// Agents anlegen lassen: Wunsch beschreiben, Belvin entwirft, du siehst den Entwurf und speicherst.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/agent_maker.dart';
import '../state/agent_teams.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/voice_service.dart' show appLog;
import 'kind_mark.dart';
import 'profile_editor.dart';
import 'theme.dart';

/// Öffnet das Blatt. Mit [team] kommen die neuen Agents gleich ins Team. Liefert, was angelegt wurde.
Future<List<AgentProfile>> makeAgents(BuildContext context, {AgentTeam? team}) async =>
    await showModalBottomSheet<List<AgentProfile>>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 680),
      builder: (_) => AgentMakerSheet(team: team),
    ) ??
    const [];

class AgentMakerSheet extends StatefulWidget {
  const AgentMakerSheet({super.key, this.team, this.drafts});
  final AgentTeam? team;

  /// Fertige Entwürfe (Bilder für die Prüfung)
  final List<AgentDraft>? drafts;

  @override
  State<AgentMakerSheet> createState() => _AgentMakerSheetState();
}

class _AgentMakerSheetState extends State<AgentMakerSheet> {
  final _wish = TextEditingController();
  late List<AgentDraft> _drafts = widget.drafts ?? [];
  final _open = <AgentDraft>{};
  bool _busy = false;
  String _note = '';

  @override
  void dispose() {
    _wish.dispose();
    super.dispose();
  }

  Future<void> _draft() async {
    final app = AppScope.read(context);
    final wish = _wish.text.trim();
    if (wish.isEmpty || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _note = '';
    });
    var found = <AgentDraft>[];
    try {
      found = await app.draftAgents(wish, team: widget.team);
    } catch (e) {
      appLog('Agents', 'Entwurf: $e', error: true);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (found.isNotEmpty) {
        _drafts = found;
      } else {
        _note = tr('Daraus konnte ich keinen Agent bauen. Ist ein Modell geladen? Beschreib sonst etwas genauer, was er tun soll.');
      }
    });
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    final out = await app.saveDrafts([for (final d in _drafts) if (d.keep) d], team: widget.team);
    if (mounted) Navigator.pop(context, out);
  }

  /// Ohne Modell: von Hand
  Future<void> _byHand() async {
    final app = AppScope.read(context);
    final p = AgentProfile(id: newId(), name: tr('Neuer Agent'), systemPrompt: _wish.text.trim().isEmpty ? tr('Du bist …') : _wish.text.trim());
    await editProfile(context, p, makeDefault: false);
    final saved = app.profiles.where((x) => x.id == p.id).toList();
    if (saved.isEmpty || !mounted) return;
    final team = widget.team;
    if (team != null && team.add(p.id)) app.saveTeam(team);
    Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final keep = _drafts.where((d) => d.keep).length;
    final room = widget.team == null ? 99 : AgentTeam.maxMembers - widget.team!.members.length;
    String toolName(String n) => app.tools.where((t) => t.name == n).firstOrNull?.title ?? n;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_drafts.isEmpty ? tr('Agent anlegen lassen') : tr('So würde ich es einrichten'), style: const TextStyle(fontSize: 22, height: 1.25, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(
              _drafts.isEmpty
                  ? (widget.team == null ? tr('Beschreib, was er können soll. Belvin schreibt Anleitung und wählt Werkzeuge.') : '${tr('Beschreib, wer im Team fehlt. Er kommt gleich in')} „${widget.team!.name}“.')
                  : tr('Noch ist nichts gespeichert. Tippe auf einen Agent, um seine Anleitung zu lesen oder zu ändern.'),
              style: const TextStyle(fontSize: 15.5, height: 1.45)),
          const SizedBox(height: 16),
          if (_drafts.isEmpty) ...[
            TextField(
              controller: _wish,
              autofocus: widget.drafts == null,
              enabled: !_busy,
              minLines: 3,
              maxLines: 8,
              decoration: InputDecoration(hintText: tr('z. B. Ein Agent, der Förderungen in Österreich sucht und die Fristen prüft')),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in [tr('Prüft Verträge auf Fristen und Kosten'), tr('Plant Reisen mit Bahn und Hotel'), tr('Drei Agents für einen Launch')])
                ActionChip(label: Text(s), onPressed: _busy ? null : () => setState(() => _wish.text = s)),
            ]),
          ] else
            for (final d in _drafts)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: c.well,
                  borderRadius: BorderRadius.circular(24),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => setState(() => _open.contains(d) ? _open.remove(d) : _open.add(d)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 10, 16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          const KindMark.agent(size: 28),
                          const SizedBox(width: 10),
                          Expanded(child: Text(d.name, style: const TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w600))),
                          if (_drafts.length > 1) Checkbox(value: d.keep, onChanged: (v) => setState(() => d.keep = v ?? false)) else Icon(_open.contains(d) ? Icons.expand_less : Icons.expand_more, size: 22),
                        ]),
                        if (d.duty.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2, right: 8), child: Text(d.duty, style: const TextStyle(fontSize: 15, height: 1.4))),
                        const SizedBox(height: 10),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final t in d.tools.isEmpty ? [''] : d.tools)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(14)),
                              child: Text(t.isEmpty ? tr('alle Werkzeuge') : tr(toolName(t)), style: const TextStyle(fontSize: 13.5)),
                            ),
                        ]),
                        if (_open.contains(d)) ...[
                          const SizedBox(height: 12),
                          TextFormField(initialValue: d.name, decoration: InputDecoration(labelText: tr('Name')), onChanged: (v) => d.name = v.trim().isEmpty ? d.name : v.trim()),
                          const SizedBox(height: 10),
                          TextFormField(initialValue: d.prompt, minLines: 4, maxLines: 14, decoration: InputDecoration(labelText: tr('Anleitung'), alignLabelWithHint: true), onChanged: (v) => d.prompt = v.trim().isEmpty ? d.prompt : v.trim()),
                        ],
                      ]),
                    ),
                  ),
                ),
              ),
          if (_note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_note, style: TextStyle(fontSize: 15, height: 1.45, color: c.amber))),
          if (keep > room) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${tr('Im Team ist noch Platz für')} $room. ${tr('Die übrigen werden angelegt, aber nicht ins Team gesetzt.')}', style: const TextStyle(fontSize: 14.5, height: 1.4))),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.call, foregroundColor: AppColors.onCall, minimumSize: const Size(0, 54), shape: const StadiumBorder()),
            onPressed: _busy || (_drafts.isNotEmpty && keep == 0) ? null : (_drafts.isEmpty ? _draft : _save),
            child: _busy
                ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5)),
                    const SizedBox(width: 12),
                    Text(tr('Belvin entwirft …'), style: const TextStyle(fontSize: 16)),
                  ])
                : Text(_drafts.isEmpty ? tr('Entwerfen') : (keep > 1 ? '$keep ${tr('Agents anlegen')}' : tr('Agent anlegen')), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 6),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: scheme.onSurface, minimumSize: const Size(0, 48)),
            onPressed: _busy ? null : (_drafts.isEmpty ? _byHand : () => setState(() => _drafts = [])),
            child: Text(_drafts.isEmpty ? tr('Lieber selbst einrichten') : tr('Anders beschreiben'), style: const TextStyle(fontSize: 15.5)),
          ),
        ]),
      ),
    );
  }
}
