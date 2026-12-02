// Prüft die Werkzeug-Regeln (ToolRouter) gegen Testsätze. Aufruf aus packages/agent_engine:
//   cp ../../scripts/routing/check_rules.dart test/_r.dart && dart run test/_r.dart ../../scripts/routing/dataset.tsv /tmp/out.tsv; rm test/_r.dart
import 'dart:io';
import 'package:agent_engine/agent_engine.dart';

const names = ['browser','calculator','calendar_add','calendar_list','call_phone','compose_email','compose_whatsapp','computer','contacts_search','control_app','create_chart','create_document','create_excel','create_presentation','create_word','datetime','edit_file','file_move','file_rename','file_search','find_loose_ends','generate_image','json_query','knowledge_search','mail_inbox','news','read_file','remember','recall_memory','save_prompt','search_history','send_notification','site_search','skill_erstellen','text_search','weather','web_fetch','web_search','write_artifact','set_alarm','set_timer'];

String intentOf(List<String> t) {
  bool has(Iterable<String> n) => t.any(n.contains);
  if (has(['computer','control_app','browser'])) return 'app';
  if (has(['calendar_add','calendar_list'])) return 'calendar';
  if (has(['mail_inbox','compose_email'])) return 'mail';
  if (has(['send_notification','set_alarm','set_timer'])) return 'reminder';
  if (has(['generate_image'])) return 'image';
  if (has(['weather'])) return 'weather';
  if (has(['remember','recall_memory'])) return 'memory';
  if (has(['read_file','knowledge_search','edit_file','text_search','file_search'])) return 'file';
  if (has(['web_search','news','web_fetch','site_search'])) return 'web';
  return 'chat';
}

void main(List<String> a) {
  final lines = File(a[0]).readAsLinesSync().skip(1).where((l) => l.trim().isNotEmpty);
  var ok = 0, lk = 0, n = 0;
  final out = StringBuffer('text\tgold\tpred\tgold_lookup\tpred_lookup\n');
  for (final l in lines) {
    final p = l.split('\t');
    final sel = ToolRouter.select<String>(names, (x) => (name: x, title: '', description: ''), p[0]);
    final req = ToolRouter.requiredToolFor(p[0]);
    final tools = [...sel, if (req != null) req];
    final pred = intentOf(tools);
    final look = tools.any((t) => const ['web_search','news','web_fetch','site_search','weather'].contains(t)) ? '1' : '0';
    n++;
    if (pred == p[1]) ok++;
    if (look == p[2]) lk++;
    out.writeln('${p[0]}\t${p[1]}\t$pred\t${p[2]}\t$look');
  }
  File(a[1]).writeAsStringSync(out.toString());
  print('Regeln: Absicht $ok/$n richtig, Nachschauen $lk/$n richtig');
}
