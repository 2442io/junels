// Profil pro Chat wählen (oben im Chat auf den Profilnamen tippen).

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/agent_teams.dart' show AgentTeam;
import 'agent_team_page.dart';
import 'team_wheel.dart' show AgentFigure, wheelColor;
import 'agent_maker_sheet.dart';
import 'kind_mark.dart';
import 'profile_editor.dart';
import 'theme.dart';
import 'ask_delete.dart';

Future<void> openProfilePicker(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _ProfilePicker(),
    );

class _ProfilePicker extends StatelessWidget {
  const _ProfilePicker();

  String _summary(BuildContext context, AgentProfile p) {
    final app = AppScope.read(context);
    final parts = <String>[
      if (!p.useTools) tr('reiner Chat') else if (p.tools != null) '${p.tools!.length} ${tr('Werkzeuge')}' else tr('alle Werkzeuge'),
      if (p.modelId != null) app.models.where((m) => m.id == p.modelId).firstOrNull?.displayName ?? tr('Modell fehlt'),
      if (p.internet == true) tr('Internet erlaubt') else if (p.internet == false) tr('ohne Internet'),
      '${p.maxSteps} ${tr('Schritte')}',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final conv = app.current;
    final selected = app.profileFor(conv);
    final source = app.profileSource(conv);
    final folder = conv?.folder;
    // Agents, die in keinem Team sitzen
    final loose = [for (final p in app.profiles) if (!app.teams.teams.any((team) => team.members.any((m) => m.profileId == p.id))) p];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(tr('Agent für diesen Chat'), style: t.titleMedium),
            const SizedBox(height: 4),
            Text(
              switch (source) {
                'chat' => tr('Eigener Agent für diesen Chat.'),
                'folder' => '${tr('Kommt vom Ordner')} „$folder“.',
                _ => tr('Standard-Agent aus den Einstellungen.'),
              },
              style: t.bodySmall?.copyWith(color: c.muted),
            ),
            const SizedBox(height: 14),
            // ------------------------------------------------------------ Teams: Agents stehen unter ihrem Team
            _Head(tr('Teams'), '${app.teams.teams.length}',
                action: TextButton.icon(
                  onPressed: () {
                    // das Blatt schließt sich – weiter mit dem Kontext dahinter, der bleibt bestehen
                    final nav = Navigator.of(context);
                    nav.pop();
                    createAgentTeam(nav.context);
                  },
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(tr('Neues Team')),
                )),
            if (app.teams.teams.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(tr('Mehrere Agents arbeiten gemeinsam an einem Auftrag (höchstens 8): Die Leitung verteilt, jeder arbeitet mit seinem Profil, am Ende liest ein Prüfer ohne Vorwissen.'),
                    style: t.bodySmall?.copyWith(color: c.muted)),
              ),
            for (final team in app.teams.teams)
              _TeamGroup(
                key: ValueKey('team-${team.id}'),
                header: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(team.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Row(children: [
                        for (final s in seatsOfTeam(app, team))
                          Container(width: 7, height: 7, margin: const EdgeInsets.only(right: 3), decoration: BoxDecoration(color: wheelColor(s, c), shape: BoxShape.circle)),
                        if (team.members.isNotEmpty) const SizedBox(width: 5),
                        Flexible(
                          child: Text('${team.members.length}/${AgentTeam.maxMembers} · /${team.command}',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: Ui.mono, fontSize: 11, color: c.muted)),
                        ),
                      ]),
                    ]),
                  ),
                  // Befehl ins Eingabefeld – dahinter nur noch den Auftrag schreiben
                  FilledButton.tonal(
                    onPressed: team.members.isEmpty
                        ? null
                        : () {
                            app.pendingInput.value = '/${team.command} ';
                            Navigator.pop(context);
                          },
                    style: FilledButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 12)),
                    child: Text(tr('Auftrag geben')),
                  ),
                  IconButton(
                    tooltip: tr('Team-Karte öffnen'),
                    icon: Icon(Icons.open_in_new, size: 18, color: c.muted),
                    onPressed: () {
                      final nav = Navigator.of(context);
                      nav.pop();
                      openAgentTeam(nav.context, team.id);
                    },
                  ),
                ]),
                children: [
                  for (final m in team.members)
                    if (app.profiles.any((p) => p.id == m.profileId)) _agentRow(context, app.profiles.firstWhere((p) => p.id == m.profileId), duty: app.teamDuty(m)),
                  if (team.members.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                      child: Text(tr('Noch keine Agents in diesem Team – über „…“ an einem Agent hinzufügen.'), style: t.bodySmall?.copyWith(color: c.muted)),
                    ),
                ],
              ),
            const SizedBox(height: 10),
            // ------------------------------------------------------------ Agents ohne Team
            _Head(app.teams.teams.isEmpty ? tr('Agents') : tr('Ohne Team'), '${loose.length}',
                action: TextButton.icon(
                  onPressed: () async {
                    final p = AgentProfile(
                      id: 'p${DateTime.now().millisecondsSinceEpoch}',
                      name: tr('Neues Profil'),
                      systemPrompt: selected.systemPrompt,
                      temperature: selected.temperature,
                      maxSteps: selected.maxSteps,
                      maxMinutes: selected.maxMinutes,
                      maxTokensK: selected.maxTokensK,
                      verify: selected.verify,
                      useTools: selected.useTools,
                      guard: selected.guard,
                    );
                    await editProfile(context, p, makeDefault: false);
                    if (app.profiles.any((x) => x.id == p.id)) await app.setChatProfile(conv, p.id);
                    if (context.mounted) Navigator.pop(context);
                  },
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(tr('Neuer Agent')),
                )),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), foregroundColor: Theme.of(context).colorScheme.onSurface, shape: const StadiumBorder()),
                onPressed: () async {
                  final made = await makeAgents(context);
                  if (made.isEmpty) return;
                  await app.setChatProfile(conv, made.first.id);
                  if (context.mounted) Navigator.pop(context);
                },
                icon: Icon(Icons.auto_awesome, size: 18, color: c.amber),
                label: Text(tr('Neuen Agent anlegen lassen')),
              ),
            ),
            for (final p in loose) _agentRow(context, p),
            if (source == 'chat')
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    await app.setChatProfile(conv, null);
                    if (context.mounted) Navigator.pop(context);
                  },
                  icon: const Icon(Icons.undo, size: 16),
                  label: Text(folder != null && app.settings.folderProfiles[folder] != null
                      ? '${tr('Profil des Ordners verwenden')} („$folder“)'
                      : '${tr('Standard verwenden')} (${tr(app.defaultProfile.name)})'),
                ),
              ),
            if (folder != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${tr('Für alle Chats im Ordner')} „$folder“'),
                subtitle: Text(app.settings.folderProfiles[folder] == null
                    ? tr('Neue und bestehende Chats im Ordner bekommen dieses Profil, solange sie kein eigenes haben')
                    : '${tr('Ordner nutzt')} ${tr(app.profiles.where((p) => p.id == app.settings.folderProfiles[folder]).firstOrNull?.name ?? '')}'),
                value: app.settings.folderProfiles[folder] == selected.id,
                onChanged: (v) => app.setFolderProfile(folder, v ? selected.id : null),
              ),
          ],
        ),
      ),
    );
  }

  /// Ein Agent: antippen wählt ihn für diesen Chat; über „…“ bearbeiten oder in ein Team setzen.
  /// [duty]: unter einem Team steht hier, wofür er dort zuständig ist.
  Widget _agentRow(BuildContext context, AgentProfile p, {String? duty}) {
    final app = AppScope.read(context);
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final conv = app.current;
    final on = p.id == app.profileFor(conv).id;
    return _Card(
      selected: on,
      accent: c.violet,
      onTap: () async {
        await app.setChatProfile(conv, p.id);
        if (context.mounted) Navigator.pop(context);
      },
      child: Row(children: [
        AgentFigure(face: p.id == 'assistant' && p.face == null ? null : app.agentFaces[p.id], size: 36),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr(p.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(duty != null && duty.isNotEmpty ? duty : _summary(context, p),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: c.muted, fontSize: 13)),
          ]),
        ),
        if (on) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(Icons.check_circle, size: 20, color: c.violet)),
        PopupMenuButton<String>(
          tooltip: tr('Bearbeiten, zu Team hinzufügen'),
          icon: const Icon(Icons.more_horiz, size: 20),
          onSelected: (v) {
            if (v == 'edit') {
              editProfile(context, p, makeDefault: false);
            } else if (v == 'copy') {
              app.duplicateProfile(p);
            } else if (v == 'delete') {
              askDelete(context, tr(p.name), detail: 'Der Agent verschwindet auch aus allen Teams.').then((ok) {
                if (ok) app.deleteProfile(p);
              });
            } else if (v == 'newteam') {
              final nav = Navigator.of(context);
              nav.pop();
              createAgentTeam(nav.context, withProfile: p.id);
            } else {
              final team = app.teams.byId(v);
              if (team != null && team.add(p.id)) app.saveTeam(team);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', child: Text(tr('Bearbeiten'))),
            PopupMenuItem(value: 'copy', child: Text(tr('Duplizieren'))),
            if (!p.builtin) PopupMenuItem(value: 'delete', child: Text(tr('Löschen'))),
            const PopupMenuDivider(),
            for (final team in app.teams.teams)
              PopupMenuItem(
                value: team.id,
                enabled: team.members.length < AgentTeam.maxMembers && !team.members.any((m) => m.profileId == p.id),
                child: Text('${tr('Zu Team')} „${team.name}“${team.members.any((m) => m.profileId == p.id) ? ' – ${tr('schon dabei')}' : (team.members.length >= AgentTeam.maxMembers ? ' – ${tr('voll (8)')}' : '')}'),
              ),
            PopupMenuItem(value: 'newteam', child: Text(tr('Neues Team mit diesem Profil …'))),
          ],
        ),
      ]),
    );
  }
}

/// Ein Team mit seinen Agents darunter – ein- und ausklappbar, anfangs eingeklappt.
class _TeamGroup extends StatefulWidget {
  const _TeamGroup({super.key, required this.header, required this.children});
  final Widget header;
  final List<Widget> children;

  @override
  State<_TeamGroup> createState() => _TeamGroupState();
}

class _TeamGroupState extends State<_TeamGroup> {
  bool _open = false; // anfangs eingeklappt – ein Tipp auf das Team zeigt seine Agents

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 2, 6),
              child: Row(children: [
                Tooltip(
                  message: _open ? tr('Einklappen') : tr('Ausklappen'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: AnimatedRotation(turns: _open ? 0.25 : 0, duration: const Duration(milliseconds: 150), child: Icon(Icons.chevron_right, size: 20, color: c.muted)),
                  ),
                ),
                Expanded(child: widget.header),
              ]),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children),
            ),
        ]),
      ),
    );
  }
}

/// Abschnittskopf: Titel in Kapitälchen, Anzahl, rechts eine Aktion.
class _Head extends StatelessWidget {
  const _Head(this.title, this.count, {this.action});
  final String title, count;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(children: [
        Text(title.toUpperCase(), style: TextStyle(fontFamily: Ui.mono, fontSize: 10.5, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: c.muted)),
        const SizedBox(width: 6),
        Text(count, style: TextStyle(fontFamily: Ui.mono, fontSize: 10.5, color: c.faint)),
        const Spacer(),
        if (action != null) action!,
      ]),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, required this.selected, required this.accent, this.onTap});
  final Widget child;
  final bool selected;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: c.panel,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: selected ? accent : c.border, width: selected ? 1.4 : 1),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Knopf über der Eingabe (neben Gerät · Fragen · Format): zeigt und wechselt das Profil dieses Chats.
class ProfileChip extends StatelessWidget {
  const ProfileChip({super.key, this.plain = false});

  /// Nur das Symbol, ohne Fläche (Zeile in der Eingabe)
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final own = app.profileSource(app.current) != 'default';
    if (plain) {
      return IconButton(
        tooltip: '${tr('Assistent')}: ${tr(app.profileFor(app.current).name)}',
        constraints: const BoxConstraints(minWidth: 38, minHeight: 44),
        padding: EdgeInsets.zero,
        icon: Icon(Icons.badge_outlined, size: 22, color: own ? c.mint : null),
        onPressed: () => openProfilePicker(context),
      );
    }
    return Tooltip(
      message: tr('Agent für diesen Chat und Teams'),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () => openProfilePicker(context),
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: own ? scheme.primaryContainer : scheme.surface,
            borderRadius: BorderRadius.circular(99),
            border: AppColors.isSoft(context) ? null : Border.all(color: own ? scheme.primary.withValues(alpha: 0.5) : c.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.badge_outlined, size: 18, color: own ? scheme.primary : scheme.onSurface),
            const SizedBox(width: 6),
            Flexible(child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(tr(app.profileFor(app.current).name),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: own ? scheme.primary : scheme.onSurface)),
            )),
          ]),
        ),
      ),
    );
  }
}
