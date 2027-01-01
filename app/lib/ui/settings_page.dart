// Einstellungen: alles, was man selten braucht, an einem Ort –
// links die Bereiche, rechts der Inhalt (auf dem Handy als Liste mit Unterseiten).

import '../state/online_services.dart';
import 'guardrails_page.dart' show openGuardrails;
import 'permissions_page.dart' show openPermissions;
import 'system_prompt_page.dart' show openSystemPrompt;
import 'browser_settings_page.dart' show openBrowserSettings;
import 'dart:io';

import 'package:agent_engine/agent_engine.dart';
import 'package:flutter/material.dart';

import '../data/models.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/duplex_voice.dart';
import '../version.dart';
import 'device_page.dart';
import 'info_pages.dart';
import 'connections_page.dart';
import 'mcp_page.dart';
import 'mcp_serve_page.dart';
import 'model_import.dart';
import 'profile_editor.dart';
import 'providers_page.dart';
import 'sync_page.dart';
import 'system_check.dart';
import 'tasks_page.dart';
import 'backup_page.dart';
import 'device_control_page.dart';
import 'mac_control_page.dart' show openMacControl;
import 'apps_page.dart';
import 'designs_page.dart';
import 'setups_page.dart';
import '../state/sync_service.dart' show PrivacyLevel;
import 'notify_settings_page.dart';
import 'self_test_page.dart';
import 'compute_page.dart';
import 'conversation_page.dart' show ConversationOptions;
import 'model_assign_page.dart';
import 'logins_page.dart';
import 'costume_picker.dart';
import 'junels_figure.dart' show junelsCostumes;
import 'agent_team_page.dart';
import '../state/agent_teams.dart' show AgentTeam;
import 'scan.dart';
import 'team_page.dart' show openTeam;
import 'theme.dart';
import 'web_settings.dart';
import 'update_page.dart';
import 'quick_nav.dart';
import '../l10n.dart';

/// Ein Eintrag der Einstellungen: entweder ein Bereich (eigener Inhalt) oder eine eigene Seite.
class SettingsEntry {
  const SettingsEntry(this.id, this.group, this.icon, this.title, this.subtitle, {this.keywords = const [], this.open});
  final String id;
  final String group;
  final IconData icon;
  final String title;
  final String subtitle;

  /// Begriffe, die in diesem Bereich vorkommen (für die Suche)
  final List<String> keywords;

  /// Eigene Seite statt Bereich
  final void Function(BuildContext context)? open;

  bool get isSection => open == null;
}

/// Die Einstellungen sind zu neun Bereichen zusammengelegt; jeder Bereich bündelt die einzelnen Seiten von früher.
/// Reihenfolge = Reihenfolge im Bereich. Nichts ist entfallen – die alten Seiten hängen als Zeilen oder Abschnitte darin.
const settingsHubs = <String, List<String>>{
  // KI an einem Ort: Chat, Voice, Agent und die Modelle – je nach Gerät
  'ki': ['models', 'zuweisen', 'rechner', 'providers', 'agent', 'systemprompt', 'voice', 'guard'],
  'ext': ['device', 'vault', 'logins', 'ext', 'browser', 'sites'],
  'app': ['app', 'costume', 'notify'],
  'account': ['sync', 'mydata', 'avoid', 'data'],
  'maint': ['updates', 'selftest', 'log'],
};

/// Der Bereich, in dem eine (alte) Einstellungsseite jetzt liegt – für Sprünge aus Hilfe und Menüs.
String settingsHubFor(String id) {
  if (settingsHubs.containsKey(id)) return id;
  for (final h in settingsHubs.entries) {
    if (h.value.contains(id)) return h.key;
  }
  return 'ki';
}

/// Welcher Reiter in „KI“ zu einer früheren Seite gehört.
String aiTabFor(String? id) => switch (id) {
      'voice' => 'voice',
      'agent' || 'systemprompt' || 'zuweisen' || 'guard' => 'agent',
      'providers' || 'rechner' => 'models',
      _ => 'chat',
    };

/// Gelber Punkt an dem Weg, der zum Update führt (Wartung → Updates & Neuigkeiten).
bool settingsDot(AppController app, String id) => (id == 'maint' || id == 'updates') && app.updates.available.value != null;

Widget _dot() => Semantics(
      label: tr('Update verfügbar'),
      child: Container(width: 10, height: 10, decoration: const BoxDecoration(color: AppColors.call, shape: BoxShape.circle)),
    );

/// Alle Einstellungen, geordnet nach dem, was man erledigen will.
List<SettingsEntry> settingsEntries(AppController app) {
  final old = {for (final e in settingsParts(app)) e.id: e};
  SettingsEntry hub(String id, String group, IconData icon, String title, String subtitle) {
    final parts = [for (final p in settingsHubs[id]!) old[p]!];
    if (parts.length == 1) {
      final e = parts.single;
      return SettingsEntry(e.id, group, e.icon, e.title, e.subtitle, keywords: e.keywords, open: e.open);
    }
    // Suche: die früheren Seitentitel und ihre Begriffe führen zum Bereich
    return SettingsEntry(id, group, icon, title, subtitle, keywords: [for (final e in parts) ...[e.title, ...e.keywords]]);
  }

  final cloud = app.providers.isEmpty ? tr('keine Cloud verbunden') : '${app.providers.length} ${tr('Cloud-Anbieter')}';
  final general = tr('Allgemein');
  return [
    hub('ki', 'KI', Icons.memory, tr('KI: Chat, Voice & Agent'),
        '${app.loadedModel?.displayName ?? tr('Kein Modell geladen')} · $cloud · ${tr('alle Modelle und Einstellungen an einem Ort')}'),
    hub('ext', tr('Verbindungen'), Icons.extension_outlined, tr('Verbindungen & Web'),
        tr('Kalender & Gerät, Mail-Konto & Tresor, MCP, Web-Zugänge, Apps, Browser & Websites')),
    hub('app', general, Icons.palette_outlined, tr('Darstellung & Benachrichtigungen'), tr('Design, Hell/Dunkel, eigene Designs, Mitteilungen und Ruhezeit')),
    hub('account', general, Icons.manage_accounts_outlined, tr('Konto & Daten'), old['sync']!.subtitle),
    hub('maint', general, Icons.health_and_safety_outlined, tr('Wartung'),
        app.updates.available.value != null ? old['updates']!.subtitle : '${tr('Installiert')}: $appVersion · ${tr('Updates, Selbsttest, Protokoll')}'),
  ];
}

/// Die einzelnen Seiten (Stand vor dem Zusammenlegen) – Bausteine der Bereiche oben.
List<SettingsEntry> settingsParts(AppController app) => [
      SettingsEntry('models', 'KI', Icons.memory, tr('Modell auf dem Gerät'),
          app.engine == null ? tr('Kein Modell geladen · Systemcheck, Modelle laden') : tr('Systemcheck, Modell laden, automatische Modellwahl'),
          keywords: [tr('Systemcheck'), 'Context', 'GGUF', tr('schnelles Modell'), tr('starkes Modell'), 'Download', 'lokal']),
      SettingsEntry('logins', tr('Verbindungen'), Icons.key_outlined, tr('Anmeldungen'),
          tr('Belvin meldet dich beim Begleiten selbst an – nach Fingerabdruck, die KI sieht kein Passwort'),
          keywords: [tr('Passwort'), 'Login', tr('Anmelden'), tr('Tresor'), tr('Zugangsdaten')],
          open: openLogins),
      SettingsEntry('zuweisen', 'KI', Icons.alt_route, tr('Modelle & Wissen zuweisen'),
          tr('Welches Modell und welches Wissen für welchen Skill, das Gespräch, Teilaufgaben und die Automatik'),
          keywords: [tr('Modell'), 'Skill', 'Agent', tr('Teilaufgaben'), tr('Automatik'), tr('stärkstes Modell'), tr('Wissen'), tr('Wissensnetz'), 'Voice'],
          open: openModelAssign),
      SettingsEntry('rechner', 'KI', Icons.dns_outlined, tr('Belvin-Rechner'),
          app.settings.computeHost
              ? tr('Dieses Gerät rechnet für deine anderen Geräte')
              : app.providers.any((p) => p.kind == ProviderKind.junels)
                  ? tr('Mit deinem Rechner gekoppelt')
                  : tr('Mac mini o. ä. als Rechenkraft für Handy und iPad – verschlüsselt im eigenen Netz'),
          keywords: ['Mac mini', tr('Rechner'), 'Server', tr('Koppeln'), 'WLAN', 'VPN', tr('Ressourcen')],
          open: openComputePage),
      SettingsEntry('providers', 'KI', Icons.cloud_outlined, tr('Cloud & eigene Server'),
          app.providers.isEmpty ? tr('OpenAI, Claude, Gemini, Ollama … verbinden') : '${app.providers.length} Anbieter · wann die Cloud helfen darf',
          keywords: [tr('KI-Anbieter'), 'OpenAI', 'Anthropic', 'Claude', 'Gemini', 'Ollama', 'On-Prem', 'Hybrid', tr('API-Schlüssel'), 'Routing']),
      SettingsEntry('agent', 'KI', Icons.smart_toy_outlined, tr('Agent & Werkzeuge'), tr('Profil, Persönlichkeit, welche Werkzeuge der Agent nutzt'),
          keywords: [tr('Profil'), 'Team', 'Teams', 'Agents', tr('Systemprompt'), tr('Werkzeuge'), 'Tools', tr('Websuche'), tr('Wetter')]),
      SettingsEntry('systemprompt', 'KI', Icons.article_outlined, tr('Systemprompt'),
          app.systemPromptCustom ? tr('Eigener Text · ansehen, bearbeiten, zurücksetzen') : tr('Standard · ansehen, bearbeiten, zurücksetzen'),
          keywords: [tr('Systemprompt'), 'System Prompt', tr('Anweisungen'), 'Prompt', tr('Standard')],
          open: openSystemPrompt),
      SettingsEntry('guard', 'KI', Icons.shield_outlined, 'Guardrails',
          switch (app.guard.level) {
            'strict' => tr('Streng · Leitplanken für den Agenten'),
            'standard' => tr('Standard · Leitplanken für den Agenten'),
            _ => tr('Aus · Leitplanken für Eingang, Aktionen, Ausgang, eigene Regeln'),
          },
          keywords: ['Guardrails', tr('Sicherheit'), tr('Regeln'), tr('Budget'), 'Prompt-Injection', tr('Schwärzen'), tr('Themen')],
          open: openGuardrails),
      SettingsEntry('voice', 'KI', Icons.graphic_eq, tr('Sprache & Stimme'), tr('Spracheingabe, Stimme, Vorlesen'),
          keywords: ['Whisper', tr('Mikrofon'), tr('Vorlesen'), tr('Stimme'), 'Wake-Word', tr('Gesprächsmodus')]),
      SettingsEntry('ext', tr('Verbindungen'), Icons.extension_outlined, tr('Erweiterungen'),
          tr('MCP-Server, Belvin für andere Programme, Web-Zugänge, Apps steuern'),
          keywords: ['MCP', 'MCP-Store', tr('MCP-Server'), 'Claude Desktop', 'n8n', 'Dify', tr('Zugänge'), 'OAuth', 'API', 'Spotify', 'Apps']),
      SettingsEntry('device', tr('Verbindungen'), Icons.event_outlined, tr('Kalender, Gerät & Ordner'),
          app.settings.homeCity.isEmpty ? tr('Kalender-Abo, Heimatort, Schnellstart, beobachtete Ordner') : 'Heimatort ${app.settings.homeCity} · Kalender-Abo · Ordner',
          keywords: [tr('Kalender'), 'iCal', tr('Google Kalender'), tr('Kalender prüfen'), tr('Heimatort'), tr('Morgen-Übersicht'), tr('Ordner'), tr('Teilen'), tr('Schnellstart'), 'Widget'],
          open: openDevicePage),
      SettingsEntry('vault', tr('Verbindungen'), Icons.lock_outline, tr('Tresor & Mail-Konto'),
          app.settings.smtpReady ? 'Mail-Konto ${app.settings.smtpUser}' : tr('Passwörter und Schlüssel sicher ablegen, Mail direkt senden'),
          keywords: [tr('Passwort'), tr('Schlüssel'), 'SMTP', tr('E-Mail'), 'IMAP'], open: openVault),
      SettingsEntry('mydata', tr('Alltag'), Icons.badge_outlined, tr('Meine Daten'),
          app.dataProfiles.every((p) => p.isEmpty) ? tr('Name, Adresse, E-Mail, Kundennummern – zum Ausfüllen von Formularen') : '${app.dataProfiles.length == 1 ? '${app.dataProfiles.first.data.length} Angaben' : '${app.dataProfiles.length} Profile'} · ${app.dataEncrypted ? 'verschlüsselt' : 'nur auf diesem Gerät'}',
          keywords: [tr('Formular'), tr('Ausfüllen'), tr('Adresse'), tr('Kundennummer'), 'Autofill'], open: openMyData),
      SettingsEntry('avoid', tr('Alltag'), Icons.no_food_outlined, tr('Meide-Liste'),
          app.settings.avoidIngredients.isEmpty
              ? tr('Zutaten, vor denen Belvin beim Scannen warnt')
              : '${app.settings.avoidIngredients.take(4).join(', ')}${app.settings.avoidIngredients.length > 4 ? ' …' : ''}',
          keywords: [tr('Zutaten'), tr('Inhaltsstoffe'), tr('Allergie'), tr('Barcode'), tr('Scannen'), 'QR', tr('Kamera'), tr('Unverträglichkeit')],
          open: openAvoidList),
      SettingsEntry('browser', tr('Verbindungen'), Icons.public, tr('Browser & Recherche'),
          '${app.settings.browserRejectCookies ? tr('Cookie-Banner ablehnen') : tr('Cookie-Banner nicht ablehnen')} · '
              '${app.settings.researchSites.isEmpty ? tr('Recherche im ganzen Web') : '${tr('Recherche auf')} ${app.settings.researchSites.length} ${tr('Seiten')}'}',
          keywords: ['Browser', 'Cookie', 'Cookies', tr('Ablehnen'), tr('Recherche'), tr('Seiten'), tr('sichtbar'), tr('Mauszeiger')],
          open: openBrowserSettings),
      SettingsEntry('sites', tr('Verbindungen'), Icons.verified_user_outlined, tr('Websites & Freigaben'),
          tr('Was Belvin im Browser frei darf: ausfüllen, absenden, nie zahlen'),
          keywords: ['Browser', tr('Web-Job'), tr('Freigabe'), tr('Absenden'), tr('Rückfrage'), 'Website'], open: openSitePolicy),
      SettingsEntry('notify', tr('Alltag'), Icons.notifications_outlined, tr('Benachrichtigungen'), tr('Arten an/aus, Ruhezeit, Infos gesammelt'),
          keywords: ['Push', tr('Ruhezeit'), tr('Erinnerung'), tr('Warnung'), tr('Ton')], open: openNotifySettings),
      SettingsEntry('costume', tr('Alltag'), Icons.face_retouching_natural_outlined, tr('Kostüm für Belvin'),
          app.settings.junelsCostume.isEmpty ? tr('Nach Jahreszeit und Wetter') : tr(junelsCostumes[app.settings.junelsCostume]?.$1 ?? ''),
          keywords: [tr('Figur'), tr('Icon'), tr('Aussehen'), tr('Kostüm'), 'Avatar'],
          open: openCostumePicker),
      SettingsEntry('app', tr('Alltag'), Icons.palette_outlined, tr('Darstellung & Designs'), tr('Hell/Dunkel, eigene Designs für Präsentationen und PDFs'),
          keywords: [tr('Dunkel'), tr('Hell'), 'Theme', 'Design', 'CI', tr('Präsentation'), tr('Schrift'), tr('Farben'), tr('Tippfehler'), tr('Rechtschreibung'), tr('Autokorrektur')]),
      SettingsEntry('sync', tr('Daten & Konto'), Icons.shield_outlined, tr('Konto, Datenschutz & Abgleich'),
          app.sync.config.level >= 0
              ? 'Stufe ${app.sync.config.level}: ${PrivacyLevel.all[app.sync.config.level].title}'
                  '${app.sync.ssoSignedIn ? ' · ${app.sync.config.ssoName.isNotEmpty ? app.sync.config.ssoName : app.sync.config.ssoEmail}' : ''}'
              : tr('Datenschutz-Stufe, SSO-Konto, Abgleich Mac ↔ Handy'),
          keywords: ['SSO', tr('Anmelden'), tr('Datenschutz'), 'Sync', tr('Abgleich'), 'Server', 'WLAN', tr('Konto')], open: openSync),
      SettingsEntry('data', tr('Daten & Konto'), Icons.archive_outlined, tr('Sicherung & Geräte-Setups'), tr('Alles sichern oder wiederherstellen, Einstellungen je Gerät'),
          keywords: ['Backup', 'Export', 'Import', tr('Wiederherstellen'), 'Setup', 'Desktop', tr('Handy')]),
      SettingsEntry('updates', tr('Hilfe & Wartung'), Icons.system_update_outlined, tr('Updates & Neuigkeiten'),
          app.updates.available.value != null ? 'Neue Version ${app.updates.available.value!.version} verfügbar' : 'Installiert: $appVersion · Was ist neu?',
          keywords: ['Version', tr('Changelog'), tr('Aktualisieren')], open: openUpdates),
      SettingsEntry('selftest', tr('Hilfe & Wartung'), Icons.health_and_safety_outlined, tr('Selbsttest'), tr('Belvin prüft sich selbst – Bericht zum Teilen'),
          keywords: [tr('Fehler'), 'Test', tr('Diagnose'), tr('funktioniert nicht')], open: openSelfTest),
      SettingsEntry('log', tr('Hilfe & Wartung'), Icons.receipt_long_outlined, tr('Protokoll'), tr('Technische Fehler und Zeiten'),
          keywords: ['Log', tr('Fehler'), 'Debug'], open: openLog),
    ];

Future<void> openSettings(BuildContext context, {String? section}) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => SettingsPage(initial: section)));

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.initial});
  final String? initial;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late String _section = settingsHubFor(widget.initial ?? 'ki');
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Treffer der Suche: Eintrag + passender Begriff
  List<(SettingsEntry, String?)> _filtered(List<SettingsEntry> all) {
    final q = _q.trim().toLowerCase();
    if (q.isEmpty) return [for (final e in all) (e, null)];
    return [
      for (final e in all)
        if (e.title.toLowerCase().contains(q) || e.subtitle.toLowerCase().contains(q))
          (e, null)
        else if (e.keywords.where((k) => k.toLowerCase().contains(q)).firstOrNull case final k?)
          (e, k)
    ];
  }

  void _activate(BuildContext context, SettingsEntry e, {required bool wide}) {
    if (e.open != null) {
      e.open!(context);
    } else if (wide) {
      setState(() => _section = e.id);
    } else {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => _SectionPage(id: e.id)));
    }
  }

  Widget _searchField(AppColors c) => TextField(
        controller: _search,
        onChanged: (v) => setState(() => _q = v),
        decoration: InputDecoration(
          isDense: true,
          prefixIcon: Icon(Icons.search, size: 18, color: c.faint),
          hintText: tr('Einstellung suchen – z. B. Kalender, Stimme, MCP'),
          suffixIcon: _q.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: () => setState(() {
                    _search.clear();
                    _q = '';
                  })),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final app = AppScope.of(context);
    final all = settingsEntries(app);
    final hits = _filtered(all);
    final groups = <String>[for (final e in all) e.group].toSet().toList();
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 760;
      if (!wide) {
        final init = widget.initial == null ? null : settingsHubFor(widget.initial!);
        if (init != null && all.any((e) => e.id == init && e.isSection)) return _SectionPage(id: init, tab: aiTabFor(widget.initial));
        return Scaffold(
          appBar: JAppBar(title: Text(tr('Einstellungen'))),
          body: ListView(
            padding: Ui.page(context, 8, 32, narrow: 12),
            children: [
              _searchField(c),
              if (hits.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(tr('Nichts gefunden. Tipp: in der Hilfe suchen.'), style: Theme.of(context).textTheme.bodySmall),
                ),
              for (final g in groups)
                if (hits.any((h) => h.$1.group == g)) ...[
                  SectionLabel(g, padding: const EdgeInsets.fromLTRB(4, 18, 4, 8)),
                  Panel(
                    padding: EdgeInsets.zero,
                    child: Column(children: [
                      for (final (e, kw) in hits.where((h) => h.$1.group == g))
                        ListTile(
                          leading: _SectionIcon(e.icon),
                          title: Text(e.title),
                          subtitle: Text(kw == null ? e.subtitle : 'enthält „$kw“', maxLines: 2, overflow: TextOverflow.ellipsis),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [if (settingsDot(app, e.id)) ...[_dot(), const SizedBox(width: 8)], const Icon(Icons.chevron_right)]),
                          onTap: () => _activate(context, e, wide: false),
                        ),
                    ]),
                  ),
                ],
              const SizedBox(height: 16),
              Center(child: MonoText('Belvin $appVersion · Build $appBuild')),
            ],
          ),
        );
      }
      final current = all.firstWhere((e) => e.id == _section && e.isSection, orElse: () => all.first);
      return Scaffold(
        appBar: JAppBar(title: Text(tr('Einstellungen'))),
        body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 280,
            decoration: BoxDecoration(color: c.panel, border: Border(right: BorderSide(color: c.border))),
            child: ListView(padding: const EdgeInsets.all(10), children: [
              _searchField(c),
              for (final g in groups)
                if (hits.any((h) => h.$1.group == g)) ...[
                  SectionLabel(g, padding: const EdgeInsets.fromLTRB(8, 14, 8, 4)),
                  for (final (e, kw) in hits.where((h) => h.$1.group == g))
                    ListTile(
                      dense: true,
                      selected: e.id == current.id,
                      leading: Icon(e.icon, size: 20, color: e.id == current.id ? c.mint : null),
                      title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w500)),
                      subtitle: kw == null ? null : Text('enthält „$kw“', style: TextStyle(fontSize: 11, color: c.faint)),
                      trailing: settingsDot(app, e.id) ? _dot() : (e.open == null ? null : Icon(Icons.open_in_new, size: 14, color: c.faint)),
                      onTap: () => _activate(context, e, wide: true),
                    ),
                ],
              const SizedBox(height: 16),
              Center(child: MonoText('Belvin $appVersion · Build $appBuild', size: 10.5)),
            ]),
          ),
          Expanded(
            child: ListView(
              key: ValueKey(current.id),
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 48),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: Ui.fill,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      PageHeader(title: current.title, subtitle: current.subtitle, icon: current.icon),
                      SettingsBody(id: current.id, tab: aiTabFor(widget.initial)),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ]),
      );
    });
  }
}

class _SectionIcon extends StatelessWidget {
  const _SectionIcon(this.icon);
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(color: c.mintSoft, borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, color: c.mint, size: 20),
    );
  }
}

class _SectionPage extends StatelessWidget {
  const _SectionPage({required this.id, this.tab});
  final String id;
  final String? tab;
  @override
  Widget build(BuildContext context) {
    final s = settingsEntries(AppScope.read(context)).firstWhere((x) => x.id == id);
    return Scaffold(
      appBar: JAppBar(title: Text(s.title)),
      body: ListView(padding: Ui.page(context, 16, 48), children: [SettingsBody(id: id, tab: tab)]),
    );
  }
}

/// Inhalt eines Einstellungsbereichs.
class SettingsBody extends StatelessWidget {
  const SettingsBody({super.key, required this.id, this.tab});
  final String id;

  /// Reiter im Bereich „KI“ (chat, voice, agent, models)
  final String? tab;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (id == 'ki') return _AiSettings(initial: tab ?? 'chat', part: (pid) => _part(context, app, pid));
    final parts = settingsHubs[id];
    if (parts == null || parts.length == 1) return _part(context, app, parts?.single ?? id);
    // Zusammengelegter Bereich: Seiten mit eigenem Inhalt stehen als Abschnitt da, eigene Seiten als Zeilen zum Antippen
    final old = {for (final e in settingsParts(app)) e.id: e};
    final out = <Widget>[];
    var tiles = <Widget>[];
    void flush() {
      if (tiles.isEmpty) return;
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Panel(padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tiles)),
      ));
      tiles = <Widget>[];
    }

    for (final p in parts) {
      final e = old[p]!;
      if (e.open != null) {
        tiles.add(_NavTile(icon: e.icon, title: e.title, subtitle: e.subtitle, dot: settingsDot(app, e.id), onTap: () => e.open!(context)));
      } else {
        flush();
        out.add(SectionLabel(e.title, padding: const EdgeInsets.fromLTRB(4, 0, 4, 10)));
        out.add(_part(context, app, p));
        out.add(const SizedBox(height: 10));
      }
    }
    flush();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }

  /// Inhalt einer einzelnen Seite von früher.
  Widget _part(BuildContext context, AppController app, String id) {
    Widget group(String? title, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (title != null) SectionLabel(title, padding: const EdgeInsets.fromLTRB(4, 0, 4, 8)),
            Panel(padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
          ]),
        );
    switch (id) {
      case 'models':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          group(null, [_ModelSection(app: app)]),
          group(tr('Automatische Modellwahl'), [_AutoModelSection(app: app)]),
          group(tr('Beim Start'), [
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(tr('Letztes Modell beim Start laden')),
              subtitle: Text(tr('Antworten sind sofort bereit, braucht aber Arbeitsspeicher')),
              value: app.settings.autoLoadLastModel,
              onChanged: app.setAutoLoad,
            ),
          ]),
        ]);
      case 'providers':
        return const ProvidersSettings();
      case 'agent':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          group(tr('Profil'), [_ProfileSection(app: app)]),
          group(tr('Team'), [
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(tr('Kontrolle')),
              subtitle: Text(tr('Prüft Arbeitsergebnisse und Entwürfe, bevor du sie siehst – schickt Mängel einmal zurück')),
              value: app.settings.teamControl,
              onChanged: (v) => app.setTeam(control: v),
            ),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(tr('Fachrollen')),
              subtitle: Text(tr('Büro, Finanzen, Übersetzung, Recherche, Texte – Belvin wählt selbst')),
              value: app.settings.teamRoles,
              onChanged: (v) => app.setTeam(roles: v),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const Icon(Icons.groups_outlined),
              title: Text(tr('Team & Freigaben')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openTeam(context),
            ),
          ]),
          group(tr('Werkzeuge'), [_ToolSection(app: app)]),
        ]);
      case 'voice':
        return group(null, [_VoiceSection(app: app)]);
      case 'ext':
        return group(null, [
          _NavTile(
            icon: Icons.hub_outlined,
            title: tr('MCP-Store & Server'),
            subtitle: app.mcpServers.isEmpty
                ? tr('Weitere Werkzeuge anbinden (Slack, Gmail, Notion, GitHub …)')
                : '${app.mcpServers.where((s) => s.enabled).length} aktiv · ${app.mcpTools.length} Werkzeuge',
            onTap: () => openMcp(context),
          ),
          _NavTile(
            icon: Icons.cable_outlined,
            title: tr('Belvin für andere Programme'),
            subtitle: app.mcpServe.running
                ? 'An · ${app.mcpServe.url}'
                : tr('Aus · Claude Desktop, n8n, Dify … deine Skills und Prozesse nutzen lassen'),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const McpServePage())),
          ),
          _NavTile(
            icon: Icons.key_outlined,
            title: tr('Web-Zugänge'),
            subtitle: app.connections.items.isEmpty
                ? tr('Anmeldungen für Web-APIs und Plattformen (API-Schlüssel, Google, SSO)')
                : '${app.connections.items.length} Zugänge',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ConnectionsPage())),
          ),
          // Feste Dienste: immer ins Internet, ohne Rückfrage (auch in geplanten Aufgaben)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
            child: Text(tr('Immer erlaubt (ohne Rückfrage)'), style: Theme.of(context).textTheme.titleSmall),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(tr('Nur feste Dienste mit bekannter Adresse. Websuche und beliebige Seiten fragen weiter je Chat.'),
                style: Theme.of(context).textTheme.bodySmall),
          ),
          for (final sv in onlineServices)
            SwitchListTile(
              value: app.settings.alwaysOnline.contains(sv.id),
              onChanged: (v) => app.setAlwaysOnline(sv.id, v),
              title: Text(tr(sv.label)),
              subtitle: Text('${tr('Übertragen wird nur')}: ${tr(sv.sends)} · ${sv.hosts.first}'),
            ),
          if (Platform.isMacOS)
            _NavTile(
              icon: Icons.mouse_outlined,
              title: tr('Mac steuern'),
              subtitle: tr('Belvin Helfer starten, Freigaben erteilen – dann klickt und tippt Belvin in freigegebenen Apps'),
              onTap: () => openMacControl(context),
            ),
          if (Platform.isAndroid)
            _NavTile(
              icon: Icons.smartphone,
              title: tr('Gerät steuern'),
              subtitle: tr('Belvin als Symbol über allen Apps, liest und tippt in Apps, die du erlaubst'),
              onTap: () => openDeviceControl(context),
            ),
          _NavTile(
            icon: Icons.apps,
            title: tr('Apps steuern'),
            subtitle: app.allowedApps.isEmpty
                ? tr('Welche Apps (z. B. Spotify) der Agent öffnen und steuern darf')
                : '${app.allowedApps.map((a) => a.name).join(', ')} freigegeben',
            onTap: () => openAppsPage(context),
          ),
        ]);
      case 'app':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          group(tr('Darstellung'), [_SettingsSection(app: app)]),
          group(tr('Eingabe'), [
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              secondary: const Icon(Icons.apps_rounded),
              title: Text(tr('Hinweis aufs Schnellmenü')),
              subtitle: Text(tr('Belvin zeigt höchstens einmal pro Woche kurz, dass sein Menü in ihm steckt')),
              value: app.settings.menuHint,
              onChanged: (v) async {
                app.settings.menuHint = v;
                await app.saveSettingsNow();
              },
            ),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              secondary: const Icon(Icons.spellcheck),
              title: Text(tr('Tippfehler erkennen und beim Senden korrigieren')),
              subtitle: Text(app.settings.spellIgnore.isEmpty
                  ? tr('Mit dem Wörterbuch des Geräts – nichts verlässt das Gerät. Vorschläge erscheinen unter dem Eingabefeld.')
                  : '${tr('Nie korrigiert')}: ${app.settings.spellIgnore.take(8).join(', ')}'),
              value: app.settings.autoFixTypos,
              onChanged: (v) async {
                app.settings.autoFixTypos = v;
                await app.saveSettingsNow();
              },
            ),
            if (app.settings.spellIgnore.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () async {
                    app.settings.spellIgnore = [];
                    await app.saveSettingsNow();
                  },
                  child: Text(tr('Liste „Nie korrigiert“ leeren')),
                ),
              ),
          ]),
          group('Designs', [
            _NavTile(
              icon: Icons.palette_outlined,
              title: tr('Eigene Designs'),
              subtitle: DesignLibrary.user.isEmpty
                  ? tr('Firmen-CI oder Lieblingsstil für Präsentationen und PDFs speichern')
                  : '${DesignLibrary.user.length} gespeichert${DesignLibrary.standard != null ? ' · Standard: ${DesignLibrary.standard!.name}' : ''}',
              onTap: () => openDesigns(context),
            ),
          ]),
        ]);
      case 'data':
        return group(null, [
          _NavTile(
            icon: Icons.archive_outlined,
            title: tr('Sicherung'),
            subtitle: tr('Alle Chats, Prozesse und Einstellungen exportieren oder wiederherstellen'),
            onTap: () => openBackup(context),
          ),
          _NavTile(
            icon: Icons.devices_outlined,
            title: tr('Geräte-Setups'),
            subtitle: tr('Einstellungen als „Desktop“, „Handy“ … speichern und anwenden'),
            onTap: () => openSetups(context),
          ),
        ]);
    }
    return const SizedBox();
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.icon, required this.title, required this.subtitle, required this.onTap, this.dot = false});
  final bool dot;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [if (dot) ...[_dot(), const SizedBox(width: 8)], const Icon(Icons.chevron_right)]),
        onTap: onTap,
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // Der Bereich hat schon eine Überschrift – Haupttitel nicht wiederholen.
    if ({tr('Modell'), tr('Sprache'), tr('Einstellungen'), tr('Lokale Tools'), tr('Agent-Profil')}.contains(text)) {
      return trailing == null ? const SizedBox(height: 4) : Align(alignment: Alignment.centerRight, child: trailing);
    }
    return SectionLabel(text, trailing: trailing, padding: const EdgeInsets.fromLTRB(4, 4, 0, 8));
  }
}

class _ModelSection extends StatelessWidget {
  const _ModelSection({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final busy = app.status == EngineStatus.loading || app.running || app.importProgress != null;
    final loadedCtx = app.engine?.contextSize;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(tr('Modell')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (app.status == EngineStatus.loading) const LinearProgressIndicator(),
                if (app.statusMessage != null) ...[
                  if (app.status == EngineStatus.loading) const SizedBox(height: 8),
                  Text(app.statusMessage!,
                      style: t.bodySmall?.copyWith(
                          color: app.status == EngineStatus.error ? scheme.error : scheme.onSurfaceVariant)),
                  const SizedBox(height: 10),
                ],
                FilledButton.icon(
                  onPressed: () => openSystemCheck(context),
                  icon: const Icon(Icons.speed_outlined),
                  label: Text(tr('Systemcheck & Modelle')),
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: busy ? null : () => pickAndImportModel(context),
                  icon: const Icon(Icons.file_open_outlined),
                  label: Text(tr('Eigene Datei laden')),
                ),
                if (Platform.isIOS) const SizedBox(height: 6),
                if (Platform.isIOS)
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final r = await app.scanDocumentsFolder();
                            messenger.showSnackBar(SnackBar(
                              content: Text(r.added > 0
                                  ? '${r.added} Modell(e) aus dem App-Ordner übernommen.'
                                  : r.errors.isNotEmpty
                                      ? r.errors.first
                                      : tr('Keine neuen .gguf-Dateien im App-Ordner gefunden.')),
                            ));
                          },
                    icon: const Icon(Icons.folder_open_outlined),
                    label: Text(tr('Aus App-Ordner übernehmen')),
                  ),
                const SizedBox(height: 4),
                Text(
                    Platform.isIOS
                        ? (tr('.gguf-Datei per Finder (USB) in den Ordner „Belvin“ legen und übernehmen – ohne Kopie. ') + tr('Oder über „Modell laden“ aus der Dateien-App wählen.'))
                        : tr('.gguf-Datei per USB, AirDrop oder Dateimanager aufs Gerät kopieren, dann hier wählen.'),
                    style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
        if (app.models.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final m in app.models)
            _ModelTile(
              model: m,
              tooBig: app.loadedModel?.id != m.id && !app.modelFitsMemory(m),
              loaded: app.loadedModel?.id == m.id,
              busy: busy,
              onLoad: () => app.loadModel(m),
              onUnload: app.unloadModel,
              onDelete: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(tr('Modell entfernen?')),
                    content: Text('${m.displayName} (${m.sizeLabel}) wird vom Gerät gelöscht.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Löschen'))),
                    ],
                  ),
                );
                if (ok == true) await app.deleteModel(m);
              },
            ),
        ],
        if (DuplexVoice.possible) ...[
          const SizedBox(height: 8),
          const HaruModelCard(),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Text('Context', style: t.bodyMedium),
            const Spacer(),
            DropdownButton<int>(
              value: app.settings.contextAuto
                  ? 0
                  : app.contextOptions.contains(app.settings.contextSize)
                      ? app.settings.contextSize
                      : app.contextOptions.last,
              underline: const SizedBox(),
              borderRadius: BorderRadius.circular(12),
              items: [
                DropdownMenuItem(value: 0, child: Text('Auto (${app.device.maxContext ~/ 1024}K)')),
                for (final c in app.contextOptions)
                  DropdownMenuItem(value: c, child: Text('${c ~/ 1024}K Tokens')),
              ],
              onChanged: busy ? null : (v) => v == null ? null : app.setContextSize(v),
            ),
          ],
        ),
        if (loadedCtx != null && loadedCtx < app.contextTarget && (app.loadedModel?.trainedContext ?? 1 << 30) > loadedCtx)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: busy ? null : () => app.loadModel(app.loadedModel!),
              icon: const Icon(Icons.refresh, size: 18),
              label: Text('Neu laden (aktuell ${loadedCtx ~/ 1024}K)'),
            ),
          ),
        Text(
          'Gerät: Klasse ${app.device.deviceClass.label}, '
          '${(app.device.totalMemory / (1 << 30)).toStringAsFixed(1)} GB RAM, '
          '${app.device.threads} Threads, ${app.device.gpuLayers != 0 ? 'Metal-GPU' : 'CPU'}',
          style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _ModelTile extends StatelessWidget {
  const _ModelTile({
    required this.model,
    this.tooBig = false,
    required this.loaded,
    required this.busy,
    required this.onLoad,
    required this.onUnload,
    required this.onDelete,
  });
  final StoredModel model;
  final bool tooBig;
  final bool loaded;
  final bool busy;
  final VoidCallback onLoad;
  final VoidCallback onUnload;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      selected: loaded,
      selectedTileColor: scheme.secondaryContainer.withValues(alpha: 0.5),
      leading: Icon(loaded ? Icons.memory : Icons.memory_outlined, color: loaded ? scheme.primary : null),
      iconColor: tooBig ? scheme.outline : null,
      title: Text(model.displayName,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: tooBig ? scheme.outline : null)),
      subtitle: Text(
          tooBig
              ? '${model.sizeLabel} · zu groß für den Arbeitsspeicher'
              : '${model.quantization} · ${model.sizeLabel}',
          style: TextStyle(color: tooBig ? scheme.outline : null)),
      onTap: busy || loaded || tooBig ? null : onLoad,
      trailing: PopupMenuButton<String>(
        enabled: !busy,
        onSelected: (v) => switch (v) {
          'load' => onLoad(),
          'unload' => onUnload(),
          'delete' => onDelete(),
          _ => null,
        },
        itemBuilder: (_) => [
          if (!loaded && !tooBig) PopupMenuItem(value: 'load', child: Text(tr('Laden'))),
          if (loaded) PopupMenuItem(value: 'unload', child: Text(tr('Entladen'))),
          PopupMenuItem(value: 'delete', child: Text(tr('Vom Gerät löschen'))),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ Profile

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final p = app.defaultProfile;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(tr('Agent-Profil'),
            trailing: TextButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: Text(tr('Neues Profil')),
              onPressed: app.running
                  ? null
                  : () => editProfile(context,
                      AgentProfile(id: newId(), name: tr('Eigenes Profil'), systemPrompt: p.systemPrompt)),
            )),
        DropdownButtonFormField<String>(
          key: ValueKey(p.id),
          initialValue: p.id,
          isExpanded: true,
          decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
          items: [
            for (final x in app.profiles) DropdownMenuItem(value: x.id, child: Text(x.name)),
          ],
          onChanged: app.running ? null : (v) => v == null ? null : app.selectProfile(v),
        ),
        const SizedBox(height: 6),
        Text(p.systemPrompt, maxLines: 3, overflow: TextOverflow.ellipsis, style: t.bodySmall),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: app.running ? null : () => editProfile(context, p),
            icon: const Icon(Icons.tune, size: 18),
            label: Text(
                '${p.useTools ? 'Agent, max. ${p.maxSteps} Schritte, ${p.maxMinutes} min${p.verify ? ', plant & prüft' : ''}' : 'Nur Chat'} · Temp. ${p.temperature.toStringAsFixed(1)}'),
          ),
        ),
        const SizedBox(height: 10),
        // Teams: bis zu 8 Agent-Profile arbeiten gemeinsam an einem Auftrag
        Row(children: [
          Expanded(child: Text(tr('Teams'), style: t.titleSmall)),
          // das gewählte Profil in ein Team setzen
          PopupMenuButton<String>(
            tooltip: tr('Dieses Profil zu einem Team hinzufügen'),
            onSelected: (id) {
              if (id == '__new__') {
                createAgentTeam(context, withProfile: p.id);
                return;
              }
              final team = app.teams.byId(id);
              if (team != null && team.add(p.id)) app.saveTeam(team);
            },
            itemBuilder: (_) => [
              for (final team in app.teams.teams)
                PopupMenuItem(
                  value: team.id,
                  enabled: team.members.length < AgentTeam.maxMembers && !team.members.any((m) => m.profileId == p.id),
                  child: Text(team.members.any((m) => m.profileId == p.id)
                      ? '${team.name} – ${tr('schon dabei')}'
                      : (team.members.length >= AgentTeam.maxMembers ? '${team.name} – ${tr('voll (8)')}' : team.name)),
                ),
              PopupMenuItem(value: '__new__', child: Text(tr('Neues Team mit diesem Profil …'))),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.group_add_outlined, size: 18),
                const SizedBox(width: 6),
                Flexible(child: Text('„${p.name}“ ${tr('zu Team')}', overflow: TextOverflow.ellipsis)),
              ]),
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.add, size: 18),
            label: Text(tr('Neues Team')),
            onPressed: () => createAgentTeam(context),
          ),
        ]),
        if (app.teams.teams.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(tr('Stell aus deinen Agent-Profilen ein Team zusammen (höchstens 8): Die Leitung verteilt den Auftrag, jedes Mitglied arbeitet mit seinem Profil, am Ende liest ein Prüfer ohne Vorwissen.'),
                style: t.bodySmall),
          ),
        for (final team in app.teams.teams)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Panel(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              onTap: () => openAgentTeam(context, team.id),
              child: Row(children: [
                // Mitglieder als Punkte in ihrer Teamfarbe
                for (var i = 0; i < team.members.length; i++)
                  Container(width: 8, height: 8, margin: const EdgeInsets.only(right: 3), decoration: BoxDecoration(color: teamColor(context, i), shape: BoxShape.circle)),
                if (team.members.isNotEmpty) const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(team.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(
                      '${team.members.length}/${AgentTeam.maxMembers} · /${team.command}${team.members.isEmpty ? '' : ' · ${[
                          for (final m in team.members) app.profiles.where((x) => x.id == m.profileId).firstOrNull?.name ?? '?'
                        ].join(', ')}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall,
                    ),
                  ]),
                ),
                const Icon(Icons.chevron_right),
              ]),
            ),
          ),
      ],
    );
  }
}

// -------------------------------------------------------------------- Tools

class _ToolSection extends StatelessWidget {
  const _ToolSection({required this.app});
  final AppController app;

  static const _icons = {
    'text_search': Icons.search,
    'read_file': Icons.description_outlined,
    'json_query': Icons.data_object,
    'calculator': Icons.calculate_outlined,
    'write_artifact': Icons.note_add_outlined,
    'mini_app': Icons.widgets_outlined,
    'datetime': Icons.schedule,
    'web_search': Icons.travel_explore,
    'web_fetch': Icons.public,
    'remember': Icons.bookmark_add_outlined,
    'create_document': Icons.picture_as_pdf_outlined,
    'create_word': Icons.description_outlined,
    'create_text': Icons.notes_outlined,
    'create_excel': Icons.table_chart_outlined,
    'create_presentation': Icons.slideshow_outlined,
    'edit_file': Icons.edit_document,
    'find_loose_ends': Icons.pending_actions_outlined,
    'mail_inbox': Icons.inbox_outlined,
    'control_app': Icons.apps,
    'begleiten': Icons.explore_outlined,
    'skill_erstellen': Icons.auto_awesome,
    'create_chart': Icons.bar_chart,
    'generate_image': Icons.brush_outlined,
    'look_at_image': Icons.visibility_outlined,
    'send_notification': Icons.notifications_active_outlined,
    'site_search': Icons.manage_search,
    'inserate': Icons.home_work_outlined,
    'browser': Icons.travel_explore,
    'weather': Icons.wb_sunny_outlined,
    'news': Icons.newspaper,
    'compose_email': Icons.mail_outline,
    'compose_whatsapp': Icons.chat_outlined,
    'call_phone': Icons.call_outlined,
    'calendar_add': Icons.event_available_outlined,
    'calendar_list': Icons.event_note_outlined,
    'contacts_search': Icons.contacts_outlined,
    'file_search': Icons.find_in_page_outlined,
    'file_rename': Icons.drive_file_rename_outline,
    'file_move': Icons.drive_file_move_outline,
    'save_prompt': Icons.bookmark_add_outlined,
    'search_history': Icons.history,
    'knowledge_search': Icons.local_library_outlined,
  };

  static final _groups = [
    (tr('Internet'), ['web_search', 'web_fetch', 'news', 'weather', 'site_search', 'inserate', 'browser', 'begleiten', 'mail_inbox']),
    (tr('Erstellen'), ['create_document', 'create_word', 'create_text', 'create_excel', 'create_presentation', 'create_chart', 'write_artifact', 'mini_app', 'edit_file', 'generate_image', 'skill_erstellen', 'save_prompt']),
    (tr('Wissen & Dateien'), ['text_search', 'read_file', 'knowledge_search', 'search_history', 'remember', 'look_at_image', 'json_query', 'file_search', 'file_rename', 'file_move']),
    (tr('Gerät & Apps'), ['calendar_list', 'calendar_add', 'contacts_search', 'compose_email', 'compose_whatsapp', 'call_phone', 'control_app', 'send_notification']),
    (tr('Rechnen & Ordnen'), ['calculator', 'datetime', 'find_loose_ends']),
  ];

  static String _groupOf(String name) {
    for (final (g, names) in _groups) {
      if (names.contains(name)) return g;
    }
    return tr('Weitere');
  }

  @override
  Widget build(BuildContext context) {
    final enabled = app.defaultProfile.useTools;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!enabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Text('Im Profil „${app.defaultProfile.name}“ sind Werkzeuge ausgeschaltet.', style: t.bodySmall),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
          child: Text(
              ('${app.tools.where((x) => app.settings.enabledTools.contains(x.name)).length} von ${app.tools.length} Werkzeugen an. ' + tr('Werkzeuge mit 🌐 gehen ins Internet und fragen vorher.')),
              style: t.bodySmall),
        ),
        for (final (group, _) in [..._groups, (tr('Weitere'), const <String>[])])
          if (app.tools.any((x) => _groupOf(x.name) == group))
            ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(group),
              subtitle: Text(
                () {
                  final ts = [for (final x in app.tools) if (_groupOf(x.name) == group) x];
                  final on = ts.where((x) => app.settings.enabledTools.contains(x.name)).length;
                  return '$on von ${ts.length} an · ${ts.map((x) => x.title).take(3).join(', ')}${ts.length > 3 ? ' …' : ''}';
                }(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.bodySmall,
              ),
              children: [
                for (final tool in app.tools)
                  if (_groupOf(tool.name) == group)
                    SwitchListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(left: 8, right: 0),
                      secondary: Icon(_icons[tool.name] ?? Icons.extension_outlined, size: 20),
                      title: Text(tool.requiresNetwork ? '${tool.title} 🌐' : tool.title),
                      subtitle: Text(tool.description.split(RegExp(r'(?<=[.!?])\s')).first, maxLines: 1, overflow: TextOverflow.ellipsis),
                      value: app.settings.enabledTools.contains(tool.name),
                      onChanged: !enabled || app.running ? null : (v) => app.setToolEnabled(tool.name, v),
                    ),
              ],
            ),
      ],
    );
  }
}

// ------------------------------------------------------------------ Sprache

class _VoiceSection extends StatelessWidget {
  const _VoiceSection({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final stt = modelCatalog.where((e) => e.kind == ModelKind.stt && app.installedPath(e) != null).toList();
    final tts = modelCatalog.where((e) => e.kind == ModelKind.tts && app.installedPath(e) != null).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(tr('Sprache')),
        if (stt.isEmpty && tts.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(tr('Noch kein Whisper-Modell und keine Stimme installiert – im Systemcheck herunterladen.'),
                style: t.bodySmall),
          ),
        if (stt.isNotEmpty) ...[
          _row(context, tr('Erkennung'), DropdownButton<String>(
            value: stt.any((e) => e.id == app.settings.sttModelId) || (app.settings.sttModelId == 'omni' && app.omniInstalled)
                ? app.settings.sttModelId
                : null,
            hint: Text(tr('wählen')),
            isDense: true,
            underline: const SizedBox(),
            items: [
              for (final e in stt) DropdownMenuItem(value: e.id, child: Text(e.name.replaceFirst('Whisper ', ''))),
              // Mac: das Sprachmodell hört selbst zu (Qwen3-Omni)
              if (app.omniInstalled) DropdownMenuItem(value: 'omni', child: Text(tr('Qwen3-Omni hört direkt (Beta)'))),
            ],
            onChanged: (v) => app.setVoiceSettings(sttModelId: v),
          )),
          _row(context, tr('Aussprache'), TextButton.icon(
            icon: const Icon(Icons.record_voice_over_outlined, size: 18),
            label: Text(app.settings.pronunciations.isEmpty ? tr('anpassen') : '${app.settings.pronunciations.length} ${tr('eigene')}'),
            onPressed: () => _editPronunciations(context),
          )),
          _row(context, tr('Sprache'), DropdownButton<String>(
            value: app.settings.sttLanguage,
            isDense: true,
            underline: const SizedBox(),
            items: [
              DropdownMenuItem(value: 'auto', child: Text(tr('Automatisch'))),
              DropdownMenuItem(value: 'de', child: Text(tr('Deutsch'))),
              DropdownMenuItem(value: 'en', child: Text(tr('Englisch'))),
            ],
            onChanged: (v) => app.setVoiceSettings(sttLanguage: v),
          )),
          SwitchListTile(
            dense: true,
            contentPadding: const EdgeInsets.only(left: 4),
            title: Text(tr('Nach Spracheingabe sofort senden')),
            value: app.settings.sendAfterVoice,
            onChanged: (v) => app.setVoiceSettings(sendAfterVoice: v),
          ),
        ],
        ...[
          _row(context, tr('Stimme'), VoicePicker(app: app)),
          if (app.settings.ttsVoiceId == 'pocket-de' && app.ttsVoicePath != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(tr('Englisches englisch aussprechen')),
              subtitle: Text(!app.settings.voiceEnglish
                  ? tr('Aus: die deutsche Stimme liest englische Namen und Passagen deutsch.')
                  : app.englishVoiceDir != null
                      ? tr('Englische Namen und Passagen („Safe Mom“, „Open Source“) spricht dieselbe Stimme mit dem englischen Paket.')
                      : (app.downloads['pocket-en']?.active ?? false)
                          ? tr('Englisches Paket wird geladen …')
                          : tr('Englisches Paket (118 MB) fehlt noch – wird beim nächsten Gespräch geladen.')),
              value: app.settings.voiceEnglish,
              onChanged: (v) => app.setVoiceEnglish(v),
            ),
          if (app.settings.ttsVoiceId == '__system__' || app.ttsVoicePath == null)
            _row(
              context,
              tr('Gerätestimme'),
              TextButton(
                onPressed: () => _pickSystemVoice(context, app),
                child: Text(app.settings.systemVoice.isEmpty ? tr('Standard – ändern') : app.settings.systemVoice.split('|').first,
                    overflow: TextOverflow.ellipsis),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 4, bottom: 4),
            child: Row(children: [
              Expanded(
                child: Text(
                  () {
                    final id = app.settings.ttsVoiceId ?? '';
                    if (id == '__system__') {
                      return (tr('Spricht die Sprachausgabe des Geräts: kein Warten, keine Pausen. Am Handy meist die beste Wahl ') + tr('(Android: „Sprachausgabe von Google“, Stimme mit hoher Qualität offline laden).'));
                    }
                    if (app.voice.output.engineLabel == 'Systemstimme') {
                      return tr('Zuletzt sprach die Systemstimme (die gewählte Stimme war nicht verfügbar).');
                    }
                    if (id.startsWith('pocket')) return tr('Pocket TTS: natürlich und schnell – 27 Sprecher, Frauen und Männer, alle sprechen Deutsch. Direkt oben unter „Stimme“ wählen.');
                    if (app.device.isMobile) return tr('Piper: rechnet neben dem Sprachmodell flüssig – am Handy die schnellste Wahl.');
                    return tr('Natürlicher klingt Pocket TTS – im Systemcheck laden.');
                  }(),
                  style: t.bodySmall,
                ),
              ),
              TextButton.icon(
                onPressed: () => app.speakText(tr('Hallo! So klinge ich. Um 14:30 Uhr sind es z. B. 21 °C – ca. 5 % wärmer als gestern.')),
                icon: const Icon(Icons.volume_up_outlined, size: 18),
                label: Text(tr('Probehören')),
              ),
            ]),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: const EdgeInsets.only(left: 4),
            title: Text(tr('Antworten automatisch vorlesen')),
            value: app.settings.autoSpeak,
            onChanged: (v) => app.setVoiceSettings(autoSpeak: v),
          ),
        ],
      ],
    );
  }

  Future<void> _pickSystemVoice(BuildContext context, AppController app) async {
    final lang = app.settings.sttLanguage == 'en' ? 'en' : 'de';
    final voices = await app.voice.output.systemVoices(lang);
    if (!context.mounted) return;
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(tr('Stimme des Geräts')),
        children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, ''), child: Text(tr('Standard der Sprache'))),
          if (voices.isEmpty)
            Padding(
              padding: EdgeInsets.all(16),
              child: Text(tr('Keine Stimmen gefunden. Android: Einstellungen → Sprachausgabe → „Sprachausgabe von Google“ → Sprachdaten installieren.')),
            ),
          for (final (name, loc) in voices)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, '$name|$loc'),
              child: Row(children: [
                Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
                if (name.contains('network')) const Text('  online', style: TextStyle(fontSize: 11)),
                if (name.contains('local')) const Text('  offline', style: TextStyle(fontSize: 11)),
              ]),
            ),
        ],
      ),
    );
    if (picked == null) return;
    await app.setVoiceSettings(systemVoice: picked);
    await app.speakText(tr('Hallo! So klinge ich.'));
  }

  Widget _row(BuildContext context, String label, Widget child) => Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Row(children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(width: 12),
          Expanded(child: Align(alignment: Alignment.centerRight, child: child)),
        ]),
      );
}

// ---------------------------------------------------------- Einstellungen

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(tr('Erscheinungsbild')),
        SegmentedButton<int>(
          segments: [
            ButtonSegment(value: 0, label: Text('System'), icon: Icon(Icons.brightness_auto, size: 18)),
            ButtonSegment(value: 1, label: Text(tr('Hell')), icon: Icon(Icons.light_mode_outlined, size: 18)),
            ButtonSegment(value: 2, label: Text(tr('Dunkel')), icon: Icon(Icons.dark_mode_outlined, size: 18)),
          ],
          selected: {
            switch (app.settings.darkMode) {
              null => 0,
              false => 1,
              true => 2,
            }
          },
          showSelectedIcon: false,
          onSelectionChanged: (s) => app.setDarkMode(switch (s.first) {
            1 => false,
            2 => true,
            _ => null,
          }),
        ),
        const SizedBox(height: 14),
        const _SectionTitle('Sprache · Language'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'de', label: Text('Deutsch')),
            ButtonSegment(value: 'en', label: Text('English')),
          ],
          selected: {app.settings.appLanguage == 'en' ? 'en' : 'de'},
          showSelectedIcon: false,
          onSelectionChanged: (s) => app.setLanguage(s.first),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(tr('Gilt für die App und den Agenten: Antworten, Spracherkennung und Stimme.'), style: Theme.of(context).textTheme.bodySmall),
        ),
        const SizedBox(height: 14),
        _SectionTitle(tr('Design')),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'begleiter', label: Text(tr('Begleiter')), icon: const Icon(Icons.blur_on, size: 18)),
            ButtonSegment(value: 'standard', label: Text(tr('Klassik')), icon: const Icon(Icons.contrast, size: 18)),
            ButtonSegment(value: 'junels', label: Text(tr('Warm')), icon: const Icon(Icons.wb_sunny_outlined, size: 18)),
          ],
          selected: {const {'junels', 'begleiter'}.contains(app.settings.uiStyle) ? app.settings.uiStyle : 'standard'},
          showSelectedIcon: false,
          onSelectionChanged: (s) => app.setUiStyle(s.first),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
              app.settings.uiStyle == 'begleiter'
                  ? tr('Begleiter: Belvin als Figur, Start mit deinen Sachen als Karten, Sachen als Auftrag – Weg – Ergebnis. Hell/Dunkel gilt hier nicht.')
                  : tr('Klassisch und Belvin · warm folgen der Einstellung Hell/Dunkel; „warm“ gilt für das helle Erscheinungsbild.'),
              style: Theme.of(context).textTheme.bodySmall),
        ),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Wetter für meinen Standort von selbst holen')),
          subtitle: Text(tr('Das Startbild zeigt dann das Wetter für den Ort, an dem du gerade bist. Dafür gehen nur dein auf rund 1 km gerundeter Standort an Open-Meteo (Wetter) und BigDataCloud (Ortsname) – sonst nichts, höchstens alle 30 Minuten.')),
          value: app.settings.autoWeather,
          onChanged: (v) async {
            final messenger = ScaffoldMessenger.of(context);
            final err = await app.setAutoWeather(v);
            if (err != null) messenger.showSnackBar(SnackBar(content: Text(tr(err))));
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Belvin macht von sich aus Vorschläge')),
          subtitle: Text(tr('Höchstens ein Vorschlag auf dem Startbild: ein neues Ergebnis aus Beobachtungen oder ein Auftrag, den du oft gibst. Alles wird nur auf diesem Gerät erkannt.')),
          value: app.settings.tips,
          onChanged: (v) => app.setTips(v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Denkschritte unter jeder Antwort zeigen')),
          subtitle: Text(tr('Aus: Überlegungen und Werkzeug-Aufrufe erscheinen nur auf Wunsch – an der Antwort unter „Mehr“ → „Denkschritte zeigen“.')),
          value: app.settings.showSteps,
          onChanged: (v) => app.setShowSteps(v),
        ),
      ],
    );
  }
}


/// Einfache Fragen → schnelles Modell, komplexe → starkes Modell.
class _AutoModelSection extends StatefulWidget {
  const _AutoModelSection({required this.app});
  final AppController app;
  @override
  State<_AutoModelSection> createState() => _AutoModelSectionState();
}

class _AutoModelSectionState extends State<_AutoModelSection> {
  @override
  void initState() {
    super.initState();
    widget.app.refreshModelPlan().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final pair = app.modelPair;
    final plan = app.modelPlan;
    final models = [...app.models]..sort((a, b) => a.sizeBytes.compareTo(b.sizeBytes));
    String gb(int b) => '${(b / (1 << 30)).toStringAsFixed(1)} GB';
    Widget pick(String label, String? value, String hint, ValueChanged<String> onChanged) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<String>(
            initialValue: models.any((m) => m.id == value) ? value : '',
            isExpanded: true,
            decoration: InputDecoration(labelText: label, helperText: hint),
            items: [
              DropdownMenuItem(value: '', child: Text(tr('Automatisch'))),
              for (final m in models) DropdownMenuItem(value: m.id, child: Text('${m.displayName} · ${gb(m.sizeBytes)}', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => onChanged(v ?? ''),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        title: Text(tr('Modell je Aufgabe wählen')),
        subtitle: Text((tr('Alltagsfragen beantwortet das schnelle Modell, Analysen, Code, Präsentationen und lange Texte das starke. ') + tr('Scheitert das schnelle, übernimmt automatisch das starke.'))),
        value: app.settings.autoModel,
        onChanged: (v) => app.setAutoModel(enabled: v),
      ),
      if (app.settings.autoModel) ...[
        if (models.length < 2)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Text((tr('Dafür braucht es zwei Sprachmodelle unterschiedlicher Größe – z. B. Qwen (schnell) und Gemma (stark). ') + tr('Im Systemcheck ein zweites laden.')), style: t.bodySmall?.copyWith(color: c.amber)),
          )
        else ...[
          const SizedBox(height: 8),
          pick(tr('Schnell (Alltag)'), app.settings.fastModelId, pair == null ? '' : 'Jetzt: ${pair.$1.displayName}',
              (v) => app.setAutoModel(fastId: v)),
          DropdownButtonFormField<String>(
            initialValue: models.any((m) => m.id == app.settings.strongModelId) ? app.settings.strongModelId : '',
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Stark (komplexe Aufgaben)'), helperText: pair == null ? '' : 'Jetzt: ${pair.$2.displayName}'),
            items: [
              DropdownMenuItem(value: '', child: Text(tr('Automatisch'))),
              for (final m in models) DropdownMenuItem(value: m.id, child: Text('${m.displayName} · ${gb(m.sizeBytes)}', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => app.setAutoModel(strongId: v ?? ''),
          ),
          const SizedBox(height: 12),
          if (pair == null)
            Text(tr('Die installierten Modelle sind zu ähnlich groß oder das größte passt nicht in den Speicher.'), style: t.bodySmall)
          else if (plan != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: plan.residency == Residency.both ? c.mintSoft : c.raised,
                borderRadius: BorderRadius.circular(Ui.r),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(
                    plan.residency == Residency.both
                        ? Icons.layers_outlined
                        : (plan.residency == Residency.swap ? Icons.swap_horiz : Icons.warning_amber_rounded),
                    size: 20,
                    color: plan.residency == Residency.both ? c.mint : c.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                        switch (plan.residency) {
                          Residency.both => tr('Beide geladen'),
                          Residency.swap => tr('Wechsel bei Bedarf'),
                          Residency.fastOnly => tr('Nur das schnelle Modell'),
                        },
                        style: t.titleSmall),
                    const SizedBox(height: 2),
                    Text(plan.message, style: t.bodySmall),
                    if (plan.residency == Residency.swap)
                      Text(tr('Schon beim Tippen einer komplexen Anfrage wird gewechselt; nach einigen Minuten Pause geht es zurück zum schnellen Modell.'),
                          style: t.bodySmall),
                    if (app.strongResident != null) ...[
                      const SizedBox(height: 4),
                      MonoText('geladen: ${app.loadedModel?.displayName ?? '–'} + ${app.strongResident!.displayName}'),
                    ],
                  ]),
                ),
              ]),
            ),
        ],
      ],
    ]);
  }
}

/// Eigene Aussprache: eine Zeile pro Wort, „Wort = so sprechen“.
Future<void> _editPronunciations(BuildContext context) async {
  final app = AppScope.read(context);
  final ctrl = TextEditingController(text: app.settings.pronunciations.entries.map((e) => '${e.key} = ${e.value}').join('\n'));
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Aussprache anpassen')),
      content: SizedBox(
        width: 460,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Eine Zeile pro Wort: so geschrieben = so gesprochen. Schreib es so, wie man es auf Deutsch lesen würde.'),
              style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 4),
          Text('Manhunt = Männhant\nrtb.li = Er Te Be Punkt Ell I\nGeobob = Geo-Bob', style: Theme.of(ctx).textTheme.bodySmall?.copyWith(fontFamily: 'monospace')),
          const SizedBox(height: 10),
          TextField(controller: ctrl, minLines: 6, maxLines: 14, decoration: const InputDecoration(border: OutlineInputBorder())),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Speichern'))),
      ],
    ),
  );
  if (ok != true) return;
  final m = <String, String>{};
  for (final line in ctrl.text.split('\n')) {
    final i = line.indexOf('=');
    if (i <= 0) continue;
    final k = line.substring(0, i).trim(), v = line.substring(i + 1).trim();
    if (k.isNotEmpty && v.isNotEmpty) m[k] = v;
  }
  await app.setPronunciations(m);
}


/// KI an einem Ort: oben die Reiter Chat · Voice · Agent · Modelle. Jeder Reiter zeigt, welches Modell dort arbeitet
/// (nur was auf diesem Gerät läuft) und alle Einstellungen dazu – nichts mehr verstreut über mehrere Menüs.
class _AiSettings extends StatefulWidget {
  const _AiSettings({required this.initial, required this.part});
  final String initial;
  final Widget Function(String id) part;
  @override
  State<_AiSettings> createState() => _AiSettingsState();
}

class _AiSettingsState extends State<_AiSettings> {
  late String _tab = widget.initial;

  Widget _group(String? title, List<Widget> children, {String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null) SectionLabel(title, padding: const EdgeInsets.fromLTRB(4, 0, 4, 6)),
          if (hint != null)
            Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8), child: Text(hint, style: Theme.of(context).textTheme.bodySmall)),
          Panel(padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
        ]),
      );

  /// „Hier arbeitet: …“ – welches Modell in diesem Bereich antwortet.
  Widget _uses(AppController app, String label, String value, {VoidCallback? change}) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: const Icon(Icons.memory),
        title: Text(label),
        subtitle: Text(value),
        trailing: change == null ? null : TextButton(onPressed: change, child: Text(tr('Ändern'))),
      );

  String _routingLabel(AppController app) => switch (app.settings.routing) {
        'cloud' => '${tr('Cloud')}${app.cloudProvider == null ? '' : ' · ${app.cloudProvider!.name}'}',
        'onprem' => '${tr('Eigener Server')}${app.onPremProvider == null ? '' : ' · ${app.onPremProvider!.name}'}',
        'hybrid' => tr('Hybrid: erst das Gerät, dann Server/Cloud'),
        _ => '${tr('Auf dem Gerät')} · ${app.loadedModel?.displayName ?? tr('kein Modell geladen')}',
      };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final d = app.device;
    final t = Theme.of(context).textTheme;
    final tabs = <(String, IconData, String)>[
      ('chat', Icons.chat_bubble_outline, tr('Chat')),
      ('voice', Icons.graphic_eq, 'Voice'),
      ('agent', Icons.smart_toy_outlined, tr('Agent')),
      ('models', Icons.inventory_2_outlined, tr('Modelle')),
    ];
    final List<Widget> body = switch (_tab) {
      'voice' => [
          _group(tr('Wer antwortet im Gespräch'), [
            _uses(app, tr('Modell fürs Gespräch'),
                app.settings.voiceRouting.isEmpty ? '${tr('Wie im Chat')} – ${_routingLabel(app)}' : app.modelChoiceLabel(app.settings.voiceRouting),
                change: () => openModelAssign(context)),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const Icon(Icons.menu_book_outlined),
              title: Text(tr('Wissen fürs Gespräch')),
              subtitle: Text(app.knowledgeSummary(app.settings.voiceKnowledge)),
              trailing: TextButton(onPressed: () => openModelAssign(context), child: Text(tr('Ändern'))),
            ),
          ]),
          _group(tr('Hören & Sprechen'), [widget.part('voice')],
              hint: tr('Spracherkennung und Stimme – angeboten wird nur, was auf diesem Gerät läuft.')),
          _group(tr('Gesprächsablauf'), [const ConversationOptions()]),
        ],
      'agent' => [
          _group(tr('Wer arbeitet als Agent'), [
            _uses(app, tr('Teilaufgaben (Sub-Agenten)'),
                app.settings.subtaskModel.isEmpty ? tr('Wie im Chat') : app.modelChoiceLabel(app.settings.subtaskModel),
                change: () => openModelAssign(context)),
            _uses(app, tr('Automatik (geplante Aufgaben, Abläufe)'),
                app.settings.automationModel.isEmpty ? tr('Wie im Chat') : app.modelChoiceLabel(app.settings.automationModel),
                change: () => openModelAssign(context)),
            _NavTile(
              icon: Icons.alt_route,
              title: tr('Modell & Wissen je Skill'),
              subtitle: '${app.skills.all.where((s) => s.model.isNotEmpty || s.knowledgeScope.isNotEmpty).length} ${tr('Skills mit eigener Vorgabe')}',
              onTap: () => openModelAssign(context),
            ),
          ]),
          widget.part('agent'),
          _group(tr('Regeln'), [
            _NavTile(
              icon: Icons.article_outlined,
              title: tr('Systemprompt'),
              subtitle: app.systemPromptCustom ? tr('Eigener Text · ansehen, bearbeiten, zurücksetzen') : tr('Standard · ansehen, bearbeiten, zurücksetzen'),
              onTap: () => openSystemPrompt(context),
            ),
            _NavTile(
              icon: Icons.verified_user_outlined,
              title: tr('Was Belvin darf'),
              subtitle: tr('Je Fähigkeit Darf / Fragt / Nie – Geld ausgeben fragt immer'),
              onTap: () => openPermissions(context),
            ),
            _NavTile(
              icon: Icons.shield_outlined,
              title: 'Guardrails',
              subtitle: tr('Erweitert: Budgets, Themen, sensible Daten, eigene Regeln'),
              onTap: () => openGuardrails(context),
            ),
          ]),
        ],
      'models' => [
          _group(tr('Dieses Gerät'), [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const Icon(Icons.speed),
              title: Text('${tr('Geräteklasse')} ${d.deviceClass.name.toUpperCase()} · ${(d.totalMemory / (1 << 30)).toStringAsFixed(1)} GB RAM'),
              subtitle: Text(tr('Modelle, Spracherkennung und Stimmen laden – nur was hier läuft')),
              trailing: TextButton(onPressed: () => openSystemCheck(context), child: Text(tr('Systemcheck'))),
            ),
            _NavTile(
              icon: Icons.dns_outlined,
              title: tr('Belvin-Rechner'),
              subtitle: app.settings.computeHost
                  ? tr('Dieses Gerät rechnet für deine anderen Geräte')
                  : app.providers.any((p) => p.kind == ProviderKind.junels)
                      ? tr('Mit deinem Rechner gekoppelt')
                      : tr('Mac mini o. ä. als Rechenkraft für Handy und iPad – verschlüsselt im eigenen Netz'),
              onTap: () => openComputePage(context),
            ),
          ]),
          _group(tr('Cloud & eigene Server'), [widget.part('providers')]),
        ],
      _ => [
          _group(tr('Wer antwortet im Chat'), [
            _uses(app, tr('KI-Modus'), _routingLabel(app)),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(tr('Umschalten pro Chat über dem Eingabefeld (Gerät, Cloud, eigener Server, Hybrid).'), style: t.bodySmall),
            ),
          ]),
          widget.part('models'),
        ],
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [for (final (id, icon, label) in tabs) ButtonSegment(value: id, icon: Icon(icon, size: 18), label: Text(label))],
          selected: {_tab},
          onSelectionChanged: (v) => setState(() => _tab = v.first),
        ),
      ),
      const SizedBox(height: 16),
      ...body,
    ]);
  }
}


/// Stimme wählen – die Sprecher von Pocket TTS (Frauen und Männer, alle sprechen Deutsch) stehen direkt in der Liste.
/// Ist das deutsche Pocket-Paket noch nicht geladen, bietet die Liste es an.
class VoicePicker extends StatelessWidget {
  const VoicePicker({super.key, required this.app});
  final AppController app;

  static String _label(CatalogEntry e) => e.name.replaceFirst('Piper ', '').replaceFirst(RegExp(r' – .*'), '');

  @override
  Widget build(BuildContext context) {
    final tts = modelCatalog.where((e) => e.kind == ModelKind.tts && app.installedPath(e) != null).toList();
    final pocketDe = modelCatalog.where((e) => e.id == 'pocket-de').firstOrNull;
    final needPocket = pocketDe != null && app.installedPath(pocketDe) == null;
    final id = app.settings.ttsVoiceId ?? '';
    final speaker = app.settings.pocketVoice.isEmpty ? 'juergen' : app.settings.pocketVoice;
    final items = <DropdownMenuItem<String>>[
      DropdownMenuItem(value: '__system__', child: Text(tr('Stimme des Geräts (schnell)'))),
      for (final e in tts)
        if (e.id == 'pocket-de')
          for (final v in AppController.pocketVoices)
            DropdownMenuItem(value: 'pocket-de#$v', child: Text('${AppController.pocketVoiceLabel(v)} · ${tr('Deutsch')}'))
        else if (e.id.startsWith('pocket'))
          DropdownMenuItem(value: '${e.id}#$speaker', child: Text(_label(e)))
        else
          DropdownMenuItem(value: e.id, child: Text(e.name.replaceFirst('Piper ', ''))),
      if (needPocket)
        DropdownMenuItem(
          value: 'dl:pocket-de',
          child: Text((app.downloads['pocket-de']?.active ?? false)
              ? tr('Frauen- und Männerstimmen werden geladen …')
              : tr('Frauen- und Männerstimmen auf Deutsch laden (118 MB)')),
        ),
    ];
    final current = id.startsWith('pocket') ? '$id#$speaker' : id;
    final value = items.any((i) => i.value == current) ? current : null;
    return DropdownButton<String>(
      value: value,
      hint: Text(tr('wählen')),
      isDense: true,
      isExpanded: false,
      menuMaxHeight: 420,
      underline: const SizedBox(),
      items: items,
      onChanged: (v) async {
        if (v == null) return;
        if (v.startsWith('dl:')) {
          if (pocketDe == null || (app.downloads['pocket-de']?.active ?? false)) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(tr('Deutsche Pocket-Stimmen werden geladen – danach stehen Anna, Vera, Eve und die anderen hier zur Auswahl.'))));
          await app.startDownload(pocketDe);
          return;
        }
        final hash = v.indexOf('#');
        final voiceId = hash < 0 ? v : v.substring(0, hash);
        await app.setVoiceSettings(ttsVoiceId: voiceId);
        if (hash >= 0) {
          final sp = v.substring(hash + 1);
          await app.setPocketVoice(sp == 'juergen' ? '' : sp);
          await app.speakText(tr('Hallo! So klinge ich. Seit 1998 gibt es IT-Sicherheit als Beruf, 2026 ist Cyber-Security im Meeting Thema – um 14:30 Uhr sind es 21 °C.'));
        }
      },
    );
  }
}
