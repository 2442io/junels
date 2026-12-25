// Belvin kennt sich selbst: Hilfe-Artikel und „Was ist neu“ als Wissen für den Agenten. Der Agent kann darin
// suchen, um Fragen zur App zu beantworten („Wie erstelle ich Apps?“), und auf Wunsch den Bereich öffnen.

import 'package:agent_engine/agent_engine.dart';

import '../ui/help_page.dart' show helpContextFor;
import '../ui/info_pages.dart' show changelog;
import '../ui/targets.dart' show appTargets, openTarget;

String _norm(String t) => t.toLowerCase().replaceAll(RegExp(r'[^a-zäöüß0-9 ]'), ' ');

/// Passende Punkte aus „Was ist neu“ (neueste zuerst).
String changelogContextFor(String q, {int max = 4}) {
  const skip = {'belvin', 'junels', 'wie', 'was', 'ich', 'man', 'kann', 'kannst', 'gibt', 'eine', 'einen', 'neu', 'neue', 'neues', 'version', 'bitte', 'diese'};
  final words = {for (final w in _norm(q).split(' ')) if (w.length >= 4 && !skip.contains(w)) w};
  if (words.isEmpty) return '';
  final hits = <(int, String)>[];
  for (final (ver, bullets) in changelog.take(60)) {
    for (final b in bullets) {
      final n = _norm(b);
      var score = 0;
      for (final w in words) {
        if (n.contains(w) || (w.length >= 6 && n.contains(w.substring(0, w.length - 1)))) score++;
      }
      if (score >= (words.length >= 3 ? 2 : 1)) hits.add((score, 'Neu in $ver: $b'));
    }
  }
  hits.sort((a, b) => b.$1.compareTo(a.$1));
  return hits.take(max).map((h) => '- ${h.$2}').join('\n');
}

/// Wissen über Belvin für eine Frage: Hilfe-Artikel + passende Neuigkeiten.
String appKnowledgeFor(String q, {int articles = 2, int maxChars = 2600}) {
  final help = helpContextFor(q, max: articles, maxChars: maxChars);
  final news = changelogContextFor(q, max: 3);
  return [
    if (help.isNotEmpty) help,
    if (news.isNotEmpty) '## Aus „Was ist neu“\n$news',
  ].join('\n\n');
}

class JunelsHelpTool extends AgentTool {
  @override
  String get name => 'junels_hilfe';
  @override
  String get title => 'Belvin-Hilfe';
  @override
  String get keywords => 'hilfe belvin junels app funktion einstellung wo finde wie geht anleitung neu version zeig bereich öffnen';
  @override
  String get description => 'Wissen über Belvin selbst (Hilfe und „Was ist neu“). aktion=suchen mit frage, wenn der Nutzer fragt, wie etwas in '
      'Belvin geht, wo er etwas findet oder was neu ist – antworte dann aus dem Ergebnis, nicht aus dem Gedächtnis. aktion=zeigen öffnet '
      'einen Bereich der App (nur wenn der Nutzer ihn sehen will: „zeig mir …“, „bring mich zu …“). Bereiche: ${appTargets.keys.join(', ')}.';
  @override
  List<ToolParam> get params => [
        const ToolParam('aktion', ParamType.enumeration, 'suchen oder zeigen', values: ['suchen', 'zeigen']),
        const ToolParam('frage', ParamType.string, 'Frage oder Stichworte (bei suchen)'),
        ToolParam('bereich', ParamType.enumeration, 'Bereich (bei zeigen)', values: appTargets.keys.toList()),
      ];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final action = '${args['aktion'] ?? 'suchen'}';
    if (action == 'zeigen') {
      final target = '${args['bereich'] ?? ''}'.trim();
      final info = appTargets[target];
      if (info == null) throw ToolException('Unbekannter Bereich „$target“. Möglich: ${appTargets.keys.join(', ')}');
      if (!openTarget(target)) throw ToolException('Der Bereich lässt sich gerade nicht öffnen.');
      return 'Geöffnet: ${info.$1} (${info.$2}). Sag dem Nutzer in einem Satz, was er dort findet.';
    }
    final q = '${args['frage'] ?? ''}'.trim();
    if (q.isEmpty) throw ToolException('frage fehlt');
    final k = appKnowledgeFor(q, articles: 3, maxChars: 3600);
    if (k.isEmpty) {
      return 'In der Hilfe steht dazu nichts Passendes. Bereiche der App: '
          '${appTargets.entries.map((e) => '${e.value.$1} (${e.value.$2})').join('; ')}. Sag ehrlich, wenn du es nicht sicher weißt.';
    }
    return '$k\n\n(Quelle: Belvin-Hilfe. Antworte kurz und konkret mit den Schritten; biete an, den Bereich zu zeigen.)';
  }
}
