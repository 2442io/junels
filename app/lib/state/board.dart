// Dashboard: woher ein Eintrag stammt (Skill, Automatisch, Team, Agent …) und wie er heißt.
// Ohne Oberfläche, damit es sich prüfen lässt.

import '../data/models.dart';

enum BoardFrom { chat, agent, skill, team, auto, flow, watch, web, voice, extern, guide, reminder, memory, update }

/// Herkunft aus einer Kennung wie „prompt:…“ oder „flow:…“
BoardFrom? boardFromId(String? id) {
  if (id == null || id.isEmpty) return null;
  bool s(String p) => id.startsWith(p);
  if (s('prompt:') || s('plan-') || s('routine-') || s('live-')) return BoardFrom.auto;
  if (s('flow:') || s('flowrun-')) return BoardFrom.flow;
  if (s('watch:')) return BoardFrom.watch;
  if (s('job:')) return BoardFrom.web;
  if (s('voice:')) return BoardFrom.voice;
  if (id == 'mcp') return BoardFrom.extern;
  return null;
}

/// Zeichen und Leerraum am Anfang einer Herkunft („⏱ Morgen-Briefing“) weglassen.
String _plain(String s) => s.replaceFirst(RegExp(r'^[^\p{L}\d]+', unicode: true), '').trim();

/// Woher kommt das? (Art, Name) – der Name ist leer, wenn die Art allein alles sagt.
(BoardFrom, String) boardFrom(Conversation c, {ChatEntry? entry}) {
  if (entry == null && c.guide?['state'] == 'aktiv') return (BoardFrom.guide, '');
  final e = entry ?? c.entries.where((e) => e.role == 'assistant').lastOrNull;
  final id = boardFromId(e?.originId) ?? boardFromId(c.id);
  if (id != null) return (id, _plain(e?.origin ?? ''));
  final skill = (e?.skill ?? '').trim();
  if (skill.startsWith('Team ') || skill == 'Team') return (BoardFrom.team, skill == 'Team' ? '' : skill.substring(5).trim());
  if (e?.crew != null) return (BoardFrom.team, '');
  if (skill.isNotEmpty) return (BoardFrom.skill, skill);
  final cmd = _command.firstMatch(c.entries.where((e) => e.role == 'user').lastOrNull?.text ?? '');
  if (cmd != null) return (BoardFrom.skill, cmd.group(1)!);
  if (e != null && e.steps.any((s) => (s.tool ?? '').isNotEmpty)) return (BoardFrom.agent, '');
  return (BoardFrom.chat, '');
}

final _command = RegExp(r'^\s*/([a-z0-9äöüß_-]{2,})\s+(?=\S)', caseSensitive: false);

/// Titel ohne den Befehl davor – der steht schon als Herkunft da: „/buergerbot wie beantrage ich …“ → „Wie beantrage ich …“.
String boardTitle(String title) {
  final t = title.replaceFirst(_command, '').trim();
  if (t.isEmpty || t == title.trim()) return title.trim();
  return t[0].toUpperCase() + t.substring(1);
}

/// Worauf es ankommt: die Frage am Ende einer Antwort, nicht ihr Anfang.
String boardQuestion(String text, {int max = 180}) {
  final lines = [
    for (final l in text.replaceAll(RegExp(r'[*_#>`|]'), '').split('\n'))
      if (l.trim().isNotEmpty) l.trim()
  ];
  if (lines.isEmpty) return '';
  var q = lines.last;
  if (q.length > max) {
    // langer Absatz: nur sein letzter Satz
    final cut = q.lastIndexOf(RegExp(r'[.!?:]\s'), q.length - 2);
    if (cut > 0) q = q.substring(cut + 1).trim();
  }
  return q.length > max ? '${q.substring(0, max).trimRight()} …' : q;
}
