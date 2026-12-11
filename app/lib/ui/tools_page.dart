// Design „Begleiter“ am Handy: die drei Orte (Heute · Verlauf · Werkzeuge) als Kopfleiste
// und die Seite „Werkzeuge“, die alle Bereiche und Einstellungen an einem Ort bündelt.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import 'call_page.dart';
import 'conversation_page.dart';
import 'nav.dart';
import 'profile_picker.dart';
import 'system_check.dart';
import 'theme.dart';
import 'transcribe_page.dart';
import 'update_page.dart';

/// Kopfleiste statt Menü-Knopf: drei Orte links, das aktive Modell rechts.
class PlacesBar extends StatelessWidget implements PreferredSizeWidget {
  const PlacesBar({super.key, required this.app, required this.place, required this.onPlace});
  final AppController app;
  final int place;
  final ValueChanged<int> onPlace;

  static const places = ['Heute', 'Verlauf', 'Werkzeuge'];

  @override
  Size get preferredSize => const Size.fromHeight(62);

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final todo = app.todoCount;
    final (dot, model) = switch (app.status) {
      EngineStatus.ready => (c.mint, app.loadedModel?.displayName ?? tr('bereit')),
      EngineStatus.loading => (c.amber, tr('lädt …')),
      EngineStatus.error => (c.red, tr('Fehler')),
      EngineStatus.none => (c.faint, tr('Modell')),
    };
    Widget seg(int i) {
      final on = i == place;
      return Semantics(
        selected: on,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => onPlace(i),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: on ? c.mint : Colors.transparent, borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(tr(places[i]),
                  style: TextStyle(fontSize: 14, fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: on ? scheme.onPrimary : scheme.onSurface)),
              if (i == 0 && todo > 0) ...[
                const SizedBox(width: 6),
                Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.amber, borderRadius: BorderRadius.circular(9)),
                  child: Text(todo > 99 ? '99+' : '$todo', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF2A2208))),
                ),
              ],
            ]),
          ),
        ),
      );
    }

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(23)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < places.length; i++) seg(i)]),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Aktives Modell – antippen: Modelle, Systemcheck
          Tooltip(
            message: tr('Modell & Systemcheck'),
            child: InkWell(
              borderRadius: BorderRadius.circular(23),
              onTap: () => openSystemCheck(context),
              child: Container(
                height: 46,
                constraints: const BoxConstraints(maxWidth: 124),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(23)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                  const SizedBox(width: 7),
                  Flexible(child: Text(model, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: Ui.mono, fontSize: 11, color: scheme.onSurface))),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// „Werkzeuge“: alles, was Junels kann, und alles zum Einrichten – nichts liegt mehr im Seitenmenü versteckt.
class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key, required this.app, this.onArtifacts});
  final AppController app;
  final VoidCallback? onArtifacts;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final skills = app.skills.enabled.length;
    final todo = app.todoCount;
    final update = app.updates.available.value != null;
    final ready = app.status == EngineStatus.ready && !app.running;
    Widget head(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
          child: Text(s.toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.7, color: c.muted)),
        );
    final can = <_Tool>[
      _Tool(Icons.graphic_eq, tr('Gespräch'), tr('Einfach losreden'), ready ? () => openConversation(context) : null),
      _Tool(AppSection.skills.icon, tr('Skills & Abläufe'), tr('Fertige Abläufe für dich'), () => openSection(context, AppSection.skills),
          badge: skills > 0 ? '$skills' : null),
      _Tool(AppSection.prompts.icon, AppSection.prompts.title, tr('Eigene Aufträge auf Knopfdruck'), () => openSection(context, AppSection.prompts)),
      _Tool(AppSection.tasks.icon, AppSection.tasks.title, tr('Was von selbst läuft'), () => openSection(context, AppSection.tasks)),
      _Tool(AppSection.flows.icon, AppSection.flows.title, tr('Mehrere Schritte nacheinander'), () => openSection(context, AppSection.flows)),
      _Tool(AppSection.watch.icon, AppSection.watch.title, tr('Seiten und Preise im Blick'), () => openSection(context, AppSection.watch)),
      _Tool(AppSection.knowledge.icon, AppSection.knowledge.title, tr('Was Junels über dich weiß'), () => openSection(context, AppSection.knowledge),
          dot: app.memory.pending.isNotEmpty),
      _Tool(Icons.phone_forwarded_outlined, tr('Anrufen lassen'), tr('Junels telefoniert für dich'), () => openCallAssistant(context)),
      _Tool(Icons.mic_none, tr('Mitschrift'), tr('Besprechungen mitschreiben'), () => openTranscriber(context)),
      _Tool(Icons.inbox_outlined, tr('Ergebnisse'), tr('Was von selbst erledigt wurde'), () => app.openFeed(),
          badge: app.feedUnread > 0 ? '${app.feedUnread}' : null),
      _Tool(Icons.dashboard_outlined, tr('Artefakte & Metriken'), tr('Dateien und Zahlen des Chats'), onArtifacts),
      _Tool(AppSection.inbox.icon, AppSection.inbox.title, tr('Was auf dich wartet'), () => openSection(context, AppSection.inbox),
          badge: todo > 0 ? '$todo' : null),
    ];
    final setup = <_Tool>[
      _Tool(Icons.bolt_outlined, tr('Modelle & Systemcheck'), app.loadedModel?.displayName ?? tr('Kein Modell geladen'), () => openSystemCheck(context)),
      _Tool(Icons.badge_outlined, tr('Profil'), tr(app.profileFor(app.current).name), () => openProfilePicker(context)),
      _Tool(AppSection.settings.icon, AppSection.settings.title, tr('Guardrails, Stimme, Darstellung, Sicherung'), () => openSection(context, AppSection.settings)),
      _Tool(AppSection.activity.icon, AppSection.activity.title, tr('Alles, was Junels getan hat'), () => openSection(context, AppSection.activity)),
      _Tool(AppSection.analytics.icon, AppSection.analytics.title, tr('Nutzung und Bewertungen'), () => openSection(context, AppSection.analytics)),
      _Tool(Icons.system_update_alt, tr('Versionen & Update'), update ? tr('Neue Version verfügbar') : tr('Was neu ist'), () => openUpdates(context), dot: update),
      _Tool(AppSection.help.icon, AppSection.help.title, tr('Anleitungen und Ideen zum Ausprobieren'), () => openSection(context, AppSection.help)),
    ];
    return LayoutBuilder(builder: (context, box) {
      final cols = box.maxWidth >= 560 ? 3 : 2;
      final w = (box.maxWidth - 32 - (cols - 1) * 8) / cols;
      return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        head(tr('Was Junels kann')),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final t in can) SizedBox(width: w, child: _ToolTile(t))]),
        head(tr('Einrichten')),
        Material(
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: c.border)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < setup.length; i++) ...[
              if (i > 0) Divider(height: 1, color: c.border),
              _ToolRow(setup[i]),
            ],
          ]),
        ),
      ]);
    });
  }
}

class _Tool {
  const _Tool(this.icon, this.title, this.sub, this.onTap, {this.badge, this.dot = false});
  final IconData icon;
  final String title, sub;
  final VoidCallback? onTap;
  final String? badge;
  final bool dot;
}

class _ToolTile extends StatelessWidget {
  const _ToolTile(this.t);
  final _Tool t;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Opacity(
      opacity: t.onTap == null ? 0.5 : 1,
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: c.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: t.onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(t.icon, size: 20, color: c.mint),
                const Spacer(),
                if (t.badge != null) MonoText(t.badge!, size: 11, color: c.muted),
                if (t.dot) Container(width: 8, height: 8, decoration: BoxDecoration(color: c.amber, shape: BoxShape.circle)),
              ]),
              const SizedBox(height: 6),
              Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: scheme.onSurface)),
              const SizedBox(height: 2),
              Text(t.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.muted)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ToolRow extends StatelessWidget {
  const _ToolRow(this.t);
  final _Tool t;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return ListTile(
      onTap: t.onTap,
      leading: Icon(t.icon, size: 20, color: c.muted),
      title: Text(t.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
      subtitle: Text(t.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.muted)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (t.dot) Container(width: 8, height: 8, decoration: BoxDecoration(color: c.amber, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Icon(Icons.chevron_right, size: 18, color: c.muted),
      ]),
    );
  }
}
