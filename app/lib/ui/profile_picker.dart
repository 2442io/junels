// Profil pro Chat wählen (oben im Chat auf den Profilnamen tippen).

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_scope.dart';
import 'profile_editor.dart';
import 'theme.dart';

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
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(tr('Profil für diesen Chat'), style: t.titleMedium),
            const SizedBox(height: 4),
            Text(
              switch (source) {
                'chat' => tr('Eigenes Profil für diesen Chat.'),
                'folder' => '${tr('Kommt vom Ordner')} „$folder“.',
                _ => tr('Standard-Profil aus den Einstellungen.'),
              },
              style: t.bodySmall?.copyWith(color: c.muted),
            ),
            const SizedBox(height: 8),
            for (final p in app.profiles)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(p.id == selected.id ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    color: p.id == selected.id ? c.violet : c.muted),
                title: Text(tr(p.name)),
                subtitle: Text(_summary(context, p), maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  tooltip: tr('Bearbeiten'),
                  icon: const Icon(Icons.tune),
                  onPressed: () => editProfile(context, p, makeDefault: false),
                ),
                onTap: () async {
                  await app.setChatProfile(conv, p.id);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            if (source == 'chat')
              TextButton.icon(
                onPressed: () async {
                  await app.setChatProfile(conv, null);
                  if (context.mounted) Navigator.pop(context);
                },
                icon: const Icon(Icons.undo),
                label: Text(folder != null && app.settings.folderProfiles[folder] != null
                    ? '${tr('Profil des Ordners verwenden')} („$folder“)'
                    : '${tr('Standard verwenden')} (${tr(app.defaultProfile.name)})'),
              ),
            if (folder != null) ...[
              const Divider(height: 24),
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
            const Divider(height: 24),
            OutlinedButton.icon(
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
              icon: const Icon(Icons.add),
              label: Text(tr('Neues Profil (Kopie des gewählten)')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Knopf über der Eingabe (neben Gerät · Fragen · Format): zeigt und wechselt das Profil dieses Chats.
class ProfileChip extends StatelessWidget {
  const ProfileChip({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final own = app.profileSource(app.current) != 'default';
    return Tooltip(
      message: tr('Profil für diesen Chat'),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () => openProfilePicker(context),
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: own ? scheme.primaryContainer : scheme.surface,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: own ? scheme.primary.withValues(alpha: 0.5) : c.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.badge_outlined, size: 18, color: own ? scheme.primary : scheme.onSurface),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(tr(app.profileFor(app.current).name),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: own ? scheme.primary : scheme.onSurface)),
            ),
          ]),
        ),
      ),
    );
  }
}
