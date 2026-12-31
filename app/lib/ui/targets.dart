// Bereiche der App mit Namen – zum Hinspringen aus der Tour, aus der Hilfe („Öffnen“) und für Belvin selbst
// („Zeig mir die Gadgets“). Ein Ziel öffnet immer von der Startseite aus, damit sich keine Seiten stapeln.

import 'package:flutter/material.dart';

import 'documents_page.dart' show openDocuments;
import 'gallery_page.dart' show openGallery;
import 'goals_page.dart' show openGoals;
import 'graph_page.dart' show openGraph;
import 'timeline_page.dart' show openHistory;
import 'nav.dart';
import 'recipes_page.dart' show openRecipes;
import 'settings_page.dart' show openSettings;
import 'system_check.dart' show openSystemCheck;
import 'team_page.dart' show openTeam;

/// Ziel → (Name für Menschen, Beschreibung für das Modell)
const appTargets = <String, (String, String)>{
  'start': ('Dashboard', 'Startseite/Übersicht: was wartet, läuft und neu ist, Wetter'),
  'inbox': ('Zeitlauf', 'alles nach Zeit: was wartet, was kommt, Ergebnisse, Meldungen, Benachrichtigungen, frühere Chats'),
  'extensions': ('Extensions', 'alles an einem Ort: Skills, Automatisierung, Gadgets (Mini-Apps), Code scannen – suchen und filtern'),
  'skills': ('Skills', 'Skills mit Eingaben, geplante Skills, Beobachtungen, Abläufe, „Im Blick“ (Mac)'),
  'tasks': ('Geplante Aufgaben', 'regelmäßige Aufgaben wie die Morgen-Übersicht'),
  'knowledge': ('Wissen & Gedächtnis', 'Notizen, Gedächtnis, Vorlagen'),
  'graph': ('Wissensnetz', 'Projekte und Zusammenhänge'),
  'documents': ('Dokumente', 'alles, was in Chats entstanden ist, auch Mini-Apps und Bild-Fassungen'),
  'team': ('Team & Freigaben', 'was gerade läuft, was auf deine Freigabe wartet (mit Urteil der Kontrolle), was fertig ist; Fachrollen und Kontrolle an/aus'),
  'gallery': ('Gadgets', 'Mini-Apps (Gadgets) und Skills von Belvin, vom Team, eigene – neues Gadget bauen'),
  'history': ('Alles durchsuchen', 'Verlauf: Suche über Chats, Gespräche, Ergebnisse'),
  'goals': ('Ziele', 'Ziele mit Coaching'),
  'recipes': ('Gelernte Wege', 'wie Belvin Aufgaben gelöst hat'),
  'activity': ('Aktivität & Überwachung', 'was Belvin getan hat'),
  'help': ('Hilfe', 'alle Funktionen erklärt'),
  'systemcheck': ('Systemcheck', 'Modelle laden, Gerät prüfen'),
  'settings': ('Einstellungen', 'alle Einstellungen'),
  'settings:ki': ('Einstellungen → KI', 'Modelle, Voice, Agent'),
  'settings:ext': ('Einstellungen → Verbindungen & Web', 'Erweiterungen, Apps steuern, Web'),
  'settings:app': ('Einstellungen → Darstellung & Mitteilungen', 'Aussehen, Figur, Benachrichtigungen'),
  'settings:account': ('Einstellungen → Konto & Daten', 'SSO, Abgleich, Sicherung'),
  'settings:maint': ('Einstellungen → Updates & Wartung', 'Updates, Protokoll'),
};

/// Zurück zur Startseite (alle Unterseiten schließen).
void popToStart([BuildContext? context]) {
  final nav = context != null ? Navigator.of(context) : ShellControls.navigatorKey.currentState;
  nav?.popUntil((r) => r.isFirst);
}

/// Öffnet ein Ziel – [context] darf fehlen (dann der Navigator der App). Gibt false zurück, wenn es das Ziel nicht gibt.
bool openTarget(String target, [BuildContext? context]) {
  final ctx = context ?? ShellControls.navigatorKey.currentContext;
  if (ctx == null) return false;
  final t = target.trim().toLowerCase();
  if (t == 'start' || t == 'chat') {
    popToStart(ctx);
    return true;
  }
  if (t == 'systemcheck') {
    popToStart(ctx);
    openSystemCheck(ctx);
    return true;
  }
  if (t.startsWith('settings')) {
    popToStart(ctx);
    openSettings(ctx, section: t.contains(':') ? t.split(':')[1] : null);
    return true;
  }
  final section = AppSection.values.where((x) => x.name == t).firstOrNull;
  if (section != null) {
    openSection(ctx, section);
    return true;
  }
  final Future<void> Function(BuildContext)? open = switch (t) {
    'documents' => openDocuments,
    'gallery' => openGallery,
    'team' => openTeam,
    'goals' => openGoals,
    'graph' => openGraph,
    'history' => (c) => openHistory(c),
    'recipes' => openRecipes,
    _ => null,
  };
  if (open == null) return false;
  popToStart(ctx);
  open(ctx);
  return true;
}
