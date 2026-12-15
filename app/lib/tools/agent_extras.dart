// Werkzeuge: Ziele (Plan, Fortschritt, abhaken) und Teilaufgaben (mehrere Fragen nacheinander oder parallel erledigen).

import 'package:agent_engine/agent_engine.dart';

class GoalsTool extends AgentTool {
  GoalsTool({required this.overview, required this.create, required this.tick, required this.note, required this.replan});
  final String Function() overview;
  final Future<String> Function(String text) create;
  final Future<String> Function(String goal, String step) tick;
  final Future<String> Function(String goal, String text, double? value) note;
  final Future<String> Function(String goal) replan;

  @override
  String get name => 'ziele';
  @override
  String get title => 'Ziele';
  @override
  String get keywords => 'ziel ziele plan vorhaben vornehmen erreichen fortschritt schritt abhaken erledigt bis märz monat jahr';
  @override
  String get description => 'Die Ziele des Nutzers mit Plan: anzeigen (liste – Fortschritt, nächste Schritte, Überfälliges), '
      'neu anlegen (neu – Junels macht einen Plan mit Schritten und Fristen), einen Schritt abhaken (erledigt), '
      'Fortschritt notieren (notiz – was passiert ist, was hakt, optional neuer Messwert wie „1200 € gespart“) '
      'oder den Plan neu machen (plan – wenn der Nutzer hinterherhinkt oder sich etwas geändert hat).';
  @override
  List<ToolParam> get params => const [
        ToolParam('aktion', ParamType.enumeration, 'liste, neu, erledigt, notiz oder plan', values: ['liste', 'neu', 'erledigt', 'notiz', 'plan']),
        ToolParam('text', ParamType.string, 'neu: das Ziel in einem Satz („bis März ein neues Auto“); erledigt/notiz/plan: Teil des Ziel-Titels'),
        ToolParam('schritt', ParamType.string, 'erledigt: Teil des Schritt-Textes; notiz: was passiert ist ("" sonst)'),
        ToolParam('wert', ParamType.string, 'notiz: neuer Messwert als Zahl, z. B. 1200 ("" sonst)'),
      ];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final a = '${args['aktion'] ?? 'liste'}';
    final text = '${args['text'] ?? ''}'.trim();
    switch (a) {
      case 'neu':
        if (text.length < 3) throw ToolException('text fehlt: Welches Ziel?');
        return create(text);
      case 'erledigt':
        return tick(text, '${args['schritt'] ?? ''}'.trim());
      case 'notiz':
        final v = double.tryParse('${args['wert'] ?? ''}'.trim().replaceAll(RegExp(r'[^\d,.-]'), '').replaceAll(',', '.'));
        return note(text, '${args['schritt'] ?? ''}'.trim(), v);
      case 'plan':
        return replan(text);
      default:
        return overview();
    }
  }
}

/// Unteragenten: zerlegt einen Auftrag in Teilaufgaben, die jede für sich mit Recherche-Werkzeugen erledigt wird –
/// mit Cloud oder Junels-Rechner gleichzeitig, sonst nacheinander auf dem Gerät.
class SubtasksTool extends AgentTool {
  SubtasksTool(this.runAll);
  final Future<String> Function(List<String> tasks, ToolContext ctx) runAll;

  @override
  String get name => 'teilaufgaben';
  @override
  String get title => 'Teilaufgaben';
  @override
  String get keywords => 'vergleiche vergleich parallel gleichzeitig mehrere anbieter optionen recherchiere jeweils je für jeden teilaufgaben';
  @override
  String get description => 'Erledigt 2–4 unabhängige Teilaufgaben getrennt (z. B. „Preise von Anbieter A“, „… B“, „… C“) und liefert '
      'die Ergebnisse gesammelt zurück. Gut für Vergleiche: danach selbst zusammenfassen.';
  @override
  bool get requiresNetwork => true;
  @override
  Duration? get timeout => const Duration(minutes: 8);
  @override
  List<ToolParam> get params => const [
        ToolParam('aufgaben', ParamType.string, 'Die Teilaufgaben, je Zeile eine (2 bis 4), jede für sich verständlich'),
      ];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final tasks = [
      for (final l in '${args['aufgaben'] ?? ''}'.split(RegExp(r'\n|;|\|')))
        if (l.trim().replaceFirst(RegExp(r'^(\d+[.)]|[-*•])\s*'), '').length > 3) l.trim().replaceFirst(RegExp(r'^(\d+[.)]|[-*•])\s*'), ''),
    ];
    if (tasks.length < 2) throw ToolException('Bitte 2 bis 4 Teilaufgaben, je Zeile eine.');
    return runAll(tasks.take(4).toList(), ctx);
  }
}


/// Was Junels in einem Zeitraum gelernt hat (Gedächtnis, Wissensnetz, gelernte Wege, Quellen, Ziele).
class LearnedTool extends AgentTool {
  LearnedTool(this.report);
  final String Function(String period) report;

  @override
  String get name => 'gelernt';
  @override
  String get title => 'Was Junels gelernt hat';
  @override
  String get keywords => 'gelernt dazugelernt gemerkt neu heute gestern woche lernen wissen';
  @override
  String get description => 'Was Junels in einem Zeitraum dazugelernt hat: über den Nutzer Gemerktes, neue Punkte im Wissensnetz, '
      'gelernte und gescheiterte Wege auf Websites, gelesene Wissensquellen, Ziele.';
  @override
  List<ToolParam> get params => const [ToolParam('zeitraum', ParamType.string, 'heute, gestern, woche oder monat')];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async => report('${args['zeitraum'] ?? 'heute'}');
}
