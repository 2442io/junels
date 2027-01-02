// Zentraler App-Zustand: Modelle, Engine, Profile, Tools, Chats, Agenten-Lauf.

import 'guardrails.dart';
import '../l10n.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:agent_engine/agent_engine.dart';
import '../ui/help_page.dart' show isAppQuestion;
import 'help_tool.dart';
import '../ui/junels_figure.dart' show junelsCostume, junelsCostumes, junelsTaskCostume, costumeForRequest;
import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../data/agent_face.dart';
import '../data/models.dart';
import '../data/private_crypt.dart';
import '../version.dart';
import '../data/storage.dart';
import 'background_work.dart';
import 'goals.dart';
import 'cloud_budget.dart';
import 'live_docs.dart';
import 'gadget_builder.dart';
import 'mini_apps.dart';
import 'online_services.dart';
import 'image_versions.dart';
import 'screen_watch.dart';
import 'logins.dart';
import '../tools/agent_extras.dart';
import 'recipes.dart';
import 'app_control.dart';
import 'loose_ends.dart';
import 'conversation_mode.dart';
import 'browser_service.dart';
import 'device_auth.dart';
import 'duplex_voice.dart';
import 'computer_use.dart';
import 'device_bridge.dart';
import 'device_float.dart';
import 'guide.dart';
import 'notifications.dart';
import 'self_test.dart';
import 'skill_tool.dart';
import 'skills.dart';
import 'step_help.dart';
import 'agent_maker.dart';
import 'agent_teams.dart';
import 'standup.dart';
import 'team_reports.dart';
import 'team_check.dart';
import 'transcriber.dart';
import 'web_jobs.dart';
import 'run_stats.dart';
import 'agent_eval_service.dart';
import 'mcp_server.dart';
import 'sync_service.dart';
import 'update_service.dart';
import '../tools/chart_render.dart';
import '../tools/save_prompt_tool.dart';
import 'activity_log.dart';
import 'event_watch.dart';
import 'automation.dart';
import 'connections.dart';
import 'memory_store.dart';
import 'smtp.dart';
import 'vault.dart';
import 'native_files.dart';
import 'voice_service.dart';
import 'meeting_notes.dart';

enum InternetMode {
  off('Internet aus'),
  ask('Jedes Mal fragen'),
  allowed('Für diesen Chat erlaubt');

  const InternetMode(this.label);
  final String label;
}

enum EngineStatus { none, loading, ready, error }

const _imageExts = {'png', 'jpg', 'jpeg', 'gif', 'bmp', 'webp', 'heic'};

/// Bilddatei anhand der Endung.
bool isImageFile(String name) => _imageExts.contains(name.split('.').last.toLowerCase());

/// Antwort auf die Frage nach Internetzugriff.
/// always = dieser feste Dienst darf immer (siehe online_services.dart)
enum NetworkChoice { once, chat, deny, always }

class DownloadState {
  DownloadState(this.entry);
  final CatalogEntry entry;
  final cancel = CancelToken();
  DownloadProgress? progress;
  String? error;
  bool extracting = false;
  bool get active => error == null;
}

class AppController extends ChangeNotifier with WidgetsBindingObserver {
  late final Storage storage;
  late final DeviceProfile device;
  AppSettings settings = AppSettings();
  List<AgentProfile> profiles = [];
  List<StoredModel> models = [];
  List<Conversation> conversations = [];
  Conversation? _current;
  Conversation? get current => _current;

  /// Beim Wechsel gilt der verlassene und der neue Chat als gelesen.
  set current(Conversation? c) {
    final prev = _current;
    if (prev != null && !identical(prev, c)) _markSeen(prev);
    _current = c;
    navTick++;
    if (c != null) _markSeen(c);
  }

  /// Zählt jede Chat-Auswahl (auch denselben Chat erneut) – die Hauptseite wechselt dann zum Chat.
  int navTick = 0;

  /// Zurück zur Startseite („Heute“): kein Chat offen. Eine laufende Antwort läuft in ihrem Chat weiter.
  /// Einen Vorschlag von Belvin ablehnen – er kommt nicht wieder.
  void dismissTip(String key) {
    final all = settings.tipsDismissed.split(',').where((k) => k.isNotEmpty).toSet()..add(key);
    settings.tipsDismissed = all.join(',');
    unawaited(storage.saveSettings(settings));
    notifyListeners();
  }

  void setTips(bool v) {
    settings.tips = v;
    unawaited(storage.saveSettings(settings));
    notifyListeners();
  }

  /// Das Dashboard ist offen (kein Chat, auch kein neuer leerer).
  bool get atDashboard => current == null;

  void goHome() {
    current = null;
    notifyListeners();
  }

  void _markSeen(Conversation c) {
    final fresh = c.updated.isAfter(c.seen);
    c.seen = DateTime.now();
    // private Chats nicht nur deswegen neu schreiben (verschlüsselt)
    if (fresh && !c.private && conversations.contains(c)) unawaited(storage.saveConversation(c));
    if (fresh) _syncInboxSoon();
    scheduleMicrotask(() => settleNotes(c));
  }

  /// Chat gelesen oder Freigabe erteilt: Die Meldungen dazu sind damit auch erledigt.
  void settleNotes(Conversation c) {
    if (c.id == feedId || isRunningIn(c.id)) return;
    final hint = chatHint(c);
    final open = hint == ChatHint.action || hint == ChatHint.question || hint == ChatHint.error;
    final seen = !c.updated.isAfter(c.seen);
    notifier.settle(
      read: (i) => seen && i.target == c.id && (i.kind == NotifyKind.ergebnis || i.kind == NotifyKind.info || i.kind == NotifyKind.warnung),
      done: (i) => !open && i.kind == NotifyKind.aktion && i.target == c.id && !i.source.startsWith('todo:'),
    );
  }

  /// Was auf allen Geräten gleich sein soll und nicht zum Inhalt gehört: gesehen, freigegeben, verschoben.
  Map<String, String> exportStates() {
    final now = DateTime.now();
    final seen = {
      if (settings.feedSeen != null) feedId: settings.feedSeen!.toUtc().toIso8601String(),
      for (final m in settings.feedRead) 'r:$m': DateTime.fromMicrosecondsSinceEpoch(m).toUtc().toIso8601String(),
      for (final c in conversations)
        if (c.id != feedId && c.entries.isNotEmpty && now.difference(c.updated).inDays < 30) c.id: c.seen.toUtc().toIso8601String(),
    };
    final acts = [
      for (final c in conversations)
        for (final e in c.entries)
          for (var i = 0; i < e.actions.length; i++)
            if (now.difference(DateTime.tryParse(e.actions[i]['sa'] ?? '') ?? DateTime(2000)).inDays < 14)
              [c.id, e.time.microsecondsSinceEpoch, i, e.actions[i]['status'], e.actions[i]['sa']],
    ];
    return {
      if (seen.isNotEmpty) 'state:seen': jsonEncode(seen),
      if (acts.isNotEmpty) 'state:acts': jsonEncode(acts),
      if (settings.snoozed.isNotEmpty) 'state:snoozed': jsonEncode(settings.snoozed),
    };
  }

  /// Stand vom anderen Gerät übernehmen. true = hier war mehr bekannt, das Zusammengeführte soll zurück.
  Future<bool> applyState(String id, String? json) async {
    switch (id) {
      case 'seen':
        if (json == null) return false;
        var more = false;
        final theirs = (jsonDecode(json) as Map).cast<String, dynamic>();
        final mine = (jsonDecode(exportStates()['state:seen'] ?? '{}') as Map).cast<String, dynamic>();
        for (final k in {...theirs.keys, ...mine.keys}) {
          final t = DateTime.tryParse('${theirs[k]}')?.toLocal(), m = DateTime.tryParse('${mine[k]}')?.toLocal();
          if (t == null || (m != null && m.isAfter(t))) {
            more = true;
            continue;
          }
          if (k == feedId) {
            if (settings.feedSeen == null || t.isAfter(settings.feedSeen!)) {
              settings.feedSeen = t;
              settings.feedRead = {for (final m in settings.feedRead) if (m > t.microsecondsSinceEpoch) m};
              await storage.saveSettings(settings);
              _settleFeedNotes();
            }
            continue;
          }
          // einzeln angesehenes Ergebnis
          if (k.startsWith('r:')) {
            final m = int.tryParse(k.substring(2));
            if (m != null && m > (settings.feedSeen?.microsecondsSinceEpoch ?? 0) && !settings.feedRead.contains(m)) {
              settings.feedRead = {...settings.feedRead, m};
              await storage.saveSettings(settings);
            }
            continue;
          }
          final c = conversations.where((x) => x.id == k).firstOrNull;
          if (c == null || !t.isAfter(c.seen)) continue;
          final wasNew = c.updated.isAfter(c.seen);
          c.seen = t;
          if (wasNew && !c.private) await storage.saveConversation(c);
          settleNotes(c);
        }
        notifyListeners();
        return more;
      case 'acts':
        if (json == null) return false;
        final theirs = jsonDecode(json) as List;
        final known = {for (final x in theirs) '${x[0]}|${x[1]}|${x[2]}': '${x[4]}'};
        for (final x in theirs) {
          final c = conversations.where((y) => y.id == x[0]).firstOrNull;
          final e = c?.entries.where((y) => y.time.microsecondsSinceEpoch == x[1] && y.actions.length > (x[2] as int)).firstOrNull;
          if (c == null || e == null) continue;
          if (applyActionState(e.actions[x[2] as int], x[3] as String?, x[4] as String?)) {
            await storage.saveConversation(c);
            settleNotes(c);
          }
        }
        notifyListeners();
        final mine = jsonDecode(exportStates()['state:acts'] ?? '[]') as List;
        return mine.any((x) => '${x[4]}'.compareTo(known['${x[0]}|${x[1]}|${x[2]}'] ?? '') > 0);
      case 'snoozed':
        final next = json == null ? <String, dynamic>{} : (jsonDecode(json) as Map).cast<String, dynamic>();
        // Hier geplante Meldungen zu Sachen, die anderswo zurückgeholt wurden, kommen nicht mehr
        for (final k in settings.snoozed.keys) {
          if (!next.containsKey(k)) unawaited(BackgroundWork.cancelNotify('snz-$k'));
        }
        settings.snoozed = next;
        await storage.saveSettings(settings);
        notifyListeners();
        return false;
    }
    return false;
  }

  /// Ergebnisse angesehen: ihre Meldungen gelten als gelesen.
  void _settleFeedNotes() {
    final seen = settings.feedSeen;
    if (seen == null) return;
    notifier.settle(
      read: (i) => i.target == feedId && !i.at.isAfter(seen) && (i.kind == NotifyKind.ergebnis || i.kind == NotifyKind.info),
      done: (_) => false,
    );
  }

  /// Hinweis neben dem Chat in der Seitenleiste.
  ChatHint hintFor(Conversation c) => isLocked(c)
      ? (isRunningIn(c.id) ? ChatHint.running : ChatHint.none)
      : chatHint(c,
          running: isRunningIn(c.id),
          queued: _queue.any((q) => q.conv.id == c.id),
          deciding: pendingDecision.value != null && running && runningConvId == c.id,
          selected: current?.id == c.id);

  /// Ordner zeigen den Hinweis des zuletzt aktiven Chats, der einen hat (Unterordner eingeschlossen).
  ChatHint folderHint(String f) {
    final inside = [for (final c in conversations) if (!isRoutineChat(c) && inFolder(c.folder, f)) c]
      ..sort((a, b) => b.updated.compareTo(a.updated));
    for (final c in inside) {
      final h = hintFor(c);
      if (h != ChatHint.none) return h;
    }
    return ChatHint.none;
  }
  List<SavedPrompt> prompts = [];
  List<McpServerConfig> mcpServers = [];
  final Map<String, McpClient> _mcpClients = {};
  Timer? _scheduleTimer;
  final List<String> _promptQueue = [];
  /// Läuft ohne Oberfläche (Android-Hintergrund-Engine für geplante Prompts)
  bool headless = false;

  late final List<AgentTool> tools;

  /// Stufenweises Laden von Skills (Katalog → Anleitung → Dateien), Agent-Skills-Standard
  late final SkillLoadTool skillLoadTool = SkillLoadTool(skills);

  // Gedächtnis & Wissensbasis
  late final MemoryStore memory;

  // ------------------------------------------------------------- Tresor für MCP-Anmeldungen

  static const _mcpSecretKeys = {'access_token', 'refresh_token', 'client_secret', 'id_token'};

  /// Anmelde-Tokens und Schlüssel-Header liegen im Tresor, nicht in mcp.json.
  Future<void> _saveMcp() async {
    final stripped = <McpServerConfig>[];
    for (final m in mcpServers) {
      final secrets = <String, String>{
        for (final e in m.oauth.entries)
          if (_mcpSecretKeys.contains(e.key)) e.key: e.value,
        for (final e in m.headers.entries) 'header:${e.key}': e.value,
      };
      try {
        await Vault.write('mcp:${m.id}', secrets.isEmpty ? null : jsonEncode(secrets));
      } catch (e) {
        appLog('Tresor', 'MCP ${m.name}: $e', error: true);
        stripped.add(m); // Tresor nicht verfügbar: lieber wie bisher speichern als Anmeldung verlieren
        continue;
      }
      final copy = McpServerConfig.fromJson(m.toJson());
      copy.oauth.removeWhere((k, _) => _mcpSecretKeys.contains(k));
      copy.headers.clear();
      if (secrets.isNotEmpty) copy.oauth['in_vault'] = '1';
      stripped.add(copy);
    }
    await storage.saveMcpServers(stripped);
  }

  Future<void> _loadMcpSecrets() async {
    var migrate = false;
    for (final m in mcpServers) {
      final raw = await Vault.read('mcp:${m.id}');
      if (raw != null) {
        try {
          final j = (jsonDecode(raw) as Map).cast<String, String>();
          for (final e in j.entries) {
            if (e.key.startsWith('header:')) {
              m.headers[e.key.substring(7)] = e.value;
            } else {
              m.oauth[e.key] = e.value;
            }
          }
        } catch (_) {}
      } else if (m.headers.isNotEmpty || m.oauth.keys.any(_mcpSecretKeys.contains)) {
        migrate = true; // alte Installation: Geheimnisse noch in mcp.json → in den Tresor
      }
      m.oauth.remove('in_vault');
    }
    if (migrate) await _saveMcp();
  }

  /// „Was hat der Agent getan?“
  late final ActivityLog activity;

  /// Watchlist (Seiten/Themen beobachten) und Prozesse (Workflows).
  late final WatchlistService watchlist = WatchlistService(this);
  late final FlowService flows = FlowService(this);
  late final ConnectionStore connections = ConnectionStore(this);

  Future<void> logActivity(Activity a) async {
    await activity.add(a);
    notifyListeners();
  }

  /// Datei-Änderung einer Antwort zurücknehmen. Bei mehreren Änderungen an derselben Datei wird auf den Stand
  /// vor dieser Änderung zurückgesetzt – spätere Änderungen an der Datei fallen damit ebenfalls weg.
  Future<String> undoChange(ChatEntry e, int index) async {
    final list = e.changes;
    if (list == null || index < 0 || index >= list.length) return isEnglish ? 'Nothing to undo.' : 'Nichts zurückzunehmen.';
    final ch = list[index];
    if (ch['undone'] == 'true') return isEnglish ? 'Already undone.' : 'Schon zurückgenommen.';
    if (!await EditFileTool.restore(ch['file']!, ch['snap']!)) {
      return isEnglish ? 'The snapshot is gone.' : 'Der Schnappschuss ist nicht mehr da.';
    }
    for (var i = index; i < list.length; i++) {
      if (list[i]['file'] == ch['file']) list[i] = {...list[i], 'undone': 'true'};
    }
    final conv = conversations.where((c) => c.entries.contains(e)).firstOrNull;
    if (conv != null) await storage.saveConversation(conv);
    appLog('Aktivität', 'Änderung zurückgenommen: ${ch['what']} (${ch['file']!.split(Platform.pathSeparator).last})');
    notifyListeners();
    return isEnglish ? 'Undone.' : 'Zurückgenommen.';
  }

  /// Nimmt eine protokollierte Aktion zurück. Rückgabe: was geschah (für die Meldung).
  Future<String> undoActivity(Activity a) async {
    final u = a.undo;
    if (u == null || a.undone) return 'Das lässt sich nicht zurücknehmen.';
    try {
      switch (u['op']) {
        case 'memory':
          final n = memory.notes.where((x) => x.text == u['text']).firstOrNull;
          if (n != null) await memory.remove(n);
        case 'internet':
          final conv = conversations.where((x) => x.id == a.conversationId).firstOrNull;
          if (conv != null) {
            conv.internetAllowed = false;
            await storage.saveConversation(conv);
          }
        case 'watch':
          final w = watchlist.items.where((x) => x.id == u['id']).firstOrNull;
          if (w != null) await watchlist.remove(w);
        case 'snapshot':
          if (!await EditFileTool.restore(u['file']!, u['snap']!)) return 'Der Schnappschuss ist nicht mehr da.';
        case 'file_rename':
          await deviceBridge.fileRename(u['now']!, u['from']!.split('/').last);
        case 'file_move':
          final from = u['from']!;
          await deviceBridge.fileMove(u['now']!, from.substring(0, from.lastIndexOf('/')));
        default:
          return 'Das lässt sich nicht zurücknehmen.';
      }
    } catch (e) {
      appLog('Aktivität', 'Rückgängig fehlgeschlagen: $e', error: true);
      return 'Das Zurücknehmen hat nicht geklappt.';
    }
    a.undone = true;
    await activity.save();
    notifyListeners();
    return 'Zurückgenommen.';
  }

  /// Die ersten Schritte am Startbild: (Kennung, erledigt). Leer, sobald alles erledigt oder weggeklickt ist.
  List<(String, bool)> get firstSteps {
    // Ohne Modell kann Belvin nicht arbeiten: dieser Schritt bleibt, auch wenn die Karte weggeklickt wurde
    if (settings.tipsDismissed.split(',').contains('start')) return canChat ? const [] : const [('model', false)];
    final steps = [
      ('model', canChat),
      ('data', dataProfiles.any((p) => !p.isEmpty)),
      ('task', conversations.any((x) => !isRoutineChat(x) && x.entries.any((e) => e.role == 'user'))),
    ];
    return steps.every((s) => s.$2) ? const [] : steps;
  }

  /// Geführter erster Auftrag: in diesem Chat zeigt eine Karte, was gerade passiert ('' = beenden).
  void setFirstTask(String chatId) {
    settings.firstTask = chatId;
    unawaited(saveSettingsNow());
  }

  /// Sehr knappes Werkzeug-Budget (1–4 Aufrufe je Auftrag): damit bricht Belvin die meisten Aufträge ab.
  int? get tightBudget {
    final n = guard.maxToolCalls;
    return n > 0 && n < 5 && !settings.tipsDismissed.split(',').contains('budget') ? n : null;
  }
  late final KnowledgeBase knowledge;

  /// Ziele mit Plan (Schritte, Fristen, Nachfassen)
  final GoalStore goals = GoalStore();

  /// Kostenlimit und Verbrauch der Cloud-Modelle (je Monat).
  final CloudBudget budget = CloudBudget();

  /// Dokumente, die Belvin von selbst aktuell hält.
  final LiveDocStore liveDocs = LiveDocStore();

  /// Mini-Apps: kleine Werkzeuge, die Belvin baut (Tracker, Protokolle …)
  final MiniAppStore miniApps = MiniAppStore();

  /// Fassungen erzeugter Bilder (Weiterbearbeiten im selben Chat)
  final ImageVersions imageVersions = ImageVersions();

  /// Gelernte Wege auf Websites (selbst geschriebene Skills) und ihr Kurator
  final RecipeStore recipes = RecipeStore();
  final _pilotLearned = <String, List<RecipeStep>>{};
  DateTime? _curatedAt;

  /// Wissensnetz: Projekte, Produkte, Funktionen … und ihre Verbindungen (wächst mit).
  late final KnowledgeGraph graph;
  String? knowledgeProgress; // Statuszeile beim Laden von Quellen
  CancelToken? _knowledgeCancel;

  // Systemcheck & Downloads
  int freeDisk = -1;
  final Map<String, DownloadState> downloads = {};
  final _downloader = Downloader();

  // Sprache
  late final VoiceService voice;
  late final ConversationMode conversation = ConversationMode(this);
  late final DeviceBridge deviceBridge = DeviceBridge(countryCodeOf: () => settings.countryCode)
    ..onCalendarRead = (ok) {
      if (settings.calendarOk == ok) return;
      settings.calendarOk = ok;
      unawaited(storage.saveSettings(settings));
      if (ok) unawaited(refreshNextEvent());
    };

  /// Eingebauter Browser, den der Agent bedient.
  late final BrowserService browser =
      BrowserService(
          confirmer: (t, d) => deviceBridge.confirm(t, d),
          currentChat: () => current?.id,
          outDir: () => outputsDir,
          rejectCookies: () => settings.browserRejectCookies,
          visualActions: () => settings.browserShowActions)
        ..askCookieWall = (host, label) async {
          final known = settings.cookieWalls[host];
          if (known != null) return known;
          if (pendingDecision.value != null) return false; // eine andere Frage wartet schon
          final yes = await askInChat(
                  'cookies',
                  '$host bietet hier kein „Ablehnen“ an, nur „$label“. Ohne Zustimmung bleibt das Fenster über der Seite, Belvin liest sie trotzdem. '
                      'Zustimmen? Belvin merkt sich deine Antwort für diese Website.',
                  () async => NetworkChoice.deny) !=
              NetworkChoice.deny;
          settings.cookieWalls[host] = yes;
          unawaited(storage.saveSettings(settings));
          return yes;
        };

  /// Web-Jobs (planen → im Browser ausführen → prüfen)
  late final WebJobs webJobs = WebJobs(this);

  /// Mitschrift (Gespräch mitschreiben)
  late final MeetingTranscriber transcriber = MeetingTranscriber(this);

  /// Oberfläche soll die Mitschrift öffnen (zählt hoch)
  final openTranscriberRequest = ValueNotifier<int>(0);

  /// Zum Chat wechseln (z. B. nach „Als Text weiter“ im Gespräch)
  final showChatRequest = ValueNotifier<int>(0);

  /// Dialog mit drei Antworten (Nein / Einmal / Immer) – setzt die Oberfläche
  Future<String> Function(String title, String detail)? choiceHandler;

  SitePolicy get sitePolicy => SitePolicy.fromJson(settings.sitePolicy);

  Future<void> saveSitePolicy(SitePolicy p) async {
    settings.sitePolicy = p.toJson();
    await storage.saveSettings(settings);
    notifyListeners();
  }

  // ------------------------------------------------------------ Vormachen

  /// Skill, für den gerade aufgenommen wird
  String? recordingSkillId;

  /// Aufnahme starten (eigene Seite „Vormachen“ zeigt den Browser), Startseite öffnen
  Future<void> startRecording(Skill s, String url) async {
    var u = url.trim();
    if (!u.contains('://')) u = 'https://$u';
    final uri = Uri.tryParse(u);
    if (uri == null || uri.host.isEmpty) throw Exception('„$url“ ist keine gültige Adresse');
    recordingSkillId = s.id;
    await browser.startRecording(uri, conversation: 'vormachen');
  }

  /// Aufnahme beenden → Schritte (mit Platzhaltern) im Skill speichern; null = abgebrochen/leer
  Skill? finishRecording({bool keep = true}) {
    final events = browser.stopRecording();
    final id = recordingSkillId;
    recordingSkillId = null;
    if (!keep || id == null) return null;
    final s = skills.byId(id);
    if (s == null) return null;
    final steps = cleanRecording(browser.recordStart, events);
    final params = autoPlaceholders(steps);
    final host = SitePolicy.hostOf(browser.recordStart);
    s
      ..macro = steps
      ..macroParams = params
      ..job = true;
    // Anleitung aus dem Vorgemachten schreiben (leer oder schon automatisch geschrieben → neu)
    if (s.instructions.trim().isEmpty || s.instructions.startsWith(_recordedHead)) s.instructions = recordedInstructions(steps, params);
    if (s.name == 'Vorgemachter Ablauf' || s.name.isEmpty) {
      s.name = 'Ablauf auf $host';
      s.slug = skills.uniqueSlug(host.split('.').first, exceptId: s.id);
    }
    if (s.when.isEmpty) s.when = 'Wenn ich den vorgemachten Ablauf auf $host brauche.';
    skills.upsert(s);
    notifyListeners();
    return s;
  }

  static const _recordedHead = 'Vorgemacht (wird genau so abgespielt):';

  /// Anleitung aus den aufgenommenen Schritten
  static String recordedInstructions(List<MacroStep> steps, Map<String, String> params) {
    final b = StringBuffer('$_recordedHead\n');
    for (var i = 0; i < steps.length; i++) {
      b.writeln('${i + 1}. ${steps[i].describe}');
    }
    if (params.isNotEmpty) {
      b.writeln('Platzhalter: ${params.entries.map((e) => '{${e.key}} (z. B. „${e.value}“)').join(', ')} – kommen aus dem Aufruf.');
    }
    b.write('Danach: Ergebnis von der Seite holen (bei Listen browser collect) und übersichtlich ausgeben.');
    return b.toString();
  }

  /// In dieser Sitzung schon erlaubt (Ausfüllen mit Rückfrage: einmal je Website)
  final Set<String> _siteOk = {};

  /// Freigabe je Website: frei → ja; nie → nein; mit Rückfrage → fragen (Absenden jedes Mal)
  /// [note]: was auf der Seite steht bzw. sich geändert hat. [confirmed]: eben schon zu genau diesem Knopf gefragt – dann zählt nur noch „nie“.
  Future<bool> siteAllow(String host, String kind, String label, {String note = '', bool confirmed = false}) async {
    final pol = sitePolicy;
    final level = pol.level(host, kind);
    if (level == 'allow') return true;
    if (level == 'block') return false;
    if (confirmed) return true;
    if (kind == 'fill' && _siteOk.contains(host)) return true;
    final what = kind == 'fill' ? 'Formular auf $host ausfüllen?' : 'Auf $host „$label“ drücken?';
    final detail = kind == 'fill'
        ? 'Belvin möchte auf $host Felder ausfüllen. Absenden fragt Belvin extra.'
        : '${note.isEmpty ? '' : '$note\n\n'}Das sendet etwas ab (z. B. Formular, Bestellung ohne Zahlung, Nachricht). Bezahlen machst du immer selbst.';
    final h = choiceHandler;
    final answer = h == null ? ((await deviceBridge.confirm(what, detail)) ? 'once' : 'no') : await h(what, detail);
    if (answer == 'always') {
      pol.set(host, kind, 'allow');
      await saveSitePolicy(pol);
    }
    if (answer != 'no' && kind == 'fill') _siteOk.add(host);
    return answer != 'no';
  }

  /// Schnellstart-Aktion (Startbildschirm-Knopf, Dock-Menü): "conversation", "newchat", "prompt:<id>"
  final pendingLaunch = ValueNotifier<String?>(null);

  /// Text für das Eingabefeld (z. B. aus „Teilen an Belvin“)
  final pendingInput = ValueNotifier<String?>(null);
  Timer? _watchTimer;
  late final SyncService sync = SyncService(this);
  late final UpdateService updates = UpdateService(storage.root);

  /// Wird von der Oberfläche gesetzt: fragt den Nutzer nach Internetzugriff.
  Future<NetworkChoice> Function(String purpose)? consentHandler;

  /// Offene Entscheidung, die als Karte im Chatverlauf steht (statt eines Dialogs über dem Chat).
  final pendingDecision = ValueNotifier<ChatDecision?>(null);

  /// Fragt im Chat (Karte); ist der Chat gerade nicht zu sehen, über [fallback] (Dialog).
  Future<NetworkChoice> askInChat(String kind, String text, Future<NetworkChoice> Function() fallback) async {
    pendingDecision.value?.answer(NetworkChoice.deny);
    final d = ChatDecision(kind, text, why: _askWhy);
    _askWhy = '';
    pendingDecision.value = d;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    NetworkChoice r;
    if (!d.seen && !d.done.isCompleted) {
      if (pendingDecision.value == d) pendingDecision.value = null;
      r = await fallback();
    } else {
      r = await d.done.future;
    }
    if (pendingDecision.value == d) pendingDecision.value = null;
    notifyListeners();
    return r;
  }
  bool _turnInternetAllowed = false;

  /// Begründung für die nächste Internet-Frage
  String _askWhy = '';

  /// Fragt mit Begründung, ob nachgesehen werden darf. Ist es schon erlaubt, kommt keine Frage.
  Future<bool> _askFresh(Conversation conv, String query, String why) async {
    _askWhy = why;
    try {
      return await _requestNetwork(conv, 'Websuche nach „$query“');
    } finally {
      _askWhy = '';
    }
  }

  // Engine
  LlamaEngine? engine;
  StoredModel? loadedModel;
  EngineStatus status = EngineStatus.none;
  String? statusMessage;
  double? importProgress;

  // Lauf
  bool running = false;

  /// Chat, in dem gerade eine Antwort entsteht.
  String? runningConvId;

  /// Läuft die Antwort im gerade angezeigten Chat? (Hauptlauf oder paralleler Cloud-/On-Prem-Chat)
  bool get runningHere => isRunningIn(current?.id);

  /// Läuft in diesem Chat gerade eine Antwort?
  bool isRunningIn(String? convId) =>
      convId != null && ((running && runningConvId == convId) || _side.containsKey(convId));

  /// Seit wann die Antwort im angezeigten Chat läuft.
  DateTime? get runStartedHere => _side[current?.id]?.started ?? runStarted;

  // Parallele Chats: Neben dem Hauptlauf dürfen Chats, die über Cloud oder On-Prem laufen, gleichzeitig antworten.
  // Das lokale Modell rechnet weiter nur eine Antwort; Browser-Aufträge (Begleiten, Web-Jobs) laufen einzeln.
  final Map<String, ({AgentHarness harness, DateTime started})> _side = {};

  /// Hauptlauf + parallele Chats zusammen höchstens drei.
  static const maxParallelChats = 3;
  int get parallelChats => _side.length;

  /// Chats, die gerade parallel antworten (Team-Übersicht)
  List<String> get sideConvIds => _side.keys.toList();

  /// Der angezeigte Chat läuft als paralleler Chat (Kommentare an die laufende Antwort gehen dort nicht).
  bool get sideHere => _side.containsKey(current?.id);

  /// Nachrichten, die warten, bis die laufende Antwort fertig ist (aus anderen Chats).
  final List<({Conversation conv, String text, List<Attachment> docs, ChatEntry placeholder})> _queue = [];

  bool isQueued(ChatEntry e) => _queue.any((q) => identical(q.placeholder, e));

  /// Seit wann die aktuelle Antwort läuft bzw. das Modell lädt (für die Zeitanzeige).
  DateTime? runStarted;
  DateTime? loadStarted;
  AgentRunner? _runner;
  AgentHarness? _harness;

  /// Antwort, an der gerade gearbeitet wird, und Kommentare, die der Nutzer währenddessen schrieb.
  ChatEntry? _runningAnswer;
  final List<ChatEntry> _noteEntries = [];
  final Map<String, List<Attachment>> _attachments = {};
  GenerationStats? lastStats;
  double? lastTokensPerSecond;
  bool inspectorAttention = false;

  // Erzeugte Dateien, Bilder, Bildverständnis
  late final Directory outputsDir;
  late final Directory attachmentsDir;
  ImageEngine? _imageEngine;
  Timer? _imageIdle;
  /// Fortschritt der Bildgenerierung, z. B. "Bild wird erzeugt … 2/4"
  String? imageProgress;
  /// Bildbeschreibungen je Bildpfad (Bildverständnis), damit ein Bild nur einmal angesehen wird
  final Map<String, String> _imageNotes = {};

  // Speicher
  int processMemory = 0;
  int availableMemory = 0;
  int peakProcessMemory = 0;
  Timer? _memTimer;

  /// Getrennt vom restlichen Zustand, damit nicht die ganze App bei jedem Token neu baut.
  final ValueNotifier<bool?> darkMode = ValueNotifier(null);
  final ValueNotifier<String> uiStyle = ValueNotifier('standard');
  final ValueNotifier<String> language = ValueNotifier('de');

  bool initialized = false;
  String? _voiceHidden; // Systemprompt des letzten Auftrags – darf im Gespräch nicht vorgelesen werden
  final _initDone = Completer<void>();
  Stopwatch? _startupWatch;
  String? initError;

  // ------------------------------------------------------------------ Start

  Future<void> init() async {
    try {
      WidgetsBinding.instance.addObserver(this);
      storage = await Storage.open();
      device = DeviceProfile.detect();
      voiceLogFile = File('${storage.documentsDir.path}/junels_log.txt');
      voice = VoiceService(await getTemporaryDirectory());
      Timer? speedSave;
      voice.output.fallbackDir = () {
        // Ersatz, falls die gewählte Stimme ausfällt: eine installierte Piper-Stimme der Sprache
        final lang = voice.output.language;
        for (final e in modelCatalog.where((e) => e.kind == ModelKind.tts && e.id.startsWith('piper') && e.language == lang)) {
          final p = settings.installed[e.id];
          if (p != null && Directory(p).existsSync()) return p;
        }
        return null;
      };
      voice.output.voiceName = () => (settings.ttsVoiceId ?? '').startsWith('pocket') ? (_asVoice ?? settings.pocketVoice) : '';
      voice.output.englishDir = () => englishVoiceDir;
      voice.output.onSpeed = (m) {
        settings.voiceSpeed
          ..clear()
          ..addAll(m);
        speedSave?.cancel();
        speedSave = Timer(const Duration(seconds: 5), () => unawaited(storage.saveSettings(settings)));
        _checkVoiceTooSlow();
      };
      memory = MemoryStore(File('${storage.root.path}/memory.json'));
      await memory.load();
      activity = ActivityLog(File('${storage.root.path}/activity.json'));
      await activity.load();
      await notifier.load();
      await skills.load();
      await teams.load();
      // Teams behalten ihren Befehl: ein gleichnamiger Skill (z. B. eine gespeicherte Rolle) bekommt einen eigenen
      skills.taken = (cmd) => teams.byCommand(cmd) != null;
      for (final s in [...skills.own]) {
        if (teams.byCommand(s.command) == null) continue;
        final was = s.command;
        skills.upsert(s);
        appLog('Skills', 'Skill „${s.name}“ hatte denselben Befehl wie ein Team (/$was) und heißt jetzt /${s.command}');
      }
      await runStats.load();
      await agentEval.load();
      unawaited(_selfTestAfterUpdate());
      unawaited(notifier.syncNative());
      knowledge = KnowledgeBase(Directory('${storage.root.path}/knowledge'));
      await knowledge.load();
      goals.file = File('${storage.root.path}/goals.json');
      await goals.load();
      budget.file = File('${storage.root.path}/cloud_budget.json');
      await budget.load();
      liveDocs.file = File('${storage.root.path}/live_docs.json');
      await liveDocs.load();
      miniApps.file = File('${storage.root.path}/mini_apps.json');
      await miniApps.load();
      await _migratePromptGadgets();
      miniApps.addListener(notifyListeners);
      imageVersions.file = File('${storage.root.path}/image_versions.json');
      await imageVersions.load();
      imageVersions.addListener(notifyListeners);
      RemoteBackend.budgetGuard = (cfg) => budget.guard(cfg, english: isEnglish);
      RemoteBackend.onUsage = (cfg, i, o) {
        if (budget.record(cfg, i, o)) {
          unawaited(notifyUser(
              NotifyKind.warnung,
              isEnglish ? 'Cloud cost: 80 % of your monthly limit' : 'Cloud-Kosten: 80 % des Monatslimits',
              isEnglish
                  ? '${CloudBudget.eur(budget.spentEur)} of ${CloudBudget.eur(budget.limitEur)} used this month. At the limit Belvin stops using cloud models.'
                  : 'Diesen Monat ${CloudBudget.eur(budget.spentEur)} von ${CloudBudget.eur(budget.limitEur)} verbraucht. Beim Limit nutzt Belvin keine Cloud-Modelle mehr.',
              source: 'cloud-budget'));
        }
      };
      recipes.file = File('${storage.root.path}/recipes.json');
      await recipes.load();
      graph = KnowledgeGraph(File('${storage.root.path}/graph.json'));
      await graph.load();
      // leeres Netz: gleich mit dem füllen, was Belvin schon weiß (Gedächtnis, Wissensquellen)
      if (graph.nodes.isEmpty) unawaited(importIntoGraph().catchError((Object _) => 0));
      outputsDir = Directory('${storage.documentsDir.path}/Ausgaben')..createSync(recursive: true);
      attachmentsDir = Directory('${storage.documentsDir.path}/Anhänge')..createSync(recursive: true);
      final out = OutputSpace(
        outputsDir,
        extraImages: () => {
          for (final a in attachments)
            if (a.path != null && isImageFile(a.name)) a.name: a.path!,
        },
        // Präsentationen/Dokumente bekommen ihre Bilder automatisch, sobald ein Bildmodell geladen und eingeschaltet ist
        imageGenerator: () =>
            imageModel != null && ImageEngine.available && settings.enabledTools.contains('generate_image') ? _generateImage : null,
        maxAutoImages: Platform.isAndroid || Platform.isIOS ? 3 : 6,
        decodeImage: _decodeRgba,
        attachedFiles: () => {
          for (final a in attachments)
            if (a.path != null && RegExp(r'\.(docx|xlsx)$', caseSensitive: false).hasMatch(a.name)) a.name: a.path!,
        },
      );
      tools = [
        ...builtinTools(),
        ...networkTools(),
        RememberTool((f, category) async {
          // Private Chats: nichts ins Gedächtnis
          if (conversations.where((c) => c.id == runningConvId).firstOrNull?.private ?? current?.private ?? false) {
            return 'Nicht gespeichert: Das ist ein privater Chat – daraus kommt nichts ins Gedächtnis.';
          }
          // Sensible Themen nur, wenn ausdrücklich erlaubt
          if (!settings.memorySensitive && MemoryNote.sensitive.hasMatch(f)) {
            return 'Nicht gespeichert: sensibles Thema (Gesundheit, Finanzen, Religion, Politik …). '
                'Der Nutzer kann das in „Wissen & Gedächtnis“ erlauben.';
          }
          await memory.add(f, category: category, confirmed: !settings.memoryConfirm);
          unawaited(logActivity(Activity(kind: 'memory', title: 'Notiz fürs Gedächtnis', detail: f,
              approval: settings.memoryConfirm ? 'Wartet auf deine Bestätigung' : 'Automatisch (Bestätigung aus)', undo: {'op': 'memory', 'text': f})));
          notifyListeners();
          return settings.memoryConfirm
              ? 'Vorgemerkt: „$f“ – der Nutzer bestätigt es unter Wissen & Gedächtnis, dann gilt es.'
              : 'Gemerkt: $f';
        }),
        RecallMemoryTool((q) async {
          final hits = memory.search(q);
          if (hits.isNotEmpty) await memory.markUsed(hits);
          await memory.recordRecall(hits.isNotEmpty);
          return [for (final h in hits) h.text];
        }),
        HistorySearchTool(_searchHistory),
        KnowledgeSearchTool(knowledge, scope: () => _knowledgeScope),
        CreateDocumentTool(out),
        CreateWordTool(out),
        CreateTextTool(out),
        CreateExcelTool(out),
        CreatePresentationTool(out),
        EditFileTool(out, onSnapshot: (file, snap, what) {
          // „Was ich geändert habe“ unter der Antwort – mit Rückgängig
          final ans = _runningAnswer;
          if (ans != null) {
            (ans.changes ??= []).add({'file': file, 'what': what, 'snap': snap});
            notifyListeners();
          }
          // vor jeder Änderung ein Schnappschuss – unter Aktivität „Rückgängig“
          unawaited(logActivity(Activity(
              kind: 'file',
              title: 'Datei geändert',
              detail: file.split(Platform.pathSeparator).last,
              approval: 'Im Chat beauftragt',
              conversationId: current?.id,
              undo: {'op': 'snapshot', 'file': file, 'snap': snap})));
        }),
        LooseEndsTool(this),
        JunelsHelpTool(),
        MiniAppTool(miniApps, convId: () => current?.id, onApp: (a) {
          final ans = _runningAnswer;
          if (ans != null && !(ans.apps ??= []).contains(a.id)) {
            ans.apps!.add(a.id);
            notifyListeners();
          }
        }),
        MailInboxTool(imapAccount),
        appControlTool,
        computerTool,
        if (Platform.isMacOS) screenWatchTool,
        guideTool,
        SkillCreateTool(
          available: () => [for (final t in activeTools) if (t.name != 'skill_erstellen' && t.name != 'skill') (t.name, t.title)],
          save: skills.upsert,
        ),
        CreateChartTool(out, renderChart),
        GenerateImageTool(_generateImage, edit: _editImage),
        LookAtImageTool(_askAboutImage),
        NotifyTool((title, text, at, kind, calendar) async {
          if (calendar && at != null) {
            // Erinnerung zusätzlich als Termin (30 Min) – Kalender des Geräts
            await deviceBridge.calendarInsert(CalendarEvent(title, at, at.add(const Duration(minutes: 30)), notes: text));
          }
          var k = NotifyKindX.parse(kind, fallback: at != null ? NotifyKind.erinnerung : NotifyKind.info);
          // Plausibilität: Warnung braucht Fehler/Grenze/Zahl, Aktion eine Handlung
          final all = '$title $text'.toLowerCase();
          if (k == NotifyKind.warnung && !RegExp(r'\d|fehl|error|grenze|unter|über|achtung|ausfall|kaputt|abgelaufen|frist').hasMatch(all)) {
            k = NotifyKind.info;
          }
          if (k == NotifyKind.aktion && !RegExp(r'bitte|tipp|bestätig|entscheid|melde|anmeld|antwort|prüf|freigeb|weiter|jetzt|du (musst|sollst)').hasMatch(all)) {
            k = NotifyKind.info;
          }
          await notifyUser(k, title, text, target: current?.id, source: 'chat:${current?.id}', at: at);
        }),
        SavePromptTool(savePrompt, () => prompts, asSkill: (title, text, internet) {
          // Ohne Zeitplan: ein Skill (in der App heißt alles Wiederverwendbare so) – gleicher Name aktualisiert
          final old = skills.own.where((x) => x.name.toLowerCase() == title.toLowerCase()).firstOrNull;
          final s = old ?? Skill(id: 'u-${DateTime.now().microsecondsSinceEpoch}', name: title, slug: skills.uniqueSlug(title), instructions: text, auto: false);
          s.instructions = text;
          if (internet) s.internet = 'allow';
          skills.upsert(s);
          return (s.command, old == null);
        }),
        WeatherTool(
          fetcher: _ahead.get,
          defaultLocation: () => settings.homeCity,
          // Wetter als Karte unter der Antwort – auch in Aufträgen und geplanten Aufgaben (Morgen-Übersicht)
          onData: (place, w) {
            final ans = _runningAnswer;
            if (ans == null) return;
            try {
              ans.weather = weatherCardData(place, w, 0, english: appLang == 'en').cast<String, dynamic>();
              notifyListeners();
            } catch (e) {
              appLog('Wetter', 'Karte aus Werkzeug-Daten fehlgeschlagen: $e');
            }
          },
        ),
        NewsTool(fetcher: _ahead.get),
        SiteSearchTool(),
        ListingTool(() => headless ? null : browser),
        browserTool,
        ContactsTool(deviceBridge),
        EmailTool(deviceBridge),
        WhatsAppTool(deviceBridge),
        CallTool(deviceBridge),
        CalendarAddTool(deviceBridge),
        CalendarChangeTool(deviceBridge),
        CalendarListTool(deviceBridge),
        FileSearchTool(deviceBridge),
        FileRenameTool(deviceBridge),
        FileMoveTool(deviceBridge),
        // Kamera & Produkte: Code scannen, nachschlagen, vor Zutaten der Meide-Liste warnen
        ScanCodeTool(() => DeviceBridge.supported ? deviceBridge : null, avoidList: () => settings.avoidIngredients),
        ProductInfoTool(avoidList: () => settings.avoidIngredients),
        IngredientListTool(read: () => settings.avoidIngredients, write: setAvoidIngredients),
        // Wissensnetz: eintragen, verbinden, Einsichten (doppelt, Lücken, zusammenbringen)
        KnowledgeGraphTool(() => graph, save: saveGraph),
        // Ziele mit Plan; Teilaufgaben (Unteragenten) für Vergleiche
        GoalsTool(
            overview: _goalsOverview,
            create: (t) async => _goalText(await createGoal(t)),
            tick: _tickGoal,
            note: _noteGoal,
            replan: (goal) async {
              final g = _findGoal(goal);
              final n = await replanGoal(g);
              return n == 0 ? 'Der Plan konnte nicht angepasst werden.' : 'Plan angepasst – $n neue Schritte.\n${_goalText(g)}';
            }),
        SubtasksTool(_runSubtasks),
        LearnedTool((text) {
          final (f, t, l) = learnedRange(text);
          return learnedReport(f, t, l);
        }),
      ];
      refreshFreeDisk();
      settings = await storage.loadSettings();
      await _loadDataProfiles();
      await loadWebShares();
      voice.output.speedByDir.addAll(settings.voiceSpeed);
      voice.output.speed = settings.voiceRate;
      await _loadDeviceSetup();
      // Neues Design „Begleiter“ einmal einschalten; wer zurückstellt, bleibt beim Gewählten
      if (settings.designVersion < 2) {
        settings.designVersion = 2;
        settings.uiStyle = 'begleiter';
        if (!headless) await storage.saveSettings(settings);
      }
      darkMode.value = settings.darkMode;
      uiStyle.value = settings.uiStyle;
      appLang = settings.appLanguage;
      guard = GuardConfig.fromJson(settings.guard);
      _installOutboundFilter();
      _loadGuardEvents();
      language.value = settings.appLanguage;
      settings.contextSize = device.clampContext(settings.contextSize, null);
      profiles = await storage.loadProfiles();
      if (!profiles.any((p) => p.id == settings.activeProfileId)) {
        settings.activeProfileId = profiles.first.id;
      }
      models = await storage.loadModels();
      // Modell sofort laden – parallel zum restlichen Start, nicht erst danach (spart beim Öffnen die Wartezeit)
      // Fehlt das zuletzt genutzte (gelöscht, Absturz beim Wechsel), lädt Belvin ein anderes vorhandenes –
      // ohne Modell kann Belvin nicht arbeiten, also nicht still „Modell wählen“ stehen lassen.
      if (!headless && settings.autoLoadLastModel) {
        final m = suggestedModel;
        if (m != null) {
          _startupWatch = Stopwatch()..start();
          unawaited(loadModel(m));
        }
      }
      unawaited(_pruneRetiredModels());
      prompts = await storage.loadPrompts();
      var migrated = false;
      for (final p in prompts) {
        if (p.text.contains('dann Nachrichten mit Link.')) {
          p.text = p.text.replaceFirst('dann Nachrichten mit Link.', _morningNewsLine);
          migrated = true;
        }
      }
      if (migrated) await storage.savePrompts(prompts);
      mcpServers = await storage.loadMcpServers();
      await _loadMcpSecrets();
      conversations = await storage.loadConversations();
      for (final t in teams.teams) {
        final lost = lostRuns(t, conversations);
        if (lost.isEmpty) continue;
        t.mergeRuns(lost);
        teams.upsert(t);
        appLog('Team', '${t.name}: ${lost.length} Auftrag/Aufträge aus dem Chat in den Verlauf zurückgeholt');
      }
      await _settleSending();
      await _mergeRoutineChats();
      await adoptScheduledPrompts();
      await loadDesigns();
      await watchlist.load();
      await flows.load();
      await _migrateHeartbeat();
      _setupOmniHearing();
      speechLexicon = settings.pronunciations;
      await webJobs.load();
      // Skills & Abläufe sind eins: jeder Ablauf hat einen Skill (bestehende Prozesse werden beim Update übernommen)
      for (final wf in flows.flows) {
        skills.syncFlow(wf.id, wf.name, wf.description, enabled: wf.enabled);
      }
      await connections.load();
      // Start: im neuen Design immer das Startbild (Belvin, Karten, Suche). Sonst nach längerer Pause neuer Chat,
      // davor im letzten eigenen Chat weiter – nie in „Ergebnisse“ oder einem Routinen-Chat (die ändern sich von selbst).
      if (settings.uiStyle == 'begleiter') {
        current = null;
      } else {
        final last = conversations.where((c) => c.id != feedId && !isRoutineChat(c)).firstOrNull;
        current = last != null && DateTime.now().difference(last.updated) < idleNewChat ? last : null;
        if (current == null) newConversation(); // neuer Chat steht gleich in der Liste
      }
      _pollMemory();
      _memTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        if (!resting) _pollMemory();
      });
      junelsCostume.value = junelsCostumes[settings.junelsCostume]?.$2;
      initialized = true;
      notifyListeners();
      unawaited(_reportLastCrash());

      if (!headless) {
        BackgroundWork.listen(
          onRunPrompt: (id) async {
            // Dienst halten, bis alles fertig ist – auch wenn zwischendurch andere Arbeit endet
            unawaited(BackgroundWork.begin('alarm-$id', isEnglish ? 'Belvin is working on a scheduled task …' : 'Belvin erledigt eine geplante Aufgabe …'));
            try {
              if (await runAutomation(id)) return;
              final p = prompts.where((x) => x.id == id).firstOrNull;
              if (p != null) await runPrompt(p, automated: true);
            } finally {
              // Der Wecker hat den Android-Dienst gestartet – ohne das lief er stundenlang weiter, bis Android die App beendete
              await BackgroundWork.end('alarm-$id');
              await BackgroundWork.settle();
              releaseAfterBackgroundJob();
            }
          },
          onOpenConversation: openConversationById,
        );
        _scheduleTimer = Timer.periodic(const Duration(seconds: 30), (_) => _checkSchedule());
        unawaited(BackgroundWork.takeLaunchConversation().then((id) {
          if (id != null) openConversationById(id);
        }));
        unawaited(_syncAlarms());
        Future<void>.delayed(const Duration(seconds: 5), _checkSchedule);
        Future<void>.delayed(const Duration(seconds: 3), refreshNextEvent);
        Future<void>.delayed(const Duration(seconds: 4), refreshSkyWeather);
        Future<void>.delayed(const Duration(seconds: 8), _planFollowUps);
      }

      if (!headless) unawaited(sync.init());
      if (!headless && settings.mcpServe) unawaited(mcpServe.start());
      if (!headless && settings.computeHost) unawaited(startComputeHost());
      if (!headless) unawaited(Future<void>.delayed(const Duration(seconds: 8), detectMagnitude));
      updates.available.addListener(notifyListeners); // Glocke, Benachrichtigungen und Schnellmenü zeigen das Update
      if (!headless) unawaited(updates.init());
      if (!headless) unawaited(_initDevice());
      McpOAuth.onTokens = (_) => unawaited(_saveMcp());

      if (!_initDone.isCompleted) _initDone.complete();
    } catch (e) {
      if (!_initDone.isCompleted) _initDone.complete();
      initError = e.toString();
      appLog('Start', 'Start fehlgeschlagen: $e', error: true);
      initialized = true;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _memTimer?.cancel();
    _scheduleTimer?.cancel();
    engine?.dispose();
    strongEngine?.dispose();
    voiceEngine?.dispose();
    _voiceIdle?.cancel();
    _swapBack?.cancel();
    _strongIdle?.cancel();
    _typingDebounce?.cancel();
    if (initialized && initError == null) voice.dispose();
    super.dispose();
  }

  void _pollMemory() {
    try {
      processMemory = LlamaEngine.processMemory();
      availableMemory = LlamaEngine.availableMemory();
      if (processMemory > peakProcessMemory) peakProcessMemory = processMemory;
      notifyListeners();
    } catch (_) {
      // native Bibliothek nicht verfügbar
    }
  }

  // Android arbeitet dank Vordergrunddienst weiter; iPadOS würde die App einfrieren,
  // dort wird die Generierung sauber angehalten.
  /// So lange ohne Nutzung → beim nächsten Öffnen ein neuer Chat.
  static const idleNewChat = Duration(minutes: 30);
  DateTime? _backgroundSince;

  /// Android beendet Apps, die im Hintergrund ohne Vordergrunddienst rechnen („EXCESSIVE CPU USAGE“). Dann ruht alles,
  /// was Belvin von selbst anstößt – Fälliges startet der Android-Wecker (mit Dienst) oder es läuft beim Zurückkommen.
  static bool restsInBackground({required bool android, required bool away, required bool service, required bool talking}) =>
      android && away && !service && !talking;
  bool get resting => restsInBackground(
      android: Platform.isAndroid, away: _backgroundSince != null, service: BackgroundWork.busy, talking: conversation.active);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (Platform.isIOS && (state == AppLifecycleState.paused || state == AppLifecycleState.hidden)) {
      if (running) stop();
    }
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _backgroundSince ??= DateTime.now();
      _scheduleBackgroundRelease();
    } else if (state == AppLifecycleState.resumed) {
      _bgRelease?.cancel();
      _bgRelease = null;
      unawaited(_reloadAfterRelease());
      if (Platform.isAndroid) unawaited(float.refresh());
      unawaited(notifier.syncNative());
      // App wieder vorne: Stand der anderen Geräte holen (erledigte/gelesene Benachrichtigungen, neue Chats)
      _syncInboxSoon();
      unawaited(_syncFeedFromDisk());
      unawaited(refreshNextEvent());
      unawaited(refreshSkyWeather());
      // Was im Hintergrund geruht hat, gleich nachholen
      Future<void>.delayed(const Duration(seconds: 5), _checkSchedule);
      final since = _backgroundSince;
      _backgroundSince = null;
      final c = current;
      if (since != null && !running && c != null && c.entries.isNotEmpty &&
          DateTime.now().difference(since) >= idleNewChat && DateTime.now().difference(c.updated) >= idleNewChat) {
        settings.uiStyle == 'begleiter' ? goHome() : newConversation();
      }
    }
  }

  // Android: Ein geladenes Modell belegt Gigabytes. Liegt Belvin damit im Hintergrund, beendet das System die App
  // als Erstes („zu wenig Arbeitsspeicher“) – beim Zurückkommen startet sie dann ganz neu. Deshalb nach ein paar
  // Minuten im Hintergrund das Modell freigeben, wenn gerade nichts läuft, und beim Zurückkommen von selbst wieder laden.
  static const backgroundRelease = Duration(minutes: 2);

  /// Modell im Hintergrund behalten? Bis 15 Minuten, solange mindestens 2 GB frei sind.
  static bool keepInBackground(Duration away, int freeBytes) => away < const Duration(minutes: 15) && freeBytes >= 2 * 1024 * 1024 * 1024;
  Timer? _bgRelease;
  StoredModel? _reloadAfterBackground;

  Future<void>? _bgReleaseJob;

  /// Zurück im Vordergrund: das im Hintergrund freigegebene Modell wieder laden. Kommt man genau dann zurück,
  /// wenn die Freigabe noch läuft oder gerade etwas rechnet, wird gewartet statt aufgegeben – sonst blieb
  /// Belvin ohne Modell stehen („Jetzt laden“).
  Future<void> _reloadAfterRelease() async {
    try {
      await _bgReleaseJob;
    } catch (_) {}
    final back = _reloadAfterBackground;
    _reloadAfterBackground = null;
    if (back == null || !models.any((m) => m.id == back.id)) return;
    for (var i = 0; i < 60 && (running || status == EngineStatus.loading); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (engine != null || status == EngineStatus.loading || _backgroundSince != null) {
      // inzwischen wieder im Hintergrund: beim nächsten Zurückkommen erneut versuchen
      if (engine == null && _backgroundSince != null) _reloadAfterBackground = back;
      return;
    }
    appLog('Speicher', '${back.displayName} wird nach dem Hintergrund wieder geladen');
    await loadModel(back, remember: false);
  }

  void _scheduleBackgroundRelease() {
    if (!Platform.isAndroid || _bgRelease != null) return;
    _bgRelease = Timer(backgroundRelease, () {
      _bgReleaseJob = _releaseInBackground();
    });
  }

  /// Nach einem Ablauf im Hintergrund: das dafür geladene Modell wieder freigeben (sonst beendet Android die App).
  void releaseAfterBackgroundJob() {
    if (_backgroundSince != null) _scheduleBackgroundRelease();
  }

  Future<void> _releaseInBackground() async {
    {
      _bgRelease = null;
      if (_backgroundSince == null) return; // schon zurück
      // Läuft etwas (Antwort, Gespräch, Laden, Auftrag im Hintergrund)? Dann später nochmals prüfen.
      if (running || conversation.active || status == EngineStatus.loading || BackgroundWork.busy) {
        _scheduleBackgroundRelease();
        return;
      }
      final m = loadedModel;
      if (engine == null && strongEngine == null && voiceEngine == null) return;
      // Nur kurz weg und genug Speicher frei: Modell behalten, damit du ohne Neuladen weitermachen kannst
      var free = 0;
      try {
        free = LlamaEngine.availableMemory();
      } catch (_) {}
      if (keepInBackground(DateTime.now().difference(_backgroundSince!), free)) {
        _scheduleBackgroundRelease();
        return;
      }
      appLog('Speicher', 'Im Hintergrund: Modelle freigegeben, damit Android Belvin nicht beendet');
      if (strongEngine != null) await _disposeStrong();
      if (voiceEngine != null) await _disposeVoiceModel();
      if (m != null) {
        _reloadAfterBackground = m;
        await unloadModel(notify: false);
      }
      notifyListeners();
    }
  }

  @override
  void didHaveMemoryPressure() {
    // Android meldet das bei großen Modellen ständig (onTrimMemory) – nicht abbrechen,
    // nur protokollieren. Wird es wirklich knapp, beendet das System selbst.
    voiceLog('Hinweis: System meldet Speicherdruck${running ? ' (Antwort läuft weiter)' : ''}');
  }

  // --------------------------------------------------------------- Getter

  /// Standard-Profil (Einstellungen) – gilt, wo Chat und Ordner nichts anderes festlegen.
  AgentProfile get defaultProfile =>
      profiles.firstWhere((p) => p.id == settings.activeProfileId, orElse: () => profiles.first);

  /// Profil des Chats, der gerade bearbeitet wird (beim Senden) bzw. angezeigt wird.
  AgentProfile get activeProfile {
    // Abläufe und Routinen ohne eigenen Agent: immer der allgemeine – nie der Spezialist, der gerade Standard oder im
    // offenen Chat eingestellt ist (sonst fragt der Behörden-Agent bei den Tech-News nach dem Bescheid).
    if (Zone.current[#agentProfile] case final String id) {
      final p = profiles.where((p) => p.id == id).firstOrNull;
      if (p != null) return p;
    }
    if (running && _sendConv != null && (runningConvId == null || runningConvId == _sendConv!.id)) return profileFor(_sendConv);
    final id = running ? (runningConvId ?? current?.id) : current?.id;
    final c = id == null ? null : conversations.where((x) => x.id == id).firstOrNull;
    return profileFor(c);
  }

  /// Chat-Profil → Ordner-Profil → Standard. Für einen neuen, noch leeren Chat: die Vorauswahl.
  AgentProfile profileFor(Conversation? c) {
    final id = c == null
        ? pendingProfileId
        : c.profileId ?? (c.folder == null ? null : settings.folderProfiles[c.folder]);
    return profiles.where((p) => p.id == id).firstOrNull ?? defaultProfile;
  }

  /// Woher kommt das Profil des Chats? 'chat', 'folder' oder 'default'.
  String profileSource(Conversation? c) {
    if (c == null) return pendingProfileId == null ? 'default' : 'chat';
    if (c.profileId != null && profiles.any((p) => p.id == c.profileId)) return 'chat';
    if (c.folder != null && profiles.any((p) => p.id == settings.folderProfiles[c.folder])) return 'folder';
    return 'default';
  }

  /// Profil für den nächsten neuen Chat (bevor er existiert).
  String? pendingProfileId;
  Conversation? _sendConv;

  /// Profil nur für diesen Chat setzen (null = wieder Ordner/Standard).
  Future<void> setChatProfile(Conversation? c, String? profileId) async {
    if (c == null) {
      pendingProfileId = profileId;
      notifyListeners();
      return;
    }
    c.profileId = profileId;
    _applyProfileInternet(c, profileFor(c));
    await storage.saveConversation(c);
    appLog('Profil', 'Chat „${c.title}“: ${profileFor(c).name}');
    notifyListeners();
  }

  /// Profil für alle Chats eines Ordners (null = keins).
  Future<void> setFolderProfile(String folder, String? profileId) async {
    if (profileId == null) {
      settings.folderProfiles.remove(folder);
    } else {
      settings.folderProfiles[folder] = profileId;
    }
    await storage.saveSettings(settings);
    appLog('Profil', 'Ordner „$folder“: ${profileId == null ? 'Standard' : profileFor(null).name}');
    notifyListeners();
  }

  void _applyProfileInternet(Conversation c, AgentProfile p) {
    if (p.internet == null) return;
    c.internetOff = p.internet == false;
    c.internetAllowed = p.internet == true;
  }

  /// Profil verlangt ein bestimmtes Modell: vor der Antwort laden (falls vorhanden und noch nicht geladen).
  Future<void> _applyProfileModel(AgentProfile p) async {
    final id = p.modelId;
    if (id == null || loadedModel?.id == id || running) return;
    final m = models.where((x) => x.id == id).firstOrNull;
    if (m == null) return;
    appLog('Profil', '„${p.name}“ möchte ${m.displayName} – lade');
    await loadModel(m, remember: false);
  }

  bool get needsSystemCheck => !settings.systemCheckSeen && models.isEmpty;

  /// Tools des Profils; Internet-Tools nur, wenn der Nutzer sie eingeschaltet hat.
  List<AgentTool> get activeTools => activeProfile.useTools ? _allowedTools(activeProfile.tools) : const [];

  /// Werkzeuge für Abläufe, Zeitpläne und Web-Jobs: was in den Einstellungen an ist – unabhängig vom Profil des gerade offenen Chats.
  List<AgentTool> get flowTools => _allowedTools(null);

  List<AgentTool> _allowedTools(List<String>? only) => [
          ...tools
              .where((t) => only == null || only.contains(t.name == 'recall_memory' ? 'remember' : t.name))
              // recall_memory gehört zum Gedächtnis: an, wenn „remember“ an ist
              .where((t) => t.name == 'computer' || settings.enabledTools.contains(t.name == 'recall_memory' ? 'remember' : t.name))
              .where((t) => t.name != 'knowledge_search' || !knowledge.isEmpty)
              .where(_toolAvailableHere),
          ...mcpTools,
        ];

  /// Ist Belvin beim letzten Mal abgestürzt? Ins Protokoll und als Meldung oben.
  final lastCrash = ValueNotifier<String?>(null);
  Future<void> _reportLastCrash() async {
    if (!DeviceBridge.supported) return;
    final t = await deviceBridge.takeCrash();
    if (t == null || t.trim().isEmpty) return;
    // Von Android im Hintergrund beendet (Speicher knapp) – kein Absturz, nur ins Protokoll
    if (t.startsWith('[leise] ') && !t.contains('\n')) {
      appLog('Speicher', 'Android hat Belvin im Hintergrund beendet: ${t.substring(8)}');
      return;
    }
    appLog('Absturz', t, error: true);
    lastCrash.value = t;
    notifyListeners();
  }

  /// Wissensnetz speichern (und Ansicht auffrischen).
  Future<void> saveGraph() async {
    await graph.save();
    notifyListeners();
  }

  // ------------------------------------------------------------ Wissensnetz: Quellen anbinden

  void _rememberGraphSource(Map<String, String> src) {
    final key = '${src['kind']}|${src['id'] ?? src['input'] ?? ''}|${src['tool'] ?? ''}';
    settings.graphSources.removeWhere((x) => '${x['kind']}|${x['id'] ?? x['input'] ?? ''}|${x['tool'] ?? ''}' == key);
    settings.graphSources.add({...src, 'at': DateTime.now().toIso8601String()});
    unawaited(storage.saveSettings(settings));
  }

  Future<void> removeGraphSource(Map<String, String> src) async {
    settings.graphSources.remove(src);
    await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Hinweis auf mögliche Dubletten nach dem Einlesen.
  String _dupHint() {
    final n = graph.duplicateNodes().length;
    if (n == 0) return '';
    return isEnglish ? ' $n possible duplicates – merge them under Insights.' : ' $n mögliche Dubletten – unter Einsichten zusammenführen.';
  }

  /// Text einer Datei (PDF, Markdown, Text) – für das Wissensnetz.
  Future<String> _docText(String path) async {
    if (path.toLowerCase().endsWith('.pdf')) return (await NativeFiles.pdfText(path, maxPages: 60)).text;
    final f = File(path);
    final len = await f.length();
    return len > 400000 ? (await f.openRead(0, 400000).transform(utf8.decoder).join()) : await f.readAsString();
  }

  /// Ordner ins Wissensnetz: Unterordner der ersten Ebene = Projekte, Dokumente darin liefern die Funktionen.
  /// [picked]: schon gewählter Ordner {id, name} (zum Aktualisieren), sonst wird gefragt.
  Future<String> importFolderIntoGraph({Map<String, String>? picked}) async {
    final f = picked ?? await deviceBridge.pickFolder(message: 'Ordner fürs Wissensnetz wählen');
    if (f == null || (f['id'] ?? '').isEmpty) return isEnglish ? 'No folder chosen.' : 'Kein Ordner gewählt.';
    await deviceBridge.grantFolders([f['id']!]);
    try {
      final tree = await deviceBridge.scanFolderTree(f['id']!);
      final root = f['name'] ?? 'Ordner';
      for (final d in tree.dirs) {
        graph.upsert(d, type: 'projekt', source: root);
      }
      var docs = 0, feats = 0;
      for (final (path, name, rel) in tree.files) {
        final project = rel.isEmpty ? root : rel.split('/').first;
        try {
          feats += addDocumentToGraph(graph, project: project, file: name, text: await _docText(path), source: root);
          docs++;
          if (docs % 15 == 0) await Future<void>.delayed(Duration.zero); // Oberfläche atmen lassen
        } catch (e) {
          appLog('Wissensnetz', '$name: $e', error: true);
        }
      }
      await saveGraph();
      _rememberGraphSource({'kind': 'folder', 'id': f['id']!, 'name': root});
      appLog('Wissensnetz', 'Ordner $root: ${tree.dirs.length} Projekte, $docs Dokumente, $feats Funktionen');
      notifyListeners();
      return isEnglish
          ? '${tree.dirs.length} projects, $docs documents and $feats features from “$root”.${_dupHint()}'
          : '${tree.dirs.length} Projekte, $docs Dokumente und $feats Funktionen aus „$root“ eingetragen.${_dupHint()}';
    } catch (e) {
      appLog('Wissensnetz', 'Ordner: $e', error: true);
      return isEnglish ? 'Could not read the folder: $e' : 'Den Ordner konnte ich nicht lesen: $e';
    }
  }

  /// Einzelne Dateien (PDF, Markdown, Text) ins Wissensnetz – [project] leer = je Datei ein Projekt nach dem Dateinamen.
  Future<String> importFilesIntoGraph(List<(String path, String name)> files, {String project = ''}) async {
    var feats = 0, docs = 0;
    for (final (path, name) in files) {
      final p = project.trim().isEmpty ? name.replaceFirst(RegExp(r'\.[^.]+$'), '') : project.trim();
      try {
        feats += addDocumentToGraph(graph, project: p, file: name, text: await _docText(path), source: name);
        docs++;
      } catch (e) {
        appLog('Wissensnetz', '$name: $e', error: true);
      }
    }
    await saveGraph();
    notifyListeners();
    return isEnglish ? '$docs files, $feats features added.${_dupHint()}' : '$docs Dateien und $feats Funktionen eingetragen.${_dupHint()}';
  }

  /// Ein MCP-Werkzeug (z. B. „list_cards“ eines Kanban-Boards) abfragen und die Einträge ins Netz übernehmen.
  Future<String> importMcpIntoGraph(String serverId, String toolName, {Map<String, dynamic> args = const {}, String type = 'idee', String? label}) async {
    final srv = mcpServers.where((s) => s.id == serverId).firstOrNull;
    final tool = mcpToolFor(serverId, toolName);
    if (srv == null || tool == null) return isEnglish ? 'MCP tool not found.' : 'Das MCP-Werkzeug gibt es nicht (mehr).';
    try {
      final ctx = ToolContext(requestNetwork: (purpose) async {
        final ask = consentHandler;
        return ask != null && await ask(purpose) != NetworkChoice.deny;
      });
      final out = await tool.run(args, ctx);
      final name = label?.trim().isNotEmpty == true ? label!.trim() : '${srv.name} · $toolName';
      final n = addMcpItemsToGraph(graph, name, out, type: type, source: 'MCP ${srv.name}');
      await saveGraph();
      _rememberGraphSource({'kind': 'mcp', 'id': serverId, 'tool': toolName, 'name': name, 'type': type, 'args': jsonEncode(args)});
      appLog('Wissensnetz', 'MCP $name: $n neue Einträge');
      notifyListeners();
      return n == 0
          ? (isEnglish ? 'The tool answered, but I found no list entries.' : 'Das Werkzeug hat geantwortet, aber ich habe keine Einträge darin erkannt.')
          : (isEnglish ? '$n entries from “$name” added.' : '$n Einträge aus „$name“ eingetragen.');
    } catch (e) {
      appLog('Wissensnetz', 'MCP $toolName: $e', error: true);
      return '${isEnglish ? 'MCP failed' : 'MCP fehlgeschlagen'}: $e';
    }
  }

  /// Alle angebundenen Quellen neu einlesen.
  Future<String> refreshGraphSources() async {
    final out = <String>[];
    for (final s in [...settings.graphSources]) {
      switch (s['kind']) {
        case 'github':
          out.add(await importGithub(s['input'] ?? ''));
        case 'folder':
          out.add(await importFolderIntoGraph(picked: {'id': s['id'] ?? '', 'name': s['name'] ?? ''}));
        case 'mcp':
          Map<String, dynamic> args = const {};
          try {
            args = (jsonDecode(s['args'] ?? '{}') as Map).cast<String, dynamic>();
          } catch (_) {}
          out.add(await importMcpIntoGraph(s['id'] ?? '', s['tool'] ?? '', args: args, type: s['type'] ?? 'idee', label: s['name']));
      }
    }
    return out.isEmpty ? (isEnglish ? 'No sources connected yet.' : 'Noch keine Quellen angebunden.') : out.join('\n');
  }

  /// GitHub-Konto oder Repo ins Wissensnetz einlesen – direkt, ohne Sprachmodell (README → Funktionen, Sprache → Technik).
  /// Gibt einen Satz fürs Ergebnis zurück.
  Future<String> importGithub(String input) async {
    final ask = consentHandler;
    if (ask == null || await ask('GitHub-Repos fürs Wissensnetz lesen') == NetworkChoice.deny) {
      return isEnglish ? 'Without internet I can\'t read GitHub.' : 'Ohne Internet kann ich GitHub nicht lesen.';
    }
    try {
      final (p, f) = await importGithubIntoGraph(graph, input);
      settings.graphGithub = input.trim();
      _rememberGraphSource({'kind': 'github', 'input': input.trim(), 'name': input.trim()});
      await saveGraph();
      appLog('Wissensnetz', 'GitHub $input: $p Projekte, $f Funktionen');
      return p == 0
          ? (isEnglish ? 'No public repos found there.' : 'Dort habe ich keine öffentlichen Repos gefunden.')
          : (isEnglish ? '$p projects and $f features added.' : '$p Projekte und $f Funktionen eingetragen.');
    } catch (e) {
      appLog('Wissensnetz', 'GitHub $input: $e', error: true);
      return e is ToolException ? e.message : (isEnglish ? 'GitHub is not reachable or the account doesn\'t exist.' : 'GitHub ist nicht erreichbar oder das Konto gibt es nicht.');
    }
  }

  /// Gedächtnis und Wissensquellen ins Wissensnetz übernehmen (als Notizen und Dokumente). Gibt die Zahl neuer Knoten zurück.
  Future<int> importIntoGraph() async {
    final before = graph.nodes.length;
    for (final n in memory.notes.where((n) => n.confirmed)) {
      final name = n.text.length > 70 ? '${n.text.substring(0, 67)}…' : n.text;
      graph.upsert(name, type: n.category == 'person' ? 'person' : 'notiz', summary: n.text, tags: [n.category], source: 'Gedächtnis');
    }
    for (final k in knowledge.sources) {
      graph.upsert(k.name, type: 'dokument', summary: k.origin, source: k.origin);
    }
    await saveGraph();
    return graph.nodes.length - before;
  }

  /// Tour gesehen oder übersprungen (bis zu dieser Version).
  void setTourVersion(String v) {
    settings.tourVersion = v;
    unawaited(storage.saveSettings(settings));
  }

  /// Kostüm der Figur wählen ('' = nach Jahreszeit und Wetter).
  void setCostume(String key) {
    settings.junelsCostume = key;
    junelsCostume.value = junelsCostumes[key]?.$2;
    unawaited(storage.saveSettings(settings));
    notifyListeners();
  }

  /// Team: Fachrollen bzw. Kontrolle an/aus.
  void setTeam({bool? roles, bool? control}) {
    if (roles != null) settings.teamRoles = roles;
    if (control != null) settings.teamControl = control;
    unawaited(storage.saveSettings(settings));
    notifyListeners();
  }

  /// Belvin passend zur Anfrage anziehen (an/aus).
  void setCostumeByTask(bool on) {
    settings.costumeByTask = on;
    if (!on) junelsTaskCostume.value = null;
    unawaited(storage.saveSettings(settings));
    notifyListeners();
  }

  /// Platz der Figur auf Vollbild-Seiten merken ('' = links oben in der Kopfleiste).
  void setJunelsDockFull(String v) {
    settings.junelsDockFull = v;
    unawaited(storage.saveSettings(settings));
    notifyListeners();
  }

  /// Schnellmenü geöffnet bzw. Hinweis darauf gezeigt: Zeitpunkt merken (ohne die Oberfläche neu zu bauen).
  void noteMenu({bool opened = false}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    opened ? settings.menuOpenAt = now : settings.menuHintAt = now;
    unawaited(storage.saveSettings(settings));
  }

  /// Platz der schwebenden Figur merken.
  void setJunelsDock(String v) {
    settings.junelsDock = v;
    unawaited(storage.saveSettings(settings));
    notifyListeners();
  }

  /// Meide-Liste speichern (Werkzeug und Einstellungen).
  Future<void> setAvoidIngredients(List<String> list) async {
    settings.avoidIngredients = [for (final x in list) if (x.trim().isNotEmpty) x.trim()];
    await storage.saveSettings(settings);
    notifyListeners();
  }

  static const _phoneTools = {'contacts_search', 'compose_email', 'compose_whatsapp', 'call_phone', 'calendar_add', 'calendar_change', 'calendar_list'};
  static const _macFileTools = {'file_search', 'file_rename', 'file_move'};

  bool _toolAvailableHere(AgentTool t) {
    if (_phoneTools.contains(t.name)) return DeviceBridge.supported;
    if (_macFileTools.contains(t.name)) return Platform.isMacOS && settings.grantedFolders.isNotEmpty;
    if (t.name == 'scan_code') return DeviceBridge.supported;
    // Android: sobald die Bedienungshilfe an ist · Mac: mit erlaubtem Programm oder schwebendem Belvin (fragt dann je Programm)
    if (t.name == 'computer') return Platform.isAndroid ? float.ready : Platform.isMacOS && (settings.floatBelvin || allowedApps.any((a) => a.computer && !a.sensitive));
    return true;
  }

  /// Adresse ist ein MCP-Server (eingerichtet oder dem Pfad nach)? Dann Hinweis statt Browser.
  String? mcpEndpointHint(String url) {
    final u = Uri.tryParse(url.trim().contains('://') ? url.trim() : 'https://${url.trim()}');
    if (u == null || u.host.isEmpty) return null;
    String norm(Uri x) => '${x.host.toLowerCase()}${x.path.replaceFirst(RegExp(r'/+$'), '')}';
    final known = mcpServers.where((m) {
      final mu = Uri.tryParse(m.url.trim());
      return mu != null && norm(mu) == norm(u);
    }).firstOrNull;
    if (known != null) {
      final names = [for (final t in known.tools) if (t.enabled) t.name].take(8).join(', ');
      return known.enabled && names.isNotEmpty
          ? 'Das ist kein Web-Auftritt, sondern dein MCP-Server „${known.name}“. Öffne ihn nicht im Browser – nutze seine Werkzeuge: $names.'
          : 'Das ist dein MCP-Server „${known.name}“, er ist aber ausgeschaltet oder noch ohne Werkzeuge. Sag dem Nutzer: '
              'unter Einstellungen → MCP-Store & Server einschalten und „Werkzeuge laden“.';
    }
    if (RegExp(r'/(mcp|sse)$').hasMatch(u.path.replaceFirst(RegExp(r'/+$'), ''))) {
      return 'Diese Adresse ist eine MCP-Schnittstelle, keine Webseite (im Browser käme nur ein Fehler wie 405). Sag dem Nutzer: '
          'unter Einstellungen → MCP-Store & Server als Server hinzufügen (Adresse und ggf. Kopfzeile „Authorization: Bearer …“), '
          'dann kann Belvin die Werkzeuge dieses Servers nutzen.';
    }
    return null;
  }

  /// Tools aller aktiven MCP-Server (aus dem Zwischenspeicher, offline verfügbar).
  List<AgentTool> get mcpTools => [
        for (final srv in mcpServers)
          if (srv.enabled)
            for (final t in srv.tools)
              if (t.enabled) McpTool(srv, t, _mcpClients),
      ];

  /// Ein bestimmtes Tool eines MCP-Servers (auch wenn es für den Chat ausgeschaltet ist) – für Prozesse.
  AgentTool? mcpToolFor(String serverId, String toolName) {
    final srv = mcpServers.where((s) => s.id == serverId).firstOrNull;
    final spec = srv?.tools.where((t) => t.name == toolName).firstOrNull;
    if (srv == null || spec == null) return null;
    return McpTool(srv, spec, _mcpClients);
  }

  // ------------------------------------------------------------- MCP-Server

  Future<void> saveMcpServer(McpServerConfig srv) async {
    final i = mcpServers.indexWhere((x) => x.id == srv.id);
    if (i >= 0) {
      mcpServers[i] = srv;
    } else {
      mcpServers.add(srv);
    }
    await _mcpClients.remove(srv.id)?.close();
    await _saveMcp();
    notifyListeners();
  }

  Future<void> removeMcpServer(McpServerConfig srv) async {
    mcpServers.removeWhere((x) => x.id == srv.id);
    await _mcpClients.remove(srv.id)?.close();
    await _saveMcp();
    notifyListeners();
  }

  /// Server, die eine Anmeldung brauchen (id → WWW-Authenticate-Hinweis).
  final Map<String, String> mcpNeedsLogin = {};

  /// Anmeldung im Browser (OAuth), danach Tools laden.
  Future<String?> loginMcpServer(McpServerConfig srv) async {
    try {
      await BackgroundWork.begin('mcp-login', 'Warte auf Anmeldung bei ${srv.name} …');
      await McpOAuth.login(srv,
          wwwAuthenticate: mcpNeedsLogin[srv.id], openBrowser: (u) => NativeFiles.openUrl(u.toString()));
      mcpNeedsLogin.remove(srv.id);
      appLog('MCP', '${srv.name}: angemeldet');
      await _saveMcp();
      return await syncMcpServer(srv);
    } catch (e) {
      appLog('MCP', '${srv.name}: Anmeldung fehlgeschlagen: $e', error: true);
      return '$e';
    } finally {
      await BackgroundWork.end('mcp-login');
      notifyListeners();
    }
  }

  Future<void> logoutMcpServer(McpServerConfig srv) async {
    McpOAuth.logout(srv);
    await _mcpClients.remove(srv.id)?.close();
    await _saveMcp();
    notifyListeners();
  }

  /// Verbindet sich mit dem Server und lädt die Tool-Liste (vom Nutzer ausgelöst).
  Future<String?> syncMcpServer(McpServerConfig srv) async {
    await _mcpClients.remove(srv.id)?.close();
    final c = McpClient(srv, timeout: const Duration(seconds: 30));
    try {
      final info = await c.initialize();
      final list = await c.listTools();
      final previous = {for (final t in srv.tools) t.name: t.enabled};
      for (final t in list) {
        // bekannte Auswahl behalten; neue Tools bei großen Servern erst einmal aus
        t.enabled = previous[t.name] ?? list.length <= 10;
      }
      srv.tools = list;
      srv.lastSync = DateTime.now();
      final si = info['serverInfo'];
      if (srv.name.trim().isEmpty && si is Map && si['name'] is String) srv.name = si['name'] as String;
      _mcpClients[srv.id] = c;
      mcpNeedsLogin.remove(srv.id);
      await saveMcpServer(srv);
      _mcpClients[srv.id] = c;
      return null;
    } on McpAuthException catch (e) {
      await c.close();
      mcpNeedsLogin[srv.id] = e.wwwAuthenticate ?? '';
      notifyListeners();
      return 'Anmeldung nötig – tippe auf „Anmelden“.';
    } catch (e) {
      await c.close();
      return e.toString();
    }
  }

  List<Attachment> get attachments => _attachments[current?.id ?? ''] ?? const [];

  List<Artifact> get artifacts =>
      [for (final a in current?.artifacts ?? const <Map<String, dynamic>>[]) Artifact.fromJson(a)];

  List<int> get contextOptions =>
      [1024, 2048, 4096, 8192, 16384].where((c) => c <= device.maxContext).toList();

  /// Gewünschte Context-Größe (automatisch = Maximum der Geräteklasse).
  int get contextTarget => settings.contextAuto ? device.maxContext : settings.contextSize;

  // ---------------------------------------------------------------- Modelle

  Future<GgufInfo> inspectModel(String path) => GgufInfo.read(path);

  /// Passt ein geladenes Modell grob in den Arbeitsspeicher? (wie im Systemcheck)
  bool modelFitsMemory(StoredModel m) =>
      DeviceProfile.estimateRuntimeBytes(m.sizeBytes) <= device.memoryBudget(availableMemory);

  FitResult checkFit(GgufInfo info) => device.checkFit(info, device.clampContext(contextTarget, info));

  /// Übernimmt eine geprüfte Datei. [fromPickerCache]: Datei liegt in einem
  /// temporären Verzeichnis des Datei-Wählers und darf verschoben werden.
  Future<StoredModel> importModel(GgufInfo info, String fileName, {required bool fromPickerCache}) async {
    importProgress = 0;
    notifyListeners();
    try {
      final file = await storage.importModelFile(info.path, fileName, move: fromPickerCache, onProgress: (p) {
        importProgress = p;
        notifyListeners();
      });
      final stored = StoredModel(
        id: newId(),
        fileName: file.uri.pathSegments.last,
        path: file.path,
        sizeBytes: info.fileSize,
        displayName: [info.name, info.sizeLabel].whereType<String>().toSet().join(' '),
        architecture: info.architecture,
        quantization: info.quantization,
        trainedContext: info.contextLength,
      );
      models.add(stored);
      await storage.saveModels(models);
      return stored;
    } finally {
      importProgress = null;
      notifyListeners();
    }
  }

  /// Übernimmt .gguf-Dateien aus dem Dokumente-Ordner ohne Kopie (iPadOS:
  /// per Finder oder Dateien-App abgelegt). Gibt die Anzahl neuer Modelle zurück.
  Future<({int added, List<String> errors})> scanDocumentsFolder() async {
    final known = models.map((m) => m.path).toSet();
    var added = 0;
    final errors = <String>[];
    for (final f in await storage.ggufInDocuments()) {
      if (known.contains(f.path)) continue;
      try {
        final info = await GgufInfo.read(f.path);
        models.add(StoredModel(
          id: newId(),
          fileName: f.uri.pathSegments.last,
          path: f.path,
          sizeBytes: info.fileSize,
          displayName: [info.name, info.sizeLabel].whereType<String>().toSet().join(' '),
          architecture: info.architecture,
          quantization: info.quantization,
          trainedContext: info.contextLength,
        ));
        added++;
      } catch (e) {
        errors.add('${f.uri.pathSegments.last}: $e');
      }
    }
    if (added > 0) await storage.saveModels(models);
    notifyListeners();
    return (added: added, errors: errors);
  }

  /// Aus dem Katalog genommene Modelle (überholt oder doppelt) – werden beim Start entfernt,
  /// sofern sie nicht gerade benutzt werden.
  static const retiredModelIds = {
    'qwen2.5-1.5b', 'gemma-4-12b', // Sprachmodelle: Qwen 3.5 / Gemma 4 E2B/E4B decken das ab
    'whisper-base', 'whisper-small', 'whisper-turbo', // Spracherkennung: Canary/Parakeet sind schneller
    'kokoro-de-martin', 'kokoro-de-victoria', 'piper-de-thorsten-high', 'piper-de-eva', 'piper-de-ramona',
    'piper-de-karlsson', 'piper-de-pavoque', 'piper-de-kerstin', // Stimmen: Pocket (Mac) bzw. Piper Thorsten (Handy)
  };

  Future<void> _pruneRetiredModels() async {
    var freed = 0;
    final names = <String>[];
    Future<void> rm(String path) async {
      try {
        final d = Directory(path);
        if (d.existsSync()) {
          freed += d.listSync(recursive: true).whereType<File>().fold<int>(0, (n, f) => n + f.lengthSync());
          await d.delete(recursive: true);
          return;
        }
        final f = File(path);
        if (f.existsSync()) {
          freed += f.lengthSync();
          await f.delete();
        }
      } catch (_) {}
    }

    String? installedOf(String id) {
      final p = settings.installed[id];
      return p != null && (File(p).existsSync() || Directory(p).existsSync()) ? p : null;
    }

    // Gewählte Stimme/Spracherkennung ausgemustert: auf die installierte Nachfolgerin wechseln
    if (retiredModelIds.contains(settings.ttsVoiceId)) {
      final next = ['pocket-de', 'piper-de-thorsten'].where((id) => installedOf(id) != null).firstOrNull;
      if (next != null) settings.ttsVoiceId = next;
    }
    if (retiredModelIds.contains(settings.sttModelId)) {
      final next = [device.isMobile ? 'canary-de' : 'parakeet-v3', 'canary-de', 'parakeet-v3', 'whisper-turbo-q5']
          .where((id) => installedOf(id) != null)
          .firstOrNull;
      if (next != null) settings.sttModelId = next;
    }
    for (final id in retiredModelIds) {
      final p = settings.installed[id];
      if (p == null || id == settings.ttsVoiceId || id == settings.sttModelId) continue;
      await rm(p);
      settings.installed.remove(id);
      names.add(id);
    }
    // Sprachmodelle: nur löschen, was nicht dein zuletzt benutztes Modell ist
    for (final m in [...models]) {
      if (!retiredModelIds.contains(m.catalogId) || m.id == settings.lastModelId || loadedModel?.id == m.id) continue;
      if (settings.fastModelId == m.id || settings.strongModelId == m.id) continue;
      await rm(m.path);
      models.removeWhere((x) => x.id == m.id);
      names.add(m.displayName);
    }
    if (names.isEmpty) return;
    await storage.saveModels(models);
    await storage.saveSettings(settings);
    appLog('Modelle', 'Aufgeräumt: ${names.join(', ')} – ${(freed / (1 << 20)).round()} MB frei');
    statusMessage = isEnglish
        ? 'Removed ${names.length} unused models (${(freed / (1 << 30)).toStringAsFixed(1)} GB freed)'
        : '${names.length} nicht mehr benötigte Modelle entfernt (${(freed / (1 << 30)).toStringAsFixed(1)} GB frei)';
    notifyListeners();
  }

  Future<void> deleteModel(StoredModel m) async {
    if (loadedModel?.id == m.id) await unloadModel();
    models.removeWhere((x) => x.id == m.id);
    await storage.saveModels(models);
    try {
      await File(m.path).delete();
    } catch (_) {}
    if (settings.lastModelId == m.id) {
      settings.lastModelId = null;
      await storage.saveSettings(settings);
    }
    notifyListeners();
  }

  /// Modell, das Belvin ohne Nachfrage laden würde: das zuletzt genutzte, sonst das schnelle oder starke aus der
  /// Modellwahl, sonst das zuletzt hinzugefügte Sprachmodell (nicht das Gesprächsmodell Omni).
  StoredModel? get suggestedModel {
    bool ok(StoredModel m) => File(m.path).existsSync();
    StoredModel? byId(String? id) => id == null ? null : models.where((x) => x.id == id && ok(x)).firstOrNull;
    final rest = [...models.where((m) => ok(m) && m.catalogId != omniId)]..sort((a, b) => b.imported.compareTo(a.imported));
    return byId(settings.lastModelId) ?? byId(settings.fastModelId) ?? byId(settings.strongModelId) ?? rest.firstOrNull;
  }

  Future<void> loadModel(StoredModel m, {bool remember = true}) async {
    if (status == EngineStatus.loading || running) return;
    // Laden und Vorwärmen rechnen am Handy eine Weile: als Vordergrunddienst, sonst beendet Android die App,
    // wenn man inzwischen wegwechselt („zu viel Rechenzeit im Hintergrund“).
    unawaited(BackgroundWork.begin('model-load', isEnglish ? 'Preparing ${m.displayName} …' : 'Bereite ${m.displayName} vor …'));
    try {
      await _loadModel(m, remember: remember);
    } finally {
      unawaited(BackgroundWork.end('model-load'));
    }
  }

  Future<void> _loadModel(StoredModel m, {bool remember = true}) async {
    if (remember) _swapBack?.cancel();
    if (strongResident?.id == m.id) await _disposeStrong();
    if (voiceResident?.id == m.id) await _disposeVoiceModel();
    status = EngineStatus.loading;
    loadStarted = DateTime.now();
    statusMessage = 'Lade ${m.displayName} …';
    notifyListeners();
    try {
      await unloadModel(notify: false);
      final info = await GgufInfo.read(m.path);
      final ctx = device.clampContext(contextTarget, info);
      final fit = device.checkFit(info, ctx);
      if (fit.level == FitLevel.refuse) throw EngineException(fit.message);
      // Selbst gewählter Context bleibt (nur wenn er gar nicht passt, wird verkleinert).
      // Automatisch: der größte, der gut passt – mindestens 4K, solange das noch geht.
      var effectiveCtx = ctx;
      if (settings.contextAuto && fit.level == FitLevel.warn) {
        final options = [32768, 16384, 8192, 6144, 4096, 3072, 2048].where((c) => c <= ctx).toList();
        effectiveCtx = options.firstWhere((c) => device.checkFit(info, c).level == FitLevel.ok,
            orElse: () => options.firstWhere((c) => c >= 4096 && device.checkFit(info, c).level != FitLevel.refuse,
                orElse: () => options.isEmpty ? ctx : options.last));
      }
      final sw = Stopwatch()..start();
      engine = await LlamaEngine.load(device.engineConfig(m.path, effectiveCtx));
      sw.stop();
      loadedModel = m;
      status = EngineStatus.ready;
      statusMessage = '${m.displayName} geladen in ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s'
          '${fit.level == FitLevel.warn ? ' – ${fit.message}' : ''}';
      if (remember) {
        settings.lastModelId = m.id;
        await storage.saveSettings(settings);
      }
      appLog('Modell', '${m.displayName} geladen in ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s, '
          'Context ${engine!.contextSize}, ${device.threads} Threads');
      final sw0 = _startupWatch;
      if (sw0 != null) {
        _startupWatch = null;
        appLog('Start', 'Modell bereit ${(sw0.elapsedMilliseconds / 1000).toStringAsFixed(1)} s nach dem Laden der Einstellungen');
      }
      // Großes Modell NICHT auf Verdacht vorladen – es wird bei der ersten komplexen Aufgabe geladen (~1 s).
      // Vorwärmen erst, wenn der Start fertig ist (braucht Werkzeuge, Profile, MCP …).
      if (!headless) unawaited(_initDone.future.then((_) => warmUp()));
    } catch (e) {
      engine = null;
      loadedModel = null;
      status = EngineStatus.error;
      statusMessage = 'Laden fehlgeschlagen: $e';
      appLog('Modell', 'Laden von ${m.displayName} fehlgeschlagen: $e', error: true);
    }
    _pollMemory();
    notifyListeners();
  }

  Future<void> unloadModel({bool notify = true}) async {
    final e = engine;
    engine = null;
    loadedModel = null;
    status = EngineStatus.none;
    if (e != null) await e.dispose();
    if (notify) notifyListeners();
  }

  /// Einstellungen des Gesprächsmodus ändern und speichern.
  Future<void> setVoiceOptions(
      {bool? manualEnd,
      int? pauseMs,
      bool? nearField,
      bool? smartVad,
      String? agentName,
      bool? wakeWord,
      bool? bargeIn,
      bool? smartTurn,
      bool? backchannel,
      bool? ahead,
      bool? duplex,
      bool? voiceModel,
      String? bargeLevel,
      double? rate}) async {
    if (bargeLevel != null) settings.voiceBargeLevel = bargeLevel;
    if (rate != null) {
      settings.voiceRate = rate.clamp(0.8, 1.4);
      voice.output.speed = settings.voiceRate;
    }
    if (voiceModel != null) {
      settings.voiceModel = voiceModel;
      if (voiceModel && conversation.active) unawaited(prepareVoiceModel());
      if (!voiceModel) unawaited(_disposeVoiceModel());
    }
    if (bargeIn != null) settings.voiceBargeIn = bargeIn;
    if (smartTurn != null) settings.voiceSmartTurn = smartTurn;
    if (backchannel != null) settings.voiceBackchannel = backchannel;
    if (ahead != null) settings.voiceAhead = ahead;
    if (duplex != null) {
      settings.voiceDuplex = duplex;
      if (!duplex) conversation.duplex.stop();
    }
    if (smartVad != null) settings.voiceSmartVad = smartVad;
    if (agentName != null && agentName.trim().isNotEmpty) settings.agentName = agentName.trim();
    if (wakeWord != null) settings.voiceWakeWord = wakeWord;
    if (manualEnd != null) settings.voiceManualEnd = manualEnd;
    if (pauseMs != null) settings.voicePauseMs = pauseMs;
    if (nearField != null) settings.voiceNearField = nearField;
    await storage.saveSettings(settings);
    conversation.applySettings();
    if (duplex == true && conversation.active) unawaited(conversation.duplex.start());
    notifyListeners();
  }

  /// Haru-4B laden (nur Mac). Eigener Weg, weil das Modell nicht in llama.cpp läuft; angezeigt wird es bei den Modellen wie die anderen.
  Future<void> downloadHaru() async {
    if (downloads[haruEntry.id]?.active ?? false) return;
    final st = DownloadState(haruEntry);
    downloads[haruEntry.id] = st;
    notifyListeners();
    unawaited(BackgroundWork.begin('dl-${haruEntry.id}', 'Lade ${haruEntry.name} herunter …'));
    try {
      if (freeDisk > 0 && freeDisk < haruEntry.sizeBytes * 1.1) throw Exception(tr('Zu wenig freier Speicherplatz.'));
      Directory(conversation.duplex.modelPath).parent.createSync(recursive: true);
      await _downloader.download(haruEntry.url, conversation.duplex.modelPath, cancel: st.cancel, onProgress: (p) {
        st.progress = p;
        notifyListeners();
      });
      downloads.remove(haruEntry.id);
      appLog('Modelle', 'Haru-4B geladen');
      await setVoiceOptions(duplex: true);
    } catch (e) {
      st.error = '$e';
      appLog('Modelle', 'Haru-4B: $e', error: true);
    } finally {
      unawaited(BackgroundWork.end('dl-${haruEntry.id}'));
      refreshFreeDisk();
      notifyListeners();
    }
  }

  Future<void> removeHaru() async {
    settings.voiceDuplex = false;
    await storage.saveSettings(settings);
    await conversation.duplex.dispose();
    final f = File(conversation.duplex.modelPath);
    if (f.existsSync()) await f.delete();
    refreshFreeDisk();
    notifyListeners();
  }

  /// [size] <= 0 = automatisch.
  Future<void> setContextSize(int size) async {
    settings.contextAuto = size <= 0;
    if (size > 0) settings.contextSize = device.clampContext(size, null);
    await storage.saveSettings(settings);
    notifyListeners();
    // gleich mit der neuen Größe neu laden, damit die Einstellung wirkt
    final m = loadedModel;
    if (m != null && !running && status == EngineStatus.ready) await loadModel(m);
  }

  // ------------------------------------------------------ Systemcheck & Downloads

  void refreshFreeDisk() {
    try {
      freeDisk = SttEngine.freeDiskBytes(storage.root.path);
    } catch (_) {
      freeDisk = -1;
    }
  }

  Future<void> markSystemCheckSeen() async {
    if (settings.systemCheckSeen) return;
    settings.systemCheckSeen = true;
    await storage.saveSettings(settings);
  }

  List<Recommendation> recommendations(ModelKind kind) =>
      recommendFor(kind, device, freeDiskBytes: freeDisk, availableMemory: LlamaEngine.availableMemory());

  /// Fertiges Modell-Set „Handy“ oder „Desktop“: je Art die Empfehlung für diesen Gerätetyp –
  /// aber nur, was laut Systemcheck auf DIESEM Gerät läuft (sonst die Empfehlung fürs Gerät).
  List<CatalogEntry> modelSet({required bool mobile}) {
    final d = device;
    final prof = DeviceProfile(
      deviceClass: d.deviceClass,
      totalMemory: d.totalMemory,
      maxContext: d.maxContext,
      threads: d.threads,
      gpuLayers: d.gpuLayers,
      quantizeKv: d.quantizeKv,
      isMobile: mobile,
    );
    final avail = LlamaEngine.availableMemory();
    final out = <CatalogEntry>[];
    for (final kind in const [ModelKind.llm, ModelKind.stt, ModelKind.tts]) {
      final here = recommendFor(kind, d, freeDiskBytes: freeDisk, availableMemory: avail);
      bool runsHere(CatalogEntry e) => here.any((r) =>
          r.entry.id == e.id && (r.suitability == Suitability.recommended || r.suitability == Suitability.suitable));
      CatalogEntry? pick;
      if (kind == ModelKind.tts) {
        // Stimme: Pocket TTS (Kyutai) ist Standard – natürlich und schneller als Echtzeit.
        // Nur auf schwachen Geräten (Klasse S) Piper, das noch weniger rechnet.
        final en = appLang == 'en';
        final weak = prof.deviceClass == DeviceClass.s;
        final pref = en
            ? [if (!weak && !mobile) 'pocket-en', 'piper-en-amy']
            : mobile
                ? ['piper-de-thorsten'] // Handy: Piper – rechnet neben dem Sprachmodell flüssig
                : [if (!weak) 'pocket-de', 'piper-de-thorsten'];
        pick = [for (final id in pref) ...modelCatalog.where((e) => e.id == id && runsHere(e))].firstOrNull;
      } else {
        final recs = recommendFor(kind, prof, freeDiskBytes: freeDisk, availableMemory: avail);
        pick = recs.where((r) => r.suitability == Suitability.recommended && runsHere(r.entry)).map((r) => r.entry).firstOrNull;
      }
      pick ??= here.where((r) => r.suitability == Suitability.recommended).map((r) => r.entry).firstOrNull;
      if (pick != null) out.add(pick);
    }
    return out;
  }

  /// Auswahl fürs eigene Set: was laut Systemcheck hier läuft, dazu alles schon Geladene.
  List<CatalogEntry> setChoices(ModelKind kind) {
    final here = recommendFor(kind, device, freeDiskBytes: freeDisk, availableMemory: LlamaEngine.availableMemory());
    return [
      for (final r in here)
        if (r.suitability == Suitability.recommended ||
            r.suitability == Suitability.suitable ||
            installedPath(r.entry) != null)
          r.entry,
    ];
  }

  /// Lädt das Set (was fehlt) und stellt es als aktiv ein.
  /// [custom]: selbst zusammengestelltes Set statt des Vorschlags.
  /// [asDefault]: danach als Setup dieses Geräts speichern.
  /// Rückgabe: Namen der Teile, die nicht geladen werden konnten.
  Future<List<String>> installModelSet({required bool mobile, List<CatalogEntry>? custom, bool asDefault = false, String? voiceRole}) async {
    final set = custom ?? modelSet(mobile: mobile);
    final failed = <String>[];
    for (final e in set) {
      if (installedPath(e) == null) {
        await startDownload(e);
        if (installedPath(e) == null) {
          failed.add(e.name); // abgebrochen oder fehlgeschlagen
          continue;
        }
      }
      switch (e.kind) {
        case ModelKind.stt:
          settings.sttModelId = e.id;
        case ModelKind.tts:
          settings.ttsVoiceId = e.id;
        case ModelKind.llm:
          final m = storedModelFor(e);
          if (m != null) {
            if (asDefault) {
              settings.lastModelId = m.id;
              // Mit automatischer Modellwahl bestimmt das „schnelle“ Modell den Alltag – sonst lädt die
              // Modellwahl nach der nächsten Pause wieder ihr eigenes Modell und der Standard wirkt nicht.
              settings.fastModelId = m.id;
              if (settings.strongModelId == m.id) settings.strongModelId = null;
              _swapBack?.cancel();
            }
            if (loadedModel?.path != m.path && !running) unawaited(loadModel(m));
          }
        case ModelKind.image:
          break;
      }
      await storage.saveSettings(settings);
      notifyListeners();
    }
    if (voiceRole != null) {
      final err = await setVoiceRole(voiceRole, sttId: set.where((e) => e.kind == ModelKind.stt).map((e) => e.id).firstOrNull);
      if (err != null) failed.add(err);
    }
    if (asDefault) {
      await saveSetup(deviceSetupName, asThisDevice: true);
      if (settings.autoModel) unawaited(refreshModelPlan());
      appLog('Setup', 'Standard „$deviceSetupName“ gespeichert: ${set.map((e) => e.name).join(' · ')}'
          '${failed.isEmpty ? '' : ' (nicht geladen: ${failed.join(', ')})'}');
    }
    return failed;
  }

  /// Pfad, falls das Katalog-Modell installiert ist.
  String? installedPath(CatalogEntry e) {
    if (e.kind == ModelKind.llm) {
      final m = models.where((m) => m.catalogId == e.id || m.fileName == e.fileName).firstOrNull;
      return m?.path;
    }
    final p = settings.installed[e.id];
    if (p == null) return null;
    final exists = e.isArchive ? Directory(p).existsSync() : File(p).existsSync();
    return exists ? p : null;
  }

  StoredModel? storedModelFor(CatalogEntry e) =>
      models.where((m) => m.catalogId == e.id || m.fileName == e.fileName).firstOrNull;

  /// Archiv entpacken (im Hintergrund-Isolate)
  Future<void> extractArchive(String archivePath, String targetDir) => _extractInBackground(archivePath, targetDir);

  /// Startet (oder setzt fort) den Download eines Katalog-Modells.
  Future<void> startDownload(CatalogEntry e) async {
    final running = downloads[e.id];
    if (running != null && running.active) return;
    final st = DownloadState(e);
    downloads[e.id] = st;
    notifyListeners();
    unawaited(BackgroundWork.begin('dl-${e.id}', 'Lade ${e.name} herunter …'));
    try {
      final dir = switch (e.kind) {
        ModelKind.llm => storage.modelsDir.path,
        ModelKind.stt => '${storage.voiceDir.path}/whisper',
        ModelKind.tts => '${storage.voiceDir.path}/piper',
        ModelKind.image => '${storage.modelsDir.path}/bild',
      };
      Directory(dir).createSync(recursive: true);
      final existing = File('$dir/${e.fileName}');
      final file = await existing.exists()
          ? existing // vollständig geladen, z. B. wenn danach das Entpacken scheiterte
          : await _downloader.download(e.url, existing.path, cancel: st.cancel, onProgress: (p) {
              st.progress = p;
              notifyListeners();
            });
      switch (e.kind) {
        case ModelKind.llm:
          final info = await GgufInfo.read(file.path);
          models.removeWhere((m) => m.fileName == e.fileName);
          models.add(StoredModel(
            id: newId(),
            fileName: e.fileName,
            path: file.path,
            sizeBytes: info.fileSize,
            displayName: e.name,
            architecture: info.architecture,
            quantization: info.quantization,
            trainedContext: info.contextLength,
            catalogId: e.id,
          ));
          await storage.saveModels(models);
        case ModelKind.stt:
          if (e.isArchive) {
            // sherpa-onnx-Erkenner (Canary, Parakeet) kommen als Archiv
            st.extracting = true;
            notifyListeners();
            await _extractInBackground(file.path, dir);
            await file.delete();
            settings.installed[e.id] = '$dir/${e.folderName}';
          } else {
            settings.installed[e.id] = file.path;
          }
          settings.sttModelId ??= e.id;
          await storage.saveSettings(settings);
        case ModelKind.image:
          settings.installed[e.id] = file.path;
          await storage.saveSettings(settings);
        case ModelKind.tts:
          st.extracting = true;
          notifyListeners();
          // Entpacken (bzip2) im Hintergrund-Isolate, damit die UI flüssig bleibt
          await _extractInBackground(file.path, dir);
          await file.delete();
          settings.installed[e.id] = '$dir/${e.folderName}';
          settings.ttsVoiceId ??= e.id;
          await storage.saveSettings(settings);
      }
      downloads.remove(e.id);
      // Qwen3-Omni hört nur mit Projektor – gleich mitladen
      if (e.id == omniId && settings.installed['mmproj:$omniId'] == null) unawaited(downloadVision(e));
    } on DownloadCancelled {
      downloads.remove(e.id);
    } catch (err) {
      st.error = err.toString();
    } finally {
      unawaited(BackgroundWork.end('dl-${e.id}'));
    }
    refreshFreeDisk();
    notifyListeners();
  }

  void cancelDownload(CatalogEntry e) => downloads[e.id]?.cancel.cancel();

  /// Lädt ein beliebiges GGUF-Modell von einer Adresse (z. B. Hugging Face „resolve“-Link).
  /// Gibt eine Fehlermeldung zurück oder null.
  String? downloadCustomUrl(String raw) {
    var url = raw.trim();
    // Hugging-Face-Seitenlink (…/blob/main/…) in Download-Link umwandeln
    url = url.replaceFirst('/blob/', '/resolve/');
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.isScheme('https')) return 'Bitte eine https-Adresse angeben.';
    final name = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    if (!name.toLowerCase().endsWith('.gguf')) return 'Die Adresse muss auf eine .gguf-Datei zeigen.';
    final entry = CatalogEntry(
      id: 'custom:$name',
      kind: ModelKind.llm,
      name: name.replaceAll('.gguf', ''),
      description: 'Eigener Download',
      url: uri.toString(),
      fileName: name,
      sizeBytes: 0,
      minClass: DeviceClass.s,
    );
    unawaited(startDownload(entry));
    return null;
  }

  List<DownloadState> get customDownloads =>
      downloads.values.where((d) => d.entry.id.startsWith('custom:')).toList();

  /// Löscht ein heruntergeladenes Sprach-Modell bzw. eine Stimme.
  Future<void> removeVoiceModel(CatalogEntry e) async {
    final p = settings.installed.remove(e.id);
    if (p != null) {
      try {
        if (e.isArchive) {
          await Directory(p).delete(recursive: true);
        } else {
          await File(p).delete();
        }
      } catch (_) {}
    }
    if (settings.sttModelId == e.id) settings.sttModelId = null;
    if (settings.ttsVoiceId == e.id) settings.ttsVoiceId = null;
    await storage.saveSettings(settings);
    refreshFreeDisk();
    notifyListeners();
  }

  // ---------------------------------------------------------------- Sprache

  String? get sttModelPath {
    final id = settings.sttModelId;
    if (id == null) return null;
    // „Zuhören: Qwen3-Omni“ – nur am Mac und wenn das Modell da ist, sonst der schnelle Erkenner
    if (id == 'omni') return omniInstalled ? 'omni' : fastSttModelPath;
    final p = settings.installed[id];
    return p != null && (File(p).existsSync() || Directory(p).existsSync()) ? p : null;
  }

  /// Schnellste installierte Spracherkennung: Parakeet/Canary (sherpa, Ordner) vor Whisper.
  String? get fastSttModelPath {
    final cur = sttModelPath;
    if (cur != null && Directory(cur).existsSync()) return cur;
    for (final e in modelCatalog.where((e) => e.kind == ModelKind.stt)) {
      final p = settings.installed[e.id];
      if (p != null && Directory(p).existsSync()) return p;
    }
    return cur;
  }

  String? get ttsVoicePath {
    final id = settings.ttsVoiceId;
    if (id == null) return null;
    final p = settings.installed[id];
    return p != null && Directory(p).existsSync() ? p : null;
  }

  /// Gewählte lokale Stimme wurde wegen Langsamkeit durch die Gerätestimme ersetzt.
  /// Text ist sofort da, die eigene Stimme müsste am Handy aber erst rechnen – dann liest eine vor, die sofort spricht.
  /// Entscheidet das gemessene Tempo; „Gewählte Stimme trotzdem verwenden“ schaltet es ab.
  bool get voiceTooSlow {
    final id = settings.ttsVoiceId ?? '', p = ttsVoicePath;
    if (settings.slowVoice == 'own' || !device.isMobile || p == null || id.startsWith('piper')) return false;
    return (voice.output.speedByDir[p] ?? 0) > slowVoiceMs;
  }

  /// Ab so vielen ms Rechenzeit je Zeichen (Sprache dauert etwa 65) kommt der erste Ton spürbar nach dem Text.
  static const slowVoiceMs = 50.0;

  /// Stimme fürs Gespräch: die gewählte – oder am Handy eine schnelle (Piper, wenn geladen, sonst die des Geräts = null).
  String? get talkVoicePath {
    if (!voiceTooSlow) return ttsVoicePath;
    final p = settings.installed[appLang == 'en' ? 'piper-en-amy' : 'piper-de-thorsten'];
    return p != null && Directory(p).existsSync() ? p : null;
  }

  /// Schnellere, ähnlich klingende Stimme, wenn die gewählte hier langsamer als Echtzeit ist.
  CatalogEntry? get fasterVoice {
    final id = settings.ttsVoiceId;
    final p = ttsVoicePath;
    if (id == null || p == null) return null;
    final ms = voice.output.speedByDir[p] ?? 0;
    if (ms < (device.isMobile ? slowVoiceMs : 85)) return null; // deutsche Sprache ≈ 65 ms Ton je Zeichen
    final alt = switch (id) {
      'pocket-de' => 'piper-de-thorsten',
      'pocket-en' => 'piper-en-amy',
      _ => null,
    };
    return modelCatalog.where((e) => e.id == alt).firstOrNull;
  }

  /// Englisches Pocket-Paket für englische Passagen in deutschem Text – nur zur deutschen Pocket-Stimme
  /// und wenn eingeschaltet; null = die deutsche Stimme spricht alles.
  String? get englishVoiceDir {
    if (!settings.voiceEnglish || settings.ttsVoiceId != 'pocket-de') return null;
    final p = settings.installed['pocket-en'];
    return p != null && Directory(p).existsSync() ? p : null;
  }

  bool _englishVoiceAsked = false;

  /// Lädt das englische Paket einmal im Hintergrund nach (Computer; am Handy nur auf Wunsch über den Schalter).
  Future<void> ensureEnglishVoice({bool force = false}) async {
    if (!settings.voiceEnglish || settings.ttsVoiceId != 'pocket-de' || englishVoiceDir != null) return;
    if (!force && (device.isMobile || _englishVoiceAsked)) return;
    _englishVoiceAsked = true;
    final e = modelCatalog.where((e) => e.id == 'pocket-en').firstOrNull;
    if (e == null || downloads.containsKey(e.id) || (freeDisk >= 0 && freeDisk < e.sizeBytes * 2)) return;
    appLog('Stimme', 'Lade englisches Paket (${e.name}) für englische Wörter und Namen');
    final keep = settings.ttsVoiceId;
    await startDownload(e);
    // Der Download darf die gewählte Stimme nicht umstellen
    if (settings.ttsVoiceId != keep) {
      settings.ttsVoiceId = keep;
      await storage.saveSettings(settings);
    }
    notifyListeners();
  }

  Future<void> setVoiceEnglish(bool v) async {
    settings.voiceEnglish = v;
    await storage.saveSettings(settings);
    notifyListeners();
    if (v) unawaited(ensureEnglishVoice(force: true));
  }

  /// Eingebaute Stimmen von Pocket TTS (gleich in allen Sprachpaketen).
  /// (Frauenstimmen zuerst nach Jürgen, dann Männerstimmen – die Sprache kommt vom Paket, der Sprecher gibt nur den Klang.)
  static const pocketVoices = [
    'juergen',
    'anna', 'vera', 'eve', 'mary', 'jane', 'alba', 'lola', 'estelle', 'cosette', 'fantine', 'eponine', 'azelma', 'caro_davy',
    'paul', 'michael', 'george', 'charles', 'daan', 'giovanni', 'javert', 'jean', 'marius', 'rafael', 'bill_boerst',
    'peter_yearsley', 'stuart_bell',
  ];

  static const pocketFemale = {'anna', 'vera', 'eve', 'mary', 'jane', 'alba', 'lola', 'estelle', 'cosette', 'fantine', 'eponine', 'azelma', 'caro_davy'};

  /// Anzeigename einer Pocket-Stimme („peter_yearsley“ → „Peter Yearsley · Mann“, „anna“ → „Anna · Frau“).
  static String pocketVoiceLabel(String v) {
    final name = v == 'juergen' ? 'Jürgen' : v.split('_').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
    return '$name · ${pocketFemale.contains(v) ? tr('Frau') : tr('Mann')}';
  }

  Future<void> setPocketVoice(String v) async {
    settings.pocketVoice = v;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  int _slowVoiceHits = 0;

  /// Pocket TTS ist Standard – rechnet das Gerät aber wiederholt langsamer als Echtzeit,
  /// automatisch auf die leichtere Piper-Stimme wechseln (wenn sie schon da ist).
  void _checkVoiceTooSlow() {
    final id = settings.ttsVoiceId ?? '';
    if (!id.startsWith('pocket')) return;
    final p = ttsVoicePath;
    final ms = p == null ? 0.0 : (voice.output.speedByDir[p] ?? 0);
    if (ms < 95) {
      _slowVoiceHits = 0;
      return;
    }
    if (++_slowVoiceHits < 3) return;
    final alt = fasterVoice;
    if (alt == null || settings.installed[alt.id] == null) return; // Hinweis im Gespräch bietet den Download an
    // Nie selbst die Stimme wechseln – ein Stimmwechsel mitten im Gespräch erschreckt. Nur im Protokoll vermerken;
    // die Gesprächsseite bietet die schnellere Stimme als Vorschlag an.
    if (_slowVoiceHits == 3) appLog('Stimme', 'Pocket TTS rechnet hier langsam (${ms.round()} ms/Zeichen) – ${alt.name} wäre schneller (nur Vorschlag)');
  }

  /// Neue Standardstimme (Pocket TTS) für diese Sprache, solange sie noch nicht eingerichtet ist.
  CatalogEntry? get newDefaultVoice {
    if (settings.pocketOffered || device.deviceClass == DeviceClass.s || device.isMobile) return null;
    final id = appLang == 'en' ? 'pocket-en' : 'pocket-de';
    if (settings.ttsVoiceId == id) return null;
    return modelCatalog.where((e) => e.id == id).firstOrNull;
  }

  /// Pocket TTS laden und als Stimme setzen (am Desktop automatisch beim ersten Gespräch).
  /// Im Gespräch weggewischter Vorschlag – bleibt weg, bis sich das Angebot ändert (der Schlüssel enthält es).
  bool voiceHintHidden(String key) => settings.voiceHintsHidden.contains(key);

  Future<void> hideVoiceHint(String key) async {
    if (voiceHintHidden(key)) return;
    settings.voiceHintsHidden = [...settings.voiceHintsHidden, key];
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> adoptNewDefaultVoice({bool dismiss = false}) async {
    final e = newDefaultVoice;
    settings.pocketOffered = true;
    await storage.saveSettings(settings);
    notifyListeners();
    if (e == null || dismiss) return;
    if (settings.installed[e.id] == null) await startDownload(e);
    if (settings.installed[e.id] != null) {
      settings.ttsVoiceId = e.id;
      await storage.saveSettings(settings);
      appLog('Stimme', 'Neue Standardstimme ${e.name} eingerichtet');
      notifyListeners();
    }
  }

  /// Schnellere Stimme laden (falls nötig) und verwenden.
  Future<void> switchToFasterVoice() async {
    final e = fasterVoice;
    if (e == null) return;
    if (settings.installed[e.id] == null) await startDownload(e);
    if (settings.installed[e.id] != null) {
      settings.ttsVoiceId = e.id;
      await storage.saveSettings(settings);
      notifyListeners();
    }
  } // Gerätestimme wird nicht mehr automatisch gewählt (Puffern stattdessen)

  Future<void> markVoiceSlow(bool slow) async {
    settings.slowVoice = slow ? '' : 'own';
    await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Eigene Aussprache speichern (Zeilen „Wort = so sprechen“).
  Future<void> setPronunciations(Map<String, String> m) async {
    settings.pronunciations
      ..clear()
      ..addAll(m);
    speechLexicon = settings.pronunciations;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setVoiceSettings({
    String? sttModelId,
    String? ttsVoiceId,
    String? systemVoice,
    String? sttLanguage,
    bool? autoSpeak,
    bool? sendAfterVoice,
  }) async {
    if (sttModelId != null) settings.sttModelId = sttModelId;
    if (ttsVoiceId != null) settings.ttsVoiceId = ttsVoiceId;
    if (systemVoice != null) settings.systemVoice = systemVoice;
    if (sttLanguage != null) settings.sttLanguage = sttLanguage;
    if (autoSpeak != null) settings.autoSpeak = autoSpeak;
    if (sendAfterVoice != null) settings.sendAfterVoice = sendAfterVoice;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Aufnahme beenden und Text erkennen.
  Future<String> finishVoiceInput() async {
    final path = sttModelPath;
    if (path == null) throw Exception('Kein Whisper-Modell installiert (Systemcheck).');
    final t = await voice.stopAndTranscribe(
      modelPath: path,
      language: settings.sttLanguage,
      threads: device.threads,
    );
    return t.text;
  }

  /// Vorlesen: Piper, falls installiert, sonst die Systemstimme.
  Future<void> speakText(String text, {Object? key}) async {
    final lang = settings.sttLanguage == 'en' ? 'en' : 'de';
    voice.output.systemVoice = settings.systemVoice;
    await voice.speak(text, voiceDir: ttsVoicePath, key: key, language: lang);
    final err = voice.output.lastError.value;
    if (err != null) {
      voice.output.lastError.value = null;
      statusMessage = err;
      notifyListeners();
    }
  }

  // ------------------------------------------------- Gedächtnis & Verlauf

  List<String> _searchHistory(String query) => searchConversations(query, [
        for (final c in conversations)
          if (c.id != current?.id && !c.private) // private Chats durchsucht der Agent nie
            (
              title: c.title,
              date: c.updated,
              messages: [for (final e in c.entries) if (e.text.isNotEmpty) (role: e.role, text: e.text)],
            ),
      ]);

  Future<void> addMemory(String text) async {
    await memory.add(text);
    notifyListeners();
  }

  Future<void> confirmMemory(MemoryNote n) async {
    await memory.confirm(n);
    unawaited(logActivity(Activity(kind: 'memory', title: 'Gedächtnis-Eintrag bestätigt', detail: n.text, approval: 'Von dir bestätigt')));
    notifyListeners();
  }

  Future<void> setMemoryCategory(MemoryNote n, String category) async {
    await memory.setCategory(n, category);
    notifyListeners();
  }

  Future<void> setMemoryOptions({bool? confirm, bool? sensitive}) async {
    if (confirm != null) settings.memoryConfirm = confirm;
    if (sensitive != null) settings.memorySensitive = sensitive;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Einstellungen speichern und Oberfläche neu zeichnen (für einfache Schalter).
  Future<void> saveSettingsNow() async {
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setMemoryPinned(MemoryNote n, bool pinned) async {
    await memory.setPinned(n, pinned);
    notifyListeners();
  }

  Future<void> removeMemory(MemoryNote n) async {
    await memory.remove(n);
    notifyListeners();
  }

  /// Gesprächsmodus: Antwort wurde nach [spoken] unterbrochen.
  Future<void> markLastAnswerInterrupted(String spoken) async {
    final c = current;
    if (c == null || c.entries.isEmpty) return;
    final last = c.entries.last;
    if (last.role != 'assistant') return;
    last
      ..text = spoken.trim().isEmpty ? '…(unterbrochen)' : '${spoken.trim()} …(unterbrochen)'
      ..truncated = true;
    await storage.saveConversation(c);
    notifyListeners();
  }

  /// Gespräch: Eine Frage war noch nicht zu Ende gesprochen – sie und die angefangene Antwort wieder entfernen,
  /// sobald der Lauf angehalten hat (die vollständige Frage kommt gleich).
  Future<void> withdrawSince(Conversation? c, DateTime since) async {
    if (c == null) return;
    final gone = [for (final e in c.entries) if (!e.time.isBefore(since)) e];
    for (var i = 0; i < 100 && running; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    c.entries.removeWhere(gone.contains);
    await storage.saveConversation(c);
    notifyListeners();
  }

  // --------------------------------------------------------- Wissensbasis

  /// Lädt eine Webseite (optional mit Unterseiten) in die Wissensbasis.
  Future<String?> addWebSource(String raw, {bool followLinks = false}) async {
    var url = raw.trim();
    if (!url.startsWith('http')) url = 'https://$url';
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return 'Ungültige Adresse.';
    final cancel = _knowledgeCancel = CancelToken();
    knowledgeProgress = 'Lade ${uri.host} …';
    notifyListeners();
    try {
      final pages = await crawlSite(uri,
          followLinks: followLinks,
          maxPages: followLinks ? 30 : 1,
          cancelled: () => cancel.isCancelled, onProgress: (n, u) {
        knowledgeProgress = '$n Seite(n) geladen – $u';
        notifyListeners();
      });
      if (pages.isEmpty) return 'Auf der Seite wurde kein Text gefunden.';
      final existing = knowledge.sources.where((s) => s.origin == uri.toString()).firstOrNull;
      final src = KnowledgeSource(
        id: existing?.id ?? newId(),
        name: pages.first.title.isEmpty ? uri.host : pages.first.title,
        origin: uri.toString(),
        kind: 'web',
        crawl: followLinks,
      );
      knowledge.putSource(src, [for (final p in pages) (title: p.title, url: p.url, text: p.text)]);
      await knowledge.save();
      return null;
    } catch (e) {
      return 'Laden fehlgeschlagen: $e';
    } finally {
      knowledgeProgress = null;
      _knowledgeCancel = null;
      notifyListeners();
    }
  }

  void cancelKnowledgeLoad() => _knowledgeCancel?.cancel();

  Future<String?> refreshSource(KnowledgeSource s) =>
      s.kind == 'web' ? addWebSource(s.origin, followLinks: s.crawl) : Future.value('Dateien bitte neu hinzufügen.');

  /// Bild → RGBA (verkleinert) für Farbanalysen von Design-Vorlagen.
  static Future<(int, int, Uint8List)?> _decodeRgba(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 120);
      final frame = await codec.getNextFrame();
      final img = frame.image;
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final r = data == null ? null : (img.width, img.height, data.buffer.asUint8List());
      img.dispose();
      codec.dispose();
      return r;
    } catch (_) {
      return null;
    }
  }

  Future<String?> addFileSource(String path, String name) async {
    try {
      final text = name.toLowerCase().endsWith('.pdf')
          ? (await NativeFiles.pdfText(path)).text
          : await File(path).readAsString();
      if (text.trim().isEmpty) return '$name enthält keinen auslesbaren Text.';
      final existing = knowledge.sources.where((s) => s.origin == name).firstOrNull;
      knowledge.putSource(
        KnowledgeSource(id: existing?.id ?? newId(), name: name, origin: name, kind: 'file'),
        [(title: name, url: name, text: text)],
      );
      await knowledge.save();
      notifyListeners();
      return null;
    } catch (e) {
      return '$name konnte nicht gelesen werden (nur Textdateien): $e';
    }
  }

  Future<void> removeSource(KnowledgeSource s) async {
    knowledge.removeSource(s.id);
    await knowledge.save();
    notifyListeners();
  }

  // --------------------------------------------------------------- Wissens-Cluster

  /// Cluster anlegen oder ändern
  Future<void> saveCluster(KnowledgeCluster c) async {
    final i = knowledge.clusters.indexWhere((x) => x.id == c.id);
    if (i < 0) {
      knowledge.clusters.add(c);
    } else {
      knowledge.clusters[i] = c;
    }
    await knowledge.save();
    appLog('Wissen', 'Cluster „${c.name}“: ${c.members(knowledge).length} Quelle(n)');
    notifyListeners();
  }

  /// Cluster löschen – Zuteilungen an Skills und das Gespräch werden mit entfernt
  Future<void> deleteCluster(String id) async {
    knowledge.clusters.removeWhere((c) => c.id == id);
    await knowledge.save();
    final key = 'c:$id';
    for (final sk in [...skills.all.where((s) => s.knowledgeScope.contains(key))]) {
      setSkillKnowledge(sk, [...sk.knowledgeScope]..remove(key));
    }
    if (settings.voiceKnowledge.contains(key)) await setVoiceKnowledge([...settings.voiceKnowledge]..remove(key));
    notifyListeners();
  }

  /// Wo ein Cluster benutzt wird (Skills, Gespräch, Abläufe, Team-Mitglieder)
  List<String> clusterUsage(String id) {
    final key = 'c:$id';
    return [
      for (final sk in skills.all) if (sk.knowledgeScope.contains(key)) '${tr('Skill')} ${sk.name}',
      if (settings.voiceKnowledge.contains(key)) tr('Gespräch (Voice)'),
      for (final wf in flows.flows)
        for (final n in wf.nodes)
          if (((n.config['knowledge'] as List?) ?? const []).contains(key) ||
              (((n.config['members'] as List?) ?? const []).any((m) => m is Map && ((m['knowledge'] as List?) ?? const []).contains(key))))
            '${tr('Ablauf')} ${wf.name}',
    ];
  }

  // --------------------------------------------------------------- Sofortbefehle (ohne Sprachmodell)

  InstantCommand? _instantOf(String input) {
    final c = parseInstant(input, appNames: [for (final a in allowedApps) a.name], name: settings.agentName);
    // Nummern am Fenster: nur am Mac mit freigegebenen Apps; „Klick 2“ nur, solange welche zu sehen sind
    if (c?.kind == InstantKind.numbers && !(ComputerHelper.supported && screenApps.isNotEmpty)) return null;
    if (c?.kind == InstantKind.clickNumber && !(ComputerHelper.supported && computerTool.numbersVisible)) return null;
    return c;
  }

  bool _toolOn(String name) => activeTools.any((t) => t.name == name);

  /// „Was steht morgen an?“ – nur, wenn der Kalender schon freigegeben ist (sonst fragt der normale Weg)
  bool _agendaAsk(String input) =>
      settings.calendarOk && _toolOn('calendar_list') && isCalendarQuestion(input) && isPlainAgendaQuestion(input);

  /// Rechenfrage, die sicher eine ist (kein Datum, keine Telefonnummer)
  static String? instantCalc(String input) {
    var t = input.trim().toLowerCase();
    if (t.length > 80 || !RegExp(r'was|wie ?viel|rechne|how much|what|=|\?|[*×^%]|\bmal\b|plus|minus|geteilt|durch|prozent|percent|times|divided').hasMatch(t)) return null;
    if (RegExp(r'\d{4}-\d{2}-\d{2}|\d{1,2}\.\d{1,2}\.\d{4}').hasMatch(t)) return null;
    t = t
        .replaceFirst(RegExp(r"^(what(?:'|’)?s|what is|how much is) "), '')
        .replaceAll('×', '*')
        .replaceAll(RegExp(r'\btimes\b'), '*')
        .replaceAll(RegExp(r'\bdivided by\b'), '/')
        .replaceAll(RegExp(r'\bpercent\b'), '%');
    return quickCalc(t);
  }

  /// Kann Belvin das ohne Sprachmodell erledigen? (Eingabefeld: dann nicht auf das Modell warten)
  bool canInstant(String input) =>
      _instantOf(input) != null || instantCalc(input) != null || _agendaAsk(input) || parseWeatherAsk(input) != null || parseQuoteAsk(input) != null;

  /// Ohne (fertig geladenes) Modell: Sofortbefehl, Wetter oder Kurs. false = dafür braucht es das Modell.
  Future<bool> sendInstant(String input) async {
    if (running || input.trim().isEmpty || attachments.isNotEmpty) return false;
    if (_openPageOf(input)) return true;
    final conv = _ensureConversation();
    if (isRoutineChat(conv) || (Guide.of(conv)?.active ?? false) || skills.match(input) != null) return false;
    return await _quickInstant(conv, input, null, voice: false) || await _quickWeather(conv, input, null) || await _quickQuote(conv, input, null);
  }

  /// „Öffne die Einstellungen“ – ohne Eintrag im Chat.
  bool _openPageOf(String input) {
    final c = _instantOf(input);
    if (c == null || c.kind != InstantKind.openPage || headless) return false;
    return openPage?.call(c.arg) ?? false;
  }

  /// „Öffne Chrome und gehe auf orf.at“: ein ausdrücklicher Auftrag für eine App auf diesem Gerät. Öffnen geht mit jeder
  /// installierten App; Adressen und Musik nur, wenn sie nichts mit Geld zu tun hat. null = nicht zuständig.
  Future<String?> _runAppOrder(Conversation conv, AppOrder o) async {
    if (!DeviceBridge.supported) return null;
    try {
      final known = {for (final a in allowedApps) a.id: a};
      var hit = matchApp(o.app, [for (final a in allowedApps) (a.name, a.id)]);
      hit ??= matchApp(o.app, await deviceBridge.listApps());
      if (hit == null) return null;
      final (name, id) = hit;
      final app = known[id] ?? AllowedApp(name: name, id: id);
      if (app.confirm) return null; // „Vor jeder Aktion fragen“: normaler Weg mit Rückfrage
      if (o.url.isNotEmpty) {
        final u = Uri.tryParse(o.url);
        if (u == null || app.sensitive || !AppControlTool.isWebBrowser(id)) return null;
        await deviceBridge.openInApp(id, o.url);
        return isEnglish ? '${u.host} is open in $name.' : '${u.host} ist in $name offen.';
      }
      final q = o.play;
      if (q != null) {
        if (app.sensitive || touchesMoney(q)) return null;
        if (q.isEmpty) {
          if (Platform.isAndroid) {
            final heard = await deviceBridge.playSearch(id, '', null);
            return heard == false
                ? (isEnglish ? '$name is open but not playing yet. Tap play there once.' : '$name ist offen, spielt aber noch nicht. Tipp dort einmal auf Play.')
                : (isEnglish ? '$name is playing.' : '$name spielt.');
          }
          await deviceBridge.launchApp(id);
          await Future<void>.delayed(const Duration(seconds: 3));
          await deviceBridge.mediaKey(id, 'play');
          return isEnglish ? '$name is playing.' : '$name spielt.';
        }
        final link = searchLinkFor(id, q, android: Platform.isAndroid);
        if (link == null && !Platform.isAndroid) return null;
        if (!Platform.isAndroid && AppControlTool.isMusicApp(id) && !await _requestNetwork(conv, 'Spotify-Link zu „$q“ suchen')) return null;
        return await appControlTool.execute(app, 'abspielen', link, query: q);
      }
      await deviceBridge.launchApp(id);
      return isEnglish ? '$name is open.' : '$name ist offen.';
    } catch (e) {
      appLog('App-Auftrag', '„${o.app}“ ging nicht direkt ($e)', error: true);
      return null;
    }
  }

  /// Ein Fach-Assistent als Standard („Bescheid- & Dokumenten-Assistent“) gilt nur, wenn die Nachricht zu ihm passt.
  /// Sonst fragt er bei „Schau auf orf.at“ nach Fristen.
  bool _fitsDefaultProfile(String input) {
    final p = defaultProfile;
    if (p.builtin) return true;
    return profileFits(p.name, p.systemPrompt, input, command: pageAddressOf(input) != null || parseAppOrder(input) != null);
  }

  Future<bool> _quickInstant(Conversation conv, String input, void Function(String, bool)? onAnswer, {required bool voice}) async {
    final en = isEnglish;
    final now = DateTime.now();
    final sw = Stopwatch()..start();
    Future<bool> reply(String text, String what) async {
      conv.entries
        ..add(ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input)))
        ..add(ChatEntry(role: 'assistant', text: text, fast: 'sofort', durationMs: sw.elapsedMilliseconds));
      if (conv.title == 'Neuer Chat') {
        final t = input.trim();
        conv.title = t.length > 40 ? '${t.substring(0, 40)}…' : t;
      }
      conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
      await storage.saveConversation(conv);
      notifyListeners();
      onAnswer?.call(text, true);
      appLog('Sofort', '$what in ${sw.elapsedMilliseconds} ms, ohne Sprachmodell');
      return true;
    }

    final order = parseAppOrder(input);
    if (order != null && order.more.isEmpty && _toolOn('control_app')) {
      final done = await _runAppOrder(conv, order);
      if (done != null) return reply(done, 'App-Auftrag');
    }
    final c = _instantOf(input);
    if (c == null) {
      final calc = instantCalc(input);
      if (calc != null) {
        final v = calc.substring(calc.lastIndexOf('=') + 1).trim();
        return reply(voice ? (en ? 'That is $v.' : 'Das ergibt $v.') : calc, 'Gerechnet');
      }
      if (_agendaAsk(input)) {
        final (day, days) = calendarDayOf(input);
        try {
          final (from, to) = parseDayRange(day, days, now);
          final list = await _eventsOf(from, to).timeout(const Duration(seconds: 10));
          // Leer: der normale Weg prüft, ob Kalender fehlen oder nicht abgeglichen sind
          if (list.isEmpty) return false;
          return await reply(sayEvents(list, from, to, now, english: en), 'Termine');
        } catch (e) {
          appLog('Sofort', 'Kalender nicht lesbar ($e) – weiter mit dem Modell', error: true);
        }
      }
      return false;
    }
    switch (c.kind) {
      case InstantKind.time:
        return reply(sayTime(now, english: en), 'Uhrzeit');
      case InstantKind.date:
        return reply(sayDate(now, english: en), 'Datum');
      case InstantKind.week:
        return reply(sayWeek(now, english: en), 'Kalenderwoche');
      case InstantKind.timer || InstantKind.remind:
        if (!_toolOn('send_notification')) return false;
        if (notifySettings.off.contains(NotifyKind.erinnerung)) {
          return reply(
              en
                  ? 'Reminders are switched off in your notification settings – so I have not set anything. Switch them on and tell me again.'
                  : 'Erinnerungen sind in deinen Mitteilungs-Einstellungen ausgeschaltet – ich habe deshalb nichts gestellt. Schalte sie ein und sag es mir nochmal.',
              'Erinnerung aus');
        }
        final at = c.at!;
        final timer = c.kind == InstantKind.timer;
        final dur = timer ? sayDuration(c.duration!, english: en) : '';
        await notifyUser(NotifyKind.erinnerung, timer ? (c.arg.isEmpty ? 'Timer: $dur' : c.arg) : c.arg,
            timer ? (en ? 'Your timer ($dur) is up.' : 'Dein Timer ($dur) ist abgelaufen.') : (en ? 'You asked me to remind you.' : 'Daran wolltest du erinnert werden.'),
            target: conv.id, source: 'chat:${conv.id}', at: at);
        final when = sayWhen(at, now, english: en);
        return reply(
            timer
                ? (en ? 'I\'ll notify you $when, in $dur.' : 'Ich melde mich $when, in $dur.')
                : (en ? 'I\'ll remind you $when: ${c.arg}.' : 'Ich erinnere dich $when: ${c.arg}.'),
            timer ? 'Timer' : 'Erinnerung');
      case InstantKind.media || InstantKind.openApp || InstantKind.play:
        if (!_toolOn('control_app')) return false;
        try {
          var name = c.app;
          if (name.isEmpty) {
            final music = allowedApps.where((a) => RegExp(r'spotify|music|musik|deezer|tidal|podcast', caseSensitive: false).hasMatch('${a.id} ${a.name}'));
            if (music.length != 1) return false; // keine oder mehrere: das Modell klärt, welche
            name = music.first.name;
          }
          final action = switch (c.kind) { InstantKind.openApp => 'oeffnen', InstantKind.play => 'abspielen', _ => c.arg };
          final (a, link, q) = appControlTool.check(name, action, c.kind == InstantKind.play ? c.arg : '');
          // „Vor jeder Aktion fragen“ und Webbrowser: normaler Weg
          if (a.confirm || (action == 'oeffnen' && AppControlTool.isWebBrowser(a.id))) return false;
          if (q.isNotEmpty && !Platform.isAndroid && AppControlTool.isMusicApp(a.id) && !await _requestNetwork(conv, 'Spotify-Link zu „$q“ suchen')) {
            return false;
          }
          return await reply(await appControlTool.execute(a, action, link, query: q), 'App-Steuerung');
        } catch (e) {
          appLog('Sofort', 'App-Steuerung ging nicht direkt ($e) – weiter mit dem Modell');
          return false;
        }
      case InstantKind.numbers || InstantKind.clickNumber:
        String text;
        try {
          text = c.kind == InstantKind.clickNumber
              ? await computerTool.clickNumber(int.parse(c.arg))
              : (c.arg == 'zeigen' ? await computerTool.showNumbers() : await computerTool.hideNumbers());
        } on ToolException catch (e) {
          text = e.message;
        }
        return reply(text, 'Nummern');
      case InstantKind.openPage:
        return false; // schon in send() erledigt; im Gespräch bleibt der Bildschirm stehen
    }
  }

  // --------------------------------------------------------------- Vorarbeiten, während du noch sprichst

  /// Abrufe, die schon beim Sprechen begonnen haben, nutzt die echte Antwort weiter.
  late final AheadCache _ahead = AheadCache((u) => pageFetch(u));

  /// Abruf für die Schnellwege (in Tests ein Fake)
  Future<String> Function(Uri) pageFetch = httpGetText;
  final Map<String, (DateTime, Future<List<CalendarEvent>>)> _aheadEvents = {};
  String _aheadKey = '';
  final Set<String> _aheadDone = {};

  Future<List<CalendarEvent>> _eventsOf(DateTime from, DateTime to) {
    final k = '$from|$to';
    final old = _aheadEvents.remove(k);
    if (old != null && DateTime.now().difference(old.$1) < const Duration(seconds: 30)) return old.$2;
    return deviceBridge.calendarList(from, to);
  }

  void clearAhead() {
    _ahead.clear();
    _aheadEvents.clear();
    _aheadDone.clear();
    _aheadKey = '';
  }

  /// Was aus dem bisher Gesagten schon geholt werden kann. Nur lesen, nie handeln: Wetter, Kurs, Nachrichten, Termine –
  /// und nur, wenn das Internet dafür schon freigegeben ist (hier wird nie gefragt). null = nichts.
  (String, Future<void> Function())? _aheadStep(String said, Conversation conv) {
    bool net(String purpose) => deviceOnline && !conv.internetOff && (conv.internetAllowed || alwaysAllowed(purpose));
    final w = parseWeatherAsk(said);
    if (w != null) {
      var loc = (w.location ?? weatherPlaceGuess(said) ?? '').trim();
      if (loc.isEmpty) loc = settings.homeCity.trim();
      if (loc.isEmpty || !net('Wetter für „$loc“ abrufen (Open-Meteo)')) return null;
      return ('Wetter $loc', () async {
        final p = (w.onPeak ? knownPeak(loc) : null) ?? await geocodePlace(_ahead.prepare, loc, lang: isEnglish ? 'en' : 'de');
        if (p != null) await _ahead.prepare(Uri.https('api.open-meteo.com', '/v1/forecast', weatherQuery(p['latitude'], p['longitude'])));
      });
    }
    final quote = parseQuoteAsk(said);
    if (quote != null) {
      if (!net('Börsenkurs von „$quote“ abrufen (Yahoo Finance)')) return null;
      return ('Kurs $quote', () async => fetchQuote(_ahead.prepare, quote));
    }
    if (_agendaAsk(said)) {
      final (day, days) = calendarDayOf(said);
      return ('Termine $day', () async {
        final (from, to) = parseDayRange(day, days, DateTime.now());
        final f = deviceBridge.calendarList(from, to);
        _aheadEvents['$from|$to'] = (DateTime.now(), f);
        await f;
      });
    }
    if (_toolOn('news') && _newsIntent.hasMatch(said) && !_otherIntent.hasMatch(said)) {
      final topic = _newsTopicOf(said, said), source = _newsSourceOf(said);
      return ('Nachrichten ${newsSection(topic) ?? ''} $source', () async {
        await NewsTool(fetcher: _ahead.prepare)
            .run({'topic': topic, 'source': source, 'count': 6}, ToolContext(requestNetwork: (p) async => net(p)));
      });
    }
    return null;
  }

  /// Gesprächsmodus: [said] ist der bisher erkannte Text. Begonnen wird erst, wenn zwei Zwischenstände dasselbe ergeben
  /// oder du kurz Pause machst ([paused]) – ein halber Satz („… in“) löst so nichts aus.
  void prepareAhead(String said, Conversation? conv, {bool paused = false}) {
    if (!settings.voiceAhead || headless || conv == null || running) return;
    final step = _aheadStep(said, conv);
    final key = step?.$1 ?? '';
    final steady = key == _aheadKey;
    _aheadKey = key;
    if (step == null || !(steady || paused) || !_aheadDone.add(key)) return;
    final sw = Stopwatch()..start();
    unawaited(step.$2().then((_) => appLog('Vorarbeit', '$key schon beim Sprechen geholt (${sw.elapsedMilliseconds} ms)'),
        onError: (Object e) => appLog('Vorarbeit', '$key ging nicht: $e')));
  }

  /// Neue Runde im Gespräch: gleiche Frage darf wieder vorbereitet werden.
  void nextAhead() {
    _aheadKey = '';
    _aheadDone.clear();
  }

  // --------------------------------------------------------------- Kurs-Schnellantwort

  Future<bool> _quickQuote(Conversation conv, String input, void Function(String, bool)? onAnswer) async {
    final name = parseQuoteAsk(input);
    if (name == null) return false;
    final en = isEnglish;
    if (!await _requestNetwork(conv, 'Börsenkurs von „$name“ abrufen (Yahoo Finance)')) return false;
    final sw = Stopwatch()..start();
    try {
      final q = await fetchQuote(_ahead.get, name).timeout(const Duration(seconds: 12));
      final text = q != null
          ? speakQuote(q, english: en)
          : en
              ? 'I can\'t find a stock quote for “$name” – the company apparently isn\'t listed on a stock exchange.'
              : 'Zu „$name“ finde ich keinen Börsenkurs – das Unternehmen ist offenbar nicht an der Börse notiert.';
      conv.entries
        ..add(ChatEntry(role: 'user', text: input.trim()))
        ..add(ChatEntry(role: 'assistant', text: text, fast: 'kurs', durationMs: sw.elapsedMilliseconds));
      conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
      await storage.saveConversation(conv);
      notifyListeners();
      onAnswer?.call(text, true);
      appLog('Kurs', 'Schnellantwort in ${sw.elapsedMilliseconds} ms: $text');
      return true;
    } catch (e) {
      // Dienst nicht erreichbar → normaler Weg (Websuche)
      appLog('Kurs', 'Yahoo Finance nicht erreichbar ($e) – weiter mit Websuche', error: true);
      return false;
    }
  }

  // --------------------------------------------------------------- „Gib mir den Link“
  /// Belvin hat die Seite schon gefunden: Adresse aus den Fundstellen dieses Gesprächs nennen – nie eine erfundene.
  Future<bool> _quickLink(Conversation conv, String input, void Function(String, bool)? onAnswer, {bool voice = false}) async {
    final id = conv.id == feedId ? feedTag?.id : null;
    if (conv.id == feedId && id == null) return false;
    final mine = [for (final e in conv.entries) if (id == null || e.originId == id) e];
    final said = [for (final e in mine) if (e.role == 'user') e.text];
    if (!wantsLink(input, before: said.lastOrNull ?? '')) return false;
    final found = <(String, String)>[];
    for (final e in mine.reversed.take(16)) {
      for (final s in e.sources) {
        if ((s.url ?? '').startsWith('http')) found.add((s.label, s.url!));
      }
      for (final c in e.cards) {
        if ((c['link'] ?? '').startsWith('http')) found.add((c['title'] ?? '', c['link']!));
      }
    }
    if (found.isEmpty) return false;
    final topic = said.reversed.take(4).join(' ');
    final hits = pickLinks(found, input, topic, countryFor('$input $topic', homeCountry));
    if (hits.isEmpty) return false;
    String host(String u) => Uri.parse(u).host.replaceFirst('www.', '');
    String label((String, String) l) => l.$1.trim().isEmpty || l.$1.startsWith('http') ? host(l.$2) : l.$1.replaceAll(RegExp(r'[\[\]]'), '').trim();
    final en = isEnglish;
    final text = '${en ? 'Here is the link' : 'Hier ist der Link'}: [${label(hits.first)}](${hits.first.$2})\n\n${hits.first.$2}'
        '${hits.length < 2 ? '' : '\n\n${en ? 'Also found' : 'Außerdem gefunden'}:\n${[for (final h in hits.skip(1)) '- [${label(h)}](${h.$2})'].join('\n')}'}';
    final now = DateTime.now();
    conv.entries
      ..add(ChatEntry(role: 'user', text: input.trim(), viaVoice: voice, time: voice ? voiceSpokenAt : null))
      ..add(ChatEntry(role: 'assistant', text: text, fast: 'link'));
    conv.updated = now;
    if (identical(conv, current)) conv.seen = now;
    if (id != null) tagVoice(conv, voiceSpokenAt ?? now);
    await storage.saveConversation(conv);
    notifyListeners();
    appLog('Agent', 'Link aus den Fundstellen: ${hits.first.$2}');
    onAnswer?.call(
        voice
            ? (en ? 'Here is the link to ${host(hits.first.$2)}. You can tap or copy it here in the conversation.' : 'Hier ist der Link zu ${host(hits.first.$2)}. Du kannst ihn hier im Gespräch antippen oder kopieren.')
            : text,
        true);
    return true;
  }

  // --------------------------------------------------------------- Wetter-Schnellantwort

  /// Chat wartet auf den Ort für eine Wetterfrage (Frage ohne Ort und ohne Heimatort).
  final _weatherNeedsPlace = <String, WeatherAsk>{};

  Future<bool> _quickWeather(Conversation conv, String input, void Function(String, bool)? onAnswer) async {
    var ask = parseWeatherAsk(input);
    // „Und morgen?“, „Wie wird es dort?“ – gemeint ist der Ort der letzten Wetter-Antwort, nicht der Heimatort
    final before = conv.entries.reversed.take(4).where((e) => e.role == 'assistant').firstOrNull;
    final lastCard = before?.fast == 'wetter' && DateTime.now().difference(before!.time).inMinutes < 30 ? before.weather : null;
    if (lastCard != null) ask = weatherFollowUp(input, '${lastCard['place'] ?? ''}', lastOnPeak: lastCard['peak'] == true) ?? ask;
    final waiting = _weatherNeedsPlace.remove(conv.id);
    var newHome = false;
    if (ask == null && waiting != null) {
      // Antwort auf „Für welchen Ort?“ – als Heimatort merken
      final p = placeReply(input);
      if (p == null) return false;
      ask = waiting.withLocation(p);
      newHome = settings.homeCity.trim().isEmpty;
    }
    if (ask == null) return false;
    final sw = Stopwatch()..start();
    final en = isEnglish;
    Future<void> reply(String text, {String? error, Map<String, dynamic>? card}) async {
      conv.entries
        ..add(ChatEntry(role: 'user', text: input.trim()))
        ..add(ChatEntry(role: 'assistant', text: error == null ? text : '', error: error, fast: 'wetter', durationMs: sw.elapsedMilliseconds, weather: card));
      conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
      await storage.saveConversation(conv);
      notifyListeners();
      onAnswer?.call(error ?? text, true);
    }

    var loc = (ask.location ?? '').trim();
    // Klein geschriebener Ort („wetter in tokio japan“): versuchen – gibt es ihn nicht, gilt der Heimatort
    var guessed = false;
    if (loc.isEmpty) {
      final g = weatherPlaceGuess(input);
      if (g != null) {
        loc = g;
        guessed = true;
      }
    }
    if (loc.isEmpty) loc = settings.homeCity.trim();
    if (loc.isEmpty) {
      _weatherNeedsPlace[conv.id] = ask;
      await reply(en ? 'For which place? For example: Vienna.' : 'Für welchen Ort? Zum Beispiel: Wien.');
      return true;
    }
    if (!await _requestNetwork(conv, 'Wetter für „$loc“ abrufen (Open-Meteo)')) {
      await reply(en ? 'Without internet I can\'t get the weather. Tap “Online” to allow it.'
          : 'Ohne Internet kann ich das Wetter nicht abrufen. Tippe auf „Online“, um es zu erlauben.');
      return true;
    }
    try {
      var place = (ask.onPeak ? knownPeak(loc) : null) ?? await geocodePlace(_ahead.get, loc, lang: en ? 'en' : 'de');
      if (place == null && guessed && settings.homeCity.trim().isNotEmpty) {
        place = await geocodePlace(_ahead.get, settings.homeCity.trim(), lang: en ? 'en' : 'de');
      }
      if (place == null) {
        _weatherNeedsPlace[conv.id] = ask;
        await reply(en ? 'I couldn\'t find “$loc”. Which place do you mean?' : 'Den Ort „$loc“ finde ich nicht. Welchen Ort meinst du?');
        return true;
      }
      final w = jsonDecode(await _ahead.get(Uri.https('api.open-meteo.com', '/v1/forecast', weatherQuery(place['latitude'], place['longitude']))))
          as Map<String, dynamic>;
      var text = speakWeather(place, w, ask.day, english: en);
      if (newHome) {
        await setHomeCity('${place['name']}');
        text += en ? ' I\'ll remember ${place['name']} as your home town.' : ' Ich merke mir ${place['name']} als deinen Heimatort.';
      }
      appLog('Wetter', 'Schnellantwort in ${sw.elapsedMilliseconds} ms: $text');
      await reply(text, card: weatherCardData(place, w, ask.day, english: en).cast<String, dynamic>());
    } catch (e) {
      appLog('Wetter', 'Schnellantwort fehlgeschlagen: $e', error: true);
      await reply('', error: en ? 'Weather service not reachable right now.' : 'Der Wetterdienst ist gerade nicht erreichbar.');
    }
    return true;
  }

  /// „Barcode gescannt: 4270001544360 …“ (oder „Was ist in 9001234567890 drin?“): fester Weg statt Sprachmodell –
  /// ein kleines Modell ruft das Werkzeug sonst oft gar nicht auf und behauptet, es könne nicht nachschauen.
  Future<bool> _quickProduct(Conversation conv, String input, void Function(String, bool)? onAnswer) async {
    final m = RegExp(r'(?<!\d)(\d{8}|\d{12,14})(?!\d)').firstMatch(input);
    if (m == null) return false;
    final lower = input.toLowerCase();
    if (!RegExp(r'barcode|strichcode|ean|gtin|gescannt|produkt|zutat|inhaltsstoff|meide|allergen|scanned|product|ingredient').hasMatch(lower)) return false;
    final code = m.group(1)!;
    final sw = Stopwatch()..start();
    Future<void> reply(String text, {String? error, List<Map<String, String>> cards = const []}) async {
      conv.entries
        ..add(ChatEntry(role: 'user', text: input.trim()))
        ..add(ChatEntry(role: 'assistant', text: error == null ? text : '', error: error, fast: 'produkt', durationMs: sw.elapsedMilliseconds, cards: cards));
      if (conv.title == 'Neuer Chat') conv.title = 'Scans';
      conv.updated = DateTime.now();
      if (identical(conv, current)) conv.seen = conv.updated;
      await storage.saveConversation(conv);
      notifyListeners();
      onAnswer?.call(error ?? text, true);
    }

    if (!await _requestNetwork(conv, 'Produkt $code bei Open Food Facts nachschlagen')) {
      await reply(isEnglish ? 'Without internet I can\'t look up the product. Tap “Online” to allow it.'
          : 'Ohne Internet kann ich das Produkt nicht nachschlagen. Tippe auf „Online“, um es zu erlauben.');
      return true;
    }
    try {
      final p = await lookupProduct(code);
      if (p == null) {
        await reply(isEnglish
            ? 'Product $code is not in Open Food Facts. Take a photo of the ingredient list and send it to me – I\'ll read it and check it against your avoid list.'
            : 'Das Produkt $code ist nicht in Open Food Facts. Fotografier die Zutatenliste und schick sie mir – ich lese sie und prüfe sie gegen deine Meide-Liste.');
        return true;
      }
      final avoid = settings.avoidIngredients;
      final hits = checkIngredients(avoid, text: p.ingredients, tags: p.tags, traceTags: p.traceTags, tracesText: p.traces.join(', '));
      final hard = [for (final h in hits) if (!h.traces) h.term];
      final soft = [for (final h in hits) if (h.traces) h.term];
      final title = [p.name, if (p.brand.isNotEmpty) p.brand].join(' – ');
      final b = StringBuffer();
      if (hard.isNotEmpty) b.writeln('⚠️ **Achtung: enthält ${hard.join(', ')}** – steht auf deiner Meide-Liste.\n');
      if (soft.isNotEmpty) b.writeln('⚠️ Kann Spuren von ${soft.join(', ')} enthalten.\n');
      b.writeln('**$title**${p.quantity.isEmpty ? '' : ' (${p.quantity})'}');
      if (avoid.isEmpty) {
        b.writeln('Deine Meide-Liste ist noch leer – sag mir z. B. „Warn mich vor Magermilchpulver“.');
      } else if (hits.isEmpty) {
        b.writeln(p.ingredients.isEmpty && p.tags.isEmpty
            ? 'Zu diesem Produkt sind keine Zutaten hinterlegt – fotografier die Zutatenliste, dann prüfe ich sie.'
            : '✓ Nichts von deiner Meide-Liste gefunden.');
      }
      if (p.ingredients.isNotEmpty) b.writeln('\n**Zutaten:** ${p.ingredients}');
      if (p.allergens.isNotEmpty) b.writeln('**Allergene:** ${p.allergens.join(', ')}');
      if (p.traces.isNotEmpty) b.writeln('**Spuren:** ${p.traces.join(', ')}');
      final more = [if (p.nutriScore.isNotEmpty) 'Nutri-Score ${p.nutriScore}', if (p.vegan.isNotEmpty) 'vegan: ${p.vegan}', if (p.vegetarian.isNotEmpty) 'vegetarisch: ${p.vegetarian}'];
      if (more.isNotEmpty) b.writeln(more.join(' · '));
      b.writeln('\nQuelle: [Open Food Facts](${p.link}) – Angaben der Community, im Zweifel die Packung prüfen.');
      final cards = [for (final c in parseResultCards(productReport(p, avoid))) {...c.toJson(), 'tag': 'Produkt'}];
      appLog('Produkt', 'Schnellantwort $code in ${sw.elapsedMilliseconds} ms (${hard.length} Treffer)');
      await reply(b.toString().trim(), cards: cards);
    } catch (e) {
      appLog('Produkt', 'Nachschlagen fehlgeschlagen: $e', error: true);
      await reply('', error: isEnglish ? 'Open Food Facts is not reachable right now.' : 'Open Food Facts ist gerade nicht erreichbar.');
    }
    return true;
  }

  /// Nebenbei mitlernen: „Meine App X kann A, B und C“ → Projekt X mit drei Funktionen im Wissensnetz.
  void _learnGraph(String input) {
    final m = RegExp(
            r'\b(?:meine?|unsere?|my|our)\s+(?:app|produkt|projekt|tool|plattform|seite|webseite|website|dienst|software|product|project|platform|service)\s+'
            r'„?"?([\w.\-]{2,40})"?“?\s+(?:kann|bietet|hat|macht|can|offers|has|does)\s+(.{3,400})',
            caseSensitive: false, unicode: true)
        .firstMatch(input);
    if (m == null) return;
    final name = m.group(1)!;
    final feats = [
      for (final f in m.group(2)!.replaceAll(RegExp(r'[.!?]+\s*$'), '').split(RegExp(r',|;|\s+und\s+|\s+and\s+|\s+sowie\s+')))
        if (f.trim().length >= 3 && f.trim().length <= 60) f.trim()
    ];
    if (feats.isEmpty) return;
    final p = graph.upsert(name, type: 'produkt', source: 'Chat');
    for (final f in feats.take(12)) {
      final have = graph.byName(f);
      final fname = have != null && have.type == 'funktion' && !graph.neighbors(have.id).any((x) => x.$2.id == p.id) ? '$f · $name' : f;
      final n = graph.upsert(fname, type: 'funktion', source: 'Chat');
      graph.relate(n.id, p.id, 'teil_von');
    }
    unawaited(saveGraph());
    appLog('Wissensnetz', 'Mitgelernt: $name (${feats.length} Funktionen)');
  }

  // ------------------------------------------------------------ Ziele

  /// Ziel anlegen: Belvin macht daraus einen Plan mit 4–8 Schritten und Fristen.
  Future<Goal> createGoal(String text, {String why = ''}) async {
    final due = dueFromText(text);
    final g = Goal(title: text.trim().replaceFirst(RegExp(r'[.!]+$'), ''), why: why, due: due);
    final metric = metricFromText(text);
    if (metric != null) {
      g.unit = metric.$1;
      g.target = metric.$2;
    }
    final today = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final plan = canChat
        ? await automationText(
            'Ziel: ${g.title}${why.isEmpty ? '' : '\nWarum: $why'}\nHeute ist ${today.year}-${two(today.month)}-${two(today.day)}.'
            '${due == null ? '' : ' Zieldatum: ${due.year}-${two(due.month)}-${two(due.day)}.'}\n\n'
            'Zerlege das Ziel in 4 bis 8 konkrete, machbare Schritte in sinnvoller Reihenfolge. '
            'Schritte, bei denen du als KI vorarbeiten kannst (recherchieren, vergleichen, Liste oder Entwurf schreiben, rechnen), '
            'beginnen mit [Belvin]. '
            'Jede Zeile: „- Schritt | JJJJ-MM-TT“ (Frist). Nur die Liste, keine Einleitung.',
            maxTokens: 500)
        : '';
    g.steps.addAll(parseGoalSteps(plan));
    if (g.steps.isEmpty) {
      g.steps.addAll([
        GoalStep(isEnglish ? 'Clarify what exactly you want' : 'Klären, was genau du willst'),
        GoalStep(isEnglish ? 'Research and compare options' : 'Möglichkeiten recherchieren und vergleichen'),
        GoalStep(isEnglish ? 'Decide' : 'Entscheiden'),
        GoalStep(isEnglish ? 'Do it' : 'Umsetzen'),
      ]);
    }
    spreadDueDates(g);
    await goals.add(g);
    appLog('Ziele', 'Neu: ${g.title} (${g.steps.length} Schritte)');
    notifyListeners();
    return g;
  }

  /// Wetterkarte im Chat auffrischen (heute): gleicher Ort, neue Daten – Karte und Satz werden ersetzt.
  Future<void> refreshWeatherEntry(ChatEntry e) async {
    final card = e.weather;
    if (card == null || !deviceOnline) return;
    final en = appLang == 'en';
    Map<String, dynamic>? place;
    if (card['lat'] != null && card['lon'] != null) {
      place = {'name': card['place'], 'latitude': card['lat'], 'longitude': card['lon']};
    } else {
      final name = '${card['place'] ?? ''}'.trim();
      if (name.isEmpty) return;
      place = await geocodePlace(httpGetText, name, lang: en ? 'en' : 'de');
      if (place == null) return;
    }
    try {
      final w = jsonDecode(await httpGetText(Uri.https('api.open-meteo.com', '/v1/forecast', weatherQuery(place['latitude'], place['longitude'])))
          .timeout(const Duration(seconds: 15))) as Map<String, dynamic>;
      e.weather = weatherCardData(place, w, 0, english: en).cast<String, dynamic>();
      e.text = speakWeather(place, w, 0, english: en);
      final conv = conversations.where((c) => c.entries.contains(e)).firstOrNull;
      if (conv != null) await storage.saveConversation(conv);
      appLog('Wetter', 'Wetterkarte im Chat aufgefrischt (${place['name']})');
      notifyListeners();
    } catch (err) {
      appLog('Wetter', 'Auffrischen fehlgeschlagen: $err');
    }
  }

  /// Regelmäßig nachfassen: Fortschritt, nächster Schritt, Überfälliges – als Erinnerung.
  Future<void> checkGoals() async {
    if (headless) return;
    final now = DateTime.now();
    final list = goals.dueForCheck(now);
    for (final g in list) {
      final overdueSteps = g.overdue(now);
      final next = g.next;
      String d(DateTime x) => '${x.day}.${x.month}.';
      final body = [
        '${g.done} ${isEnglish ? 'of' : 'von'} ${g.steps.length} ${isEnglish ? 'steps done' : 'Schritten erledigt'}',
        if (next != null) '${isEnglish ? 'Next' : 'Nächster'}: ${next.text}${next.due == null ? '' : ' (${isEnglish ? 'by' : 'bis'} ${d(next.due!)})'}',
        if (overdueSteps.isNotEmpty) '⚠ ${overdueSteps.length} ${isEnglish ? 'overdue' : 'überfällig'}',
      ].join(' · ');
      // Nicht nur erinnern: ein konkreter Mini-Schritt für heute, und Belvin bietet an, selbst vorzuarbeiten
      if (canChat && next != null) {
        try {
          final tip = await automationText(goalCoachPrompt(g, now), maxTokens: 140);
          g.tip = tip.trim().replaceAll(RegExp(r'\s+'), ' ');
          if (g.tip.length > 220) g.tip = '${g.tip.substring(0, 217)}…';
        } catch (_) {}
      }
      final behind = (g.pace(now) ?? 0) < -0.15 || overdueSteps.length >= 2;
      await notifyUser(NotifyKind.erinnerung, '${isEnglish ? 'Goal' : 'Ziel'}: ${g.title}', g.tip.isEmpty ? body : '$body\n${g.tip}',
          source: 'goal:${g.id}',
          actions: [
            if (behind) (tr('Plan anpassen'), 'goalplan:${g.id}') else if (next != null) (tr('Belvin arbeitet vor'), 'goalwork:${g.id}'),
            (tr('Besprechen'), 'goaltalk:${g.id}'),
          ]);
      g.lastCheck = now;
    }
    if (list.isNotEmpty) await goals.save();
  }

  String _goalText(Goal g) {
    String d(DateTime x) => '${x.day}.${x.month}.${x.year}';
    final now = DateTime.now();
    return [
      '${g.title}${g.due == null ? '' : ' (bis ${d(g.due!)})'} – ${g.done}/${g.steps.length} erledigt${g.state == 'offen' ? '' : ', ${g.state}'}'
          '${g.measurable ? ' · Stand ${goalNum(g.current)}/${goalNum(g.target)} ${g.unit}' : ''}',
      if (g.log.isNotEmpty) '  Zuletzt: ${g.log.take(3).map((n) => n.text).join(' · ')}',
      for (final s in g.steps) '  ${s.done ? '[x]' : '[ ]'} ${s.text}${s.due == null ? '' : ' – ${d(s.due!)}'}${s.overdue(now) ? ' (überfällig)' : ''}',
    ].join('\n');
  }

  String _goalsOverview() {
    if (goals.goals.isEmpty) return 'Noch keine Ziele. Mit aktion neu kann der Nutzer eines anlegen.';
    return [for (final g in goals.goals) _goalText(g)].join('\n\n');
  }

  Goal _findGoal(String goal) {
    final q = goal.toLowerCase().trim();
    final g = (q.isEmpty ? null : goals.goals.where((x) => x.title.toLowerCase().contains(q)).firstOrNull) ??
        (goals.open.length == 1 ? goals.open.first : null);
    if (g == null) throw ToolException('Ziel „$goal“ nicht gefunden. Vorhanden: ${goals.goals.map((x) => x.title).join(', ')}');
    return g;
  }

  Future<String> _noteGoal(String goal, String text, double? value) async {
    final g = _findGoal(goal);
    await goals.note(g, text, value: value);
    notifyListeners();
    return 'Notiert bei „${g.title}“.${g.measurable ? ' Stand: ${goalNum(g.current)} von ${goalNum(g.target)} ${g.unit}.' : ''}'
        '${g.state == 'erreicht' ? ' Ziel erreicht!' : ''}';
  }

  Future<String> _tickGoal(String goal, String step) async {
    final g = _findGoal(goal);
    final st = g.steps.where((x) => !x.done && x.text.toLowerCase().contains(step.toLowerCase())).firstOrNull ?? (step.isEmpty ? g.next : null);
    if (st == null) throw ToolException('Schritt „$step“ nicht gefunden.');
    await goals.toggle(g, st);
    notifyListeners();
    return 'Abgehakt: ${st.text}. ${g.done}/${g.steps.length} erledigt${g.state == 'erreicht' ? ' – Ziel erreicht!' : ''}.';
  }

  /// Belvin arbeitet einen Schritt vor: in einem eigenen Chat recherchieren, vergleichen, entwerfen –
  /// das Ergebnis hängt danach am Schritt (Kurzfassung + Chat).
  Future<void> workOnStep(Goal g, GoalStep s) async {
    newConversation();
    final conv = current!;
    conv.title = '${tr('Ziel')}: ${g.title}';
    s.chatId = conv.id;
    _longWork.add(conv.id);
    await goals.save();
    // Ziel mit Team: die Vorarbeit macht das ganze Team (mit Briefing, Prüfer und Verlauf) statt eines einzelnen Agents
    final team = g.teamId == null ? null : teams.byId(g.teamId!);
    final shownStep = '${tr('Ziel')} „${g.title}“ – ${s.text}';
    final prompt = goalStepPrompt(g, s, DateTime.now());
    final brief = '${s.text}. Ziel: ${g.title}${g.why.isEmpty ? '' : ' (${g.why})'}';
    // 1. Inserate: selbst auf den Portalen suchen. Kriterien stehen oft im Ziel oder in früheren Schritten
    var found = false, triedListings = false, triedJob = false;
    if (wantsListings(s.text)) {
      final all = parseListing(goalSummary(g, DateTime.now()));
      final ask = (parseListing(s.text) ?? all)?.fill(parseListing('${g.title} ${g.why}'))?.fill(all);
      if (ask != null) {
        triedListings = true;
        found = await _quickListings(conv, brief, given: ask, shown: shownStep);
      }
    }
    final hasTeam = team != null && team.members.any((m) => profiles.any((p) => p.id == m.profileId));
    // 2. Passt ein Skill, der im Browser arbeitet (Preise, Reisen, Termine, Belege …), nimmt Belvin ihn
    final skill = found ? null : relevantSkills(skills.enabled, '${s.text} ${g.title}', max: 1).firstOrNull;
    if (hasTeam) {
      final data = found ? '\n\nGerade selbst gefundene Anzeigen (bewerte sie, such nicht nochmal):\n${conv.entries.last.text}' : '';
      await runTeam(team, '$prompt$data', conv: conv, shown: shownStep);
    } else if (!found) {
      final job = skill != null && (skill.job || skill.macro.isNotEmpty);
      triedJob = job;
      final done = job
          ? await _browserWork(conv, brief, skill: skill, why: isEnglish ? 'I am using the skill “${skill.name}” for this.' : 'Dafür nehme ich den Skill „${skill.name}“.')
          : null;
      if (done == null) await send(skill == null || job ? prompt : '$prompt\n\n${skill.brief()}', target: conv, shown: shownStep);
    }
    // 3. Kam nur ein Rat zurück statt eines Ergebnisses: selbst im Browser weitermachen
    if (!found && !triedJob && handsBack(conv.entries.last.text)) await _carryOn(conv, brief, listings: !triedListings);
    final ans = conv.entries.lastWhere((e) => e.role == 'assistant', orElse: () => ChatEntry(role: 'assistant')).text.trim();
    if (ans.isNotEmpty && !isUnfinishedText(ans) && !handsBack(ans) && !ans.startsWith('⚠️') && ans != 'Abgebrochen.') {
      s.note = ans.length > 900 ? '${ans.substring(0, 897)}…' : ans;
      g.log.insert(0, GoalNote('${team != null ? 'Team ${team.name} ${tr('hat vorgearbeitet')}' : tr('Belvin hat vorgearbeitet')}: ${s.text}'));
      await goals.save();
    }
    notifyListeners();
  }

  /// Über das Ziel sprechen: eigener Coaching-Chat, der beim nächsten Mal weitergeht.
  Future<void> discussGoal(Goal g) async {
    final old = g.chatId == null ? null : conversations.where((c) => c.id == g.chatId).firstOrNull;
    if (old != null) {
      selectConversation(old);
      return;
    }
    newConversation();
    final conv = current!;
    conv.title = '${tr('Ziel')}: ${g.title}';
    g.chatId = conv.id;
    await goals.save();
    await send(goalTalkPrompt(g, DateTime.now()), target: conv);
  }

  /// Plan anpassen: erledigte Schritte bleiben, die offenen plant Belvin neu – mit dem, was bisher passiert ist.
  Future<int> replanGoal(Goal g) async {
    if (!canChat) return 0;
    final now = DateTime.now();
    final plan = await automationText(goalReplanPrompt(g, now), maxTokens: 500);
    final fresh = parseGoalSteps(plan, now: now);
    if (fresh.isEmpty) return 0;
    g.steps
      ..removeWhere((x) => !x.done)
      ..addAll(fresh);
    final copy = Goal(title: g.title, due: g.due, steps: fresh);
    spreadDueDates(copy, now: now);
    g.log.insert(0, GoalNote(tr('Plan angepasst')));
    if (g.state == 'erreicht') g.state = 'offen';
    await goals.save();
    notifyListeners();
    return fresh.length;
  }

  /// Kurzfassung der offenen Ziele für den System-Prompt – Belvin hat sie in jedem Gespräch im Blick.
  String goalsPromptBlock() {
    final open = goals.open.take(3).toList();
    if (open.isEmpty) return '';
    return [
      'Ziele des Nutzers (beziehe dich nur darauf, wenn es zur Frage passt):',
      for (final g in open) '- ${g.title}${g.next == null ? '' : ' – nächster Schritt: ${g.next!.text}'}',
    ].join('\n');
  }

  // ------------------------------------------------------------------ Agent-Teams

  /// Teams aus Agent-Profilen (höchstens 8 Mitglieder je Team)
  late final TeamLibrary teams = TeamLibrary(File('${storage.root.path}/teams.json'))..addListener(notifyListeners);

  /// Laufender bzw. letzter Team-Lauf (für die Team-Runde)
  final TeamBoard teamBoard = TeamBoard();
  bool _teamStop = false;
  final List<AgentRunner> _teamRunners = [];

  /// Team speichern; der Chat-Befehl folgt dem Namen und kollidiert nicht mit Skills.
  void saveTeam(AgentTeam t) {
    t.slug = teams.uniqueSlug(t.name, exceptId: t.id, taken: (s) => skills.all.any((k) => k.command == s));
    teams.upsert(t);
    // Umbenannt: Das geplante Standup ruft das Team beim Namen
    final plan = standupPlan(t);
    if (plan != null && plan.text != '/${t.command} standup') {
      plan
        ..text = '/${t.command} standup'
        ..title = 'Standup ${t.name}';
      unawaited(storage.savePrompts(prompts));
    }
  }

  void deleteTeam(AgentTeam t) {
    final plan = standupPlan(t);
    if (plan != null) unawaited(deletePrompt(plan));
    teams.remove(t.id);
  }

  /// Laufendes Team anhalten: Wer gerade arbeitet, macht seinen Teil fertig – der nächste Schritt wartet auf „Weiter“.
  void pauseTeam() {
    final r = teamBoard.run;
    if (r == null || r.phase == TeamPhase.done) return;
    r.paused = true;
    appLog('Team', 'pausiert');
    teamBoard.touch();
    notifyListeners();
  }

  // ---- Laufende Aufgabe anhalten und umlenken (Chat, Begleiten, Team)
  /// Das Team, das gerade im angezeigten Chat arbeitet.
  TeamRun? get teamHere {
    final r = teamBoard.run;
    return r != null && r.phase != TeamPhase.done && r.chatId.isNotEmpty && r.chatId == current?.id ? r : null;
  }

  bool _pilotPaused = false;
  bool get _mainHere => running && runningConvId != null && runningConvId == current?.id;
  bool get canPauseHere => teamHere != null || (_mainHere && (_pilotRunning || (_runner?.isActive ?? false)));
  bool get pausedHere => teamHere?.paused ?? (_mainHere && (_pilotRunning ? _pilotPaused : (_runner?.isPaused ?? false)));

  void pauseHere() {
    if (teamHere != null) return pauseTeam();
    if (!canPauseHere) return;
    _pilotRunning ? _pilotPaused = true : _runner?.pause();
    appLog('Agent', 'angehalten');
    notifyListeners();
  }

  void resumeHere() {
    if (teamHere != null) return resumeTeam();
    _pilotPaused = false;
    _runner?.resume();
    appLog('Agent', 'arbeitet weiter');
    notifyListeners();
  }

  /// Neue Vorgabe ans laufende Team: Wer gerade arbeitet, bekommt sie sofort, alle danach mit ihrem Auftrag.
  void _steerTeam(TeamRun run, Conversation conv, String text) {
    run.notes.add(text);
    for (final r in _teamRunners) {
      r.addNote(text);
    }
    final i = conv.entries.lastIndexWhere((e) => e.role == 'assistant');
    conv.entries.insert(i < 0 ? conv.entries.length : i, ChatEntry(role: 'user', text: text));
    appLog('Team', 'Neue Vorgabe während der Arbeit: $text');
    if (run.paused) {
      resumeTeam();
    } else {
      teamBoard.touch();
      notifyListeners();
    }
  }

  void resumeTeam() {
    final r = teamBoard.run;
    if (r == null) return;
    r.paused = false;
    appLog('Team', 'läuft weiter');
    teamBoard.touch();
    notifyListeners();
  }

  /// Leitung klonen: Eine eigene Kopie übernimmt, das Original bleibt, wie es ist. Aus Belvin wird ein eigener Agent mit
  /// einer Anleitung zum Leiten, den du ganz nach Wunsch ändern kannst.
  Future<AgentProfile> cloneLead(AgentTeam team) async {
    final p = profiles.where((p) => p.id == team.leadId).firstOrNull;
    final AgentProfile copy;
    if (p != null) {
      copy = await duplicateProfile(p);
    } else {
      copy = AgentProfile(
        id: newId(),
        name: isEnglish ? 'Lead ${team.name}' : 'Leitung ${team.name}',
        systemPrompt: isEnglish
            ? 'You lead a team. Give every member a small part of the task that fits their role, never the whole task. Combine the contributions into one answer with the recommendation first. If contributions contradict each other, decide and give the reason.'
            : 'Du leitest ein Team. Gib jedem Mitglied einen kleinen Teil des Auftrags, der zu seiner Rolle passt, nie den ganzen. Füge die Beiträge zu einer Antwort zusammen, die Empfehlung zuerst. Widersprechen sich Beiträge, entscheide dich und nenne den Grund.',
      );
      await saveProfile(copy);
    }
    team.leadId = copy.id;
    saveTeam(team);
    return copy;
  }

  /// Team klonen: gleiche Mitglieder, Zuständigkeiten, Rechte und Leitung unter neuem Namen.
  AgentTeam cloneTeam(AgentTeam t) {
    var name = '${t.name} (${isEnglish ? 'copy' : 'Kopie'})';
    for (var i = 2; teams.teams.any((x) => x.name == name); i++) {
      name = '${t.name} (${isEnglish ? 'copy' : 'Kopie'} $i)';
    }
    final copy = t.clone(newId(), name);
    saveTeam(copy);
    return copy;
  }

  /// Skills, die man einer Rolle fest zuteilen kann: Anleitungen (keine Abläufe und keine Browser-Aufträge).
  List<Skill> get roleSkills => [for (final s in skills.enabled) if (!s.runsFlow && !s.job && s.macro.isEmpty) s]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// Rolle als eigenen Skill speichern – dann gibt es sie auch ohne Team im Chat (/befehl).
  Skill saveRoleAsSkill(TeamMember m) {
    final p = profiles.firstWhere((x) => x.id == m.profileId);
    final name = teamShownName(p.name);
    const base = ['web_search', 'web_fetch', 'knowledge_search', 'calculator'];
    final s = Skill(
      id: 'u-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      slug: skills.uniqueSlug(name),
      when: teamDuty(m),
      instructions: '${p.systemPrompt.trim()}${teamChecklist(m.checks)}',
      tools: p.useTools ? {...(p.tools ?? base), ...TeamRight.toolsFor(m.can)}.toList() : null,
    );
    skills.upsert(s);
    appLog('Skills', 'Rolle „$name“ als Skill gespeichert: /${s.command}');
    return s;
  }

  /// Zuständigkeit eines Mitglieds: die eigene Zeile, sonst aus dem System-Prompt seines Profils abgeleitet.
  String teamDuty(TeamMember m) {
    if (m.duty.trim().isNotEmpty) return m.duty.trim();
    final p = profiles.where((x) => x.id == m.profileId).firstOrNull;
    return p == null ? '' : dutyFromPrompt(p.systemPrompt);
  }

  Future<bool> _quickTeam(Conversation conv, String input, void Function(String, bool)? onAnswer) async {
    final c = teamCommandOf(input);
    // „Starte das Standup“ geht auch ohne Befehl
    final wish = standupWish(c == null ? input : c.$2);
    final team = c != null ? teams.byCommand(c.$1) : (wish == null ? null : standupTeam(wish.team));
    if (team == null) return false;
    if (wish != null && team.members.isNotEmpty) {
      await runStandup(team, topic: wish.topic, conv: conv, shown: input.trim(), onAnswer: onAnswer);
      return true;
    }
    if (c == null) return false;
    await runTeam(team, c.$2, conv: conv, shown: input.trim(), onAnswer: onAnswer);
    return true;
  }

  // ------------------------------------------------------------------- Standup

  /// Welches Team gemeint ist: beim Namen genannt, sonst das mit Ziel, sonst das zuletzt beschäftigte.
  AgentTeam? standupTeam([String name = '']) {
    final all = [for (final t in teams.teams) if (t.members.isNotEmpty) t];
    final q = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9äöüß]+'), ' ').trim();
    if (q.isNotEmpty) {
      final hit = all.where((t) {
        final n = t.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9äöüß]+'), ' ').trim();
        return n == q || n.contains(q) || q.contains(n);
      }).firstOrNull;
      if (hit != null) return hit;
    }
    DateTime at(AgentTeam t) => t.lastRun ?? DateTime(2000);
    all.sort((a, b) => a.goal.isSet != b.goal.isSet ? (a.goal.isSet ? -1 : 1) : at(b).compareTo(at(a)));
    return all.firstOrNull;
  }

  /// Berichte vorbereiten: ohne Stimme als Bericht, mit Stimme hört das Gespräch auf [onRun].
  Future<void> runStandup(AgentTeam team, {String topic = '', bool voice = false, Conversation? conv, String? shown, void Function(String, bool)? onAnswer, void Function(TeamRun run)? onRun}) {
    final now = DateTime.now();
    final s = Standup(topic: topic.trim(), goal: team.goal.what.trim(), voice: voice);
    return runTeam(team, standupTitle(s, fallback: 'Standup ${now.day}.${now.month}.'), conv: conv, shown: shown ?? '/${team.command} standup${topic.trim().isEmpty ? '' : ' ${isEnglish ? 'about' : 'zum Thema'} ${topic.trim()}'}', onAnswer: onAnswer, standup: s, onRun: onRun);
  }

  /// Stand eines Standups festhalten (Mitschrift, Beschlüsse, gelesen) und abgleichen.
  void keepStandup(AgentTeam team, TeamRun run) {
    final s = run.standup;
    // während noch vorbereitet wird, speichert der Lauf am Ende selbst
    if (s == null || run.phase != TeamPhase.done) return;
    run.result = standupText(s, (id) => agentFaces[id]?.name ?? '');
    final i = team.history.indexWhere((h) => h['id'] == run.id);
    i < 0 ? team.addRun(run.toJson()) : team.history[i] = run.toJson();
    teams.upsert(team);
    _syncInboxSoon();
    notifyListeners();
  }

  /// Zwischenfrage an ein Mitglied. In der Cloud sofort; am Gerät, sobald das Modell frei ist.
  Future<String> askStandup(AgentTeam team, TeamRun run, String profileId, String question) async {
    final p = profiles.where((x) => x.id == profileId).firstOrNull;
    final rep = run.standup?.reports[profileId];
    final system = '${p?.systemPrompt.trim() ?? ''}\n\n${teamToday(DateTime.now(), english: isEnglish)}'.trim();
    final user = standupAskPrompt(question, report: rep?.text ?? '', goal: team.goal.brief, before: standupBefore(team, profileId, max: 1800));
    final chat = conversations.where((c) => c.id == run.chatId).firstOrNull;
    final remote = _standupProvider(chat);
    if (remote != null) {
      final b = await remoteBackend(remote);
      try {
        return shortSpoken(await _teamAskOnce(b, system, user, maxTokens: 300));
      } finally {
        b.close();
      }
    }
    return _exclusive('standup-${run.id}', () async {
      if (!await _ensureEngine()) throw StateError(isEnglish ? 'No model loaded.' : 'Kein Modell geladen.');
      return shortSpoken(await _teamAskOnce(engine!, system, user, maxTokens: 300));
    });
  }

  /// Wo das Team rechnet (wie in [runTeam]); null = am Gerät
  ProviderConfig? _standupProvider(Conversation? c) {
    final sm = settings.subtaskModel;
    if (sm.startsWith('p:')) return providerById(sm.substring(2)) ?? cloudProvider;
    final mode = sm.isEmpty ? (c?.routing ?? settings.routing) : sm;
    return switch (mode) {
      'cloud' => cloudProvider,
      'onprem' => onPremProvider,
      _ => c != null && mode.startsWith('hybrid') && deviceOnline && !c.private ? _teamTarget(escalationProvider(c)) : null,
    };
  }

  /// Rechnet das Team woanders, bereiten alle gleichzeitig vor
  bool get standupParallel => _standupProvider(null) != null || settings.routing.startsWith('hybrid');

  /// Was du mitnimmst: Aufträge laufen als ein Team-Lauf mit fester Aufteilung, deine Todos kommen in den Zeitlauf.
  Future<void> startStandupItems(AgentTeam team, TeamRun run, {void Function(TeamRun run)? onRun}) async {
    final s = run.standup;
    if (s == null) return;
    for (final (i, t) in s.todos.indexed) {
      if (!t.on || t.started) continue;
      t.started = true;
      await notifier.addTodo('standup-${run.id}-$i', t.text, '${tr('aus')} „${team.name}“', target: run.chatId);
    }
    final go = [for (final o in s.orders) if (o.on && !o.started && team.members.any((m) => m.profileId == o.who)) o];
    for (final o in go) {
      o.started = true;
    }
    keepStandup(team, run);
    if (go.isEmpty) return;
    final given = <String, String>{};
    for (final o in go) {
      given[o.who] = [if (given[o.who] != null) given[o.who]!, o.text].join('\n');
    }
    final task = [if (team.goal.isSet) '${isEnglish ? 'Goal' : 'Ziel'}: ${team.goal.what.trim()}', '${isEnglish ? 'From the standup' : 'Aus dem Standup'}:', for (final o in go) '- ${o.text}'].join('\n');
    await runTeam(team, task, given: given, onRun: onRun);
  }

  static String _standupPlan(String teamId) => 'standup-$teamId';
  SavedPrompt? standupPlan(AgentTeam team) => prompts.where((p) => p.id == _standupPlan(team.id)).firstOrNull;

  /// Feste Zeit, als stiller Bericht. kind off = nur auf Zuruf.
  Future<void> setStandupPlan(AgentTeam team, {required ScheduleKind kind, int hour = 8, int minute = 30, int weekday = DateTime.monday}) async {
    final old = standupPlan(team);
    if (kind == ScheduleKind.off) {
      if (old != null) await deletePrompt(old);
      return;
    }
    await savePrompt(SavedPrompt(
      id: _standupPlan(team.id),
      title: 'Standup ${team.name}',
      text: '/${team.command} standup',
      schedule: kind,
      hour: hour,
      minute: minute,
      weekday: weekday,
      allowInternet: true,
      // das Team meldet sich selbst, wenn die Berichte da sind
      notify: false,
    ));
  }

  /// Auf der Startseite: das letzte stille Standup von heute, solange du es nicht gelesen hast
  (AgentTeam, TeamRun)? get openStandup {
    final now = DateTime.now();
    for (final t in teams.teams) {
      final h = t.history.where((h) => h['standup'] is Map).firstOrNull;
      if (h == null) continue;
      final r = TeamRun.fromJson(t.id, h)!;
      final at = r.finished ?? r.started;
      if (r.end == TeamEnd.ok && !r.standup!.seen && !r.standup!.voice && at.year == now.year && at.month == now.month && at.day == now.day) return (t, r);
    }
    return null;
  }

  /// Mit Stimme: „Starte das Standup“ im Gespräch öffnet das Standup (Team, Thema)
  final standupRequest = ValueNotifier<(String teamId, String topic)?>(null);

  /// Für ein Gespräch: einen Satz in der Stimme dieses Agents sprechen. [onSentence] = welcher Teil gerade zu hören ist.
  Future<void> sayAs(AgentFace? f, String text, {void Function(String sentence)? onSentence}) async {
    _asVoice = f?.voice;
    voice.output.onSentence = onSentence;
    try {
      await speakText(text);
    } finally {
      _asVoice = null;
      voice.output.onSentence = null;
    }
  }

  /// Hat jeder Agent eine eigene Stimme? (nur mit Pocket TTS)
  bool get agentVoices => (settings.ttsVoiceId ?? '').startsWith('pocket') && ttsVoicePath != null;

  /// Ein Team erledigt einen Auftrag: Leitung verteilt → Mitglieder arbeiten (jedes mit seinem Profil) →
  /// Leitung fügt zusammen → Prüfer ohne Vorwissen liest → ggf. einmal nachbessern.
  /// Mitglieder dürfen nachschlagen (Web, Wissen, Kalender lesen), aber nichts senden, ändern oder kaufen.
  /// [basedOn]: ein früherer Lauf aus dem Verlauf – der Auftrag läuft dann als neue, damit verknüpfte Version;
  /// die Leitung bekommt das Ergebnis der vorigen Version mit.
  Future<void> runTeam(AgentTeam team, String task,
      {Conversation? conv, String? shown, void Function(String, bool)? onAnswer, Map<String, dynamic>? basedOn, Standup? standup, Map<String, String>? given, void Function(TeamRun run)? onRun}) async {
    if (conv == null) {
      newConversation();
      conv = current!;
    }
    final c = conv;
    final sw = Stopwatch()..start();
    final answer = ChatEntry(role: 'assistant', text: '', skill: 'Team ${team.name}');
    TeamRun? running0;
    // Was die Mitglieder wirklich nachgeschlagen haben – dagegen werden die Angaben im Ergebnis geprüft
    final proof = <String>[];
    c.entries
      ..add(ChatEntry(role: 'user', text: shown ?? '/${team.command} $task'))
      ..add(answer);
    if (c.title == 'Neuer Chat') {
      final plain = task.replaceAll(RegExp(r'[*_#`]{2,}|^#+\s*'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
      c.title = 'Team ${team.name}: ${plain.length > 40 ? '${plain.substring(0, 40)}…' : plain}';
    }
    Future<void> finish(String text) async {
      answer.text = text;
      if (!_teamStop && answer.error == null && standup == null) {
        final claims = openClaims(text, proof.join('\n'), said: '$task\n${team.briefing}', now: DateTime.now());
        final loose = [for (final f in claims) if (!f.confirmed) f.text];
        if (claims.isNotEmpty) {
          answer.facts = proof.isEmpty ? {'state': 'memory'} : loose.isEmpty ? {'state': 'ok', 'n': claims.length} : {'state': 'open', 'open': loose.take(8).toList()};
          appLog('Fakten', 'Team ${team.name}: ${claims.length} Angaben geprüft, ${loose.length} nicht belegt${loose.isEmpty ? '' : ': ${loose.join(' | ')}'}');
        }
        await _truthGate(null, c, task, answer, extra: [...proof, for (final e in answer.steps) '${e.thought ?? ''}\n${e.observation ?? ''}'].join('\n'));
      }
      text = answer.text;
      answer.durationMs = sw.elapsedMilliseconds;
      if (running0 != null) answer.team = {'id': team.id, 'run': running0!.id, 'data': running0!.toChatJson()};
      statusMessage = null;
      c.updated = DateTime.now();
      if (identical(c, current)) c.seen = c.updated;
      await storage.saveConversation(c);
      teamBoard.touch();
      notifyListeners();
      onAnswer?.call(text, true);
    }

    /// Fertig, gestoppt oder abgebrochen: Mitteilung (auch als Push, wenn die App nicht vorn ist)
    Future<void> tell(TeamRun run) async {
      final what = run.version > 1 ? ' (v${run.version})' : '';
      final title = switch (run.end) {
        TeamEnd.ok => isEnglish ? 'Team ${team.name} is done$what' : 'Team ${team.name} ist fertig$what',
        TeamEnd.stopped => isEnglish ? 'Team ${team.name} was stopped$what' : 'Team ${team.name} wurde gestoppt$what',
        TeamEnd.failed => isEnglish ? 'Team ${team.name} aborted$what' : 'Team ${team.name} hat abgebrochen$what',
      };
      // mit Stimme bist du dabei – kein Hinweis auf das, was du gerade hörst
      if (standup != null && standup.voice && run.end == TeamEnd.ok) return;
      final body = run.end == TeamEnd.ok && standup != null
          ? standupSummary(standup)
          : run.end == TeamEnd.ok
          ? (run.task.length > 120 ? '${run.task.substring(0, 120)}…' : run.task)
          : '${isEnglish ? 'Why' : 'Warum'}: ${run.reason}';
      await notifyUser(run.end == TeamEnd.ok ? NotifyKind.ergebnis : NotifyKind.warnung, title, body, target: c.id, source: 'team:${team.id}');
    }

    final members = [for (final m in team.members) if (profiles.any((p) => p.id == m.profileId)) m];
    AgentProfile profileOf(TeamMember m) => profiles.firstWhere((p) => p.id == m.profileId);
    if (task.trim().isEmpty) {
      return finish(isEnglish
          ? 'What should team “${team.name}” do? Write the task after the command: `/${team.command} <task>`'
          : 'Was soll das Team „${team.name}“ tun? Schreib den Auftrag hinter den Befehl: `/${team.command} <Auftrag>`');
    }
    if (members.isEmpty) {
      return finish(isEnglish
          ? 'Team “${team.name}” has no members yet. Tap “Agent” above the input › Teams to add agent profiles.'
          : 'Das Team „${team.name}“ hat noch keine Mitglieder. Tippe über der Eingabe auf „Agent“ › Teams und füge Agent-Profile hinzu.');
    }
    // Leitung: ein gewähltes Agent-Profil (sein System-Prompt gilt beim Verteilen, Zusammenfügen, Nachbessern) – sonst Belvin
    final leadProfile = profiles.where((p) => p.id == team.leadId).firstOrNull;
    // Alle im Team kennen das heutige Datum – sonst gilt dem Modell der Stand seines Trainings als „aktuell“
    final leadSystem = '${leadProfile == null ? '' : '${leadProfile.systemPrompt.trim()}\n\n'}${team.leadNote.trim().isEmpty ? '' : 'SO LEITEST DU DIESES TEAM:\n${team.leadNote.trim()}\n\n'}${teamToday(DateTime.now(), english: isEnglish)}';
    final run = TeamRun(team.id, task, [for (final m in members) TeamSeat(m.profileId, teamShownName(profileOf(m).name), skill: team.usesAsSkill(m))])
      ..device = sync.config.deviceName
      ..chatId = c.id
      ..way = team.way
      ..land = isOfficialTopic('$task ${team.briefing}') ? countryRule(countryFor(task, homeCountry)) : ''
      ..standup = standup
      ..lead = leadProfile == null ? '' : teamShownName(leadProfile.name);
    running0 = run;
    onRun?.call(run);
    answer.team = {'id': team.id, 'run': run.id};
    // Neue Version eines früheren Auftrags: gleiche Wurzel, Nummer zählt hoch
    var leadTask = task;
    if (basedOn != null) {
      final root = '${basedOn['root'] ?? basedOn['id'] ?? ''}';
      final chain = team.versionsOf(root);
      run
        ..rootId = root
        ..parentId = '${basedOn['id'] ?? ''}'
        ..version = (chain.isEmpty ? ((basedOn['v'] as num?)?.toInt() ?? 1) : ((chain.last['v'] as num?)?.toInt() ?? 1)) + 1;
      leadTask = '$task${teamVersionContext(run.version, '${basedOn['result'] ?? ''}', previousEnd: TeamEnd.of(basedOn['end']))}${teamOpenPoints(basedOn)}';
    }
    teamBoard.show(run);
    // Im Hintergrund weiterlaufen (am Handy als Vordergrunddienst) – am Ende gibt es eine Mitteilung
    final bgKey = 'team-${run.id}';
    unawaited(BackgroundWork.begin(bgKey, isEnglish ? 'Team ${team.name} is working …' : 'Team ${team.name} arbeitet …'));
    /// Sichere Stelle zwischen zwei Schritten: bei „Pause“ hier warten, bei „Stopp“ hier aussteigen.
    Future<void> gate() async {
      if (run.paused) {
        statusMessage = isEnglish ? 'Team ${team.name}: paused' : 'Team ${team.name}: pausiert';
        teamBoard.touch();
        notifyListeners();
        while (run.paused && !_teamStop) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
      }
      if (_teamStop) throw const _TeamStopped();
    }

    // Lauf am Team festhalten und gleich abgleichen: Team-Karte und Ergebnis stimmen dann auf allen Geräten
    void keep() {
      team.addRun(run.toJson());
      teams.upsert(team);
      _syncInboxSoon();
    }

    // Briefing (deine Eckdaten) und gewünschtes Ergebnis des Teams gelten für Leitung, Mitglieder und Prüfer
    var frame = teamFrame(team.briefing, team.outcome);
    _teamStop = false;
    var stepNo = 0;
    void log(String thought, String observation, {bool error = false}) {
      answer.steps.add(StepLog(step: ++stepNo, thought: thought, observation: observation, isError: error));
    }

    void phase(TeamPhase p, String status) {
      run.phase = p;
      statusMessage = status;
      teamBoard.touch();
      notifyListeners();
    }

    // Wer rechnet: wie bei Teilaufgaben – Cloud/eigener Server, sonst das Gerät.
    // Hybrid: Ein Team ist genau die schwere Aufgabe, für die Hybrid weitergibt – es rechnet am Hybrid-Ziel (Cloud oder
    // eigener Server), nicht acht Mal nacheinander am Gerät. Ohne Netz bleibt es am Gerät.
    final sm = settings.subtaskModel;
    final mode = sm.isEmpty ? (c.routing ?? settings.routing) : sm;
    final remote = sm.startsWith('p:')
        ? (providerById(sm.substring(2)) ?? cloudProvider)
        : switch (mode) {
            'cloud' => cloudProvider,
            'onprem' => onPremProvider,
            _ => mode.startsWith('hybrid') && deviceOnline && !c.private ? _teamTarget(escalationProvider(c)) : null,
          };
    const allowed = {'web_search', 'web_fetch', 'site_search', 'weather', 'news', 'knowledge_search', 'search_history', 'wissensnetz', 'calendar_list', 'calculator', 'datetime'};
    // Entwürfe (Mail, WhatsApp) landen wie im Chat als „Freigeben“ an der Antwort, erstellte Dateien ebenso
    // Internet: einmal am Anfang klären, nicht mitten im Lauf fragen. Ein Agent, dessen Profil das Internet erlaubt,
    // braucht keine Rückfrage; sonst gilt die Freigabe des Chats oder eine Frage vor dem Start.
    bool webCapable(TeamMember m) => profileOf(m).useTools && profileOf(m).internet != false;
    var teamNet = c.internetAllowed;
    if (!teamNet && !c.internetOff && deviceOnline && members.any((m) => webCapable(m) && profileOf(m).internet != true)) {
      teamNet = await _requestNetwork(c, isEnglish ? 'Team ${team.name} may look things up on the web' : 'Team ${team.name} darf im Web nachschlagen');
      if (!teamNet) appLog('Team', '${team.name}: Internet nicht freigegeben – Mitglieder ohne eigene Freigabe arbeiten ohne Websuche');
    }
    ToolContext ctxFor(bool ownNet) => ToolContext(
      requestNetwork: (purpose) async => !c.internetOff && (ownNet || teamNet || c.internetAllowed || alwaysAllowed(purpose)),
      propose: (a) {
        answer.actions.add(a);
        notifyListeners();
      },
      onArtifact: (a) {
        c.artifacts.removeWhere((x) => x['content'] == a.content && x['kind'] == a.kind);
        c.artifacts.add(a.toJson());
        if (const {'pdf', 'pptx', 'docx', 'xlsx', 'image', 'file'}.contains(a.kind) && !answer.files.contains(a.content)) answer.files.add(a.content);
        notifyListeners();
      },
    )
      ..userRequest = task
      ..country = homeCountry;

    // [hub]: Die Rolle läuft als Skill der Leitung – gleiches Gespräch, gleiche Leitung, dazu die Anleitung und nur die
    // Werkzeuge dieser Rolle. [m] null = die Leitung arbeitet ganz ohne Rolle.
    Future<String> memberWork(AgentBackend eng, TeamMember? m, String sub, {List<ChatMessage>? hub, TeamSeat? seat}) async {
      final p = m == null
          ? (leadProfile ?? profiles.where((x) => x.id == 'assistant').firstOrNull ?? activeProfile) // Belvin selbst, nicht der Agent des offenen Chats
          : profileOf(m);
      final can = m?.can ?? const <String>[];
      final duty = m == null ? '' : teamDuty(m);
      final ctx = ctxFor(p.internet == true);
      // freigeschaltete Rechte dieses Mitglieds (Senden = Entwurf mit Freigabe; Kaufen gibt es im Team nicht)
      final may = TeamRight.toolsFor(can);
      // fest zugeteilter Skill zuerst, sonst wählt Belvin passende selbst
      final fixed = (m?.skillId ?? '').isEmpty ? null : skills.enabled.where((s) => s.id == m!.skillId).firstOrNull;
      final fits = [if (fixed != null) fixed, if (p.useTools && fixed == null) ...relevantSkills(skills.enabled, '$sub $duty'.replaceAll(RegExp(r'\b(agent\w*|team\w*|rolle\w*|definition\w*|lead)\b', caseSensitive: false), ' '), max: 2)];
      final canBrowse = !headless && deviceOnline && (remote == null || team.chain || hub != null);
      final own = !p.useTools
          ? const <AgentTool>[]
          : [
              for (final t in tools)
                if ((allowed.contains(t.name) || may.contains(t.name)) &&
                    settings.enabledTools.contains(t.name) &&
                    _toolAvailableHere(t) &&
                    (t.name != 'knowledge_search' || !knowledge.isEmpty) &&
                    // Das Wissensnetz kennt nur deine Projekte – bei anderen Themen verbrauchten Mitglieder damit Minuten
                    (t.name != 'wissensnetz' || teamNeedsGraph('$task ${team.briefing} $duty')) &&
                    (p.tools == null || p.tools!.contains(t.name)) &&
                    (p.internet != false || !t.requiresNetwork))
                  t,
              // Webseiten selbst öffnen und durchsuchen (nur lesen: Absenden und Ausfüllen bleiben gesperrt). Es gibt nur
              // einen Browser – arbeiten die Mitglieder gleichzeitig, bleibt er weg.
              if (canBrowse && p.internet != false && settings.enabledTools.contains('browser') && (p.tools == null || p.tools!.contains('browser')))
                _teamBrowser,
              if (canBrowse && p.internet != false && settings.enabledTools.contains('inserate') && parseListing('$sub $task') != null)
                for (final t in tools) if (t is ListingTool) t,
              if (fits.isNotEmpty) SkillLoadTool(skills, only: fits),
            ];
      if (fits.isNotEmpty) appLog('Team', '${teamShownName(p.name)}: arbeitet mit Skill „${fits.first.name}“');
      if (fits.isNotEmpty) seat?.used.add(fits.first.name);
      final rights = p.useTools ? TeamRight.describe(can) : '';
      final how = fixed == null ? skillForMember(fits) : '${TeamRun.cut(fixed.brief(), remote == null ? 3500 : 9000)}\n\n';
      final brief = '$how${hub == null ? teamMemberBrief(team.name, teamShownName(p.name), duty, rights: rights) : teamRoleSkill(m == null ? team.name : teamShownName(p.name), duty, m == null ? '' : p.systemPrompt, rights: rights)}'
          '${teamChecklist(m?.checks ?? const [])}${teamBriefing(team.briefing)}';
      final base = hub == null ? p.systemPrompt.trim() : (leadProfile?.systemPrompt.trim() ?? '');
      final canLookUp = own.any((t) => t.name == 'web_search' || t.name == 'news');
      final today = teamToday(DateTime.now(), canLookUp: canLookUp, english: isEnglish);
      if (own.isEmpty) return _teamAsk(eng, '$base\n\n$brief\n\n$today'.trim(), sub, temperature: p.temperature, history: hub ?? const [], maxTokens: hub == null ? 900 : 1400);
      final r = _makeRunner(eng, '$base\n\n${agentIdentity(online: deviceOnline)}\n\n$brief\n\n$today'.trim(), tools: own, conv: c, interactive: can.isNotEmpty);
      _teamRunners.add(r);
      var out = '';
      try {
        await for (final ev in r.run(history: hub ?? const [], userInput: '$sub${run.extraText}', context: ctx)) {
          if (ev is FinalAnswer) out = ev.text;
          // im Log nachvollziehbar, ob ein Mitglied wirklich nachgeschlagen hat und ob es geklappt hat
          if (ev is ToolResult) {
            if (!ev.isError && !isRepeatNotice(ev.output)) proof.add(ev.output);
            if (!ev.isError && !isRepeatNotice(ev.output) && seat != null) {
              final title = own.where((t) => t.name == ev.tool).firstOrNull?.title ?? ev.tool;
              seat.tools[title] = (seat.tools[title] ?? 0) + 1;
              teamBoard.touch();
            }
            appLog('Team', '${teamShownName(p.name)}: ${ev.tool} ${isRepeatNotice(ev.output) ? '– schon abgefragt, nicht wiederholt' : ev.isError ? '– Fehler: ${TeamRun.cut(ev.output, 160)}' : 'ok (${ev.output.length} Zeichen)'}', error: ev.isError && !isRepeatNotice(ev.output));
          }
        }
      } finally {
        _teamRunners.remove(r);
      }
      out = cleanModelText(out).trim();
      // Kein Ergebnis aus dem Agent-Lauf (Schrittlimit, nur Tool-Fehler): ein Mitglied liefert trotzdem – direkt als Text, ohne Werkzeuge
      if (out.isEmpty && !_teamStop) {
        appLog('Team', '${teamShownName(p.name)}: Agent-Lauf ohne Ergebnis – zweiter Versuch als direkte Antwort', error: true);
        out = await _teamAsk(eng, '$base\n\n$brief\n\n${teamToday(DateTime.now(), english: isEnglish)}',
            '$sub\n\n${isEnglish ? 'Answer directly as plain text (Markdown allowed), not as JSON.' : 'Antworte direkt als Text (Markdown erlaubt), nicht als JSON.'}',
            temperature: p.temperature, history: hub ?? const []);
      }
      return out;
    }

    await _exclusive(c.id, () async {
      AgentBackend? lead;
      try {
        if (remote != null) {
          lead = await remoteBackend(remote);
        } else {
          if (!await _ensureEngine()) throw StateError(isEnglish ? 'No model loaded.' : 'Kein Modell geladen.');
          lead = engine!;
        }
        final eng = lead;
        await gate();
        run.place = remote == null ? (isEnglish ? 'on this device' : 'am Gerät') : remote.name;
        appLog('Team', '${team.name}: rechnet ${remote == null ? 'am Gerät' : 'bei ${remote.name}'} (Modellwahl: $mode${sm.isEmpty ? '' : ', Teilaufgaben: $sm'}), ${team.chain ? 'aufeinander aufbauend' : 'jedes für sich'}');
        // 0. Bestandsaufnahme: die genannten Seiten und den Markt nachlesen, bevor jemand Vorschläge macht
        final maySearch = deviceOnline && !c.internetOff && (teamNet || c.internetAllowed || members.any((m) => profileOf(m).internet == true));
        final said = '$task\n${team.briefing}';
        final short = _shortAsk(remote);
        final room = _teamRoom(eng, short);
        final partsMax = short ? 1700 : (eng.contextSize * 1.4).round().clamp(5000, 60000);
        final plainFrame = frame; // ohne Bestandsaufnahme (für Anfragen, in die sie nicht mehr passt)
        _teamLinks.clear();
        var ground = const <TeamSource>[];
        if (maySearch && standup == null && given == null) {
          phase(TeamPhase.look, isEnglish ? 'Team ${team.name}: checking what already exists …' : 'Team ${team.name}: sieht nach, was es schon gibt …');
          final sites = namedSites(said);
          final queries = parseLook(await _teamAsk(eng, '', teamLookPrompt(task, team.briefing, DateTime.now()), maxTokens: 160, temperature: 0.1));
          await gate();
          ground = await _teamLook(sites, queries, gate: gate);
          if (ground.isNotEmpty) {
            frame += teamGroundText(ground, maxChars: room);
            proof.add(sourcesText(ground, maxChars: 40000));
            run.sources = [for (final g in ground) [g.title, g.url]];
            log(isEnglish ? 'What already exists' : 'Bestandsaufnahme: was es schon gibt', sourcesText(ground, maxChars: 6000));
          } else if (sites.isNotEmpty || queries.isNotEmpty) {
            log(isEnglish ? 'What already exists' : 'Bestandsaufnahme: was es schon gibt', isEnglish ? 'Nothing readable found.' : 'Nichts Lesbares gefunden.', error: true);
          }
        }
        // 1. Leitung verteilt (ein Mitglied: der ganze Auftrag geht an es)
        final onDemand = team.way != TeamWay.agents && standup == null && given == null; // Rollen nur, wenn der Auftrag sie braucht
        appLog('Team', '${team.name}: Arbeitsweise „${team.way.label}“${team.way == TeamWay.mixed ? ' (${run.seats.where((s) => s.skill).length} Skills, ${run.seats.where((s) => !s.skill).length} Agenten)' : ''}');
        phase(TeamPhase.plan, onDemand
            ? (isEnglish ? 'Team ${team.name}: choosing roles …' : 'Team ${team.name}: Leitung wählt die Rollen …')
            : (isEnglish ? 'Team ${team.name}: assigning …' : 'Team ${team.name}: Leitung verteilt …'));
        var plan = <String, String>{};
        final fullTask = <String, String>{}; // was das Mitglied wirklich bekommt, wenn die Anzeige nur eine Kurzform ist
        if (standup != null) {
          // Standup: niemand wird verteilt, jeder berichtet aus seiner Rolle
          for (var i = 0; i < members.length; i++) {
            final s = run.seats[i];
            plan[s.name] = isEnglish ? 'Report for the standup' : 'Bericht fürs Standup';
            fullTask[s.name] = standupTask(team.goal, topic: standup.topic, role: teamRoleName(s.name), before: standupBefore(team, s.profileId, nameOf: (id) => agentFaces[id]?.name ?? ''));
          }
        } else if (given != null) {
          // schon im Standup vergeben: wer was macht, steht fest
          plan = {for (final s in run.seats) if (given[s.profileId] case final t?) s.name: t};
        } else if (members.length == 1) {
          plan = {run.seats.first.name: task};
        } else if (onDemand) {
          final rights = {for (final m in members) if (profileOf(m).useTools) teamShownName(profileOf(m).name): TeamRight.describe(m.can)};
          final raw = await _teamAsk(eng, leadSystem,
              teamHubPrompt(team.name, [for (var i = 0; i < members.length; i++) (run.seats[i].name, teamDuty(members[i]), run.seats[i].skill)], '$leadTask$frame', rights: rights),
              maxTokens: 1000, temperature: 0.2);
          final decided = teamPlanReason(raw);
          final reply = decided.plan;
          run.why = decided.why;
          if (!teamNeedsNoRole(reply)) {
            plan = parseTeamPlan(reply, [for (final s in run.seats) s.name]);
            if (plan.isEmpty) {
              appLog('Team', '${team.name}: Auswahl der Leitung nicht lesbar – nehme die Rollen, die zum Auftrag passen. Antwort: ${TeamRun.cut(reply.replaceAll('\n', ' ⏎ '), 500)}', error: true);
              for (final i in teamRolesFor(task, [for (var i = 0; i < members.length; i++) (run.seats[i].name, teamDuty(members[i]))])) {
                final f = teamFallbackTask(task, run.seats[i].name, teamDuty(members[i]));
                plan[run.seats[i].name] = f.$1;
                fullTask[run.seats[i].name] = f.$2;
              }
            }
          }
        } else {
          final reply = await _teamAsk(
              eng,
              leadSystem,
              teamPlanPrompt(team.name, [for (final m in members) (teamShownName(profileOf(m).name), teamDuty(m))], '$leadTask$frame',
                  rights: {for (final m in members) if (profileOf(m).useTools) teamShownName(profileOf(m).name): TeamRight.describe(m.can)}),
              maxTokens: math.max(1400, 300 + 260 * members.length), temperature: 0.2);
          plan = parseTeamPlan(reply, [for (final s in run.seats) s.name]);
          // Wen die Leitung ausgelassen hat (oder dessen Zeile nicht lesbar war): einmal gezielt nachfordern. Sonst
          // bekäme jeder davon den ganzen Auftrag, und alle arbeiteten an demselben.
          for (var again = 0; again < 2; again++) {
            final open = [for (var i = 0; i < members.length; i++) if ((plan[run.seats[i].name] ?? '').trim().isEmpty) i];
            if (open.isEmpty) break;
            appLog('Team', '${team.name}: ${open.length} von ${members.length} ohne lesbaren Teilauftrag – Leitung verteilt nach. Antwort: ${TeamRun.cut(reply.replaceAll('\n', ' ⏎ '), 500)}');
            final more = await _teamAsk(eng, '', teamPlanAgainPrompt([for (final i in open) (run.seats[i].name, teamDuty(members[i]))], task, plan), maxTokens: 200 + 120 * open.length, temperature: 0.1);
            plan.addAll(parseTeamPlanAgain(more, [for (final i in open) run.seats[i].name]));
            await gate();
          }
          if (plan.isEmpty) {
            // Verteilung nicht lesbar: jedes Mitglied nimmt den Auftrag aus Sicht seiner Zuständigkeit
            appLog('Team', '${team.name}: Verteilung der Leitung nicht lesbar – jedes Mitglied arbeitet aus seiner Sicht. Antwort der Leitung: ${TeamRun.cut(reply.replaceAll('\n', ' ⏎ '), 700)}', error: true);
            for (var i = 0; i < members.length; i++) {
              final f = teamFallbackTask(task, run.seats[i].name, teamDuty(members[i]));
              plan[run.seats[i].name] = f.$1;
              fullTask[run.seats[i].name] = f.$2;
            }
          }
        }
        // Wen die Leitung nicht bedacht hat (oder wessen Zeile nicht lesbar war), arbeitet aus Sicht seiner Zuständigkeit mit –
        // du hast das Team so zusammengestellt, also soll auch jeder beitragen.
        // Bei Skills und gemischten Teams gilt das nicht: dort holt die Leitung nur, wen sie braucht.
        final left = [if (!onDemand && given == null) for (var i = 0; i < members.length; i++) if ((plan[run.seats[i].name] ?? '').trim().isEmpty) i];
        if (left.isNotEmpty && left.length < members.length) {
          appLog('Team', '${team.name}: Leitung hat ${members.length - left.length} von ${members.length} Mitgliedern etwas zugeteilt – die übrigen arbeiten aus ihrer Sicht mit');
        }
        for (final i in left) {
          final f = teamFallbackTask(task, run.seats[i].name, teamDuty(members[i]));
          plan[run.seats[i].name] = f.$1;
          fullTask[run.seats[i].name] = f.$2;
        }
        for (final s in run.seats) {
          s.task = plan[s.name] ?? '';
          s.state = s.task.isEmpty ? 'frei' : 'wartet';
        }
        final chosen = [for (final s in run.seats) if (s.task.isNotEmpty) '${s.name}${onDemand ? (s.skill ? ' (Skill)' : ' (Agent)') : ''}: ${s.task}'];
        log(onDemand ? (isEnglish ? 'Lead picks the roles this task needs' : 'Leitung wählt die Rollen, die der Auftrag braucht') : (isEnglish ? 'Lead assigns the work' : 'Leitung verteilt den Auftrag'),
            chosen.isEmpty ? (isEnglish ? 'No role needed – the lead does it alone.' : 'Keine Rolle nötig – die Leitung macht es allein.') : chosen.join('\n'));
        // 2. Mitglieder arbeiten
        final busy = [for (var i = 0; i < members.length; i++) if (run.seats[i].task.isNotEmpty) i];
        if (onDemand) {
          // Reihenfolge der Leitung; ohne „Aufeinander aufbauen“ liefern erst die Agenten zu, dann arbeitet die Leitung ihre Skills ab
          final order = plan.keys.toList();
          int rank(int i) => (!team.chain && run.seats[i].skill ? 100 : 0) + order.indexOf(run.seats[i].name);
          busy.sort((a, b) => rank(a).compareTo(rank(b)));
        }
        var turn = 0;
        final finished = <TeamSeat>[]; // in der Reihenfolge, in der sie fertig wurden
        List<ChatMessage> hubSoFar() => [
              for (final (user, text) in teamHubHistory('$leadTask$frame', finished, maxChars: remote == null ? 9000 : 40000)) ChatMessage(user ? 'user' : 'assistant', text),
            ];
        Future<void> work(int i, AgentBackend b) async {
          final seat = run.seats[i];
          if (_teamStop) return;
          // Pause greift zwischen zwei Mitgliedern – wer gerade arbeitet, macht seinen Teil noch fertig
          while (run.paused && !_teamStop) {
            statusMessage = isEnglish ? 'Team ${team.name}: paused' : 'Team ${team.name}: pausiert';
            teamBoard.touch();
            await Future<void>.delayed(const Duration(milliseconds: 300));
          }
          if (_teamStop) return;
          seat
            ..state = 'arbeitet'
            ..order = ++turn;
          final own = Stopwatch()..start();
          phase(TeamPhase.work, seat.skill
              ? (isEnglish ? 'Team ${team.name}: using skill ${seat.name} …' : 'Team ${team.name}: nutzt Skill ${seat.name} …')
              : (isEnglish ? 'Team ${team.name}: ${seat.name} is working …' : 'Team ${team.name}: ${seat.name} arbeitet …'));
          try {
            // Aufeinander aufbauen: Das Mitglied sieht, was die davor schon erarbeitet haben
            final prior = team.chain && !seat.skill && standup == null ? teamPriorContext([for (final s in finished) (s.name, s.result)]) : '';
            final sub = fullTask[seat.name] ?? seat.task;
            // Als Skill sieht die Leitung ihr ganzes bisheriges Gespräch; beim ersten Teil steht der Gesamtauftrag dabei
            final hub = seat.skill && onDemand ? hubSoFar() : null;
            seat.result = await memberWork(b, members[i],
                hub == null ? '$sub$prior${teamGroundText(ground, maxChars: short ? 900 : room)}' : (hub.isEmpty && sub != task ? 'AUFTRAG (gesamt): $leadTask$frame\n\nDein nächster Teil als „${seat.name}“: $sub' : sub),
                hub: hub, seat: seat);
            if (standup != null && seat.result.isNotEmpty) {
              final rep = parseStandupReport(seat.result);
              standup.reports[seat.profileId] = rep;
              seat.result = rep.text;
            }
            if (seat.result.isNotEmpty) finished.add(seat);
            seat.state = seat.result.isEmpty ? 'fehler' : 'fertig';
            if (seat.result.isEmpty) seat.note = isEnglish ? 'The model returned an empty answer.' : 'Das Modell hat eine leere Antwort geliefert.';
          } catch (e) {
            seat.state = 'fehler';
            seat.result = '';
            seat.note = e is StateError ? e.message : '$e';
            appLog('Team', '${seat.name}: $e', error: true);
          }
          seat.ms = own.elapsedMilliseconds;
          log('${seat.name}: ${seat.task}', seat.result.isEmpty ? (isEnglish ? '(no contribution)' : '(kein Beitrag)') : seat.result, error: seat.state == 'fehler');
          teamBoard.touch();
          notifyListeners();
        }

        final parallel = remote != null && (standup != null || !(team.chain && busy.length > 1)) ? [for (final i in busy) if (standup != null || !run.seats[i].skill) i] : const <int>[];
        if (parallel.isNotEmpty) {
          await Future.wait([
            for (final i in parallel)
              () async {
                final b = await remoteBackend(remote!);
                try {
                  await work(i, b);
                } finally {
                  b.close();
                }
              }(),
          ]);
        }
        for (final i in busy) {
          if (!parallel.contains(i)) await work(i, eng);
        }
        await gate();
        var parts = [for (final s in (onDemand ? finished : run.seats)) if (s.result.isNotEmpty) (s.name, s.result)];
        if (parts.isEmpty && busy.isEmpty && onDemand) {
          // Keine Rolle nötig: die Leitung erledigt den Auftrag selbst
          phase(TeamPhase.work, isEnglish ? 'Team ${team.name}: lead is working …' : 'Team ${team.name}: Leitung arbeitet …');
          final solo = await memberWork(eng, null, '$leadTask$frame', hub: const []);
          if (solo.isNotEmpty) parts = [(isEnglish ? 'Lead' : 'Leitung', solo)];
          await gate();
        }
        if (parts.isEmpty) throw StateError(isEnglish ? 'No member delivered a contribution.' : 'Kein Mitglied hat einen Beitrag geliefert.');
        // 3. Leitung fügt zusammen (ein einziger Beitrag ist schon die Antwort)
        phase(TeamPhase.merge, onDemand ? (isEnglish ? 'Team ${team.name}: writing the result …' : 'Team ${team.name}: Leitung schreibt das Ergebnis …') : isEnglish ? 'Team ${team.name}: putting it together …' : 'Team ${team.name}: Leitung fügt zusammen …');
        var result = '';
        if (standup != null) {
          final close = parseStandupClose(await _teamAsk(eng, leadSystem, standupClosePrompt(team.goal, fitTeamParts(parts, partsMax), topic: standup.topic), maxTokens: 700));
          standup.stand = close.stand;
          for (final o in close.orders) {
            final who = run.seats.where((s) => parseTeamPlan('${o.$1}: x', [s.name]).isNotEmpty || (agentFaces[s.profileId]?.name ?? '').toLowerCase() == o.$1.toLowerCase()).firstOrNull;
            if (who != null) standup.orders.add(StandupItem(o.$2, who: who.profileId));
          }
          for (final t in {...close.todos, for (final r in standup.reports.values) if (r.need.isNotEmpty) r.need}) {
            standup.todos.add(StandupItem(t, who: standup.reports.entries.where((r) => r.value.need == t).firstOrNull?.key ?? ''));
          }
          result = standupText(standup, (id) => agentFaces[id]?.name ?? '');
        } else {
          result = parts.length == 1 ? parts.first.$2 : await _teamAsk(eng, leadSystem, teamMergePrompt('$leadTask${short ? plainFrame : frame}', fitTeamParts(parts, partsMax)), maxTokens: 1800);
        }
        await gate();
        if (result.isEmpty) result = [for (final p in parts) '**${p.$1}**\n${p.$2}'].join('\n\n');
        final corrected = <String>[];
        // 4. Prüfer ohne Vorwissen: sieht nur Auftrag und Ergebnis
        if (team.review && standup == null) {
          phase(TeamPhase.review, isEnglish ? 'Team ${team.name}: fresh-eyes review …' : 'Team ${team.name}: Prüfer ohne Vorwissen liest …');
          // Der Prüfer liest auch, was auf deine Freigabe wartet – bevor du es siehst
          final drafts = [
            for (final a in answer.actions)
              if (a['status'] == 'pending')
                '${a['type']} an ${(a['name'] ?? '').isNotEmpty ? a['name'] : a['to'] ?? ''}'
                    '${(a['subject'] ?? '').isEmpty ? '' : ' · Betreff: ${a['subject']}'}\n${a['body'] ?? ''}',
          ].join('\n---\n');
          final seen = parseGoldfish(await _teamAsk(eng, '', goldfishPrompt(task, short ? TeamRun.cut(result, 2200) : result, drafts: drafts, today: DateTime.now(), wanted: team.outcome), maxTokens: 450, temperature: 0.1));
          await gate();
          // Feste Regeln (Datum, Rechnung, Anzahl …) zählen immer – auch wenn der Prüfer nichts gefunden hat
          final ruled = checkOutput(task, result, now: DateTime.now(), evidence: proof.join('\n'), english: isEnglish);
          result = ruled.text;
          corrected.addAll(ruled.fixed);
          // Der Prüfer sieht selbst nach: Gibt es das schon – beim genannten Produkt oder bei anderen? Stimmt die wichtigste Behauptung?
          final (found, look) = await _teamProbe(eng, task, result, said, ground, maySearch, room, gate);
          final first = await _teamJudge(eng, task, result, found: found, look: look, wanted: team.outcome, evidence: proof.join('\n'), said: said);
          await gate();
          final verdict = (understood: seen.understood, issues: {...contradictionIssues(result), ...ruled.open, ...issuesFrom(first.exists), ...seen.issues, ...first.issues}.take(8).toList());
          run
            ..understood = verdict.understood
            ..issues = verdict.issues;
          var check = first;
          if (verdict.issues.isNotEmpty) {
            phase(TeamPhase.revise, isEnglish ? 'Team ${team.name}: revising …' : 'Team ${team.name}: Leitung bessert nach …');
            final better = stripReviseTalk(await _teamAsk(eng, leadSystem,
                short ? teamRevisePrompt(task, TeamRun.cut(result, 1700), verdict.issues.take(4).toList(), const [], found: TeamRun.cut(found, 600)) : teamRevisePrompt('$task$frame', result, verdict.issues, fitTeamParts(parts, partsMax ~/ 2), found: found),
                maxTokens: 2200));
            await gate();
            if (better.length > 40) {
              result = better;
              run.fixed = true;
              // Widerspruch noch da? Dann bekommt die Leitung nur diesen einen Mangel – unter vielen geht er leicht unter
              final clash = contradictionIssues(result);
              if (clash.isNotEmpty) {
                final clear = stripReviseTalk(await _teamAsk(eng, leadSystem, teamRevisePrompt(task, short ? TeamRun.cut(result, 1700) : result, clash, short ? const [] : fitTeamParts(parts, partsMax ~/ 2)), maxTokens: 2200));
                await gate();
                if (clear.length > result.length ~/ 2 && contradictionIssues(clear).length < clash.length) result = clear;
              }
              // Punkte gelten für das, was du bekommst – also nach dem Nachbessern noch einmal bewerten
              phase(TeamPhase.review, isEnglish ? 'Team ${team.name}: scoring …' : 'Team ${team.name}: Prüfer bewertet …');
              check = await _teamJudge(eng, task, result, found: found, look: look, wanted: team.outcome, evidence: '${proof.join('\n')}\n$found', said: said);
              await gate();
            }
          }
          run.checks = [check.toJson()];
          log(isEnglish ? 'Reviewer looked it up himself' : 'Gegenprüfung mit eigener Recherche',
              [
                if (check.score != null) '${isEnglish ? 'Score' : 'Punkte'}: ${check.score}/100',
                if (first.exists.isNotEmpty) 'Gibt es schon:\n${first.exists.map((x) => '- $x').join('\n')}',
                if (first.learn.isNotEmpty) 'Von anderen lernen:\n${first.learn.map((x) => '- $x').join('\n')}',
                look.isEmpty ? (isEnglish ? 'Checked without the web.' : 'Ohne Internet geprüft.') : 'Gelesen:\n${look.map((x) => '- ${x.url}').join('\n')}',
              ].join('\n'));
          answer.review = verdict.issues.isEmpty ? (corrected.isEmpty ? {'ok': true} : {'ok': false, 'notes': corrected, 'fixed': true}) : {'ok': false, 'notes': verdict.issues, 'fixed': run.fixed};
          log(isEnglish ? 'Fresh-eyes reviewer (sees only task and result)' : 'Prüfer ohne Vorwissen (sieht nur Auftrag und Ergebnis)',
              '${verdict.understood.isEmpty ? '' : 'Verstanden: ${verdict.understood}\n'}'
              '${verdict.issues.isEmpty ? 'Keine Mängel.' : 'Mängel:\n${verdict.issues.map((i) => '- $i').join('\n')}\n${run.fixed ? 'Nachgebessert.' : 'Nicht nachgebessert.'}'}');
        }
        run
          ..result = result
          ..finished = DateTime.now()
          ..phase = TeamPhase.done;
        team
          ..lastRun = DateTime.now()
          ..lastTask = task;
        keep();
        appLog('Team', '${team.name}: ${busy.length} ${onDemand ? 'Rolle(n)' : 'Mitglied(er)'}, ${run.issues.length} Mängel${run.fixed ? ' (nachgebessert)' : ''}, '
            '${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s (${remote == null ? 'am Gerät, nacheinander' : '${remote.name}, ${team.chain && busy.length > 1 ? 'aufeinander aufbauend' : 'gleichzeitig'}'})');
        await finish(result);
        unawaited(tell(run));
      } catch (e) {
        // Gestoppt oder abgebrochen: es gibt immer einen Bericht – warum, wie weit, und was schon vorlag
        final stopped = e is _TeamStopped || _teamStop;
        final msg = stopped
            ? (isEnglish ? 'You stopped the team.' : 'Du hast das Team gestoppt.')
            : (e is StateError ? e.message : '$e');
        appLog('Team', '${team.name}: ${stopped ? 'gestoppt' : 'abgebrochen'} – $msg', error: !stopped);
        final report = teamStopReport(run, stopped: stopped, reason: msg, english: isEnglish);
        run
          ..end = stopped ? TeamEnd.stopped : TeamEnd.failed
          ..reason = msg
          ..result = report
          ..finished = DateTime.now()
          ..paused = false
          ..phase = TeamPhase.done;
        if (!stopped) answer.error = msg;
        keep();
        await finish(report);
        unawaited(tell(run));
      } finally {
        unawaited(BackgroundWork.end(bgKey));
        if (lead is RemoteBackend) lead.close();
      }
    });
    // Das Team hat nur zum Selbersuchen geraten: im Browser weitermachen (bei Zielen übernimmt das workOnStep)
    if (!_longWork.contains(c.id) && !_teamStop && answer.error == null && onAnswer == null && (teamNet || c.internetAllowed) && handsBack(answer.text)) {
      await _carryOn(c, task);
    }
  }

  /// Browser für Team-Mitglieder: lesen, suchen, blättern – nichts absenden, keine Daten eintragen, nicht anmelden.
  /// Die 2442 API nimmt nur kurze Fragen (rund 3.900 Zeichen). Beiträge von acht Agents passen da nicht hinein –
  /// am Mac rechnet das Team deshalb mit dem Modell am Gerät.
  ProviderConfig? _teamTarget(ProviderConfig? p) {
    if (!_shortAsk(p) || !Platform.isMacOS || (loadedModel == null && modelPair == null)) return p;
    appLog('Team', '${p!.name} nimmt nur kurze Fragen – das Team rechnet am Gerät');
    return null;
  }

  static bool _shortAsk(ProviderConfig? p) => p?.kind == ProviderKind.api2442;

  /// Wie viel Nachgelesenes in eine Anfrage passt (Zeichen).
  static int _teamRoom(AgentBackend eng, bool short) => short ? 1300 : eng.contextSize.clamp(2800, 14000);

  /// Seiten, auf die die gelesenen Seiten verweisen (eigene Produkte) – der Prüfer liest die, um die es im Ergebnis geht.
  final _teamLinks = <Uri>[];

  /// Seiten und Suchen nachlesen: genannte Seiten samt Funktions-/Preisseiten, dazu die besten Treffer je Suche.
  Future<List<TeamSource>> _teamLook(List<String> sites, List<String> queries, {Future<void> Function()? gate, bool products = true}) async {
    final out = <TeamSource>[];
    Future<(String, List<String>)> page(Uri u) async {
      var text = '';
      var links = const <String>[];
      try {
        final html = await _ahead.get(u).timeout(const Duration(seconds: 12));
        text = htmlToText(html.replaceAll(RegExp(r'<(script|style|nav|footer)[^>]*>.*?</\1>', dotAll: true, caseSensitive: false), ' ')).trim();
        links = [for (final m in RegExp(r'''<a\s[^>]*href=["']([^"'#]+)''', caseSensitive: false).allMatches(html)) m.group(1)!];
      } catch (e) {
        appLog('Team', 'Nachlesen: $u – $e', error: true);
      }
      // Seiten, die ihren Inhalt erst im Browser aufbauen
      if (text.length < 400 && !headless && settings.enabledTools.contains('browser')) {
        try {
          await browser.show();
          await browser.open(u).timeout(const Duration(seconds: 25));
          Object? v = await browser.eval("JSON.stringify({t:(document.body?document.body.innerText:'').slice(0,9000),l:Array.prototype.slice.call(document.links).map(function(a){return a.href}).slice(0,200)})");
          for (var i = 0; i < 3 && v is String; i++) {
            v = jsonDecode(v);
          }
          if (v is Map && '${v['t'] ?? ''}'.trim().length > text.length) {
            text = '${v['t']}'.trim();
            links = [for (final l in (v['l'] as List? ?? const [])) '$l'];
          }
        } catch (e) {
          appLog('Team', 'Nachlesen im Browser: $u – $e', error: true);
        } finally {
          browser.hide();
        }
      }
      return (text, links);
    }

    for (final s in sites) {
      final home = Uri.tryParse(s);
      if (home == null) continue;
      final (text, links) = await page(home);
      await gate?.call();
      if (text.length < 80) continue;
      out.add(TeamSource(home.host, '$home', text));
      for (final u in featurePages(links, home)) {
        final (sub, _) = await page(u);
        await gate?.call();
        if (sub.length >= 200) out.add(TeamSource('${home.host}${u.path}', '$u', sub));
      }
      // verweist die Seite auf eigene Produkte, gehören die zum Bestand
      if (!products) continue;
      for (final u in linkedProducts(links, home, text)) {
        _teamLinks.add(u);
        final (sub, _) = await page(u);
        await gate?.call();
        if (sub.length >= 200) out.add(TeamSource(u.host, '$u', sub));
      }
    }
    final own = {for (final s in sites) Uri.tryParse(s)?.host.replaceFirst('www.', '')};
    for (final q in queries) {
      try {
        final (hits, _, _) = await WebSearchTool.searchAllEngines(q, _ahead.get).timeout(const Duration(seconds: 25));
        final top = [for (final h in hits) if (!isJunkLink(h.url, h.title) && !own.contains(Uri.tryParse(h.url)?.host.replaceFirst('www.', ''))) h].take(5).toList();
        final texts = await WebSearchTool.autoRead(top, q, _ahead.get);
        for (final h in top) {
          if (out.any((x) => x.url == h.url)) continue;
          final ex = texts.where((t) => t.startsWith('Auszug aus ${h.url}')).firstOrNull;
          out.add(TeamSource(h.title, h.url, ex == null ? h.snippet : '${h.snippet} ${ex.substring(ex.indexOf('\n') + 1)}', query: q));
        }
      } catch (e) {
        appLog('Team', 'Marktsuche „$q“: $e', error: true);
      }
      await gate?.call();
    }
    appLog('Team', 'Bestandsaufnahme: ${sites.length} Seite(n), ${queries.length} Suche(n) → ${out.length} Quellen');
    return out;
  }

  /// Der Prüfer nennt aus Auftrag und Ergebnis, wonach er selbst nachsehen will, und liest es nach.
  Future<(String, List<TeamSource>)> _teamProbe(AgentBackend eng, String task, String result, String said, List<TeamSource> ground, bool maySearch, int room, Future<void> Function()? gate) async {
    if (!maySearch) return ('', const <TeamSource>[]);
    final queries = parseLook(await _teamAsk(eng, '', teamProbePrompt(task, result), maxTokens: 160, temperature: 0.1));
    await gate?.call();
    // genannte Seiten hat die Bestandsaufnahme schon gelesen – sonst jetzt
    var pages = [for (final g in ground) if (g.query.isEmpty) g];
    if (pages.isEmpty) pages = await _teamLook(namedSites(said), const [], gate: gate);
    // Heißt der Vorschlag „Snaff Pulse“, muss snaff.ai samt Funktionsseite gelesen werden
    final about = [for (final u in sitesInResult(result, _teamLinks)) if (pages.where((p) => Uri.parse(p.url).host == u.host).length < 2) '$u'];
    final fresh = await _teamLook(about, queries, gate: gate, products: false);
    // das, worum es geht, zuerst – falls gekürzt werden muss
    final own = [for (final f in fresh) if (f.query.isEmpty) f];
    final all = [...own, for (final p in pages) if (!own.any((o) => o.url == p.url)) p, for (final f in fresh) if (f.query.isNotEmpty) f];
    return (sourcesText(all, maxChars: room), all);
  }

  Future<TeamCheck> _teamJudge(AgentBackend eng, String task, String result,
      {required String found, required List<TeamSource> look, required String wanted, String evidence = '', String said = '', (int, int)? known}) async {
    final v = parseJudge(await _teamAsk(eng, '', teamJudgePrompt(task, eng is RemoteBackend && _shortAsk(eng.config) ? TeamRun.cut(result, 1300) : result, found: found, wanted: wanted, today: DateTime.now()), maxTokens: 900, temperature: 0.0), found: found);
    var (claims, proven) = known ?? (0, 0);
    if (known == null) {
      final list = openClaims(result, evidence, said: said, now: DateTime.now());
      claims = list.length;
      proven = list.where((f) => f.confirmed).length;
    }
    return TeamCheck(
      at: DateTime.now(),
      marks: capProof(v.marks, claims, proven),
      exists: v.exists,
      learn: v.learn,
      issues: v.issues,
      looked: [for (final x in look) x.url],
      claims: claims,
      proven: proven,
      ownSites: look.where((x) => x.query.isEmpty).length,
    );
  }

  /// Was gerade mit einem gespeicherten Ergebnis geschieht: (Lauf, „prüft“ | „vergleicht“) – für die Ergebnis-Seite.
  final teamBusy = ValueNotifier<(String, String)?>(null);

  /// Das ganze Ergebnis eines Laufs: aus dem Chat des Auftrags, sonst die gespeicherte Fassung.
  String teamResultText(Map<String, dynamic> run) {
    final chat = conversations.where((x) => x.id == run['chat']).firstOrNull;
    final e = chat?.entries.where((e) => e.team?['run'] == run['id'] && e.text.trim().isNotEmpty).firstOrNull;
    return e?.text ?? '${run['result'] ?? ''}';
  }

  /// Modell wie beim Team-Lauf: Cloud/eigener Server je nach Einstellung, sonst das Gerät.
  Future<T> _withTeamModel<T>(String key, Conversation? conv, Future<T> Function(AgentBackend eng, bool local) body) {
    final sm = settings.subtaskModel;
    final mode = sm.isEmpty ? (conv?.routing ?? settings.routing) : sm;
    final remote = sm.startsWith('p:')
        ? (providerById(sm.substring(2)) ?? cloudProvider)
        : switch (mode) {
            'cloud' => cloudProvider,
            'onprem' => onPremProvider,
            _ => mode.startsWith('hybrid') && deviceOnline && conv != null && !conv.private ? _teamTarget(escalationProvider(conv)) : null,
          };
    return _exclusive(key, () async {
      _teamStop = false;
      if (remote == null && !await _ensureEngine()) throw StateError(isEnglish ? 'No model loaded.' : 'Kein Modell geladen.');
      final AgentBackend eng = remote == null ? engine! : await remoteBackend(remote);
      try {
        return await body(eng, remote == null);
      } finally {
        if (eng is RemoteBackend) eng.close();
      }
    });
  }

  void _saveTeamRun(AgentTeam team, Map<String, dynamic> run) {
    // derselbe Lauf an seinem Platz – die Reihenfolge im Verlauf bleibt
    final i = team.history.indexWhere((h) => h['id'] == run['id']);
    if (i < 0) return;
    team.history[i] = run;
    teams.upsert(team);
    _syncInboxSoon();
  }

  /// „Nochmal prüfen“: Der Prüfer liest ein gespeichertes Ergebnis mit frischer Recherche und bewertet es neu.
  /// null = fertig, sonst der Grund, warum es nicht ging.
  Future<String?> recheckTeamRun(AgentTeam team, String runId) async {
    _teamLinks.clear();
    final h = team.history.where((h) => h['id'] == runId).firstOrNull;
    if (h == null || teamBusy.value != null) return null;
    final conv = conversations.where((x) => x.id == h['chat']).firstOrNull;
    final task = '${h['task'] ?? ''}', said = '$task\n${team.briefing}';
    final result = teamResultText(h);
    teamBusy.value = (runId, 'check');
    try {
      final net = deviceOnline && !(conv?.internetOff ?? false);
      final check = await _withTeamModel('team-check', conv, (eng, _) async {
        final (found, look) = await _teamProbe(eng, task, result, said, const [], net, _teamRoom(eng, eng is RemoteBackend && _shortAsk(eng.config)), null);
        final old = checksOf(h).lastOrNull;
        return _teamJudge(eng, task, result, found: found, look: look, wanted: team.outcome, evidence: found, said: said, known: old == null ? null : (old.claims, old.proven));
      });
      if (_teamStop) return isEnglish ? 'Stopped.' : 'Gestoppt.';
      if (check.marks.isEmpty && check.issues.isEmpty) return isEnglish ? 'The reviewer gave no readable verdict. Please try again.' : 'Der Prüfer hat kein lesbares Urteil geliefert. Versuch es noch einmal.';
      _saveTeamRun(team, {...h, 'checks': [...(h['checks'] as List? ?? const []), check.toJson()].reversed.take(10).toList().reversed.toList()});
      appLog('Team', '${team.name}: v${h['v'] ?? 1} erneut geprüft – ${check.score ?? '–'}/100, ${check.exists.length} schon vorhanden, ${check.looked.length} Quellen');
      return null;
    } catch (e) {
      appLog('Team', 'Nochmal prüfen: $e', error: true);
      return e is StateError ? e.message : '$e';
    } finally {
      teamBusy.value = null;
    }
  }

  /// Widerspruch im Ergebnis klären: Die Leitung entscheidet nach den vorhandenen Berichten, ohne dass das ganze Team
  /// noch einmal arbeitet. Das Ergebnis kommt als neue Version dazu, die alte bleibt. Liefert (Kennung, Fehler).
  Future<(String?, String?)> clarifyTeamRun(AgentTeam team, String runId) async {
    final h = team.history.where((h) => h['id'] == runId).firstOrNull;
    if (h == null || teamBusy.value != null) return (null, null);
    final conv = conversations.where((x) => x.id == h['chat']).firstOrNull;
    final result = teamResultText(h), issues = contradictionIssues(result);
    if (issues.isEmpty) return (null, null);
    final old = TeamRun.fromJson(team.id, h)!;
    if (conv != null) fillTeamReports(old, conv.entries);
    teamBusy.value = (runId, 'clear');
    try {
      final lead = profiles.where((p) => p.id == team.leadId).firstOrNull;
      final text = await _withTeamModel('team-klaeren', conv, (eng, _) async {
        final small = eng is RemoteBackend && _shortAsk(eng.config);
        return stripReviseTalk(await _teamAsk(
            eng,
            '${lead == null ? '' : '${lead.systemPrompt.trim()}\n\n'}${team.leadNote.trim().isEmpty ? '' : 'SO LEITEST DU DIESES TEAM:\n${team.leadNote.trim()}\n\n'}${teamToday(DateTime.now(), english: isEnglish)}',
            teamRevisePrompt('${h['task'] ?? ''}', small ? TeamRun.cut(result, 1700) : result, issues,
                small ? const [] : fitTeamParts([for (final s in old.seats) if (s.hasReport) (s.name, s.result)], (eng.contextSize * 0.8).round().clamp(3000, 30000))),
            maxTokens: 2200));
      });
      if (_teamStop) return (null, isEnglish ? 'Stopped.' : 'Gestoppt.');
      if (text.length < math.max(80, result.length ~/ 3)) return (null, isEnglish ? 'The lead gave no usable answer. Please try again.' : 'Die Leitung hat keine brauchbare Antwort geliefert. Versuch es noch einmal.');
      if (contradictionIssues(text).length >= issues.length) return (null, isEnglish ? 'The contradiction is still there. Commission the task as a new version instead.' : 'Der Widerspruch ist noch da. Beauftrage den Auftrag besser als neue Version.');
      final root = '${h['root'] ?? h['id']}', now = DateTime.now().toIso8601String();
      final id = 'r${DateTime.now().microsecondsSinceEpoch}';
      final v = (team.versionsOf(root).lastOrNull?['v'] as num?)?.toInt() ?? 1;
      team.addRun({...h, 'id': id, 'root': root, 'parent': runId, 'v': v + 1, 'result': TeamRun.cut(text, 16000), 'started': now, 'finished': now, 'cleared': true}
        ..remove('checks')
        ..remove('cmp'));
      teams.upsert(team);
      _syncInboxSoon();
      appLog('Team', '${team.name}: Widerspruch geklärt, v${v + 1}');
      return (id, null);
    } catch (e) {
      appLog('Team', 'Klären: $e', error: true);
      return (null, e is StateError ? e.message : '$e');
    } finally {
      teamBusy.value = null;
    }
  }

  /// „So lassen“: Der Hinweis auf den Widerspruch kommt für dieses Ergebnis nicht mehr.
  void keepContradiction(AgentTeam team, String runId) {
    final h = team.history.where((h) => h['id'] == runId).firstOrNull;
    if (h != null) _saveTeamRun(team, {...h, 'clashOk': true});
  }

  // ------------------------------------------------------- Figuren der Agents

  /// Name, Stimme und Aussehen aller Agents. Wer noch niemand ist, bekommt hier einen Vorschlag (zuerst die in Teams), und
  /// der wird gleich gemerkt: Sonst hießen alle anders, sobald ein Agent dazukommt oder geht.
  Map<String, AgentFace> get agentFaces {
    if (profiles.every((p) => p.face != null)) return {for (final p in profiles) p.id: p.face!};
    final order = <String>{for (final t in teams.teams) ...[for (final m in t.members) m.profileId, if (t.leadId.isNotEmpty) t.leadId], for (final p in profiles) p.id};
    final all = suggestFaces(
      [for (final id in order) if (profiles.where((p) => p.id == id).firstOrNull case final p?) (p.id, p.name)],
      {for (final p in profiles) if (p.face != null) p.id: p.face!},
      teams: [for (final t in teams.teams) [for (final m in t.members) m.profileId, if (t.leadId.isNotEmpty) t.leadId]],
      taken: settings.pocketVoice.isEmpty ? 'juergen' : settings.pocketVoice,
    );
    for (final p in profiles) {
      p.face ??= all[p.id];
    }
    unawaited(storage.saveProfiles(profiles));
    return all;
  }

  Future<void> setFace(AgentProfile p, AgentFace f) async {
    p
      ..face = f
      ..faceOk = true;
    await saveProfile(p);
  }

  /// Vorschlag übernehmen: Alle im Team heißen ab jetzt so – auch wenn neue Agents dazukommen.
  Future<void> acceptFaces(AgentTeam team) async {
    for (final p in profiles) {
      if (p.id == team.leadId || team.members.any((m) => m.profileId == p.id)) p.faceOk = true;
    }
    await storage.saveProfiles(profiles);
    notifyListeners();
  }

  String? _asVoice;

  /// Hören, wie ein Agent klingt. false = dafür fehlen die Stimmen von Pocket TTS (dann spricht Belvins Stimme).
  Future<bool> hearFace(AgentFace f) async {
    _asVoice = f.voice;
    try {
      await speakText(isEnglish ? 'Hi, I am ${f.name}. This is how I sound.' : 'Hallo, ich bin ${f.name}. So klinge ich.');
      return (settings.ttsVoiceId ?? '').startsWith('pocket');
    } finally {
      _asVoice = null;
    }
  }

  /// Zwei Versionen vom Modell vergleichen lassen; das Urteil bleibt an der neueren gespeichert.
  Future<String?> compareTeamRuns(AgentTeam team, String olderId, String newerId) async {
    final a = team.history.where((h) => h['id'] == olderId).firstOrNull, b = team.history.where((h) => h['id'] == newerId).firstOrNull;
    if (a == null || b == null || teamBusy.value != null) return null;
    final conv = conversations.where((x) => x.id == b['chat']).firstOrNull;
    teamBusy.value = (newerId, 'compare');
    try {
      final text = await _withTeamModel('team-vergleich', conv,
          (eng, _) => _teamAsk(eng, '', teamComparePrompt('${b['task'] ?? ''}', 'v${a['v'] ?? 1}', teamResultText(a), 'v${b['v'] ?? 1}', teamResultText(b)), maxTokens: 900, temperature: 0.1));
      if (_teamStop) return isEnglish ? 'Stopped.' : 'Gestoppt.';
      if (text.length < 20) return isEnglish ? 'The model returned no comparison.' : 'Das Modell hat keinen Vergleich geliefert.';
      _saveTeamRun(team, {...b, 'cmp': {...(b['cmp'] as Map? ?? const {}), olderId: text}});
      return null;
    } catch (e) {
      appLog('Team', 'Vergleich: $e', error: true);
      return e is StateError ? e.message : '$e';
    } finally {
      teamBusy.value = null;
    }
  }

  late final BrowserTool _teamBrowser = BrowserTool(() => headless ? null : browser, allow: teamMayBrowse);

  // ------------------------------------------------------------ Selbst weitermachen statt zurückgeben

  /// Inserate direkt auf den Portalen suchen und die passenden auflisten – ohne Sprachmodell, damit nichts erfunden wird.
  /// false = keine Inserate-Suche, kein Internet oder keine Seite lesbar (dann übernimmt der normale Weg).
  Future<bool> _quickListings(Conversation conv, String input, {ListingAsk? given, String? shown}) async {
    var ask = given;
    if (ask == null && wantsListings(input)) {
      ask = parseListing(input);
      if (ask != null && !ask.hasFilter && !RegExp(r'inserat|anzeige|angebot|willhaben|immoscout', caseSensitive: false).hasMatch(input)) ask = null;
    }
    if (ask == null || headless || !deviceOnline || !settings.enabledTools.contains('inserate')) return false;
    if (ask.region.isEmpty) {
      // Andere Länder kann die Suche nicht; ohne Angabe gilt das Bundesland des Heimatorts
      if (RegExp(r'deutschland|schweiz|berlin|münchen|hamburg|köln|frankfurt|zürich|germany|spanien|italien|kroatien|ungarn', caseSensitive: false).hasMatch(input)) return false;
      final home = parseListing('Grundstück ${settings.homeCity}');
      if (home != null && home.region.isNotEmpty) {
        ask = ListingAsk(kind: ask.kind, rent: ask.rent, region: home.region, around: ask.around, maxPrice: ask.maxPrice, minArea: ask.minArea);
      }
    }
    if (!await _requestNetwork(conv, 'Inserate auf ImmoScout24.at und willhaben suchen')) return false;
    final a = ask;
    final user = ChatEntry(role: 'user', text: input.trim(), shown: shown ?? _shownFor(input));
    final log = StepLog(step: 1, thought: isEnglish ? 'I search the portals myself.' : 'Ich suche selbst auf den Portalen.', tool: 'inserate', args: {'suche': '$a'});
    final answer = ChatEntry(role: 'assistant', fast: 'inserate', steps: [log]);
    conv.entries
      ..add(user)
      ..add(answer);
    if (conv.title == 'Neuer Chat') conv.title = input.trim().length > 40 ? '${input.trim().substring(0, 40)}…' : input.trim();
    notifyListeners();
    _listingStop = false;
    final sw = Stopwatch()..start();
    ListingResult? r;
    try {
      r = await _exclusive(conv.id, () async {
        await browser.showFor(conv.id, pin: true);
        return searchListings(browser, a, stopped: () => _listingStop, onStep: (s) {
          log.observation = isEnglish ? 'Searching: $s …' : 'Suche: $s …';
          browser.setActivity('sucht: $s');
          notifyListeners();
        });
      });
    } catch (e) {
      appLog('Inserate', '$e', error: true);
    } finally {
      browser.pinned = null;
      browser.setActivity('');
      browser.hide();
    }
    if (r == null || (r.searched.isEmpty && !_listingStop)) {
      appLog('Inserate', 'Portale nicht lesbar: ${r?.failed.join('; ')} – weiter auf dem normalen Weg', error: true);
      conv.entries
        ..remove(user)
        ..remove(answer);
      notifyListeners();
      return false;
    }
    final text = '${_listingStop ? (isEnglish ? '_(stopped – so far:)_\n\n' : '_(gestoppt – bis dahin:)_\n\n') : ''}${listingAnswer(a, r)}';
    answer
      ..text = text
      ..durationMs = sw.elapsedMilliseconds
      ..cards.addAll([for (final c in parseResultCards(listingCards(r)).take(24)) {...c.toJson(), 'tag': 'Inserate'}]);
    log
      ..observation = '${r.seen} Anzeigen gelesen, ${r.hits.length} passen. ${r.failed.join('; ')}'
      ..durationMs = sw.elapsedMilliseconds;
    conv.updated = DateTime.now();
    if (identical(conv, current)) conv.seen = conv.updated;
    await storage.saveConversation(conv);
    notifyListeners();
    appLog('Inserate', '$a: ${r.seen} gelesen, ${r.hits.length} passend, ${r.failed.length} Seiten nicht lesbar, ${sw.elapsed.inSeconds} s');
    return true;
  }

  bool _listingStop = false, _carrying = false;

  /// Auftrag im eingebauten Browser erledigen (plant, klickt, liest, prüft) und das Ergebnis in den Chat holen.
  /// null = ging nicht (kein Browser, kein Internet, abgebrochen).
  Future<String?> _browserWork(Conversation conv, String goal, {Skill? skill, required String why}) async {
    if (headless || !deviceOnline || !settings.enabledTools.contains('browser')) return null;
    if (!await _requestNetwork(conv, isEnglish ? 'Work on websites in the browser: ${conv.title}' : 'Im Browser auf Webseiten arbeiten: ${conv.title}')) return null;
    final j = webJobs.start(goal: goal, title: skill?.name ?? conv.title, skill: skill);
    // sofort anmelden: ein Job, der gleich scheitert, wäre sonst schon vorbei. Pausiert ihn jemand, wartet der Chat nicht ewig
    final done = webJobs.waitFor(j).timeout(const Duration(minutes: 30), onTimeout: () => '⚠️ Der Web-Job „${j.title}“ läuft noch oder ist pausiert – das Ergebnis kommt in „Ergebnisse“.');
    final entry = ChatEntry(role: 'assistant', skill: skill?.name, originId: 'job:${j.id}', text: '🧭 $why');
    conv.entries.add(entry);
    conv.updated = DateTime.now();
    await storage.saveConversation(conv);
    notifyListeners();
    appLog('Agent', 'macht selbst weiter: ${skill == null ? 'Browser-Auftrag' : 'Skill „${skill.name}“'}');
    final text = await done;
    entry.text = text;
    conv.updated = DateTime.now();
    await storage.saveConversation(conv);
    notifyListeners();
    return text.startsWith('⚠️') ? null : text;
  }

  /// Die Antwort gibt die Arbeit zurück („such selbst auf dem Portal“) → Belvin macht es selbst.
  Future<String?> _carryOn(Conversation conv, String task, {bool listings = true}) async {
    final ask = listings ? parseListing(task) : null;
    if (ask != null && ask.hasFilter && await _quickListings(conv, task, given: ask, shown: isEnglish ? 'Belvin searches itself' : 'Belvin sucht selbst weiter')) {
      return conv.entries.last.text;
    }
    return _browserWork(conv, task,
        why: isEnglish ? 'That was not a result yet – I am opening the websites and looking myself.' : 'Das war noch kein Ergebnis – ich öffne die Webseiten und sehe selbst nach.');
  }

  /// Anfrage ans Modell ohne Werkzeuge (Leitung, Prüfer, Mitglieder ohne Werkzeuge).
  Future<String> _teamAsk(AgentBackend eng, String system, String user, {int maxTokens = 900, double temperature = 0.3, List<ChatMessage> history = const []}) async {
    final out = await _teamAskOnce(eng, system, user, maxTokens: maxTokens, temperature: temperature, history: history);
    if (out.isNotEmpty || _teamStop) return out;
    appLog('Team', 'Leere Antwort vom Modell – frage noch einmal', error: true);
    return _teamAskOnce(eng, system, user, maxTokens: maxTokens * 2, temperature: temperature, history: history);
  }

  Future<String> _teamAskOnce(AgentBackend eng, String system, String user, {int maxTokens = 900, double temperature = 0.3, List<ChatMessage> history = const []}) async {
    final buf = StringBuffer();
    final msgs = [if (system.trim().isNotEmpty) ChatMessage('system', system), ...history, ChatMessage('user', '$user${teamBoard.run?.extraText ?? ''}')];
    await for (final ev in eng.generate(skipThinking(await eng.formatChat(msgs)), sampling: SamplingParams(temperature: temperature), // Cloud-Modelle, die erst nachdenken, brauchen dafür Platz – sonst kommt eine leere Antwort zurück
        maxTokens: eng is RemoteBackend ? math.max(maxTokens, 3000) : maxTokens)) {
      if (ev is TokenEvent) buf.write(ev.text);
      if (_teamStop) break;
    }
    return cleanModelText(buf.toString()).trim();
  }

  /// Teilaufgaben: jede mit eigenem Lauf (nur Recherche-Werkzeuge). Cloud/Rechner: gleichzeitig, Gerät: nacheinander.
  Future<String> _runSubtasks(List<String> tasks, ToolContext ctx) async {
    const allowed = {'web_search', 'web_fetch', 'site_search', 'weather', 'news', 'knowledge_search', 'search_history', 'wissensnetz', 'calendar_list'};
    final sub = [for (final t in activeTools) if (allowed.contains(t.name)) t];
    Future<String> one(AgentBackend eng, String task) async {
      final r = _makeRunner(eng, _systemText(voice: false, tools: sub), tools: sub);
      var out = '';
      await for (final ev in r.run(history: const [], userInput: '$task\n\n(Teilaufgabe: knapp antworten, Zahlen und Quellen nennen.)', context: ctx)) {
        if (ev is FinalAnswer) out = ev.text;
      }
      return cleanModelText(out).trim();
    }

    final sm = settings.subtaskModel;
    final remote = sm.startsWith('p:')
        ? (providerById(sm.substring(2)) ?? cloudProvider)
        : switch (sm.isEmpty ? settings.routing : sm) { 'cloud' => cloudProvider, 'onprem' => onPremProvider, _ => null };
    final List<String> results;
    if (remote != null) {
      results = await Future.wait([
        for (final t in tasks)
          () async {
            final b = await remoteBackend(remote);
            try {
              return await one(b, t);
            } finally {
              b.close();
            }
          }(),
      ]);
    } else {
      final eng = engine;
      if (eng == null) throw ToolException('Kein Modell geladen.');
      results = [];
      for (final t in tasks) {
        results.add(await one(eng, t));
      }
    }
    appLog('Teilaufgaben', '${tasks.length} erledigt (${remote == null ? 'nacheinander' : 'gleichzeitig'})');
    return [for (var i = 0; i < tasks.length; i++) '### ${i + 1}. ${tasks[i]}\n${results[i].isEmpty ? '(keine Antwort)' : results[i]}'].join('\n\n');
  }

  /// Fehlerberichte an ein stärkeres Modell geben: neuer Chat, Bericht als Auftrag.
  /// [how]: strong (starkes Modell auf dem Gerät) | cloud | onprem (Belvin-Rechner/eigener Server)
  Future<void> analyzeFailures(List<Recipe> list, String how) async {
    if (list.isEmpty) return;
    newConversation();
    final conv = current!;
    conv.title = list.length == 1 ? 'Fehleranalyse: ${list.first.name}' : 'Fehleranalyse: ${list.length} Wege';
    if (how == 'cloud' || how == 'onprem') conv.routing = how;
    notifyListeners();
    await send(failureAnalysisPrompt(list), forceStrong: how == 'strong', forceCloud: how == 'cloud');
  }

  /// Kurator (einmal am Tag): gelernte Wege, die lange nicht genutzt wurden oder öfter scheitern, ins Archiv.
  Future<void> curateSkills() async {
    if (headless) return;
    final now = DateTime.now();
    if (_curatedAt != null && now.difference(_curatedAt!).inHours < 20) return;
    _curatedAt = now;
    final gone = await recipes.curate(now);
    if (gone.isEmpty) return;
    appLog('Kurator', 'Archiviert: ${gone.join(', ')}');
    final failed = recipes.recipes.where((r) => gone.contains(r.name) && r.failLog.isNotEmpty).length;
    await notifier.send(NotifyKind.info, isEnglish ? 'Tidied up learned ways' : 'Gelernte Wege aufgeräumt',
        '${gone.length} ${isEnglish ? 'archived (unused for a long time or failing)' : 'ins Archiv (lange nicht genutzt oder oft gescheitert)'}: ${gone.join(', ')}'
        '${failed == 0 ? '' : isEnglish ? '\n$failed with failure report – Skills & automation › Learned ways › Failure reports.' : '\n$failed mit Fehlerbericht – Skills & Automatik › Gelernte Wege › Fehlerberichte.'}',
        source: 'kurator', inboxOnly: true);
  }

  /// „/ziel …“ oder „Mein Ziel: …“ → Ziel mit Plan anlegen und im Chat zeigen.
  // ------------------------------------------------------------ Agents anlegen lassen

  Future<List<AgentDraft>> draftAgents(String wish, {AgentTeam? team}) async {
    // ohne Umwege: was ein Agent nicht braucht (Skills, Gedächtnis), steht gar nicht zur Wahl
    const skip = {'skill', 'skill_erstellen', 'recall_memory', 'remember'};
    final list = [for (final t in tools) if (!skip.contains(t.name) && settings.enabledTools.contains(t.name)) (t.name, t.title)];
    final there = [for (final m in team?.members ?? const <TeamMember>[]) profiles.where((p) => p.id == m.profileId).firstOrNull?.name].whereType<String>().toList();
    final raw = await automationText(agentDraftRequest(wish, list, team: there), maxTokens: 2200);
    final out = parseAgentDrafts(raw, {for (final t in list) t.$1}, taken: {for (final p in profiles) p.name});
    appLog('Agents', 'Entwurf: ${out.length} aus ${raw.length} Zeichen');
    return out;
  }

  /// Entwürfe als Profile speichern, auf Wunsch gleich ins Team.
  Future<List<AgentProfile>> saveDrafts(List<AgentDraft> drafts, {AgentTeam? team}) async {
    final out = <AgentProfile>[];
    for (final d in drafts) {
      final p = AgentProfile(id: newId(), name: d.name, systemPrompt: d.prompt, tools: d.tools.isEmpty ? null : [...d.tools]);
      await saveProfile(p);
      out.add(p);
      team?.add(p.id, duty: d.duty);
    }
    if (team != null && out.isNotEmpty) saveTeam(team);
    return out;
  }

  /// „Erstell mir einen Agent, der …“ im Chat
  Future<bool> _quickAgents(Conversation conv, String input, void Function(String, bool)? onAnswer) async {
    if (!wantsAgents(input) || !canChat) return false;
    final sw = Stopwatch()..start();
    final user = ChatEntry(role: 'user', text: input.trim()), answer = ChatEntry(role: 'assistant', fast: 'agents');
    conv.entries.addAll([user, answer]);
    if (conv.title == 'Neuer Chat') conv.title = isEnglish ? 'New agent' : 'Neuer Agent';
    statusMessage = isEnglish ? 'Designing the agent …' : 'Entwerfe den Agent …';
    notifyListeners();
    var made = <AgentProfile>[];
    var drafts = <AgentDraft>[];
    try {
      drafts = await draftAgents(input);
      made = await saveDrafts(drafts);
    } catch (e) {
      appLog('Agents', '$e', error: true);
    }
    final b = StringBuffer();
    if (made.isEmpty) {
      b.write(isEnglish
          ? 'I could not build an agent from that. Describe in one or two sentences what it should do, or create it under Agent › Create agent.'
          : 'Daraus konnte ich keinen Agent bauen. Beschreib in ein, zwei Sätzen, was er tun soll, oder leg ihn unter Agent › Agent anlegen an.');
    } else {
      b.writeln(isEnglish ? (made.length == 1 ? 'Done, your agent is ready:' : 'Done, your agents are ready:') : (made.length == 1 ? 'Dein Agent ist angelegt:' : 'Deine Agents sind angelegt:'));
      for (var i = 0; i < made.length; i++) {
        final t = [for (final n in made[i].tools ?? const <String>[]) tools.where((x) => x.name == n).firstOrNull?.title ?? n];
        b.writeln('\n**${made[i].name}**${drafts[i].duty.isEmpty ? '' : '\n${drafts[i].duty}'}\n${isEnglish ? 'Tools' : 'Werkzeuge'}: ${t.isEmpty ? (isEnglish ? 'all' : 'alle') : t.join(', ')}');
      }
      b.write(isEnglish
          ? '\nPick it as “Agent for this chat” or add it to a team. You can change its instructions there.'
          : '\nDu wählst ihn bei „Agent für diesen Chat“ oder setzt ihn in ein Team. Dort kannst du auch seine Anleitung ändern.');
    }
    answer
      ..text = b.toString()
      ..durationMs = sw.elapsedMilliseconds;
    statusMessage = null;
    conv.updated = DateTime.now();
    await storage.saveConversation(conv);
    notifyListeners();
    onAnswer?.call(answer.text, true);
    return true;
  }

  Future<bool> _quickGoal(Conversation conv, String input, void Function(String, bool)? onAnswer) async {
    final text = goalFromInput(input);
    if (text == null) return false;
    final sw = Stopwatch()..start();
    final g = await createGoal(text);
    String d(DateTime x) => '${x.day}.${x.month}.${x.year}';
    final b = StringBuffer('**${isEnglish ? 'New goal' : 'Neues Ziel'}: ${g.title}**${g.due == null ? '' : ' (${isEnglish ? 'by' : 'bis'} ${d(g.due!)})'}\n\n');
    for (final s in g.steps) {
      b.writeln('- [ ] ${s.text}${s.due == null ? '' : ' – ${d(s.due!)}'}');
    }
    b.write(isEnglish
        ? '\nI\'ll check in weekly. Tick off steps under Skills & automation › Goals.'
        : '\nIch frage wöchentlich nach, wie es läuft. Abhaken kannst du unter Skills & Automatik › Ziele.');
    conv.entries
      ..add(ChatEntry(role: 'user', text: input.trim()))
      ..add(ChatEntry(role: 'assistant', text: b.toString(), fast: 'ziel', durationMs: sw.elapsedMilliseconds));
    if (conv.title == 'Neuer Chat') conv.title = '${isEnglish ? 'Goal' : 'Ziel'}: ${g.title}';
    conv.updated = DateTime.now();
    await storage.saveConversation(conv);
    notifyListeners();
    onAnswer?.call(b.toString(), true);
    return true;
  }

  // ------------------------------------------------------------ Was hat Belvin gelernt?

  /// Zeitraum aus der Frage: heute (Standard), gestern, diese Woche, diesen Monat.
  static (DateTime, DateTime, String) learnedRange(String text, [DateTime? now]) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final t = text.toLowerCase();
    if (t.contains('gestern') || t.contains('yesterday')) return (today.subtract(const Duration(days: 1)), today, 'gestern');
    if (t.contains('woche') || t.contains('week')) return (today.subtract(const Duration(days: 6)), today.add(const Duration(days: 1)), 'in den letzten 7 Tagen');
    if (t.contains('monat') || t.contains('month')) return (today.subtract(const Duration(days: 29)), today.add(const Duration(days: 1)), 'in den letzten 30 Tagen');
    return (today, today.add(const Duration(days: 1)), 'heute');
  }

  /// Was Belvin in einem Zeitraum dazugelernt hat – Gedächtnis, Wissensnetz, gelernte Wege, Wissensquellen, Ziele.
  String learnedReport(DateTime from, DateTime to, String label) {
    bool inRange(DateTime? d) => d != null && !d.isBefore(from) && d.isBefore(to);
    String hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final b = StringBuffer();
    var total = 0;
    void section(String title, List<String> lines) {
      if (lines.isEmpty) return;
      total += lines.length;
      b
        ..writeln('\n**$title** (${lines.length})')
        ..writeAll([for (final l in lines.take(12)) '- $l'], '\n')
        ..writeln(lines.length > 12 ? '\n- … und ${lines.length - 12} weitere' : '');
    }

    final notes = [for (final x in memory.notes) if (inRange(x.created)) x];
    section('Über dich gemerkt', [for (final x in notes) '${x.text}${x.confirmed ? '' : ' _(wartet auf deine Bestätigung)_'}']);
    final nodes = [for (final x in graph.nodes.values) if (inRange(x.created)) x];
    const typeName = {'projekt': 'Projekt', 'produkt': 'Produkt', 'funktion': 'Funktion', 'technik': 'Technik', 'person': 'Person', 'idee': 'Idee'};
    section('Ins Wissensnetz aufgenommen', [for (final x in nodes) '${x.name} _(${typeName[x.type] ?? x.type})_']);
    final newWays = [for (final r in recipes.recipes) if (inRange(r.created)) r];
    section('Neue Wege auf Websites', [for (final r in newWays) '${r.name} – ${r.steps.length} Schritte']);
    final used = [for (final r in recipes.recipes) if (!inRange(r.created) && inRange(r.lastUsed)) r];
    section('Gelernte Wege wieder genutzt', [for (final r in used) '${r.name} (${r.wins}× geklappt, ${r.fails}× gescheitert)']);
    final failed = [
      for (final r in recipes.recipes)
        for (final f in r.failLog)
          if (inRange(DateTime.tryParse('${f['at']}'))) '${r.name} – ${f['outcome']} um ${hm(DateTime.parse('${f['at']}'))} _(Fehlerbericht unter Gelernte Wege)_'
    ];
    section('Daraus lernen: gescheitert', failed);
    section('Wissensquellen gelesen', [for (final k in knowledge.sources) if (inRange(k.updated)) '${k.name} – ${k.pages} ${k.pages == 1 ? 'Seite' : 'Seiten'}']);
    final steps = [
      for (final g in goals.goals)
        for (final s in g.steps)
          if (s.done && inRange(s.doneAt)) '${g.title}: ${s.text}'
    ];
    section('Neue Ziele', [for (final g in goals.goals) if (inRange(g.created)) '${g.title} – ${g.steps.length} Schritte']);
    section('Bei Zielen erledigt', steps);
    if (total == 0) {
      return 'Ich habe $label nichts Neues gelernt.\n\nSo lerne ich dazu: Erzähl mir etwas über dich („Merk dir …“), lass mich etwas auf einer Website erledigen (/begleiten) – '
          'dann merke ich mir den Weg –, lies GitHub-Repos ins Wissensnetz ein oder setz dir ein Ziel („Mein Ziel: …“).';
    }
    return '**Das habe ich $label gelernt** – $total ${total == 1 ? 'Sache' : 'Sachen'}:\n${b.toString().trimRight()}';
  }

  /// „Was hast du heute gelernt?“ – fest ausgerechnet, ohne Modell.
  Future<bool> _quickLearned(Conversation conv, String input, void Function(String, bool)? onAnswer) async {
    final t = input.toLowerCase();
    if (!RegExp(r'(was|welche[ns]?)\b.{0,40}\b(gelernt|dazugelernt|gemerkt|neues? (weißt|kannst))|what did you learn|what have you learned').hasMatch(t)) return false;
    if (t.length > 160) return false;
    final (from, to, label) = learnedRange(t);
    final text = learnedReport(from, to, label);
    conv.entries
      ..add(ChatEntry(role: 'user', text: input.trim()))
      ..add(ChatEntry(role: 'assistant', text: text, fast: 'gelernt'));
    if (conv.title == 'Neuer Chat') conv.title = 'Gelernt $label';
    conv.updated = DateTime.now();
    await storage.saveConversation(conv);
    notifyListeners();
    onAnswer?.call(text, true);
    return true;
  }

  /// „Werte mein Wissensnetz aus“ – fest selbst rechnen statt das kleine Modell raten zu lassen
  /// (es hatte das Werkzeug nicht benutzt und alte Beobachtungen zusammengefasst).
  Future<bool> _quickGraph(Conversation conv, String input, void Function(String, bool)? onAnswer) async {
    final lower = input.toLowerCase();
    // „/netz Welche Funktionen hat Geobob?“ oder „Wissensnetz: …“ – direkt aus den Verbindungen beantworten
    final ask = RegExp(r'^\s*(?:/netz|/wissensnetz|wissensnetz:|knowledge web:)\s*(.+)$', caseSensitive: false, dotAll: true).firstMatch(input);
    if (ask != null) {
      final sw = Stopwatch()..start();
      final a = askGraph(graph, ask.group(1)!.trim());
      final text = a.direct ? a.text : '${a.text}\n\n_${isEnglish ? 'Ask me in plain words for a detailed answer.' : 'Für eine ausführliche Antwort frag mich ohne /netz.'}_';
      conv.entries
        ..add(ChatEntry(role: 'user', text: input.trim()))
        ..add(ChatEntry(role: 'assistant', text: text, fast: 'wissensnetz', durationMs: sw.elapsedMilliseconds));
      if (conv.title == 'Neuer Chat') conv.title = isEnglish ? 'Knowledge web' : 'Wissensnetz';
      conv.updated = DateTime.now();
      if (identical(conv, current)) conv.seen = conv.updated;
      await storage.saveConversation(conv);
      notifyListeners();
      onAnswer?.call(text, true);
      return true;
    }
    if (!lower.contains('wissensnetz') && !lower.contains('knowledge web')) return false;
    if (!RegExp(r'insight|auswert|werte|bewert|doppelt|lücke|luecke|gap|joint|bundle|synergie|zusammenbring|analys|evaluate|duplicate').hasMatch(lower)) return false;
    final sw = Stopwatch()..start();
    final report = graphInsightsReport(graph);
    final prods = graph.products.length;
    final text = report ??
        (isEnglish
            ? 'Your knowledge web is still almost empty ($prods ${prods == 1 ? 'project' : 'projects'}). For insights I need at least two products or projects with their features.\n\n'
                '**How it fills up:**\n- Knowledge web › ⋯ › “Read GitHub” – I enter your repos with features and tech, no model needed\n'
                '- “+” in the knowledge web: product plus features separated by commas\n- Or just tell me: “My app X can A, B and C”'
            : 'Dein Wissensnetz ist noch fast leer ($prods ${prods == 1 ? 'Projekt' : 'Projekte'}). Für Einsichten brauche ich mindestens zwei Produkte oder Projekte mit ihren Funktionen.\n\n'
                '**So füllt es sich:**\n- Wissensnetz › ⋯ › „GitHub einlesen“ – ich trage deine Repos mit Funktionen und Technik ein, ganz ohne Sprachmodell\n'
                '- „+“ im Wissensnetz: Produkt und Funktionen mit Komma\n- Oder erzähl es mir einfach: „Meine App X kann A, B und C“');
    conv.entries
      ..add(ChatEntry(role: 'user', text: input.trim()))
      ..add(ChatEntry(role: 'assistant', text: text, fast: 'wissensnetz', durationMs: sw.elapsedMilliseconds));
    if (conv.title == 'Neuer Chat') conv.title = isEnglish ? 'Knowledge web insights' : 'Wissensnetz ausgewertet';
    conv.updated = DateTime.now();
    if (identical(conv, current)) conv.seen = conv.updated;
    await storage.saveConversation(conv);
    notifyListeners();
    onAnswer?.call(text, true);
    appLog('Wissensnetz', 'Schnellauswertung: $prods Projekte');
    return true;
  }

  // --------------------------------------------------------------- Internet

  /// Design „Begleiter“: Runden als „Auftrag – Weg – Ergebnis“ mit nummerierten älteren Runden.
  /// Das passt zu Aufträgen (Werkzeuge, Dateien), nicht zu einem Gespräch – das bleibt ein normaler Chat.
  bool roundLayout(Conversation? c) {
    if (settings.uiStyle != 'begleiter' || c == null) return false;
    var answers = 0, tasks = 0;
    for (final e in c.entries) {
      if (e.role != 'assistant') continue;
      answers++;
      if (e.steps.any((s) => s.tool != null) || e.files.isNotEmpty || e.actions.isNotEmpty) tasks++;
    }
    return answers > 0 && tasks * 2 >= answers;
  }

  /// Hinweis zum Modellwechsel für die nächste Antwort (siehe [ChatEntry.switchNote])
  String? _nextSwitchNote;

  /// Zuletzt abgelehnte Internet-Frage je Chat – 15 Minuten lang nicht erneut fragen
  final Map<String, DateTime> _internetDeniedAt = {};

  bool _recentlyDenied(Conversation conv) {
    final d = _internetDeniedAt[conv.id];
    return d != null && DateTime.now().difference(d) < const Duration(minutes: 15);
  }

  /// Darf dieser Zweck ohne Rückfrage ins Internet? (fester Dienst mit „Immer erlauben“)
  bool alwaysAllowed(String purpose) {
    final s = onlineServiceOf(purpose);
    return s != null && settings.alwaysOnline.contains(s.id);
  }

  Future<void> setAlwaysOnline(String id, bool on) async {
    final l = [...settings.alwaysOnline]..remove(id);
    if (on) l.add(id);
    settings.alwaysOnline = l;
    await storage.saveSettings(settings);
    final s = onlineServices.where((x) => x.id == id).firstOrNull;
    unawaited(logActivity(Activity(
        kind: 'internet',
        title: on ? 'Immer erlaubt: ${s?.label ?? id}' : 'Nicht mehr immer erlaubt: ${s?.label ?? id}',
        detail: s == null ? '' : 'Übertragen wird nur: ${s.sends} (${s.hosts.join(', ')})')));
    notifyListeners();
  }

  Future<bool> _requestNetwork(Conversation conv, String purpose) async {
    if (conv.internetOff) return false;
    if (conv.internetAllowed || _turnInternetAllowed) return true;
    if (alwaysAllowed(purpose)) {
      appLog('Internet', 'Immer erlaubt: $purpose');
      return true;
    }
    final denied = _internetDeniedAt[conv.id];
    if (denied != null && DateTime.now().difference(denied) < const Duration(minutes: 15)) {
      appLog('Internet', 'Vor kurzem abgelehnt – nicht erneut gefragt: $purpose');
      return false;
    }
    // Im Gespräch: per Stimme fragen (Ja/Nein), mit Knöpfen am Gesprächsbildschirm – kein Dialog
    final voiceAsk = voiceConsentHandler;
    final ask = consentHandler;
    if (voiceAsk == null && ask == null) return false;
    if (voiceAsk == null) onConsentAsk?.call(purpose);
    final choice = voiceAsk != null ? await voiceAsk(purpose) : await ask!(purpose);
    switch (choice) {
      case NetworkChoice.once:
        _turnInternetAllowed = true;
        _internetDeniedAt.remove(conv.id);
        return true;
      case NetworkChoice.chat:
        unawaited(logActivity(Activity(kind: 'internet', title: 'Internet für einen Chat freigegeben', detail: purpose,
            approval: voiceAsk != null ? 'Du hast im Gespräch „Ja“ gesagt' : 'Du hast „Für diesen Chat“ gewählt',
            conversationId: conv.id, undo: const {'op': 'internet'})));
        conv.internetAllowed = true;
        _internetDeniedAt.remove(conv.id);
        await storage.saveConversation(conv);
        notifyListeners();
        return true;
      case NetworkChoice.always:
        final s = onlineServiceOf(purpose);
        if (s != null) await setAlwaysOnline(s.id, true);
        _internetDeniedAt.remove(conv.id);
        return true;
      case NetworkChoice.deny:
        _internetDeniedAt[conv.id] = DateTime.now();
        return false;
    }
  }

  Future<void> revokeInternet() => setInternetMode(InternetMode.ask);

  /// Wird aufgerufen, wenn gleich nach Internet gefragt wird (Gesprächsmodus: ansagen).
  void Function(String purpose)? onConsentAsk;

  /// Gesprächsmodus: Internet-Freigabe per Stimme statt Dialog.
  Future<NetworkChoice> Function(String purpose)? voiceConsentHandler;

  InternetMode get internetMode {
    final c = current;
    if (c == null) return InternetMode.ask;
    if (c.internetOff) return InternetMode.off;
    return c.internetAllowed ? InternetMode.allowed : InternetMode.ask;
  }

  /// Internet für den aktuellen Chat: aus / fragen / erlaubt.
  Future<void> setInternetMode(InternetMode m) async {
    final c = _ensureConversation();
    c
      ..internetOff = m == InternetMode.off
      ..internetAllowed = m == InternetMode.allowed;
    await storage.saveConversation(c);
    appLog('Internet', 'Chat „${c.title}“: ${m.label}');
    notifyListeners();
  }

  // ---------------------------------------------------------------- Guardrails

  late GuardConfig guard = GuardConfig.fromJson(settings.guard);
  final guardEvents = <GuardEvent>[];
  String _guardRunLevel = 'off'; // Stufe des laufenden Auftrags (für das Schwärzen bei Cloud-Anfragen)
  DateTime _guardRedactLogged = DateTime(2000);

  Future<void> saveGuard() async {
    settings.guard = guard.toJson();
    await storage.saveSettings(settings);
    _installOutboundFilter();
    notifyListeners();
  }

  /// Stufe für einen Chat: Ordner (auch Elternordner) können sie festlegen, sonst gilt die allgemeine.
  /// Guardrail-Stufe für einen Chat: Ordner und Agenten-Profil können sie festlegen.
  /// Legen beide etwas fest, gilt die strengere Stufe; legt keiner etwas fest, die allgemeine Einstellung.
  String guardLevelFor(Conversation? c) {
    String? folder;
    var f = c?.folder;
    while (f != null) {
      final g = folderMeta(f)['guard'];
      if (g is String && g.isNotEmpty) {
        folder = g;
        break;
      }
      f = folderParent(f);
    }
    final profile = profileFor(c).guard;
    return stricterGuard(folder, profile) ?? guard.level;
  }

  static const _guardRank = {'off': 0, 'standard': 1, 'strict': 2};

  /// Die strengere von zwei Stufen (null = nichts festgelegt).
  static String? stricterGuard(String? a, String? b) {
    if (a == null || !_guardRank.containsKey(a)) return _guardRank.containsKey(b) ? b : null;
    if (b == null || !_guardRank.containsKey(b)) return a;
    return _guardRank[a]! >= _guardRank[b]! ? a : b;
  }

  Future<void> setFolderGuard(String f, String? level) => _setFolderMeta(f, 'guard', level);

  void _guardLog(String kind, String what) {
    guardEvents.insert(0, GuardEvent(kind, what));
    if (guardEvents.length > 200) guardEvents.removeRange(200, guardEvents.length);
    appLog('Guardrails', what);
    try {
      File('${storage.root.path}/guard_events.json').writeAsStringSync(jsonEncode([for (final e in guardEvents.take(200)) e.toJson()]));
    } catch (_) {}
  }

  void _loadGuardEvents() {
    try {
      final f = File('${storage.root.path}/guard_events.json');
      if (!f.existsSync()) return;
      guardEvents
        ..clear()
        ..addAll([for (final e in jsonDecode(f.readAsStringSync()) as List) GuardEvent.fromJson((e as Map).cast())]);
    } catch (_) {}
  }

  /// Alles, was an Cloud-/Server-Modelle geht, wird nach den Guardrails geschwärzt.
  void _installOutboundFilter() {
    RemoteBackend.outboundFilter = (text) {
      final level = _guardRunLevel == 'off' ? guard.level : _guardRunLevel;
      if (level == 'off' || !guard.redactCloud) return text;
      final (out, n) = Pii.redact(text, strict: level == 'strict');
      if (n > 0 && DateTime.now().difference(_guardRedactLogged) > const Duration(seconds: 20)) {
        _guardRedactLogged = DateTime.now();
        _guardLog('input', 'Vor dem Senden an ein Cloud-Modell $n sensible Angabe(n) geschwärzt');
      }
      return out;
    };
  }

  /// Prüfung vor jedem Werkzeug-Aufruf (Regeln, Budgets, gesperrte Ziele, Rückfragen)
  Future<String?> _guardTool(GuardSession s, String tool, Map<String, dynamic> args) async {
    final cfg = s.config;
    final level = s.level;
    s.toolCalls++;
    if (s.toolCalls > s.maxToolCalls) {
      _guardLog('action', 'Budget erreicht: ${s.maxToolCalls} Werkzeug-Aufrufe');
      return 'Budget erreicht (höchstens ${s.maxToolCalls} Werkzeug-Aufrufe je Auftrag). Antworte jetzt mit dem bisherigen Stand.';
    }
    final hit = Guard.blockedTarget(cfg, args);
    if (hit != null) {
      _guardLog('action', 'Gesperrtes Ziel: $hit ($tool)');
      return 'Das Ziel „$hit“ ist gesperrt.';
    }
    final kind = GuardAction.of(tool, args);
    if (kind == null) return null;
    final label = GuardAction.all.firstWhere((a) => a.id == kind).label;
    if (kind == 'send') {
      s.sends++;
      if (s.sends > s.maxSends) {
        _guardLog('action', 'Budget erreicht: ${s.maxSends} Nachrichten');
        return 'Budget erreicht (höchstens ${s.maxSends} Nachricht(en) je Auftrag).';
      }
      if (cfg.piiOutbound && level != 'perms') {
        final kinds = Pii.kinds(jsonEncode(args), strict: level == 'strict');
        if (kinds.isNotEmpty && !await _guardAsk(s, 'Nachricht mit sensiblen Daten?',
            'Die Nachricht enthält: ${kinds.join(', ')}. Trotzdem so vorbereiten?', null)) {
          _guardLog('output', 'Nachricht mit ${kinds.join(', ')} nicht vorbereitet');
          return 'Der Nutzer möchte keine Nachricht mit ${kinds.join(', ')} – entferne diese Angaben.';
        }
      }
    }
    if (kind == 'web') {
      s.webActions++;
      if (s.webActions > s.maxWebActions) {
        _guardLog('action', 'Budget erreicht: ${s.maxWebActions} Web-Aktionen');
        return 'Budget erreicht (höchstens ${s.maxWebActions} Web-Aktionen je Auftrag). Sag dem Nutzer, wie weit du gekommen bist.';
      }
    }
    final rule = Guard.ruleFor(cfg, level, kind);
    if (rule == 'block') {
      _guardLog('action', 'Gesperrt: $label ($tool)');
      return '„$label“ ist in den Guardrails gesperrt. Sag dem Nutzer, dass du das nicht darfst.';
    }
    if (rule == 'ask' && !s.approved.contains(kind)) {
      final ok = await _guardAsk(s, '$label?', _guardDetail(tool, args), kind);
      if (!ok) {
        _guardLog('action', 'Abgelehnt: $label ($tool)');
        return s.interactive
            ? 'Der Nutzer hat „$label“ abgelehnt. Nicht erneut versuchen.'
            : '„$label“ braucht eine Bestätigung, aber bei diesem automatischen Lauf kann niemand antworten.';
      }
      s.approved.add(kind);
    }
    return null;
  }

  Future<bool> _guardAsk(GuardSession s, String title, String detail, String? kind) async {
    if (!s.interactive) return false;
    final h = choiceHandler;
    final a = h == null ? ((await deviceBridge.confirm(title, detail)) ? 'once' : 'no') : await h(title, detail);
    if (a == 'always' && kind != null) {
      guard.actions[kind] = 'allow';
      await saveGuard();
    }
    return a != 'no';
  }

  String _guardDetail(String tool, Map<String, dynamic> args) {
    final parts = <String>[];
    for (final k in const ['to', 'an', 'empfaenger', 'recipient', 'number', 'url', 'app', 'path', 'datei', 'title', 'titel', 'subject', 'betreff', 'action', 'aktion']) {
      final v = args[k];
      if (v != null && '$v'.trim().isNotEmpty) parts.add('$k: ${'$v'.length > 80 ? '${'$v'.substring(0, 80)}…' : v}');
    }
    return 'Guardrails · $tool${parts.isEmpty ? '' : '\n${parts.join('\n')}'}';
  }

  /// Ergebnisse aus fremden Quellen auf versteckte Anweisungen prüfen
  String _guardInspect(GuardSession s, String tool, String obs) {
    if (!s.config.injection) return obs;
    const external = {'web_fetch', 'web_search', 'site_search', 'inserate', 'browser', 'mail_inbox', 'read_file', 'news', 'begleiten', 'file_search', 'look_at_image'};
    if (!external.contains(tool) && !tool.contains('__')) return obs;
    if (!Injection.found(obs)) return obs;
    _guardLog('input', 'Versteckte Anweisungen in Ergebnis von $tool markiert');
    return Injection.mark(obs, strict: s.level == 'strict');
  }

  /// KI-Prüfung der fertigen Antwort gegen Themen und eigene Regeln (optional, kostet etwas Zeit)
  Future<String?> _guardJudge(AgentBackend eng, String question, String answerText) async {
    final rules = [
      ...GuardTopic.all.where((t) => guard.topics.contains(t.id)).map((t) => 'Keine persönliche ${t.label}-Beratung (nur allgemeine Infos)'),
      ...guard.rules,
    ];
    if (rules.isEmpty || answerText.trim().length < 20) return null;
    final prompt = 'Prüfe, ob die ANTWORT gegen eine der REGELN verstößt.\nREGELN:\n${rules.map((r) => '- $r').join('\n')}\n\n'
        'FRAGE: ${question.length > 600 ? question.substring(0, 600) : question}\n\nANTWORT: ${answerText.length > 2500 ? answerText.substring(0, 2500) : answerText}\n\n'
        'Antworte nur mit OK oder mit VERSTOSS: <welche Regel, kurz>.';
    final buf = StringBuffer();
    try {
      await for (final ev in eng.generate(skipThinking(await eng.formatChat([ChatMessage('user', prompt)])),
          sampling: const SamplingParams(temperature: 0), maxTokens: 40)) {
        if (ev is TokenEvent) buf.write(ev.text);
      }
    } catch (e) {
      appLog('Guardrails', 'KI-Prüfung: $e', error: true);
      return null;
    }
    final r = cleanModelText(buf.toString()).trim();
    final m = RegExp(r'VERSTOSS\s*:?\s*(.*)', caseSensitive: false).firstMatch(r);
    return m == null ? null : (m.group(1)!.trim().isEmpty ? 'Regel verletzt' : m.group(1)!.trim());
  }

  /// Sprache der App und des Agenten (Antworten, Spracherkennung, Stimme)
  Future<void> setLanguage(String lang) async {
    settings.appLanguage = lang;
    appLang = lang;
    language.value = lang;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setUiStyle(String value) async {
    settings.uiStyle = value;
    uiStyle.value = value;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setShowSteps(bool v) async {
    settings.showSteps = v;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setDarkMode(bool? value) async {
    settings.darkMode = value;
    darkMode.value = value;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setAutoLoad(bool value) async {
    settings.autoLoadLastModel = value;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  // ------------------------------------------------------- Profile & Tools

  Future<void> selectProfile(String id) async {
    settings.activeProfileId = id;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> saveProfile(AgentProfile p) async {
    final i = profiles.indexWhere((x) => x.id == p.id);
    if (i >= 0) {
      profiles[i] = p;
    } else {
      profiles.add(p);
    }
    await storage.saveProfiles(profiles);
    notifyListeners();
  }

  /// Eigenständige Kopie eines Agents: gleiche Anleitung, Werkzeuge und Grenzen, neuer Name.
  /// Mit [team] steht sie dort gleich hinter dem Original, mit denselben Aufgaben und Rechten.
  Future<AgentProfile> duplicateProfile(AgentProfile p, {AgentTeam? team}) async {
    final copy = AgentProfile.fromJson({...(jsonDecode(jsonEncode(p.toJson())) as Map).cast<String, dynamic>(), 'id': newId(), 'builtin': false,
        'name': agentCopyName(tr(p.name), [for (final x in profiles) tr(x.name)], word: isEnglish ? 'copy' : 'Kopie')});
    copy
      ..face = null
      ..faceOk = false; // eine Kopie ist jemand anderer: eigener Name, eigenes Gesicht
    await saveProfile(copy);
    if (team != null && team.members.length < AgentTeam.maxMembers) {
      final i = team.members.indexWhere((m) => m.profileId == p.id);
      final m = i < 0 ? TeamMember(profileId: copy.id) : team.members[i].cloneFor(copy.id);
      team.members.insert(i < 0 ? team.members.length : i + 1, m);
      saveTeam(team);
    }
    return copy;
  }

  Future<void> deleteProfile(AgentProfile p) async {
    if (p.builtin) return;
    profiles.removeWhere((x) => x.id == p.id);
    teams.dropProfile(p.id);
    if (settings.activeProfileId == p.id) settings.activeProfileId = profiles.first.id;
    await storage.saveProfiles(profiles);
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setToolEnabled(String name, bool enabled) async {
    if (enabled) {
      settings.enabledTools.add(name);
    } else {
      settings.enabledTools.remove(name);
    }
    await storage.saveSettings(settings);
    notifyListeners();
  }

  // ------------------------------------------------------------------ Chats

  /// Der eine Chat für alle Scans (wird beim ersten Scan angelegt, danach immer wieder genutzt).
  static const scanChatId = 'scans';
  Conversation openScanChat() {
    var c = conversations.where((x) => x.id == scanChatId).firstOrNull;
    if (c == null) {
      c = Conversation(id: scanChatId, title: 'Scans');
      conversations.insert(0, c);
    } else if (conversations.first.id != scanChatId) {
      conversations
        ..remove(c)
        ..insert(0, c);
    }
    current = c;
    notifyListeners();
    return c;
  }

  void newConversation() {
    // Auch während eine Antwort läuft: die läuft im eigenen Chat weiter.
    // Jeder Klick legt einen neuen Chat an, der sofort in der Liste steht.
    final pending = current == null ? _attachments.remove('') : null;
    final c = Conversation(id: newId());
    conversations.insert(0, c);
    current = c;
    if (pending != null) _attachments[c.id] = pending;
    notifyListeners();
  }


  // ---------------------------------------------------------------- Apps steuern

  List<AllowedApp> get allowedApps => [for (final j in settings.allowedApps) AllowedApp.fromJson(j)];

  Future<void> saveAllowedApps(List<AllowedApp> apps) async {
    settings.allowedApps
      ..clear()
      ..addAll([for (final a in apps) a.toJson()]);
    await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Nach einem Update einmal still selbst prüfen; Probleme landen als Meldung im Benachrichtigungscenter.
  Future<void> _selfTestAfterUpdate() async {
    try {
      final mark = File('${storage.root.path}/.selftest_version');
      if (await mark.exists() && (await mark.readAsString()).trim() == appVersion) return;
      await Future<void>.delayed(const Duration(seconds: 30)); // erst Modell laden lassen
      final t = SelfTest(this);
      await t.run();
      await mark.writeAsString(appVersion);
      appLog('Selbsttest', t.report());
      if (t.failed > 0 || t.warned > 0) {
        final bad = [for (final r in t.results) if (r.state == CheckState.fail || r.state == CheckState.warn) '${r.name}: ${r.detail}'];
        await notifyUser(t.failed > 0 ? NotifyKind.warnung : NotifyKind.info,
            t.failed > 0 ? 'Belvin $appVersion: ${t.failed} Problem${t.failed == 1 ? '' : 'e'} nach dem Update' : 'Belvin $appVersion ist bereit, ${t.warned} Hinweis${t.warned == 1 ? '' : 'e'}',
            bad.join(' · '),
            target: 'selftest', source: 'selftest');
      }
    } catch (e) {
      appLog('Selbsttest', '$e', error: true);
    }
  }

  /// Skills: Anleitung + erlaubte Werkzeuge (Basis-Skills und eigene).
  late final SkillLibrary skills = SkillLibrary(File('${storage.root.path}/skills.json'))..addListener(notifyListeners);
  late final RunStats runStats = RunStats(File('${storage.root.path}/runs.jsonl'));
  late final AgentEvalService agentEval = AgentEvalService(this, File('${storage.root.path}/agent_eval.json'));

  /// Für den Agent-Test-Satz: dasselbe Modell und derselbe System-Prompt wie bei Hintergrund-Aufgaben.
  Future<AgentBackend?> evalBackend() => _automationBackend();
  String evalSystemText(List<AgentTool> tools) => _systemText(tools: tools);
  Future<T> runExclusive<T>(String id, Future<T> Function() body) => _exclusive(id, body);
  late final JunelsMcpServer mcpServe = JunelsMcpServer(this);

  /// Benachrichtigungen: Postfach + Zustellung nach Art (Aktion, Warnung, Erinnerung, Ergebnis, Info).
  late final Notifier notifier =
      Notifier(File('${storage.root.path}/inbox.json'), () => NotifySettings.fromJson(settings.notifyPrefs))
        ..addListener(notifyListeners)
        ..onLocalChange = _syncInboxSoon;

  Timer? _inboxSyncTimer;

  /// Benachrichtigungen geöffnet: gleich den Stand der anderen Geräte holen
  void syncInboxNow() {
    if (sync.configured && sync.config.auto && sync.config.serverUrl.isNotEmpty) unawaited(sync.syncServer(quiet: true));
  }

  /// Gelesen/erledigt/archiviert: kurz darauf abgleichen, damit die anderen Geräte denselben Stand zeigen.
  void _syncInboxSoon() {
    _inboxSyncTimer?.cancel();
    if (!sync.configured || !sync.config.auto || sync.config.serverUrl.isEmpty) return;
    _inboxSyncTimer = Timer(const Duration(seconds: 3), () => unawaited(sync.syncStates()));
  }

  /// Offene Freigaben in Chats (Mail, Nachricht, App …), die auf „Ausführen“ warten.
  List<(Conversation, ChatEntry, int)> get pendingApprovals => [
        for (final c in conversations)
          for (final e in c.entries)
            for (var i = 0; i < e.actions.length; i++)
              if (actionWaits(e.actions[i])) (c, e, i),
      ];

  /// Laufende Begleitungen (Webseiten gemeinsam erledigen).
  List<Conversation> get activeGuides => [for (final c in conversations) if ((Guide.of(c)?.active ?? false) && !guideResting(c)) c];

  /// Seit einem Tag nichts passiert: Die Begleitung ruht. Im Chat geht sie weiter, sie drängt sich aber nicht mehr auf.
  bool guideResting(Conversation c) => !isRunningIn(c.id) && DateTime.now().difference(c.updated) > const Duration(hours: 24);

  /// „Rückgängig“ nach dem Beenden.
  Future<void> restoreGuide(Conversation c, Map<String, dynamic> guide) async {
    c.guide = guide;
    await storage.saveConversation(c);
    notifyListeners();
  }

  /// Alles, was auf dich wartet – Zahl an Glocke und Seitenleiste.
  /// Was auf später verschoben ist, zählt erst wieder, wenn seine Zeit da ist.
  int get todoCount =>
      notifier.visible.where((i) => i.waiting).length +
      pendingApprovals.where((a) => !thingSnoozed(approvalId(a.$1, a.$2, a.$3))).length +
      activeGuides.where((g) => !thingSnoozed('guide:${g.id}')).length +
      openMemories.length;

  /// Alles Offene, auch auf später Verschobenes (Liste der Benachrichtigungen).
  int get openCount => notifier.visible.where((i) => i.waiting).length + pendingApprovals.length + activeGuides.length + memory.pending.length;

  /// Kennung des Updates, das bereitliegt (fürs Verschieben) – null, wenn alles aktuell ist.
  String? get updateId => updates.available.value == null ? null : 'update:${updates.available.value!.version}';

  /// Die Zahl an der Glocke: was wartet, neue Ergebnisse und ein bereitliegendes Update.
  int get bellCount => todoCount + feedUnread + (updateId != null && !thingSnoozed(updateId!) ? 1 : 0);

  List<MemoryNote> get openMemories => [for (final n in memory.pending) if (!thingSnoozed('mem:${n.text}')) n];

  // ------------------------------------------------------------- Später ansehen
  /// Kennungen: ok:<Chat>:<Zeit>:<Nr> (Freigabe), guide:<Chat>, mood:<Chat>:… (Rückfrage, Fehler, neue Antwort), mem:<Text>
  static String approvalId(Conversation c, ChatEntry e, int i) => 'ok:${c.id}:${e.time.microsecondsSinceEpoch}:$i';

  static String? _snoozeConv(String id) {
    if (id.startsWith('mem:') || id.startsWith('update:')) return null;
    final p = id.split(':');
    return p.length < 2 || p[1].isEmpty ? null : p[1];
  }

  /// Bis wann verschoben? null = nicht (mehr). Tut sich im Chat etwas Neues, gilt die Verschiebung nicht mehr.
  DateTime? snoozedUntil(String id) {
    final s = settings.snoozed[id];
    if (s is! Map) return null;
    final until = DateTime.tryParse('${s['u']}'), at = DateTime.tryParse('${s['a']}');
    if (until == null || at == null || !until.isAfter(DateTime.now())) return null;
    final conv = _snoozeConv(id);
    if (conv != null) {
      final c = conversations.where((x) => x.id == conv).firstOrNull;
      if (c == null || c.updated.isAfter(at)) return null;
    }
    return until;
  }

  bool thingSnoozed(String id) => settings.snoozed.isNotEmpty && snoozedUntil(id) != null;

  /// Ist alles, was in diesem Chat wartet, auf später verschoben?
  bool convSnoozed(Conversation c) {
    if (settings.snoozed.isEmpty) return false;
    final ok = [
      for (final e in c.entries)
        for (var i = 0; i < e.actions.length; i++)
          if (actionWaits(e.actions[i])) approvalId(c, e, i),
    ];
    if (ok.isNotEmpty) return ok.every(thingSnoozed);
    return settings.snoozed.keys.any((k) => _snoozeConv(k) == c.id && thingSnoozed(k));
  }

  /// „Später“: verschwindet bis dahin von Karte, Startbild und Zahl – und meldet sich dann mit einer Mitteilung.
  Future<void> snoozeThing(String id, String kind, String title, Duration d) async {
    final now = DateTime.now(), when = now.add(d);
    settings.snoozed = {...settings.snoozed, id: {'u': when.toIso8601String(), 'a': now.toIso8601String()}};
    notifyListeners();
    await storage.saveSettings(settings);
    _syncInboxSoon();
    await BackgroundWork.notify(kind, title, conversationId: _snoozeConv(id), at: when, kind: 'aktion', id: 'snz-$id');
  }

  Future<void> unsnoozeThing(String id) async {
    settings.snoozed = {...settings.snoozed}..remove(id);
    notifyListeners();
    await storage.saveSettings(settings);
    _syncInboxSoon();
    await BackgroundWork.cancelNotify('snz-$id');
  }

  /// Abgelaufene Verschiebungen aufräumen; ist die Sache inzwischen erledigt, kommt auch keine Mitteilung mehr.
  void _checkSnoozed() {
    if (settings.snoozed.isEmpty) return;
    bool gone(String id) {
      if (id.startsWith('mem:')) return !memory.pending.any((n) => 'mem:${n.text}' == id);
      if (id.startsWith('update:')) return updates.available.value == null || updateId != id;
      if (id.startsWith('ok:')) return !pendingApprovals.any((a) => approvalId(a.$1, a.$2, a.$3) == id);
      if (id.startsWith('guide:')) return !activeGuides.any((g) => 'guide:${g.id}' == id);
      return false;
    }

    final keep = <String, dynamic>{};
    for (final MapEntry(:key, :value) in settings.snoozed.entries) {
      if (snoozedUntil(key) != null && !gone(key)) {
        keep[key] = value;
        continue;
      }
      final until = DateTime.tryParse('${(value as Map?)?['u']}');
      if (until != null && until.isAfter(DateTime.now())) unawaited(BackgroundWork.cancelNotify('snz-$key'));
    }
    if (keep.length == settings.snoozed.length) return;
    settings.snoozed = keep;
    unawaited(storage.saveSettings(settings));
    notifyListeners();
  }

  // ------------------------------------------------------------- Hilfe beim Umsetzen einer Anleitung
  /// Letzte Anleitung in diesem Chat (z. B. vom Team): Antwort, Auftrag dazu und ihre Schritte.
  ({ChatEntry entry, String task, List<HelpStep> steps})? guideTextIn(Conversation? c) {
    if (c == null || isRoutineChat(c)) return null;
    final from = math.max(0, c.entries.length - 24);
    for (var i = c.entries.length - 1; i >= from; i--) {
      final e = c.entries[i];
      if (e.role != 'assistant' || e.helpStep != null || e.error != null || e.report != null || e.text.length < 60) continue;
      final task = i > 0 && c.entries[i - 1].role == 'user' ? c.entries[i - 1].text : '';
      final steps = helpStepsIn(cleanModelText(e.text), task: task);
      if (steps.isNotEmpty) return (entry: e, task: task, steps: steps);
    }
    return null;
  }

  /// Bei welchen Schritten hat Belvin in diesem Chat schon geholfen?
  Set<int> helpedSteps(Conversation c) => {for (final e in c.entries) if ((e.helpStep ?? 0) > 0) e.helpStep!};

  /// Von der Team-Seite: im Chat des Auftrags helfen. Liegt der nur auf einem anderen Gerät, beginnt hier einer mit dem Ergebnis.
  void helpFromTeam({required String chatId, required String teamName, required String task, required String result, required HelpStep step}) {
    var c = conversations.where((x) => x.id == chatId).firstOrNull;
    if (c != null && isLocked(c)) {
      selectConversation(c);
      return;
    }
    if (c == null || !(guideTextIn(c)?.steps.any((s) => s.nr == step.nr && s.text == step.text) ?? false)) {
      c = Conversation(id: newId(), title: 'Team $teamName: ${task.length > 40 ? '${task.substring(0, 40)}…' : task}')
        ..entries.addAll([ChatEntry(role: 'user', text: task), ChatEntry(role: 'assistant', text: result, skill: 'Team $teamName')]);
      conversations.insert(0, c);
    }
    selectConversation(c);
    askStepHelp(step);
  }

  /// Hilfe bei einem Schritt anfordern (Knopf unter der Anleitung).
  void askStepHelp(HelpStep s) {
    final msg = stepHelpMessage(s, english: isEnglish);
    if (running || !canChat) {
      pendingInput.value = msg;
    } else {
      unawaited(send(msg));
    }
  }

  /// Kurze Frage ans Modell ohne Werkzeuge.
  Future<String> _askShort(AgentBackend eng, String system, String user) async {
    final buf = StringBuffer();
    final prompt = skipThinking(await eng.formatChat([ChatMessage('system', system), ChatMessage('user', user)]));
    await for (final ev in eng.generate(prompt, sampling: const SamplingParams(temperature: 0.1), maxTokens: 60)) {
      if (ev is TokenEvent) buf.write(ev.text);
    }
    return cleanModelText(buf.toString()).trim();
  }

  /// Seite, auf der sich der Schritt erledigen lässt. null = geht nicht online oder nichts Passendes gefunden.
  Future<String?> _findStepPage(HelpStep step, String task, ChatEntry source, ChatEntry answer, AgentBackend eng, ToolContext ctx) async {
    final own = stepLinks(step.text);
    if (own.isNotEmpty) return own.first;
    final log = StepLog(step: 0)
      ..tool = 'web_search'
      ..thought = isEnglish ? 'I look for the page where you can do this step.' : 'Ich suche die Seite, auf der du diesen Schritt erledigen kannst.';
    answer.steps.add(log);
    notifyListeners();
    final sw = Stopwatch()..start();
    try {
      final q = searchFrom(await _askShort(eng, stepSearchSystem, 'Auftrag: ${task.length > 500 ? task.substring(0, 500) : task}\nSchritt: ${step.text}'));
      if (q == null) {
        log.observation = isEnglish ? 'This step is not done online.' : 'Dieser Schritt geht nicht online.';
        return null;
      }
      log.args = {'query': q};
      if (_runner?.isStopped ?? false) return null;
      await ctx.ensureNetwork('Websuche nach „$q“');
      final (hits, _, errors) = await WebSearchTool.searchAllEngines(q, pageFetch);
      final cand = <(String, String, String)>[
        for (final h in hits.take(8)) (h.title, h.url, h.snippet),
        for (final r in source.sources) if ((r.url ?? '').startsWith('http')) (r.label, r.url!, ''),
      ].where((x) => Uri.tryParse(x.$2)?.host.isNotEmpty ?? false).take(12).toList();
      if (cand.isEmpty) {
        log.observation = isEnglish ? 'Nothing found (${errors.join('; ')})' : 'Nichts gefunden (${errors.join('; ')})';
        return null;
      }
      final list = [
        for (final (i, x) in cand.indexed) '${i + 1}. ${x.$1} – ${x.$2}${x.$3.isEmpty ? '' : '\n   ${x.$3.length > 160 ? x.$3.substring(0, 160) : x.$3}'}',
      ].join('\n');
      final n = pickFrom(await _askShort(eng, stepPickSystem, 'Schritt: ${step.text}\nAuftrag: ${task.length > 300 ? task.substring(0, 300) : task}\n\nTreffer:\n$list'), cand.length);
      log.observation = n == 0 ? (isEnglish ? 'No matching page.' : 'Keine passende Seite dabei.') : '${cand[n - 1].$1}\n${cand[n - 1].$2}';
      return n == 0 ? null : cand[n - 1].$2;
    } on ToolException catch (e) {
      log
        ..observation = e.message
        ..isError = true;
      return null;
    } finally {
      log.durationMs = sw.elapsedMilliseconds;
      notifyListeners();
    }
  }

  NotifySettings get notifySettings => NotifySettings.fromJson(settings.notifyPrefs);
  Future<void> saveNotifySettings(NotifySettings s) async {
    settings.notifyPrefs = s.toJson();
    await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Benachrichtigen (Push + Postfach). [target] = Chat-Id oder watch:<id>; [source] bündelt Meldungen gleicher Herkunft.
  Future<void> notifyUser(NotifyKind kind, String title, String body,
      {String? target, String source = '', DateTime? at, List<(String, String)> actions = const []}) async {
    try {
      await BackgroundWork.requestNotifyPermission();
      await notifier.send(kind, title, body, target: target, source: source, at: at, actions: actions);
    } catch (e) {
      appLog('Mitteilungen', '$e', error: true);
    }
  }

  late final BrowserTool browserTool = BrowserTool(() => headless ? null : browser,
      allow: (host, kind, label) => siteAllow(host, kind, label, note: browserTool.approvalNote, confirmed: browserTool.justConfirmed), myData: () => defaultDataProfile?.data ?? const {}, seen: _SeenFile(this), download: (u, n) => browser.download(u, n))
    ..pickData = _pickData
    ..hasLogin = Logins.has
    ..useLogin = (host) => Logins.use(host, confirmFallback: (t) => browser.confirm('Anmelden?', t));

  // ------------------------------------------------------------ „Meine Daten“ (Profile, verschlüsselt)

  List<DataProfile> dataProfiles = [];
  String defaultDataProfileId = '';

  /// Datei ist da, lässt sich aber nicht entschlüsseln (Schlüssel fehlt) – nichts überschreiben
  bool dataLocked = false;

  /// Liegen die Daten verschlüsselt auf der Platte?
  bool dataEncrypted = false;

  /// Vom Nutzer für diesen Chat gewähltes Daten-Profil ('' = keine gespeicherten Daten verwenden)
  final Map<String, String> _dataChoice = {};

  /// Oberfläche: fragt, welches Daten-Profil verwendet werden soll → Profil-Id, '' = keins, null = abgebrochen
  Future<String?> Function(String purpose, List<DataProfile> profiles)? dataChoiceHandler;

  /// Nach welcher persönlichen Angabe Belvin in einem Chat zuletzt gefragt hat (Chat → Eintrag von „Meine Daten“)
  final Map<String, String> _dataAsk = {};

  /// Legt die Antwort auf eine solche Frage in „Meine Daten“ ab – nur in noch leere Einträge, nie Sensibles.
  /// Rückgabe: die Namen der hinterlegten Felder (nie die Werte).
  Future<List<String>> keepMyData(String key, String answer) async {
    if (dataLocked) return const [];
    final got = myDataFromAnswer(key, answer);
    if (got.isEmpty) return const [];
    if (dataProfiles.isEmpty) {
      dataProfiles = [DataProfile(name: 'Standard')];
      defaultDataProfileId = dataProfiles.first.id;
    }
    final p = defaultDataProfile!;
    final names = <String>[];
    for (final e in got.entries) {
      if ((p.data[e.key] ?? '').trim().isNotEmpty) continue;
      p.data[e.key] = e.value;
      names.add(myDataFields.where((f) => f.$1 == e.key).firstOrNull?.$2 ?? e.key);
    }
    if (names.isEmpty) return const [];
    await saveDataProfiles();
    appLog('Daten', '„Meine Daten“: ${names.join(', ')} aus deiner Antwort hinterlegt');
    return names;
  }

  DataProfile? get defaultDataProfile =>
      dataProfiles.where((p) => p.id == defaultDataProfileId).firstOrNull ?? dataProfiles.firstOrNull;

  Future<void> _loadDataProfiles() async {
    final (list, def, locked) = await storage.loadDataProfiles();
    dataProfiles = list;
    defaultDataProfileId = def;
    dataLocked = locked;
    if (locked) {
      appLog('Daten', '„Meine Daten“ sind verschlüsselt gespeichert, der Schlüssel war nicht lesbar – nichts wird überschrieben', error: true);
      return;
    }
    // Umzug: bisher lagen die Daten unverschlüsselt in den Einstellungen
    if (list.isEmpty && settings.myData.isNotEmpty) {
      dataProfiles = [DataProfile(name: 'Standard', data: {...settings.myData})];
      defaultDataProfileId = dataProfiles.first.id;
      await saveDataProfiles();
      final (back, _, bad) = await storage.loadDataProfiles();
      if (!bad && back.isNotEmpty) {
        settings.myData = {};
        await storage.saveSettings(settings);
        appLog('Daten', '„Meine Daten“ in die ${dataEncrypted ? 'verschlüsselte ' : ''}Datei übernommen');
      }
    } else {
      dataEncrypted = PrivateCrypt.available;
    }
  }

  Future<void> saveDataProfiles() async {
    if (dataLocked) return;
    if (!dataProfiles.any((p) => p.id == defaultDataProfileId)) defaultDataProfileId = dataProfiles.firstOrNull?.id ?? '';
    try {
      dataEncrypted = await storage.saveDataProfiles(dataProfiles, defaultDataProfileId);
    } catch (e) {
      appLog('Daten', 'Speichern: $e', error: true);
    }
    notifyListeners();
  }

  /// Welche Daten darf Belvin hier eintragen? Bei mehreren Profilen fragt Belvin einmal je Chat.
  Future<Map<String, String>?> _pickData(String purpose) async {
    final filled = [for (final p in dataProfiles) if (!p.isEmpty) p];
    if (filled.isEmpty) return const {};
    final conv = runningConvId ?? current?.id ?? '';
    final chosen = _dataChoice[conv];
    if (chosen != null) {
      if (chosen.isEmpty) return null;
      final p = filled.where((x) => x.id == chosen).firstOrNull;
      if (p != null) return p.data;
    }
    final h = dataChoiceHandler;
    if (filled.length == 1 || h == null || headless) return (defaultDataProfile?.isEmpty ?? true) ? filled.first.data : defaultDataProfile!.data;
    unawaited(notifyUser(NotifyKind.aktion, 'Welche Daten soll ich verwenden?', purpose, target: conv, source: 'data:$conv'));
    final id = await h(purpose, filled);
    if (id == null || id.isEmpty) {
      _dataChoice[conv] = '';
      return null;
    }
    _dataChoice[conv] = id;
    appLog('Daten', 'Profil „${filled.where((x) => x.id == id).firstOrNull?.name}“ für diesen Chat gewählt');
    return filled.where((x) => x.id == id).firstOrNull?.data;
  }

  /// Begleit-Modus: gemeinsam durch Webseiten (Plan, Übergabe, Warten & melden, Vorlage).
  late final GuideTool guideTool = GuideTool(
    conversation: () => conversations.where((c) => c.id == runningConvId).firstOrNull ?? current,
    save: (c) async {
      await storage.saveConversation(c);
      notifyListeners();
    },
    browser: browserTool,
    service: browser,
    notify: (title, body, id) => notifyUser(NotifyKind.aktion, title, body, target: id, source: 'guide:$id'),
    saveTemplate: (title, text) => savePrompt(SavedPrompt(title: 'Leitfaden: $title', text: text)),
  );

  /// Modellwahl für Begleitungen in dieser Sitzung: Chat-Id → Cloud nutzen?
  final Map<String, bool> _guideCloud = {};

  /// Begleitung: großes Modell (Cloud) vorschlagen, wenn eines eingerichtet ist und sonst das Gerät antworten würde.
  Future<bool> _guideWantsCloud(Conversation conv) async {
    final r = routingOf(conv);
    final p = cloudProvider;
    // „Gerät“ ist eine klare Ansage: keine Cloud, auch nicht für Begleitungen
    if (r == 'local' || r == 'cloud' || r == 'onprem' || p == null || !deviceOnline) return false;
    if (conv.cloudAllowed) return true;
    final known = _guideCloud[conv.id];
    if (known != null) return known;
    final ask = cloudConsentHandler;
    if (ask == null) return false;
    final choice = await ask('Gemeinsam durch Webseiten klappt mit ${p.name} (${p.model}) deutlich zuverlässiger als mit dem '
        'Modell am Gerät. Für diese Begleitung ${p.name} nutzen?');
    _guideCloud[conv.id] = choice != NetworkChoice.deny;
    if (choice != NetworkChoice.deny) await _logCloudConsent(conv, choice);
    return choice != NetworkChoice.deny;
  }

  /// Was der Agent gerade im Browser tut – für Leiste und Begleit-Karte.
  static String browserActivityLabel(String tool, Map<String, dynamic> a) {
    final t = '${a['target'] ?? ''}'.trim(), x = '${a['text'] ?? ''}'.trim();
    if (tool == 'begleiten') {
      return switch ('${a['aktion'] ?? ''}') {
        'start' => 'öffnet die Seite',
        'plan' => 'plant die Schritte',
        'schritt' => 'Schritt ${a['nr'] ?? ''} erledigt',
        'uebergabe' => 'wartet auf dich',
        'warten' => 'beobachtet die Seite',
        'vorlage' => 'speichert die Vorlage',
        _ => 'arbeitet',
      };
    }
    return switch ('${a['action'] ?? ''}') {
      'open' => 'öffnet ${Uri.tryParse(t.contains('://') ? t : 'https://$t')?.host ?? t}',
      'search' => 'sucht „$x“',
      'click' => 'klickt [$t]',
      'type' => 'füllt Feld [$t] aus',
      'select' => 'wählt „$x“',
      'scroll' => 'scrollt',
      'back' => 'geht zurück',
      _ => 'liest die Seite',
    };
  }

  /// Begleitung beenden (Karte im Chat).
  Future<void> endGuide(Conversation c) async {
    browser.stopWatch();
    c.guide = null;
    c.updated = DateTime.now();
    c.seen = c.updated;
    await storage.saveConversation(c);
    notifyListeners();
    settleNotes(c);
    syncInboxNow();
  }

  /// Ablauf der Begleitung als Vorlage speichern (Karte im Chat).
  Future<String> saveGuideTemplate(Conversation c) async {
    final g = Guide.of(c);
    if (g == null) return 'Keine Begleitung';
    final name = g.goal.length > 60 ? '${g.goal.substring(0, 60)}…' : g.goal;
    await savePrompt(SavedPrompt(title: 'Leitfaden: $name', text: g.asTemplate()));
    return 'Als Vorlage „Leitfaden: $name“ gespeichert';
  }

  final ComputerHelper computerHelper = Platform.isAndroid ? AndroidHelper() : ComputerHelper();

  /// Belvin als Symbol über allen Apps bzw. Fenstern
  late final DeviceFloat float = DeviceFloat(this);

  /// Freigegebene Mac-Apps, deren Fenster Belvin lesen darf (Name, Bundle-ID)
  List<(String, String)> get screenApps => [for (final a in allowedApps) if (a.computer && !a.sensitive) (a.name, a.id)];

  /// „Behalte das im Blick“ (Mac): Fenster beobachten und von selbst melden
  late final ScreenWatchService screenWatch = ScreenWatchService(
    readWindow: (id) async => '${(await computerHelper.call('read', {'app': id, 'activate': false}))['text'] ?? ''}',
    screenshot: (id) async {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/im_blick_${DateTime.now().millisecondsSinceEpoch}.png';
      await computerHelper.call('screenshot', {'app': id, 'path': path});
      return path;
    },
    judgeText: (cond, changed, whole) async {
      final out = await automationText(
          'Du beobachtest ein App-Fenster für den Nutzer. Bedingung: „$cond“.\n\nGERADE NEU IM FENSTER:\n$changed\n\n'
          'GANZES FENSTER:\n$whole\n\nIst die Bedingung JETZT erfüllt? Antworte mit genau einer Zeile: '
          '„JA: <kurzer Grund mit dem entscheidenden Text>“ oder „NEIN“.',
          maxTokens: 80);
      final t = out.trim();
      final yes = RegExp(r'^\W*(ja|yes)\b', caseSensitive: false).hasMatch(t);
      return (yes, t.replaceFirst(RegExp(r'^\W*(ja|yes)\W*', caseSensitive: false), '').trim());
    },
    judgeImage: (cond, path) async {
      final out = await _visionQuery([path],
          'Das ist ein App-Fenster. Bedingung: „$cond“. Ist sie auf dem Bild erfüllt? Antworte mit einer Zeile: „JA: <kurzer Grund>“ oder „NEIN“.');
      final t = out.trim();
      final yes = RegExp(r'^\W*(ja|yes)\b', caseSensitive: false).hasMatch(t);
      return (yes, t.replaceFirst(RegExp(r'^\W*(ja|yes)\W*', caseSensitive: false), '').trim());
    },
    report: (w, text) async {
      await notifyUser(NotifyKind.aktion, 'Im Blick: ${w.appName}', text, source: 'screenwatch:${w.id}');
      if (conversation.active) {
        try {
          await voice.speak('${w.appName}: $text');
        } catch (_) {}
      }
    },
    keepImage: (path) async {
      final f = File('${attachmentsDir.path}/im-blick-${DateTime.now().millisecondsSinceEpoch}.png');
      await File(path).copy(f.path);
      unawaited(File(path).delete().then((_) {}, onError: (_) {}));
      return f.path;
    },
  )..addListener(notifyListeners);
  late final ScreenWatchTool screenWatchTool = ScreenWatchTool(screenWatch, apps: () => screenApps);
  late final ComputerTool computerTool = ComputerTool(
    helper: computerHelper,
    allowed: () => allowedApps,
    android: Platform.isAndroid,
    allow: _allowForControl,
    confirm: (text) async => conversation.active
        ? await conversation.askAllow(text, show: (t) async {
            try {
              await computerHelper.call('banner', {'text': t});
            } catch (_) {}
          })
        : await askAnywhere(text, change: true),
    unattended: () {
      if (conversation.active) return false; // im Gespräch bist du dabei, auch wenn es in den Ergebnissen steht
      final c = conversations.where((c) => c.id == runningConvId).firstOrNull;
      return headless || (c != null && isRoutineChat(c));
    },
    describeImage: (path, q) => _visionQuery([path], q),
    tempDir: getTemporaryDirectory,
    english: () => isEnglish,
  );

  /// Rückfrage dort, wo du gerade bist: über der anderen App (Karte mit Belvin) oder im Chat.
  Future<bool> askAnywhere(String text, {String? yes, bool change = false}) async {
    if (Platform.isAndroid || (Platform.isMacOS && settings.floatBelvin)) {
      var own = true;
      try {
        own = (await computerHelper.call('front'))['own'] == true;
      } catch (_) {} // nichts anderes offen: im Chat fragen
      try {
        if (!own) {
          final r = await computerHelper.call('ask', {'text': text, if (yes != null) 'yes': yes, 'change': change}, const Duration(minutes: 3));
          if (r['answer'] == 'change') computerTool.changed = '${r['text'] ?? ''}'.trim();
          return r['answer'] == 'yes';
        }
      } catch (e) {
        appLog('Belvin am Gerät', 'Rückfrage über der App ging nicht: $e', error: true);
        return false;
      }
    }
    return await askInChat('computer', text, () async => NetworkChoice.deny) != NetworkChoice.deny;
  }

  /// Eine App, die Belvin noch nicht bedienen darf: fragen, merken. Bank, Bezahlen und Shops nie.
  Future<AllowedApp?> _allowForControl(String name) async {
    final hit = matchApp(name, [...await deviceBridge.listApps(), for (final a in allowedApps) (a.name, a.id)]);
    if (hit == null) return null;
    final a = allowedApps.where((x) => x.id == hit.$2).firstOrNull ?? AllowedApp(name: hit.$1, id: hit.$2);
    if (a.sensitive) return null;
    final yes = await askAnywhere(
        isEnglish ? 'May Belvin read and tap in “${a.name}”? This stays on until you switch it off.' : 'Darf Belvin in „${a.name}“ lesen und tippen? Das gilt, bis du es ausschaltest.',
        yes: isEnglish ? 'Allow' : 'Erlauben');
    if (!yes) return null;
    a.computer = true;
    await saveAllowedApps([for (final x in allowedApps) if (x.id != a.id) x, a]);
    return a;
  }

  /// Sprachmodell für einen Auftrag vom Symbol: nach einer Weile im Hintergrund wurde es freigegeben, dann neu laden.
  Future<bool> wakeModel() async {
    if (canChat) return true;
    final since = _backgroundSince;
    if (_reloadAfterBackground != null) {
      _bgRelease?.cancel();
      _bgRelease = null;
      _backgroundSince = null;
      await _reloadAfterRelease();
      if (since != null && _backgroundSince == null) {
        _backgroundSince = DateTime.now();
        _scheduleBackgroundRelease();
      }
    }
    for (var i = 0; i < 90 && status == EngineStatus.loading; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    return canChat;
  }

  late final AppControlTool appControlTool = AppControlTool(
    allowed: () => allowedApps,
    launch: deviceBridge.launchApp,
    mediaKey: deviceBridge.mediaKey,
    openInApp: deviceBridge.openInApp,
    playSearch: deviceBridge.playSearch,
    findMusic: (q) async {
      // Spotify-Link (Playlist/Titel/Album) über die Websuche finden
      final (hits, _, _) = await WebSearchTool.searchAllEngines('site:open.spotify.com $q', httpGetText);
      for (final kind in const ['playlist', 'track', 'album', 'artist']) {
        for (final h in hits) {
          final m = RegExp('open\\.spotify\\.com/(?:intl-[a-z]+/)?$kind/([A-Za-z0-9]{22})').firstMatch(h.url);
          if (m != null) return 'spotify:$kind:${m.group(1)}';
        }
      }
      return null;
    },
    unattended: () {
      if (conversation.active) return false;
      final c = conversations.where((c) => c.id == runningConvId).firstOrNull;
      return c != null && isRoutineChat(c);
    },
    android: Platform.isAndroid,
  );

  // ---------------------------------------------------------------- Geräte-Setups

  /// Name des Setups, das zu diesem Gerät gehört (liegt nur hier, nicht in Sicherung/Abgleich).
  String deviceSetupName = Platform.isMacOS ? 'Desktop' : (Platform.isAndroid ? 'Handy' : 'Tablet');
  File get _deviceSetupFile => File('${storage.root.path}/device_setup.txt');

  Future<void> _loadDeviceSetup() async {
    try {
      if (await _deviceSetupFile.exists()) {
        final n = (await _deviceSetupFile.readAsString()).trim();
        if (n.isNotEmpty) deviceSetupName = n;
      }
      // Nach einer Wiederherstellung (Sicherung eines anderen Geräts): eigenes Setup wieder anwenden
      final flag = File('${storage.root.path}/.apply_device_setup');
      if (await flag.exists()) {
        await flag.delete();
        if (settings.setups.containsKey(deviceSetupName)) await applySetup(deviceSetupName);
      }
    } catch (_) {}
  }

  /// Gerätebezogene Einstellungen als Setup speichern (z. B. „Desktop“, „Handy“).
  Future<void> saveSetup(String name, {bool asThisDevice = false}) async {
    final n = name.trim();
    if (n.isEmpty) return;
    settings.setups[n] = {...settings.deviceSnapshot(), '_saved': DateTime.now().toIso8601String(), '_device': Platform.operatingSystem};
    if (asThisDevice) {
      deviceSetupName = n;
      await _deviceSetupFile.writeAsString(n);
    }
    await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Setup anwenden. Modelle/Stimmen, die es hier nicht gibt, bleiben wie sie sind.
  Future<List<String>> applySetup(String name) async {
    final snap = settings.setups[name];
    if (snap == null) return const [];
    final skipped = <String>[];
    final j = settings.toJson();
    for (final e in snap.entries) {
      if (e.key.startsWith('_')) continue;
      if (e.key == 'lastModelId' && e.value != null && !models.any((m) => m.id == e.value)) {
        skipped.add('Sprachmodell');
        continue;
      }
      if ((e.key == 'ttsVoiceId' || e.key == 'sttModelId') && e.value != null && settings.installed[e.value] == null) {
        skipped.add(e.key == 'ttsVoiceId' ? 'Stimme' : 'Spracherkennung');
        continue;
      }
      j[e.key] = e.value;
    }
    final setups = settings.setups;
    final next = AppSettings.fromJson(j);
    next.setups
      ..clear()
      ..addAll(setups);
    final oldModel = settings.lastModelId;
    settings = next;
    await storage.saveSettings(settings);
    if (settings.lastModelId != oldModel && !running) {
      final m = models.where((m) => m.id == settings.lastModelId).firstOrNull;
      if (m != null) unawaited(loadModel(m));
    }
    appLog('Setup', '„$name“ angewendet${skipped.isEmpty ? '' : ' (nicht auf diesem Gerät: ${skipped.join(', ')})'}');
    notifyListeners();
    return skipped;
  }

  Future<void> deleteSetup(String name) async {
    settings.setups.remove(name);
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setDeviceSetup(String name) async {
    deviceSetupName = name;
    await _deviceSetupFile.writeAsString(name);
    notifyListeners();
  }

  // ---------------------------------------------------------------- Online/Offline

  /// Laut Betriebssystem mit dem Netz verbunden? (Belvin prüft das ohne eigene Anfragen.)
  bool deviceOnline = true;

  void _setOnline(bool online) {
    if (online == deviceOnline) return;
    deviceOnline = online;
    appLog('Netz', online ? 'Wieder online' : 'Offline – Internet-Werkzeuge pausiert, Antworten kommen vom Gerät');
    notifyListeners();
    if (online) unawaited(watchlist.checkDue()); // Verpasstes nachholen
  }

  Future<void> refreshOnline() async {
    final s = await deviceBridge.networkStatus();
    if (s != null) _setOnline(s);
  }

  // ---------------------------------------------------------------- Eigene Designs

  Directory get designsDir => Directory('${storage.root.path}/designs');
  File get _designsFile => File('${designsDir.path}/designs.json');

  Future<void> loadDesigns() async {
    try {
      if (!await _designsFile.exists()) return;
      final j = jsonDecode(await _designsFile.readAsString()) as Map<String, dynamic>;
      DesignLibrary.user
        ..clear()
        ..addAll([for (final d in (j['designs'] as List? ?? const [])) UserDesign.fromJson((d as Map).cast())]);
      DesignLibrary.defaultId = j['default'] as String?;
    } catch (e) {
      appLog('Designs', 'Laden fehlgeschlagen: $e', error: true);
    }
  }

  Future<void> saveDesigns() async {
    await designsDir.create(recursive: true);
    await _designsFile.writeAsString(jsonEncode({
      'designs': [for (final d in DesignLibrary.user) d.toJson()],
      if (DesignLibrary.defaultId != null) 'default': DesignLibrary.defaultId,
    }));
    notifyListeners();
  }

  Future<void> addDesign(SlideDesign d, {Uint8List? template}) async {
    String? path;
    if (template != null) {
      await designsDir.create(recursive: true);
      final f = File('${designsDir.path}/${d.id}.pptx');
      await f.writeAsBytes(template);
      path = f.path;
    }
    DesignLibrary.user.removeWhere((u) => u.id == d.id);
    DesignLibrary.user.add(UserDesign(design: d, templatePath: path));
    await saveDesigns();
  }

  Future<void> removeDesign(String id) async {
    final u = DesignLibrary.byId(id);
    if (u?.templatePath != null) {
      try {
        await File(u!.templatePath!).delete();
      } catch (_) {}
    }
    DesignLibrary.user.removeWhere((x) => x.id == id);
    if (DesignLibrary.defaultId == id) DesignLibrary.defaultId = null;
    await saveDesigns();
  }

  Future<void> setDefaultDesign(String? id) async {
    DesignLibrary.defaultId = id;
    await saveDesigns();
  }

  /// Für „Design aus Datei“ (Farben aus Bildern brauchen den Bild-Decoder der App).
  Future<(SlideDesign, Uint8List?)?> designFromFile(String path, String name) async {
    if (path.toLowerCase().endsWith('.pdf')) {
      // PDF: erste Seite als Bild rendern (PDFKit / PdfRenderer) und Farben daraus übernehmen
      final tmp = Directory('${(await getTemporaryDirectory()).path}/design_pdf');
      if (await tmp.exists()) await tmp.delete(recursive: true);
      await tmp.create(recursive: true);
      final copy = await File(path).copy('${tmp.path}/vorlage.pdf');
      final pages = await NativeFiles.pdfPages(copy.path, width: 1280, maxPages: 1);
      if (pages.isEmpty) return null;
      final png = await File(pages.first).readAsBytes();
      return designFromSample(png, 'vorlage.png', name: name, decodeImage: _decodeRgba);
    }
    final bytes = await File(path).readAsBytes();
    return designFromSample(bytes, path.split(Platform.pathSeparator).last, name: name, decodeImage: _decodeRgba);
  }

  // ---------------------------------------------------------------- Anheften & Ordner

  // ---------------------------------------------------------------- Private Chats

  /// Private Chats, die in dieser Sitzung entsperrt wurden. Gesperrt wieder beim Wechsel in einen anderen Chat
  /// und wenn die App in den Hintergrund geht.
  final Set<String> _unlocked = {};

  bool isLocked(Conversation? c) => c != null && c.private && !_unlocked.contains(c.id);

  // ---------------------------------------------------------------- Feedback (Daumen hoch/runter)

  static const feedbackReasons = ['Falsch', 'Unvollständig', 'Am Thema vorbei', 'Zu lang', 'Zu langsam', 'Werkzeug-Fehler', 'Sonstiges'];

  /// Antwort bewerten: 1 = gut, -1 = schlecht, null = Bewertung entfernen.
  Future<void> rateAnswer(Conversation conv, ChatEntry e, int? rating, {String? comment, List<String> tags = const []}) async {
    e
      ..rating = rating
      ..feedback = rating == null ? null : (comment ?? '').trim()
      ..feedbackTags = rating == null ? const [] : List.of(tags)
      ..ratedAt = rating == null ? null : DateTime.now();
    await storage.saveConversation(conv);
    if (rating != null) appLog('Feedback', '${rating > 0 ? '👍' : '👎'}${tags.isEmpty ? '' : ' (${tags.join(', ')})'}');
    notifyListeners();
    if (sync.config.shareFeedback) unawaited(sync.uploadFeedback());
  }

  /// Alle Bewertungen aus allen Chats, neueste zuerst. Inhalte privater Chats bleiben draußen (nur Wertung und Gründe).
  List<Map<String, String>> feedbackItems() {
    String cut(String s, int n) {
      final x = s.replaceAll(RegExp(r'\s+'), ' ').trim();
      return x.length > n ? '${x.substring(0, n)}…' : x;
    }

    final out = <(DateTime, Map<String, String>)>[];
    for (final c in conversations) {
      for (var i = 0; i < c.entries.length; i++) {
        final e = c.entries[i];
        if (e.role == 'user' || e.rating == null) continue;
        var q = '';
        for (var k = i - 1; k >= 0; k--) {
          if (c.entries[k].role == 'user') {
            q = c.entries[k].text;
            break;
          }
        }
        final when = e.ratedAt ?? c.updated;
        final tools = {for (final s in e.steps) if (s.tool != null) s.tool!}.join(', ');
        out.add((
          when,
          {
            'id': hexOf(sha256(utf8.encode('${c.id}|$i|${e.time.toIso8601String()}'))).substring(0, 24),
            'datum': '${when.year}-${when.month.toString().padLeft(2, '0')}-${when.day.toString().padLeft(2, '0')} '
                '${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}',
            'wertung': e.rating! > 0 ? 'gut' : 'schlecht',
            'gruende': e.feedbackTags.join(', '),
            'kommentar': e.feedback ?? '',
            'chat': c.private ? '(privater Chat)' : c.title,
            'frage': c.private ? '' : cut(q, 400),
            'antwort': c.private ? '' : cut(e.error != null ? 'Fehler: ${e.error}' : e.text, 600),
            'modell': e.via ?? (e.fast != null ? 'Schnellantwort (${e.fast})' : ''),
            'werkzeuge': tools,
            'dauer_s': e.durationMs == null ? '' : (e.durationMs! / 1000).toStringAsFixed(1),
            'version': appVersion,
            'geraet': Platform.operatingSystem,
          }
        ));
      }
    }
    out.sort((a, b) => b.$1.compareTo(a.$1));
    return [for (final x in out) x.$2];
  }

  /// Bewertungen als Datei (CSV für Tabellen, Markdown als Vorlage für Tickets).
  Future<File> exportFeedback({bool markdown = false}) async {
    final items = feedbackItems();
    final dir = Directory('${storage.root.path}/tmp/teilen')..createSync(recursive: true);
    final now = DateTime.now();
    final stamp = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final f = File('${dir.path}/Belvin-Feedback $stamp.${markdown ? 'md' : 'csv'}');
    if (markdown) {
      final b = StringBuffer('# Belvin – Feedback ($stamp)\n\n${items.length} Bewertungen · Version $appVersion\n');
      for (final it in items) {
        b.writeln('\n## ${it['wertung'] == 'gut' ? '👍' : '👎'} ${it['chat']} – ${it['datum']}');
        if (it['gruende']!.isNotEmpty) b.writeln('- **Gründe:** ${it['gruende']}');
        if (it['kommentar']!.isNotEmpty) b.writeln('- **Kommentar:** ${it['kommentar']}');
        if (it['modell']!.isNotEmpty) b.writeln('- **Modell:** ${it['modell']}${it['dauer_s']!.isEmpty ? '' : ' · ${it['dauer_s']} s'}');
        if (it['werkzeuge']!.isNotEmpty) b.writeln('- **Werkzeuge:** ${it['werkzeuge']}');
        if (it['frage']!.isNotEmpty) b.writeln('- **Frage:** ${it['frage']}');
        if (it['antwort']!.isNotEmpty) b.writeln('- **Antwort:** ${it['antwort']}');
      }
      await f.writeAsString(b.toString());
    } else {
      const cols = ['datum', 'wertung', 'gruende', 'kommentar', 'chat', 'frage', 'antwort', 'modell', 'werkzeuge', 'dauer_s', 'version', 'geraet'];
      String cell(String v) => '"${v.replaceAll('"', '""')}"';
      final b = StringBuffer('﻿${cols.join(';')}\r\n');
      for (final it in items) {
        b.write('${cols.map((k) => cell(it[k] ?? '')).join(';')}\r\n');
      }
      await f.writeAsString(b.toString());
    }
    return f;
  }

  // ---------------------------------------------------------------- Qualitätsbericht

  /// Runden der letzten [days] Tage (ohne private Chats) für den Qualitätsbericht.
  List<QualityTurn> qualityTurns({int days = 7, DateTime? now}) {
    final from = (now ?? DateTime.now()).subtract(Duration(days: days));
    final out = <QualityTurn>[];
    for (final c in conversations) {
      if (c.private) continue;
      final es = c.entries;
      for (var i = 0; i < es.length; i++) {
        final a = es[i];
        if (a.role != 'assistant' || a.time.isBefore(from) || a.reaction != null) continue;
        var q = '', next = '';
        for (var k = i - 1; k >= 0; k--) {
          if (es[k].role == 'user') {
            q = es[k].text;
            break;
          }
        }
        for (var k = i + 1; k < es.length; k++) {
          if (es[k].role == 'user') {
            next = es[k].text;
            break;
          }
        }
        if (q.isEmpty) continue; // Begrüßung, Mitteilung ohne Frage
        out.add(QualityTurn(
          chat: c.title,
          time: a.time,
          question: q,
          answer: a.text,
          error: a.error,
          truncated: a.truncated,
          rating: a.rating,
          feedback: [a.feedback ?? '', ...a.feedbackTags].where((x) => x.isNotEmpty).join(' · '),
          model: a.via ?? (a.fast != null ? 'Schnellweg (${a.fast})' : ''),
          tools: [for (final st in a.steps) if (st.tool != null) st.tool!],
          nextUser: next,
          seconds: a.durationMs == null ? null : a.durationMs! ~/ 1000,
          toolErrors: [for (final st in a.steps) if (st.tool != null && st.isError) st.tool!],
          tps: a.tokensPerSecond,
        ));
      }
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }

  /// Fehlerzeilen aus dem App-Protokoll seit [from].
  List<String> _logErrorsSince(DateTime from) {
    final f = voiceLogFile;
    if (f == null || !f.existsSync()) return const [];
    final stamp = from.toIso8601String().substring(0, 19).replaceFirst('T', ' ');
    try {
      return [
        for (final l in f.readAsLinesSync())
          if (l.contains('FEHLER') && l.length > 19 && l.substring(0, 19).compareTo(stamp) >= 0) l
      ];
    } catch (_) {
      return const [];
    }
  }

  // ---------------------------------------------------------------- Erfahrungen (lernt aus Chats & Protokoll)

  List<Lesson>? _lessons;
  File get _lessonsFile => File('${storage.root.path}/lessons.json');

  /// Was Belvin aus der Selbstdiagnose gelernt hat (aktive gehen in den System-Prompt).
  List<Lesson> get lessons {
    if (_lessons != null) return _lessons!;
    try {
      final f = _lessonsFile;
      _lessons = f.existsSync() ? [for (final j in jsonDecode(f.readAsStringSync()) as List) Lesson.fromJson((j as Map).cast())] : [];
    } catch (_) {
      _lessons = [];
    }
    return _lessons!;
  }

  Future<void> _saveLessons() async {
    await _lessonsFile.writeAsString(jsonEncode([for (final l in lessons) l.toJson()]));
    notifyListeners();
  }

  Future<void> setLessonActive(Lesson l, bool on) async {
    l.active = on;
    await _saveLessons();
  }

  Future<void> removeLesson(Lesson l) async {
    lessons.remove(l);
    await _saveLessons();
  }

  /// Neue Erfahrungen übernehmen (gleiche nicht doppelt, höchstens 12).
  Future<List<Lesson>> _applyLessons(List<Lesson> fresh) async {
    final added = <Lesson>[];
    for (final l in fresh) {
      if (lessons.any((x) => x.key == l.key || x.text == l.text)) continue;
      lessons.insert(0, l);
      added.add(l);
    }
    if (lessons.length > 12) lessons.removeRange(12, lessons.length);
    if (added.isNotEmpty) await _saveLessons();
    return added;
  }

  /// Block für den System-Prompt.
  String lessonsPromptBlock() {
    final on = lessons.where((l) => l.active).take(6).toList();
    if (on.isEmpty) return '';
    return 'Erfahrungen aus früheren Gesprächen (beachte sie):\n${on.map((l) => '- ${l.text}').join('\n')}';
  }

  /// Qualitätsbericht mit Selbstdiagnose: Chats und Fehler prüfen, unbeantwortete Themen zusammenfassen,
  /// Erfahrungen ableiten (und übernehmen), neue Funktionen vorschlagen.
  /// Liegt als Markdown-Datei unter „berichte“ – zum Teilen bzw. zur Analyse.
  Future<File> buildQualityReport({int days = 7, bool summarize = true}) async {
    final now = DateTime.now();
    final from = now.subtract(Duration(days: days));
    final turns = qualityTurns(days: days, now: now);
    final issues = findIssues(turns);
    final logErrors = _logErrorsSince(from);
    final diag = diagnose(turns, logErrors);
    final learned = await _applyLessons(learnLessons(issues, diag));
    final rules = ruleSuggestions(diag, repeatedRequests(turns));
    var summary = '', ideas = '';
    if (summarize && canChat) {
      try {
        if (issues.isNotEmpty) summary = (await automationText(qualitySummaryPrompt(issues), maxTokens: 400)).trim();
        if (turns.length >= 5) ideas = (await automationText(featureSuggestionPrompt(diag, issues, turns), maxTokens: 500)).trim();
      } catch (e) {
        appLog('Qualität', 'Zusammenfassung fehlgeschlagen: $e', error: true);
      }
    }
    final base = qualityReportMarkdown(
      from: from,
      to: now,
      turnCount: turns.length,
      issues: issues,
      logErrors: logErrors,
      summary: summary,
      version: appVersion,
      device: Platform.operatingSystem,
      models: [
        if (loadedModel != null) loadedModel!.displayName,
        if (cloudProvider != null) 'Cloud: ${cloudProvider!.name} · ${cloudProvider!.model}',
        if (onPremProvider != null) 'Rechner: ${onPremProvider!.name} · ${onPremProvider!.model}',
      ],
    );
    // Selbstdiagnose vor die Einzelfälle; Passwörter, IBAN & Co. schwärzen, bevor der Bericht das Gerät verlässt
    final cut = base.indexOf('\n## Einzelne Fälle');
    final review = selfReviewMarkdown(diag, learned, rules, ideas);
    final raw = cut < 0 ? '$base$review' : '${base.substring(0, cut)}$review${base.substring(cut)}';
    final md = RemoteBackend.outboundFilter?.call(raw) ?? raw;
    final dir = Directory('${storage.root.path}/berichte')..createSync(recursive: true);
    final stamp = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final f = File('${dir.path}/Belvin-Qualitaetsbericht $stamp.md');
    await f.writeAsString(md);
    appLog('Qualität', 'Bericht: ${turns.length} Runden, ${issues.length} mit Problem → ${f.path}');
    return f;
  }

  /// Bericht per Mail an die eigene Adresse (Mail-Konto aus dem Tresor). null = geschickt, sonst Fehlertext.
  Future<String?> mailQualityReport(File f) async {
    final acc = await smtpAccount();
    if (acc == null) return tr('Kein Mail-Konto eingerichtet (Einstellungen → Verbindungen → Tresor & Mail-Konto).');
    try {
      await sendMail(acc, to: acc.from, subject: 'Belvin – ${f.uri.pathSegments.last.replaceAll('.md', '')}', body: await f.readAsString());
      appLog('Qualität', 'Bericht an ${acc.from} geschickt');
      return null;
    } catch (e) {
      return '$e';
    }
  }

  /// Bisherige Berichte, neueste zuerst.
  List<File> qualityReports() {
    final dir = Directory('${storage.root.path}/berichte');
    if (!dir.existsSync()) return const [];
    return [for (final e in dir.listSync()) if (e is File && e.path.endsWith('.md')) e]
      ..sort((a, b) => b.path.compareTo(a.path));
  }

  /// Einmal pro Woche von selbst (Einstellung „Wöchentlicher Qualitätsbericht“).
  Future<void> checkQualityReport() async {
    if (!settings.qualityWeekly) return;
    final now = DateTime.now();
    final last = settings.qualityLast;
    if (last == null) {
      // erst ab jetzt zählen – der erste Bericht kommt nach einer Woche
      settings.qualityLast = now;
      await saveSettingsNow();
      return;
    }
    if (now.difference(last).inDays < 7 || running) return;
    settings.qualityLast = now;
    await saveSettingsNow();
    final f = await buildQualityReport();
    final issues = findIssues(qualityTurns()).length;
    await notifyUser(
        NotifyKind.info,
        tr('Qualitätsbericht der Woche'),
        issues == 0
            ? tr('Diese Woche keine Probleme gefunden.')
            : '$issues ${tr('Antworten mit Problem – zusammengefasst zum Weitergeben.')}',
        source: 'quality',
        actions: [(tr('Ansehen'), 'quality:open')]);
    appLog('Qualität', 'Wochenbericht erstellt: ${f.path}');
  }

  // ---------------------------------------------------------------- Chat teilen

  /// Chat als Markdown: Fragen und Antworten in Reihenfolge, Karten und Web-Quellen als Links.
  /// Denkschritte, Werkzeug-Aufrufe und Anhänge bleiben draußen.
  String conversationMarkdown(Conversation c) {
    final b = StringBuffer('# ${c.title.trim().isEmpty ? 'Chat' : c.title.trim()}\n\n');
    final d = c.updated;
    b.writeln('_Aus Belvin · ${d.day}.${d.month}.${d.year}_\n');
    for (final e in c.entries) {
      final text = e.text.trim();
      if (e.role == 'user') {
        if (text.isEmpty) continue;
        b.writeln('**${isEnglish ? 'Question' : 'Frage'}:** $text\n');
        continue;
      }
      final cards = e.cards;
      if (text.isEmpty && cards.isEmpty) continue;
      b.writeln('**Belvin:**\n');
      if (text.isNotEmpty) b.writeln('$text\n');
      for (final k in cards) {
        final title = '${k['title'] ?? ''}'.trim(), link = '${k['link'] ?? ''}'.trim(), note = '${k['note'] ?? ''}'.trim();
        if (title.isEmpty) continue;
        b.writeln('- ${link.startsWith('http') ? '[$title]($link)' : title}${note.isEmpty ? '' : ' – $note'}');
      }
      if (cards.isNotEmpty) b.writeln();
      final web = [for (final s in e.sources) if (s.kind == 'web' && (s.url ?? '').startsWith('http')) s];
      if (web.isNotEmpty) {
        b.writeln('${isEnglish ? 'Sources' : 'Quellen'}: ${web.map((s) => '[${s.label}](${s.url})').join(' · ')}\n');
      }
    }
    return b.toString().trimRight() + '\n';
  }

  // Geteilte Web-Links: Titel, Link und Code liegen nur auf diesem Gerät (versiegelt, wo es einen Tresor gibt).
  List<Map<String, dynamic>> webShares = [];
  File get _sharesFile => File('${storage.root.path}/shares.json');

  Future<void> loadWebShares() async {
    try {
      if (!await _sharesFile.exists()) return;
      final j = jsonDecode(await _sharesFile.readAsString());
      Object? inner = j;
      if (j is Map && j['sealed'] is String) {
        final plain = await PrivateCrypt.open(j['sealed'] as String);
        inner = plain == null ? null : jsonDecode(plain);
      }
      if (inner is Map && inner['shares'] is List) {
        webShares = [for (final x in inner['shares'] as List) if (x is Map) x.cast<String, dynamic>()];
      }
    } catch (e) {
      appLog('Teilen', 'Liste der Links nicht lesbar: $e', error: true);
    }
  }

  Future<void> _saveWebShares() async {
    final plain = jsonEncode({'shares': webShares});
    final sealed = PrivateCrypt.available ? await PrivateCrypt.seal(plain) : null;
    await _sharesFile.writeAsString(sealed != null ? jsonEncode({'v': 1, 'sealed': sealed}) : plain);
  }

  /// Chat verschlüsselt auf den eigenen Server legen. Rückgabe: (Link mit Geheimnis, Code für den Empfänger, Ablauf).
  Future<({String link, String code, DateTime expires})> shareConversationToWeb(Conversation c, {int days = 7}) async {
    if (c.private) throw Exception('Private Chats werden nie per Link geteilt.');
    final d = c.updated;
    final payload = jsonEncode({
      'v': 1,
      'title': c.title.trim().isEmpty ? 'Chat' : c.title.trim(),
      'date': '${d.day}.${d.month}.${d.year}',
      'entries': [
        for (final e in c.entries)
          if (e.text.trim().isNotEmpty || (e.role != 'user' && e.cards.isNotEmpty))
            {
              'role': e.role == 'user' ? 'user' : 'assistant',
              'text': e.text.trim(),
              if (e.role != 'user')
                'links': [
                  for (final k in e.cards)
                    if ('${k['title'] ?? ''}'.trim().isNotEmpty)
                      {'title': '${k['title']}'.trim(), 'url': '${k['link'] ?? ''}'.trim(), 'note': '${k['note'] ?? ''}'.trim()},
                  for (final s in e.sources)
                    if (s.kind == 'web' && (s.url ?? '').startsWith('http')) {'title': s.label, 'url': s.url},
                ],
            },
      ],
    });
    final secret = ChatShare.newSecret(), code = ChatShare.newCode();
    // Schlüsselableitung braucht 1–3 s → nicht auf dem Oberflächen-Faden
    final blob = await Isolate.run(() => ChatShare.seal(payload, secret, code));
    final r = await sync.shareApi({'op': 'create', 'blob': blob, 'days': days});
    final url = '${r['url'] ?? ''}';
    if (!url.startsWith('http')) throw Exception('Der Server hat keinen Link geliefert – läuft dort schon Version 12?');
    final exp = DateTime.fromMillisecondsSinceEpoch(((r['expires'] as num?)?.toInt() ?? 0) * 1000);
    final link = '$url#$secret';
    webShares.insert(0, {'id': '${r['id']}', 'title': c.title, 'link': link, 'code': code, 'created': DateTime.now().toIso8601String(), 'expires': exp.toIso8601String()});
    await _saveWebShares();
    appLog('Teilen', 'Chat als verschlüsselter Link geteilt ($days Tage, ${(blob.length / 1024).ceil()} KB)');
    notifyListeners();
    return (link: link, code: ChatShare.showCode(code), expires: exp);
  }

  /// Liste mit dem Server abgleichen (abgelaufene verschwinden, fremde Geräte kommen ohne Titel dazu).
  Future<void> refreshWebShares() async {
    final r = await sync.shareApi({'op': 'list'});
    final server = [for (final x in (r['shares'] as List? ?? const [])) if (x is Map) x.cast<String, dynamic>()];
    final ids = {for (final s in server) '${s['id']}': s};
    webShares = [
      for (final w in webShares)
        if (ids.containsKey(w['id'])) {...w, 'views': ids[w['id']]!['views']},
      for (final s in server)
        if (!webShares.any((w) => w['id'] == s['id']))
          {
            'id': '${s['id']}',
            'title': '',
            'created': DateTime.fromMillisecondsSinceEpoch(((s['created'] as num?)?.toInt() ?? 0) * 1000).toIso8601String(),
            'expires': DateTime.fromMillisecondsSinceEpoch(((s['expires'] as num?)?.toInt() ?? 0) * 1000).toIso8601String(),
            'views': s['views'],
          },
    ];
    await _saveWebShares();
    notifyListeners();
  }

  Future<void> deleteWebShare(String id) async {
    await sync.shareApi({'op': 'delete', 'id': id});
    webShares.removeWhere((w) => w['id'] == id);
    await _saveWebShares();
    appLog('Teilen', 'Geteilten Link gelöscht');
    notifyListeners();
  }

  /// Chat als Datei zum Teilen (md oder pdf) – liegt im Zwischenspeicher, nicht in den Ausgaben.
  Future<File> exportConversation(Conversation c, {bool pdf = false}) async {
    final dir = Directory('${storage.root.path}/tmp/teilen')..createSync(recursive: true);
    for (final old in dir.listSync().whereType<File>()) {
      try {
        old.deleteSync();
      } catch (_) {}
    }
    var name = c.title.replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (name.isEmpty) name = 'Chat';
    if (name.length > 60) name = name.substring(0, 60).trim();
    final md = conversationMarkdown(c);
    final f = File('${dir.path}/$name.${pdf ? 'pdf' : 'md'}');
    if (pdf) {
      // Titel steht schon als Überschrift im Dokument
      await f.writeAsBytes(buildPdfDocument(title: name, markdown: md.replaceFirst(RegExp(r'^# .*\n+'), '')));
    } else {
      await f.writeAsString(md);
    }
    appLog('Teilen', 'Chat als ${pdf ? 'PDF' : 'Markdown'} bereitgestellt (${c.entries.length} Einträge)');
    return f;
  }

  /// Fingerabdruck / Gerätecode abfragen. Liefert eine Fehlermeldung oder null bei Erfolg.
  /// Fragt nach dem App-Code (UI setzt das). [create]: neuen Code festlegen. null = abgebrochen.
  Future<String?> Function(bool create)? pinPrompt;

  /// Fingerabdruck / Gerätecode – ohne Bildschirmsperre der eigene App-Code.
  /// Rückgabe: null = bestätigt, '' = abgebrochen, sonst Fehlermeldung.
  Future<String?> _confirmOwner(String reason) async {
    final r = await DeviceAuth.confirm(reason);
    if (r == DeviceAuthResult.ok) return null;
    if (r == DeviceAuthResult.cancelled) return '';
    final ask = pinPrompt;
    if (ask == null) return tr('Private Chats lassen sich auf diesem Gerät nicht öffnen (keine Bestätigung per Fingerabdruck oder Code möglich).');
    if (!await AppPin.isSet) {
      final pin = await ask(true);
      if (pin == null) return '';
      await AppPin.set(pin);
      return null;
    }
    final wait = AppPin.waitSeconds;
    if (wait > 0) return tr('Zu viele falsche Versuche. Bitte in {s} Sekunden erneut versuchen.').replaceAll('{s}', '$wait');
    final pin = await ask(false);
    if (pin == null) return '';
    return await AppPin.check(pin) ? null : tr('Falscher Code.');
  }

  Future<String?> unlockChat(Conversation c) async {
    if (!c.private || _unlocked.contains(c.id)) return null;
    final err = await _confirmOwner(tr('Privaten Chat öffnen'));
    if (err == null) {
      _unlocked.add(c.id);
      notifyListeners();
    }
    return err == null || err.isEmpty ? null : err;
  }

  void lockPrivateChats() {
    if (_unlocked.isEmpty) return;
    _unlocked.clear();
    notifyListeners();
  }

  /// Chat privat machen (Bestätigung per Fingerabdruck/Code) oder wieder öffentlich.
  Future<String?> setPrivate(Conversation c, bool private) async {
    final err = await _confirmOwner(private ? tr('Chat privat machen') : tr('Privat-Modus aufheben'));
    if (err != null) return err.isEmpty ? null : err;
    c.private = private;
    if (private) _unlocked.add(c.id);
    await storage.saveConversation(c);
    notifyListeners();
    return null;
  }

  Future<void> setPinned(Conversation c, bool pinned) async {
    c.pinned = pinned;
    await storage.saveConversation(c);
    notifyListeners();
  }

  /// Ordner (Projekte) in der Seitenleiste: aus den Chats – plus angeheftete/gestaltete/angelegte, auch wenn leer.
  /// Unterordner als Pfad „Eltern/Kind“; Elternordner sind immer mit dabei.
  List<String> get chatFolders {
    final set = <String>{
      for (final c in conversations) if (c.folder != null && c.folder!.trim().isNotEmpty) c.folder!,
      ...settings.folderMeta.keys,
    };
    for (final f in set.toList()) {
      final parts = f.split('/');
      for (var i = 1; i < parts.length; i++) {
        set.add(parts.take(i).join('/'));
      }
    }
    return set.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  static String folderName(String path) => path.split('/').last;
  static String? folderParent(String path) => path.contains('/') ? path.substring(0, path.lastIndexOf('/')) : null;
  static bool inFolder(String? folder, String path) => folder != null && (folder == path || folder.startsWith('$path/'));

  Map<String, dynamic> folderMeta(String f) => settings.folderMeta[f] ?? const {};
  bool folderPinned(String f) => folderMeta(f)['pinned'] == true;

  Future<void> _setFolderMeta(String f, String key, Object? value) async {
    final m = {...folderMeta(f)};
    if (value == null || value == false) {
      m.remove(key);
    } else {
      m[key] = value;
    }
    if (m.isEmpty) {
      settings.folderMeta.remove(f);
    } else {
      settings.folderMeta[f] = m;
    }
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setFolderPinned(String f, bool pinned) => _setFolderMeta(f, 'pinned', pinned);

  /// Leeren Ordner anlegen (bleibt sichtbar, auch ohne Chats)
  Future<void> createFolder(String path) async {
    final p = path.split('/').map((x) => x.trim()).where((x) => x.isNotEmpty).join('/');
    if (p.isEmpty) return;
    await _setFolderMeta(p, 'keep', true);
  }

  /// Symbol und Farbmarke eines Ordners (null = keins)
  Future<void> setFolderStyle(String f, {String? icon, String? color}) async {
    await _setFolderMeta(f, 'icon', icon);
    await _setFolderMeta(f, 'color', color);
  }

  /// Symbol und Farbmarke eines Chats (null = keins)
  Future<void> setChatStyle(Conversation c, {String? icon, String? color}) async {
    c
      ..icon = icon
      ..color = color;
    await storage.saveConversation(c);
    notifyListeners();
  }

  /// Ordner auflösen: Chats und Unterordner rutschen eine Ebene nach oben
  Future<void> dissolveFolder(String f) async {
    final parent = folderParent(f);
    String up(String path) => path == f ? (parent ?? '') : '${parent == null ? '' : '$parent/'}${path.substring(f.length + 1)}';
    for (final c in conversations.where((c) => inFolder(c.folder, f))) {
      final n = up(c.folder!);
      c.folder = n.isEmpty ? null : n;
      await storage.saveConversation(c);
    }
    settings.folderMeta.remove(f);
    for (final k in settings.folderMeta.keys.where((k) => k.startsWith('$f/')).toList()) {
      settings.folderMeta[up(k)] = settings.folderMeta.remove(k)!;
    }
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setFolder(Conversation c, String? folder) async {
    final f = folder?.trim();
    c.folder = f == null || f.isEmpty ? null : f;
    await storage.saveConversation(c);
    notifyListeners();
  }

  /// Ordner umbenennen bzw. verschieben (Pfad ändern) – mit allen Unterordnern und Chats
  Future<void> renameFolder(String from, String to) async {
    final t = to.split('/').map((x) => x.trim()).where((x) => x.isNotEmpty).join('/');
    if (t == from || t.startsWith('$from/')) return; // nicht in sich selbst
    String move(String path) => t.isEmpty ? '' : t + path.substring(from.length);
    for (final c in conversations.where((c) => inFolder(c.folder, from))) {
      final n = move(c.folder!);
      c.folder = n.isEmpty ? null : n;
      await storage.saveConversation(c);
    }
    // Anheften, Symbol und Farbe ziehen mit um
    var changed = false;
    for (final k in settings.folderMeta.keys.where((k) => k == from || k.startsWith('$from/')).toList()) {
      final meta = settings.folderMeta.remove(k)!;
      if (t.isNotEmpty) settings.folderMeta[move(k)] = meta;
      changed = true;
    }
    if (changed) await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Ordner in einen anderen verschieben (null = oberste Ebene)
  Future<void> moveFolder(String from, String? into) async {
    if (into != null && (into == from || into.startsWith('$from/'))) return;
    final to = into == null ? folderName(from) : '$into/${folderName(from)}';
    if (to == from) return;
    await renameFolder(from, to);
  }

  Future<void> renameConversation(Conversation c, String title) async {
    if (title.trim().isEmpty) return;
    c.title = title.trim();
    await storage.saveConversation(c);
    notifyListeners();
  }

  void selectConversation(Conversation c) {
    // Wechsel in einen anderen Chat: private Chats wieder sperren
    if (current?.id != c.id) _unlocked.removeWhere((id) => id != c.id);
    current = c;
    notifyListeners();
  }

  /// Vom Startbild „archivieren“: als gelesen markieren – die Karte wandert unter „Früher“. Gibt das Rückgängig zurück.
  VoidCallback archiveFromBoard(Conversation c) {
    final before = c.seen;
    _markSeen(c);
    notifyListeners();
    return () {
      c.seen = before;
      if (!c.private) unawaited(storage.saveConversation(c));
      notifyListeners();
    };
  }

  /// Löschen mit Rückgängig: verschwindet sofort, wird erst nach [grace] endgültig gelöscht.
  VoidCallback deleteConversationUndoable(Conversation c, {Duration grace = const Duration(seconds: 6)}) {
    if (running && runningConvId == c.id) return () {};
    final i = conversations.indexWhere((x) => x.id == c.id);
    if (i < 0) return () {};
    conversations.removeAt(i);
    if (current?.id == c.id) current = null;
    notifyListeners();
    var undone = false;
    Timer(grace, () {
      if (undone) return;
      _attachments.remove(c.id);
      unawaited(storage.deleteConversation(c.id));
    });
    return () {
      if (undone) return;
      undone = true;
      conversations.insert(i.clamp(0, conversations.length), c);
      notifyListeners();
    };
  }

  Future<void> deleteConversation(Conversation c) async {
    if (running && runningConvId == c.id) return;
    conversations.removeWhere((x) => x.id == c.id);
    _attachments.remove(c.id);
    if (current?.id == c.id) current = null;
    await storage.deleteConversation(c.id);
    notifyListeners();
  }

  Conversation _ensureConversation() {
    var c = current;
    if (c == null) {
      c = Conversation(id: newId(), profileId: pendingProfileId);
      pendingProfileId = null;
      if (c.profileId != null) _applyProfileInternet(c, profileFor(c));
      conversations.insert(0, c);
      current = c;
      // bereits gewählte Anhänge übernehmen
      final pending = _attachments.remove('');
      if (pending != null) _attachments[c.id] = pending;
    }
    return c;
  }

  static const maxAttachmentChars = 400000;

  /// Liest eine Textdatei als Anhang. Gibt eine Fehlermeldung zurück oder null.
  Future<String?> addAttachment(String path, String name) async {
    final key = current?.id ?? '';
    final ext = name.split('.').last.toLowerCase();
    try {
      final src = File(path);
      final size = await src.length();
      // Bilder und PDFs dauerhaft ablegen (die Auswahl liefert oft nur temporäre Kopien)
      Future<File> keep() async {
        var target = File('${attachmentsDir.path}/$name');
        var i = 2;
        while (target.existsSync() && target.lengthSync() != size) {
          final dot = name.lastIndexOf('.');
          target = File('${attachmentsDir.path}/${dot > 0 ? name.substring(0, dot) : name} ($i)${dot > 0 ? name.substring(dot) : ''}');
          i++;
        }
        if (!target.existsSync()) await src.copy(target.path);
        return target;
      }

      if (isImageFile(name)) {
        if (size > 25 * 1024 * 1024) return '$name ist größer als 25 MB.';
        if (ext == 'heic' || ext == 'webp') {
          return '$name: Format ${ext.toUpperCase()} wird nicht unterstützt – bitte als JPG oder PNG anhängen.';
        }
        final f = await keep();
        (_attachments[key] ??= []).add(Attachment(
          name: f.uri.pathSegments.last,
          content: 'Bild "${f.uri.pathSegments.last}". Inhalt mit dem Tool look_at_image ansehen. '
              'In Dokumente/Folien einbinden mit ![](${f.uri.pathSegments.last}).',
          path: f.path,
        ));
        notifyListeners();
        if (!canSeeImages) {
          statusMessage = visionHint;
          notifyListeners();
        }
        return null;
      }

      if (const {'docx', 'dotx', 'xlsx', 'pptx', 'potx'}.contains(ext)) {
        if (size > 80 * 1024 * 1024) return '$name ist größer als 80 MB.';
        final f = await keep();
        var text = officeText(await f.readAsBytes(), ext).trim();
        if (text.length > maxAttachmentChars) text = '${text.substring(0, maxAttachmentChars)}\n[… gekürzt]';
        final kind = switch (ext) { 'xlsx' => 'Excel', 'pptx' || 'potx' => 'PowerPoint', _ => 'Word' };
        (_attachments[key] ??= []).add(Attachment(
          name: name,
          content: '[$kind-Datei – Inhalt unten. Wird automatisch als Design-Vorlage (Farben, Schriften'
              '${kind == 'PowerPoint' ? ', Folienmaster' : ''}) für neue Präsentationen und Dokumente verwendet.]\n$text',
          path: f.path,
        ));
        notifyListeners();
        return null;
      }

      if (ext == 'pdf') {
        if (size > 80 * 1024 * 1024) return '$name ist größer als 80 MB.';
        final f = await keep();
        final r = await NativeFiles.pdfText(f.path);
        var text = r.text.trim();
        if (text.isEmpty) {
          return '$name enthält keinen auslesbaren Text (eingescanntes PDF?). '
              'Tipp: Seiten als Bilder anhängen, dann liest der Agent sie mit Bildverständnis.';
        }
        if (text.length > maxAttachmentChars) text = '${text.substring(0, maxAttachmentChars)}\n[… gekürzt]';
        (_attachments[key] ??= []).add(Attachment(name: name, content: '[PDF, ${r.pages} Seiten]\n$text', path: f.path));
        notifyListeners();
        return null;
      }

      final bytes = await src.readAsBytes();
      if (bytes.length > 4 * 1024 * 1024) return '$name ist größer als 4 MB.';
      // einfache Binärprüfung
      final probe = bytes.length > 4096 ? bytes.sublist(0, 4096) : bytes;
      if (probe.where((b) => b == 0).length > 2) {
        return '$name wird nicht unterstützt (möglich: PDF, Word, Excel, PowerPoint, Bilder, TXT, MD, CSV, JSON, Code).';
      }
      var text = utf8.decode(bytes, allowMalformed: true);
      if (text.length > maxAttachmentChars) {
        text = '${text.substring(0, maxAttachmentChars)}\n[… gekürzt]';
      }
      (_attachments[key] ??= []).add(Attachment(name: name, content: text, path: path));
      notifyListeners();
      return null;
    } on PlatformException catch (e) {
      return '$name konnte nicht gelesen werden: ${e.message ?? e.code}';
    } catch (e) {
      return '$name konnte nicht gelesen werden: $e';
    }
  }

  // ------------------------------------------------------- Bildverständnis

  CatalogEntry? get _loadedCatalog => loadedModel?.catalogId == null
      ? null
      : modelCatalog.where((e) => e.id == loadedModel!.catalogId).firstOrNull;

  /// Kann das geladene Modell überhaupt Bilder verstehen?
  bool get modelSupportsVision => _loadedCatalog?.vision ?? false;

  String? get visionPath {
    final c = _loadedCatalog;
    if (c == null) return null;
    final p = settings.installed['mmproj:${c.id}'];
    return p != null && File(p).existsSync() ? p : null;
  }

  bool get canSeeImages => engine != null && modelSupportsVision && visionPath != null;

  String get visionHint {
    if (engine == null) return 'Bild angehängt. Zum Ansehen zuerst ein Sprachmodell laden.';
    if (!modelSupportsVision) {
      return 'Bild angehängt – ${loadedModel?.displayName ?? 'dieses Modell'} kann aber keine Bilder sehen. '
          'Für Bildverständnis Qwen 3.5 oder Gemma 4 laden (Systemcheck). '
          'In Dokumente/Folien einbinden geht trotzdem.';
    }
    return 'Bild angehängt. Für Bildverständnis die Zusatzdatei laden: Systemcheck → ${loadedModel?.displayName} → „Bilder verstehen“.';
  }

  /// Lädt die Projektor-Datei (mmproj) für das Katalogmodell aus demselben Hugging-Face-Repo.
  Future<void> downloadVision(CatalogEntry model) async {
    final id = 'mmproj:${model.id}';
    if (downloads[id]?.active ?? false) return;
    final repo = model.hfRepo;
    if (repo == null) return;
    var st = DownloadState(CatalogEntry(
      id: id,
      kind: ModelKind.llm,
      name: 'Bildverständnis für ${model.name}',
      description: '',
      url: '',
      fileName: 'mmproj-${model.id}.gguf',
      sizeBytes: 0,
      minClass: DeviceClass.s,
    ));
    downloads[id] = st;
    notifyListeners();
    unawaited(BackgroundWork.begin('dl-$id', 'Lade Bildverständnis …'));
    try {
      final files = await _hfFiles(repo);
      final mm = files.where((f) => f.path.split('/').last.toLowerCase().startsWith('mmproj')).toList();
      if (mm.isEmpty) throw Exception('Im Repo $repo gibt es keine Projektor-Datei (mmproj).');
      int rank(String n) {
        final l = n.toLowerCase();
        if (l.contains('q8')) return 0;
        if (l.contains('f16') && !l.contains('bf16')) return 1;
        if (l.contains('bf16')) return 2;
        return 3;
      }
      mm.sort((a, b) => rank(a.path).compareTo(rank(b.path)));
      final pick = mm.first;
      final entry = CatalogEntry(
        id: id,
        kind: ModelKind.llm,
        name: 'Bildverständnis für ${model.name}',
        description: pick.path,
        url: 'https://huggingface.co/$repo/resolve/main/${pick.path}',
        fileName: 'mmproj-${model.id}.gguf',
        sizeBytes: pick.size,
        minClass: DeviceClass.s,
      );
      st = DownloadState(entry);
      downloads[id] = st;
      notifyListeners();
      final target = '${storage.modelsDir.path}/${entry.fileName}';
      final f = await _downloader.download(entry.url, target, cancel: st.cancel, onProgress: (p) {
        st.progress = p;
        notifyListeners();
      });
      settings.installed[id] = f.path;
      await storage.saveSettings(settings);
      downloads.remove(id);
      if (statusMessage == visionHint) statusMessage = null;
    } on DownloadCancelled {
      downloads.remove(id);
    } catch (e) {
      st.error = e.toString();
    } finally {
      unawaited(BackgroundWork.end('dl-$id'));
      refreshFreeDisk();
      notifyListeners();
    }
  }

  Future<void> removeVision(CatalogEntry model) async {
    final p = settings.installed.remove('mmproj:${model.id}');
    if (p != null) {
      try {
        await File(p).delete();
      } catch (_) {}
    }
    await storage.saveSettings(settings);
    refreshFreeDisk();
    notifyListeners();
  }

  Future<List<({String path, int size})>> _hfFiles(String repo) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.getUrl(Uri.parse('https://huggingface.co/api/models/$repo/tree/main'));
      final res = await req.close();
      if (res.statusCode != 200) throw Exception('Hugging Face antwortet mit ${res.statusCode}');
      final body = await res.transform(utf8.decoder).join();
      final list = jsonDecode(body) as List;
      return [
        for (final f in list.cast<Map>())
          if (f['type'] == 'file') (path: f['path'] as String, size: ((f['lfs'] as Map?)?['size'] ?? f['size'] ?? 0) as int),
      ];
    } finally {
      client.close();
    }
  }

  /// Fragt das Sprachmodell zu Bildern (lädt bei Bedarf den Projektor).
  // ------------------------------------------------------------ Qwen3-Omni hört direkt

  static const omniId = 'qwen3-omni-30b';

  /// Qwen3-Omni samt Projektor installiert (nur Mac)?
  bool get omniInstalled {
    if (!Platform.isMacOS) return false;
    final c = modelCatalog.where((e) => e.id == omniId).firstOrNull;
    return c != null && models.any((m) => m.catalogId == omniId) && settings.installed['mmproj:$omniId'] != null;
  }

  Transcriber? _omniFallback;
  bool _omniHearing = false;

  void _setupOmniHearing() {
    voice.omniHear = _omniHear;
    voice.omniFallback = () async {
      final p = fastSttModelPath;
      if (p == null || !Directory(p).existsSync()) return null;
      return _omniFallback ??= await SherpaAsr.start(p);
    };
  }

  /// Wörtliche Abschrift durch Qwen3-Omni (Ton geht direkt ins Modell, ohne eigenen Erkenner).
  Future<String> _omniHear(Float32List pcm) async {
    if (running || _omniHearing) throw StateError('Modell antwortet gerade');
    final mm = settings.installed['mmproj:$omniId'];
    if (mm == null) throw StateError('Qwen3-Omni-Projektor fehlt');
    LlamaEngine? eng;
    if (loadedModel?.catalogId == omniId) {
      eng = engine; // Omni ist selbst das Hauptmodell
    } else {
      final m = models.where((x) => x.catalogId == omniId).firstOrNull;
      if (m == null) throw StateError('Qwen3-Omni nicht installiert');
      if (voiceRole == 'omni') {
        // Rolle „Gespräch“: Omni bleibt NEBEN dem Hauptmodell geladen – kein Umladen
        if (voiceResident?.catalogId != omniId || voiceEngine == null) await prepareVoiceModel(force: true);
        if (voiceResident?.catalogId == omniId) eng = voiceEngine;
        // Reicht der Speicher nicht für beide: der schnelle Erkenner hört zu, das Hauptmodell bleibt
        if (eng == null) throw StateError(voiceModelNote.value ?? 'Qwen3-Omni nicht parallel geladen');
        _touchVoiceModel(idle: !conversation.active);
      } else {
        appLog('Sprache', 'Lade Qwen3-Omni zum Zuhören');
        await loadModel(m, remember: false);
        eng = engine;
      }
    }
    if (eng == null) throw StateError('Qwen3-Omni nicht geladen');
    _omniHearing = true;
    final dir = await getTemporaryDirectory();
    final wav = File('${dir.path}/hear_${DateTime.now().microsecondsSinceEpoch}.wav');
    try {
      await wav.writeAsBytes(encodeWav16(pcm, 16000));
      await eng.loadVision(mm);
      final prompt = await eng.formatChat([
        ChatMessage('user', '${LlamaEngine.imageMarker}\nSchreib wörtlich auf, was gesagt wird (Sprache wie gesprochen). '
            'Nur der gesprochene Text, ohne Kommentar. Ist nichts Verständliches zu hören, gib nichts aus.'),
      ]);
      final out = StringBuffer();
      String? error;
      await for (final ev in eng.generateWithImages(prompt, [wav.path], maxTokens: 200)) {
        if (ev is TokenEvent) out.write(ev.text);
        if (ev is DoneEvent && ev.reason == FinishReason.error) error = ev.error;
      }
      if (error != null) throw StateError(error);
      return cleanModelText(out.toString()).trim();
    } finally {
      _omniHearing = false;
      unawaited(wav.delete().catchError((_) => wav));
    }
  }

  Future<String> _visionQuery(List<String> imagePaths, String question) async {
    var eng = engine;
    var mm = visionPath;
    // Sieht das Sprachmodell keine Bilder (z. B. Qwen 4), schaut Qwen3-Omni, wenn es daneben fürs Gespräch eingerichtet ist
    if ((eng == null || !modelSupportsVision || mm == null) && omniInstalled && voiceRole == 'omni' && !_omniHearing) {
      if (voiceResident?.catalogId != omniId || voiceEngine == null) await prepareVoiceModel(force: true);
      if (voiceResident?.catalogId == omniId && voiceEngine != null) {
        eng = voiceEngine;
        mm = settings.installed['mmproj:$omniId'];
        _touchVoiceModel(idle: !conversation.active);
        appLog('Bilder', 'Qwen3-Omni sieht das Bild an');
      }
    }
    if (eng == null) throw ToolException('Kein Modell geladen.');
    if (mm == null || (identical(eng, engine) && !modelSupportsVision)) throw ToolException(visionHint);
    await eng.loadVision(mm);
    final marker = LlamaEngine.imageMarker;
    final prompt = await eng.formatChat([
      ChatMessage('user', '${List.filled(imagePaths.length, marker).join('\n')}\n$question'),
    ]);
    final out = StringBuffer();
    String? error;
    await for (final ev in eng.generateWithImages(prompt, imagePaths, maxTokens: 700)) {
      if (ev is TokenEvent) out.write(ev.text);
      if (ev is DoneEvent && ev.reason == FinishReason.error) error = ev.error;
    }
    if (error != null) throw ToolException('Bild konnte nicht ausgewertet werden: $error');
    return out.toString().trim();
  }

  Future<String> _askAboutImage(String name, String question) async {
    final all = attachments.where((a) => a.path != null && isImageFile(a.name)).toList();
    final hit = all.where((a) => a.name.toLowerCase() == name.toLowerCase()).firstOrNull ??
        all.where((a) => a.name.toLowerCase().contains(name.toLowerCase())).firstOrNull ??
        (all.length == 1 ? all.first : null);
    String? path = hit?.path;
    if (path == null) {
      final f = File('${outputsDir.path}/$name');
      if (f.existsSync()) path = f.path;
    }
    if (path == null) {
      throw ToolException('Bild "$name" nicht gefunden. Vorhanden: ${all.map((a) => a.name).join(', ')}');
    }
    return _visionQuery([path], '$question\nAntworte auf Deutsch.');
  }

  // ------------------------------------------------------- Bildgenerierung

  CatalogEntry? get imageModel => modelCatalog.where((e) => e.kind == ModelKind.image && installedPath(e) != null).firstOrNull;

  Future<String> _generateImage(String prompt, String format, String negative) => _makeImage(prompt, format, negative);

  /// Letztes Bild in diesem Chat (erzeugt oder angehängt) – bei einer Reihe die gewählte Fassung.
  String? lastImageInChat([Conversation? conv]) {
    final c = conv ?? current;
    if (c == null) return null;
    for (final e in c.entries.reversed) {
      for (final p in [...e.files, ...e.attachments].reversed) {
        final path = p.replaceFirst('file://', '');
        if (isImageFile(path) && File(path).existsSync()) return imageVersions.baseFor(path);
      }
    }
    return null;
  }

  /// Bild-zu-Bild: neue Fassung eines Bildes aus diesem Chat
  Future<String> _editImage(String prompt, String base, String strength, String negative) async {
    if (!ImageEngine.canEdit) {
      throw ToolException('Bilder weiterbearbeiten kann diese App-Version noch nicht. Erzeuge stattdessen ein neues Bild mit '
          'vollständiger Beschreibung (ohne bearbeiten) und sag dem Nutzer, dass es ein neues Bild ist.');
    }
    String? path;
    final b = base.trim();
    if (b.isEmpty || RegExp(r'^(letzte[sn]?|last|latest|aktuell|das bild)$', caseSensitive: false).hasMatch(b)) {
      path = lastImageInChat();
    } else {
      final name = b.split(RegExp(r'[/\\]')).last;
      for (final e in [...?current?.entries].reversed) {
        for (final p in [...e.files, ...e.attachments]) {
          final q = p.replaceFirst('file://', '');
          if (q == b || q.split(Platform.pathSeparator).last == name) path ??= imageVersions.baseFor(q);
        }
      }
      path ??= File(b).existsSync() ? b : lastImageInChat();
    }
    if (path == null) throw ToolException('In diesem Chat gibt es noch kein Bild zum Ändern – erst eines erzeugen (ohne bearbeiten).');
    final bytes = await File(path).readAsBytes();
    RasterImage src;
    try {
      src = decodePng(bytes);
    } catch (_) {
      throw ToolException('Das Ausgangsbild lässt sich nicht lesen (nur PNG). Erzeuge ein neues Bild ohne bearbeiten.');
    }
    final (w, h) = editSize(src.width, src.height);
    final init = resizeRgb(src, w, h);
    final out = await _makeImage(prompt, 'square', negative, init: init, strength: editStrength(strength));
    await imageVersions.add(path, out);
    return out;
  }

  Future<String> _makeImage(String prompt, String format, String negative, {RasterImage? init, double strength = 0.55}) async {
    final m = imageModel;
    if (m == null) {
      throw ToolException('Kein Bildmodell installiert. Der Nutzer kann im Systemcheck unter „Bilder erzeugen“ '
          'SD-Turbo laden (ca. 2 GB). Sag ihm das.');
    }
    if (!ImageEngine.available) throw ToolException('Bildgenerierung ist in dieser App-Version nicht enthalten.');
    _imageIdle?.cancel();
    imageProgress = 'Bildmodell wird geladen …';
    notifyListeners();
    try {
      final path = installedPath(m)!;
      if (_imageEngine?.modelPath != path) {
        await _imageEngine?.dispose();
        _imageEngine = await ImageEngine.load(path, threads: device.threads);
      }
      final (w, h) = init != null
          ? (init.width, init.height)
          : switch (format) {
              'landscape' => (640, 448),
              'portrait' => (448, 640),
              _ => (512, 512),
            };
      // Bild-zu-Bild rechnet nur den Anteil „Stärke“ der Schritte – darum mehr Schritte, damit mind. 2 wirken
      final steps = init != null ? (2 / strength).ceil().clamp(device.isMobile ? 3 : 4, 8) : (device.isMobile ? 2 : 4);
      final started = DateTime.now();
      imageProgress = 'Bild wird erzeugt …';
      notifyListeners();
      final img = await _imageEngine!.generate(
        ImageRequest(prompt,
            negative: negative.isEmpty ? 'blurry, low quality, distorted, text, watermark' : negative,
            width: w,
            height: h,
            steps: steps,
            cfg: 1.0,
            init: init,
            strength: strength),
        onProgress: (step, total) {
          final secs = DateTime.now().difference(started).inSeconds;
          imageProgress = total > 0 && step > 0 ? 'Bild wird erzeugt … Schritt $step/$total ($secs s)' : 'Bild wird erzeugt … ($secs s)';
          notifyListeners();
        },
      );
      final rgba = Uint8List(img.width * img.height * 4);
      for (var i = 0; i < img.width * img.height; i++) {
        rgba[i * 4] = img.rgb[i * 3];
        rgba[i * 4 + 1] = img.rgb[i * 3 + 1];
        rgba[i * 4 + 2] = img.rgb[i * 3 + 2];
        rgba[i * 4 + 3] = 255;
      }
      // EU-Kennzeichnung: Symbol „AI GENERATED“ im Bild + maschinenlesbare Metadaten
      stampAiLabel(rgba, img.width, img.height);
      final words = prompt.replaceAll(RegExp(r'[^\w\s-]'), ' ').trim().split(RegExp(r'\s+')).take(5).join(' ');
      final f = OutputSpace(outputsDir).fileFor(init != null ? 'KI-Bild $words (geändert)' : 'KI-Bild $words', 'png');
      await f.writeAsBytes(encodePngRgba(img.width, img.height, rgba, text: aiImageMetadata(prompt: prompt)));
      return f.path;
    } on ImageGenException catch (e) {
      throw ToolException(e.message);
    } finally {
      imageProgress = null;
      notifyListeners();
      // Speicher freigeben: am Handy sofort, am Mac nach 5 Minuten Leerlauf
      _imageIdle = Timer(device.isMobile ? Duration.zero : const Duration(minutes: 5), () async {
        final e = _imageEngine;
        _imageEngine = null;
        await e?.dispose();
      });
    }
  }

  void cancelImage() => _imageEngine?.cancel();

  void removeAttachment(Attachment a) {
    _attachments[current?.id ?? '']?.remove(a);
    notifyListeners();
  }

  void clearInspectorAttention() {
    if (inspectorAttention) {
      inspectorAttention = false;
      notifyListeners();
    }
  }

  /// System-Prompt: Profil + Gedächtnis (+ Gesprächsmodus). Bleibt zwischen Turns gleich,
  /// damit der Präfix-Cache greift; die Wissensbasis-Auszüge kommen in die Nutzernachricht.
  /// Standard-Systemprompt des aktiven Profils (ohne Erinnerungen, Werkzeugliste und Gesprächsmodus –
  /// die ergänzt die App automatisch).
  String defaultSystemPrompt({bool files = true, bool browser = true}) {
    final b = StringBuffer(activeProfile.systemPrompt.trim());
    // Reine Mitteilungen erkennt die App selbst und gibt dann einen Hinweis zur Frage mit – eine allgemeine
    // „Antworte mit 👍“-Regel hier ließ Modelle auch auf Fragen und Aufträge nur 👍 bzw. „Alles klar“ sagen.
    b.write('\n\nFrag nur nach, wenn wirklich etwas Wesentliches fehlt; sonst handle mit sinnvollen Annahmen. '
        'RÜCKFRAGEN GESAMMELT: Fehlt dir mehr als eine Angabe, stell ALLE Fragen auf einmal – am Ende deiner Antwort als '
        'nummerierte Liste, je Frage eine Zeile, die mit „?“ endet, und wenn möglich mit Vorschlag in Klammern „(z. B. …)“. '
        'Nie Stück für Stück nachfragen. Was in „Meine Daten“, im Gedächtnis oder im Verlauf steht, nicht fragen – nutzen. '
        'Was du sinnvoll selbst entscheiden kannst, entscheide und sag kurz, wie.');
    b.write('\n\nQUELLEN: Stütze dich auf Auszüge aus der Wissensbasis, angehängte Dokumente oder '
        'Webseiten, wenn vorhanden, und nenne sie im Text (Titel oder Adresse). Nutzt du nur dein eigenes '
        'Wissen, sag das nicht extra – die App ergänzt die Quellenangabe automatisch. Nenne NIE eine Adresse, Website oder '
        '„Quelle: …“, die du in diesem Auftrag nicht mit einem Werkzeug gefunden hast – nicht geprüfte Quellen entfernt die App. '
        'Fragt der Nutzer nach Quellen, such sie (web_search) statt sie aus dem Gedächtnis zu nennen.');
    if (files) b.write('\n\nDATEIEN: Wünscht der Nutzer ein Dokument, eine Präsentation, ein Diagramm oder ein Bild, '
        'erstelle es mit create_document (PDF), create_word (Word), create_excel (Excel-Tabelle), create_presentation, '
        'create_chart bzw. generate_image. Angehängte oder erstellte Dateien änderst du mit edit_file statt neu. '
        'Bilder und Diagramme zuerst erzeugen, dann im Dokument/den Folien mit ![](dateiname.png) einbinden. '
        'Schreibe Inhalte vollständig und gut gegliedert. Beschreibe Folien oder Dokumente nie nur (kein Folienplan, '
        'keine Anleitung zum Selbermachen) – erstelle die Datei. Links zu Design-Vorlagen oder Beispielbildern nicht öffnen, '
        'sondern bei create_presentation als vorlage angeben. Die Dateien erscheinen automatisch im Chat – '
        'in der final_answer nur kurz sagen, was erstellt wurde.');
    if (browser) b.write('\n\nBROWSER: Nennt der Nutzer eine Webseite oder Adresse, öffne sie mit browser '
        '(action "open" oder "search") – nicht web_search. Wiederhole keine Suche, die schon nichts gefunden hat. '
        'Für aktuelle Preise, Flüge, Hotels, Bahn und Verfügbarkeiten öffne mit browser direkt eine passende Seite, z. B. '
        'https://www.google.com/travel/flights?q=Flights+from+Vienna+to+Toulouse oder https://www.booking.com – '
        'und lies dort die Preise ab. Gib nicht auf, ohne den Browser versucht zu haben, und verweise nie auf unpassende Seiten '
        '(z. B. Geizhals ist für Technik, nicht für Flüge).');
    return b.toString();
  }

  /// Systemprompt, den der Agent nutzt: eigener Text (Einstellungen → KI → Systemprompt) oder Standard.
  String get systemPrompt {
    final own = settings.systemPrompts[activeProfile.id];
    return own != null && own.trim().isNotEmpty ? own.trim() : defaultSystemPrompt();
  }

  bool get systemPromptCustom => (settings.systemPrompts[activeProfile.id] ?? '').trim().isNotEmpty;

  Future<void> saveSystemPrompt(String text) async {
    final t = text.trim();
    if (t.isEmpty || t == defaultSystemPrompt().trim()) {
      settings.systemPrompts.remove(activeProfile.id);
    } else {
      settings.systemPrompts[activeProfile.id] = t;
    }
    await storage.saveSettings(settings);
    appLog('Einstellungen', systemPromptCustom ? 'Eigener Systemprompt gespeichert (${activeProfile.name})' : 'Systemprompt auf Standard (${activeProfile.name})');
    notifyListeners();
  }

  Future<void> resetSystemPrompt() => saveSystemPrompt('');

  /// Vollständiger Text, den das Modell bekommt (für die Vorschau) – ohne Werkzeugbeschreibungen.
  String systemPromptPreview({bool voice = false}) => _systemText(voice: voice);

  /// Wer Belvin ist und was es kann – gegen „Ich bin Gemma, ein Sprachmodell ohne Internetzugang“.
  String agentIdentity({bool online = true}) => isEnglish
      ? 'You are Belvin, an AI agent inside an app – not a bare language model. Your name stands for “Built to Execute Locally: Voice, Intelligence, Navigation”. The app runs tools for you'
          '${online ? ' (web search, reading web pages, files, calendar, documents …)' : ''}. Never say you are just a language model, '
          'cannot search or have no internet access, and never name the underlying model or its maker. If a tool would help, use it. '
          'Answer directly and personally, like a helpful person – never talk about the question, "the user" or your approach.'
      : 'Du bist Belvin, ein KI-Agent in einer App – kein reines Sprachmodell. Dein Name steht für „Built to Execute Locally: Voice, Intelligence, Navigation“. Die App führt Werkzeuge für dich aus'
          '${online ? ' (Websuche, Webseiten lesen, Dateien, Kalender, Dokumente …)' : ''}. Sag nie, du seist nur ein Sprachmodell, '
          'könntest nicht suchen oder hättest keinen Internetzugang, und nenne nie das zugrunde liegende Modell oder seinen Hersteller. '
          'Hilft ein Werkzeug, nutze es. Antworte direkt und persönlich in Du-Form, wie ein hilfsbereiter Mensch – '
          'nie über die Frage, „den Benutzer“ oder dein Vorgehen reden („Die Frage ist vage“, „Ich muss wissen“). '
          'Ist etwas unklar, gib deine beste Antwort und frag in einem Satz nach.';

  /// [neutral]: ohne den eigenen Systemprompt eines Chat-Profils. Abläufe haben ihren Auftrag selbst – sonst beantwortet
  /// z. B. ein Profil „Behördenbriefe“ die täglichen Nachrichten.
  String _systemText({bool voice = false, List<AgentTool>? tools, bool neutral = false}) {
    final activeTools = tools ?? this.activeTools;
    final systemPromptCustom = !neutral && this.systemPromptCustom;
    // Standard: Datei- und Browser-Regeln nur, wenn die Werkzeuge dabei sind (kürzerer Prompt = schnellerer Start)
    final system = StringBuffer(systemPromptCustom
        ? systemPrompt
        : defaultSystemPrompt(
            files: activeTools.any((t) => t.name.startsWith('create_') || t.name == 'generate_image'),
            browser: activeTools.any((t) => t.name == 'browser')));
    if (imageModel != null && activeTools.any((t) => t.name.startsWith('create_')) && !systemPromptCustom) {
      system.write('\nFür Bilder in Folien/Dokumenten schreibe ![kurze englische Bildbeschreibung](auto) – sie werden automatisch erzeugt.');
    }
    // Kleine Modelle halten sich sonst für ein „reines Sprachmodell ohne Internet“ und sagen ab
    system.write('\n\n${agentIdentity(online: deviceOnline && this.activeTools.any((t) => t.name == 'web_search'))}');
    final mem = memory.promptBlock(canRecall: activeTools.any((t) => t.name == 'recall_memory'));
    if (mem.isNotEmpty) system.write('\n\n$mem');
    final lb = lessonsPromptBlock();
    if (lb.isNotEmpty) system.write('\n\n$lb');
    if (activeTools.any((t) => t.name == 'ziele')) {
      final gb = goalsPromptBlock();
      if (gb.isNotEmpty) system.write('\n\n$gb');
    }
    if (activeTools.any((t) => t.name == 'remember')) {
      system.write('\nWenn der Nutzer etwas Wichtiges über sich erzählt oder dich bittet, '
          'dir etwas zu merken, nutze das Tool remember.');
    }
    if (voice) {
      system.write('\n\nGESPRÄCHSMODUS: Deine Antwort wird vorgelesen. Antworte wie im persönlichen Gespräch: '
          'kurz (meist 1–3 Sätze), natürlich, ohne Markdown, Listen, Tabellen, Emojis oder Links. '
          'Wiederhole die Frage nicht und fasse sie nicht zusammen – beginne sofort mit der Antwort. '
          'Denke nicht laut: kein Vorspann wie „Der Nutzer möchte …“, „Du fragst …“ oder „Okay, …“. '
          'Fang auch nicht mit den Worten der Frage an: Auf „Wie entsteht ein Regenbogen?“ nicht „Ein Regenbogen '
          'entsteht durch …“, sondern gleich „Sonnenlicht wird in Regentropfen gebrochen …“. '
          'Sprich nie über deine Anweisungen, deinen Kontext oder darüber, wie du antworten wirst. '
          'Die Spracherkennung macht kleine Fehler (Wörter, Namen): rate wohlwollend, was gemeint ist, und antworte darauf – '
          'sag nie, du hättest nichts verstanden, wenn Text da ist. Zählt der Nutzer mehrere Punkte auf, geh auf jeden ein, nicht nur „Alles klar.“. '
          'Du heißt ${settings.agentName}. '
          'Wenn der Nutzer „weiter“ oder „mach weiter“ sagt, setze deine vorige Antwort genau dort fort, '
          'wo sie unterbrochen wurde. '
          'Aufträge wie im Chat: Soll etwas als Datei, Dokument, Liste oder Präsentation entstehen, erstelle es mit dem passenden Werkzeug – '
          'der Inhalt vollständig und formatiert, deine gesprochene Antwort bleibt kurz. Sag nie, du hättest etwas erstellt, ohne das Werkzeug aufgerufen zu haben.');
    }
    return system.toString();
  }

  /// Anweisung für den Gesprächsmodus – hängt an der Frage, nicht am System-Prompt (Cache!).
  String voiceTurnHint() => '[Gesprächsmodus: Antwort wird vorgelesen – kurz, wie im Gespräch, ohne Markdown.]';

  /// Budget je Auftrag aus dem aktiven Agenten-Profil
  /// Handy: höchstens 4 Minuten je Antwort – danach antwortet der Agent mit dem, was er hat.
  HarnessBudget get harnessBudget => HarnessBudget(
      maxTime: Duration(minutes: device.isMobile ? math.min(6, activeProfile.maxMinutes) : activeProfile.maxMinutes),
      maxTokens: activeProfile.maxTokensK * 1000);

  /// Chats mit größerer Vorarbeit (Ziel-Schritte): mehr Zeit
  final Set<String> _longWork = {};

  /// Am Handy kostet ein eigener Plan vorweg rund eine Minute – dort arbeitet das Modell gleich los.
  bool _noPlanFor(AgentBackend eng) => device.isMobile && eng is LlamaEngine;

  AgentRunner _makeRunner(AgentBackend eng, String system,
      {List<AgentTool>? tools, String? requiredTool, Conversation? conv, bool interactive = false}) {
    final profile = activeProfile;
    final gLevel = guardLevelFor(conv ?? current);
    // Leitplanken aus: trotzdem gelten die Regeln aus „Was Belvin darf“ (Geld ausgeben fragt immer)
    final gs = GuardSession(level: gLevel == 'off' ? 'perms' : gLevel, config: guard, interactive: interactive && !headless);
    if (gLevel != 'off') system = '$system${Guard.systemText(guard, gLevel)}';
    final browsing = (tools ?? activeTools).any((t) => t.name == 'browser' || t.name == 'computer');
    // Skill nennt genau eine Seite („auf amazon.de suchen“): Websuche auf diese Seite beschränken
    var sites = skillSites(system);
    Future<String?> guardFn(String tool, Map<String, dynamic> args) async {
      if (tool == 'skill') {
        final n = '${args['name'] ?? ''}'.trim().replaceFirst(RegExp(r'^/'), '');
        final sk = skills.byCommand(n) ?? skills.enabled.where((x) => x.name.toLowerCase() == n.toLowerCase()).firstOrNull;
        if (sk != null) sites = skillSites(sk.brief());
      }
      if (tool == 'web_search' && sites.length == 1) {
        final q = '${args['query'] ?? ''}'.trim();
        if (q.isNotEmpty && !q.contains('site:')) args['query'] = '$q site:${sites.first}';
      }
      // Eine MCP-Schnittstelle ist keine Webseite: nicht im Browser öffnen (gäbe nur „405“), sondern auf die MCP-Werkzeuge verweisen
      if (tool == 'browser' && '${args['action'] ?? ''}' == 'open') {
        final hint = mcpEndpointHint('${args['target'] ?? ''}');
        if (hint != null) return hint;
      }
      return _guardTool(gs, tool, args);
    }
    return AgentRunner(
      engine: eng,
      systemPrompt: system,
      tools: tools ?? activeTools,
      // Im Browser braucht der Agent mehrere Klicks
      maxSteps: browsing ? math.max(profile.maxSteps, (tools ?? activeTools).any((t) => t.name == 'computer') ? 20 : 12) : profile.maxSteps,
      // Platz für ganze Dokumente in einem Tool-Aufruf
      maxTokensPerStep: (eng.contextSize ~/ 3).clamp(256, 4096),
      observationLimit: device.deviceClass == DeviceClass.s ? (browsing ? 1800 : 1000) : (browsing ? 3000 : 2000),
      sampling: SamplingParams(temperature: profile.temperature.clamp(0.0, 0.5), topP: 0.9),
      chatSampling: SamplingParams(temperature: profile.temperature),
      requiredTool: requiredTool,
      guard: guardFn,
      inspect: gLevel == 'off' ? null : (tool, obs) => _guardInspect(gs, tool, obs),
    );
  }

  /// Webseiten, die eine Skill-Anleitung nennt (nur aus dem Skill-Teil des Prompts).
  static List<String> skillSites(String text) {
    final i = text.indexOf('[SKILL „');
    if (i < 0) return const [];
    final found = <String>{};
    for (final m in RegExp(r'\b(?:www\.)?([a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:de|at|ch|com|net|org|eu|io|it|fr|co\.uk))\b', caseSensitive: false)
        .allMatches(text.substring(i))) {
      found.add(m.group(1)!.toLowerCase());
    }
    return found.toList();
  }

  static String? requiredToolFor(String text, {bool hasFiles = false}) => ToolRouter.requiredToolFor(text, hasFiles: hasFiles);

  /// Werkzeuge passend zur Nachricht (Chat und Gespräch).
  List<AgentTool> toolsFor(String input, {bool hasImages = false, bool hasDocs = false}) {
    final all = activeTools;
    final picked = ToolRouter.select(all, (t) => (name: t.name, title: t.title, description: t.description), input,
        hasImages: hasImages, hasDocs: hasDocs);
    // Mac bedienen: Nennt die Nachricht eine dafür freigegebene App („was ist in Chrome offen?“), gehört das Werkzeug dazu
    final comp = all.where((t) => t.name == 'computer').firstOrNull;
    var out = picked;
    if (comp != null && !picked.contains(comp) && (mentionsComputerApp(input) || (float.busy && !hasDocs))) out = [...out, comp];
    // App-Wunsch, der eigentlich eine Web-Aufgabe ist („Termin bei Fressnapf“, „in Chrome bestellen“): eigener Browser dazu
    final low = input.toLowerCase();
    for (final m in mcpServers) {
      if (!m.enabled) continue;
      final mu = Uri.tryParse(m.url.trim());
      final named = m.name.trim().length >= 3 && low.contains(m.name.trim().toLowerCase());
      if (named || (mu != null && mu.host.isNotEmpty && low.contains('${mu.host}${mu.path}'.toLowerCase()))) {
        final mine = [for (final t in all) if (t is McpTool && t.server.id == m.id && !out.contains(t)) t];
        if (mine.isNotEmpty) out = [...out, ...mine];
      }
    }
    final br = all.where((t) => t.name == 'browser').firstOrNull;
    if (br != null && !out.contains(br) && out.any((t) => t.name == 'control_app' || t.name == 'computer') &&
        RegExp(r'chrome|safari|firefox|browser|webseite|website|termin (bei|beim|im)|vereinbar|buchen|bestell|reservier|anmeld|formular',
                caseSensitive: false)
            .hasMatch(input)) {
      out = [...out, br];
    }
    return out;
  }

  /// Nennt [text] eine App, die Belvin bedienen darf (Name oder letzter Teil der Bundle-ID)?
  bool mentionsComputerApp(String text) {
    final t = text.toLowerCase();
    for (final a in allowedApps) {
      if (!a.computer || a.sensitive) continue;
      final names = {
        a.name.toLowerCase(),
        a.id.split('.').last.toLowerCase(),
        ...a.name.toLowerCase().split(RegExp(r'\s+')).where((w) => w.length >= 4 && w != 'google' && w != 'microsoft' && w != 'apple'),
      };
      if (names.any((n) => n.length >= 3 && RegExp('\\b${RegExp.escape(n)}\\b').hasMatch(t))) return true;
    }
    return false;
  }

  @Deprecated('toolsFor verwenden')
  List<AgentTool> voiceToolsFor(String input) => toolsFor(input);

  // ---------------------------------------------------------------- Freigabe-Karten

  /// Mail-Konto für den Direktversand (Passwort aus dem Tresor).
  Future<SmtpAccount?> smtpAccount() async {
    if (!settings.smtpReady) return null;
    final pw = await Vault.read('smtp:${settings.smtpUser}');
    if (pw == null || pw.isEmpty) return null;
    return SmtpAccount(
        host: settings.smtpHost, port: settings.smtpPort, user: settings.smtpUser, password: pw, from: settings.smtpFrom);
  }

  /// Posteingang (IMAP): gleicher Benutzer und dasselbe Passwort wie beim Versand.
  Future<ImapAccount?> imapAccount() async {
    if (!settings.imapReady) return null;
    final pw = await Vault.read('smtp:${settings.smtpUser}');
    if (pw == null || pw.isEmpty) return null;
    return ImapAccount(host: settings.imapHost, port: settings.imapPort, user: settings.smtpUser, password: pw);
  }

  Future<void> saveImap({required bool enabled, required String host, required int port}) async {
    settings
      ..imapEnabled = enabled
      ..imapHost = host.trim()
      ..imapPort = port;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> saveSmtp({required String host, required int port, required String user, required String password, String from = ''}) async {
    if (settings.smtpUser.isNotEmpty && settings.smtpUser != user) await Vault.delete('smtp:${settings.smtpUser}');
    settings
      ..smtpHost = host.trim()
      ..smtpPort = port
      ..smtpUser = user.trim()
      ..smtpFrom = from.trim();
    if (password.isNotEmpty) await Vault.write('smtp:${user.trim()}', password);
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> removeSmtp() async {
    if (settings.smtpUser.isNotEmpty) await Vault.delete('smtp:${settings.smtpUser}');
    settings
      ..smtpHost = ''
      ..smtpUser = ''
      ..smtpFrom = '';
    await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Freigegebene Aktion ausführen (Tipp auf „Senden“ oder „Ja“ im Gespräch).
  /// Liefert eine kurze Meldung für die Oberfläche.
  Future<String> runAction(ChatEntry entry, int index, {String approval = 'Du hast „Senden“ getippt'}) async {
    final a = entry.actions[index];
    if (a['status'] == 'unklar') return tr('Unklar, ob das schon hinausging. Schau bitte zuerst nach.');
    if (a['status'] == 'sending' || _acting.contains(a)) return tr('Wird gerade gesendet');
    if (a['status'] != 'pending') return 'Schon erledigt';
    // Karte, Mitteilung und Stimme können dasselbe gleichzeitig auslösen – nur einmal ausführen
    _acting.add(a);
    try {
      return await _runAction(entry, a, approval);
    } finally {
      _acting.remove(a);
      if (a['status'] != 'pending') {
        a['sa'] = DateTime.now().toUtc().toIso8601String();
        final conv = conversations.where((c) => c.entries.contains(entry)).firstOrNull;
        if (conv != null) {
          await storage.saveConversation(conv);
          settleNotes(conv);
        }
        _syncInboxSoon();
      }
    }
  }

  final Set<Map<String, String>> _acting = Set.identity();

  /// Beim letzten Mal mitten im Senden beendet: Niemand weiß, ob die Mail hinausging – also fragen statt wiederholen.
  Future<void> _settleSending() async {
    for (final c in conversations) {
      var changed = false;
      for (final a in c.entries.expand((e) => e.actions)) {
        if (a['status'] != 'sending') continue;
        a['status'] = 'unklar';
        a['error'] = '';
        changed = true;
      }
      if (changed) await storage.saveConversation(c);
    }
  }

  Future<String> _runAction(ChatEntry entry, Map<String, String> a, String approval) async {
    final conv = conversations.where((c) => c.entries.contains(entry)).firstOrNull;
    final who = (a['name'] ?? '').isNotEmpty ? a['name']! : (a['to'] ?? '');
    String msg;
    try {
      if (a['type'] == 'app') {
        // nochmals prüfen (Freigabe kann sich geändert haben), dann ausführen
        final (app, link, q) = appControlTool.check(a['app'] ?? '', a['action'] ?? 'oeffnen', a['query'] ?? (a['url'] == null ? '' : '-'));
        msg = await appControlTool.execute(app, a['action'] ?? 'oeffnen', a['url'] ?? link, query: a['query'] ?? q);
        a['status'] = 'sent';
        unawaited(logActivity(Activity(kind: 'app', title: '${app.name}: ${a['body'] ?? ''}', detail: msg, approval: approval, conversationId: conv?.id)));
        await storage.saveConversation(conv!);
        notifyListeners();
        return msg;
      }
      if (a['type'] == 'email') {
        final acc = await smtpAccount();
        if (acc != null && (a['to'] ?? '').contains('@')) {
          // Vor dem Senden speichern: Wird die App jetzt beendet, fragt Belvin danach nach, statt still nochmals zu senden
          if ((a['mid'] ?? '').isEmpty) a['mid'] = newId();
          a['status'] = 'sending';
          a['error'] = '';
          if (conv != null) await storage.saveConversation(conv);
          notifyListeners();
          await sendMail(acc, to: a['to']!, subject: a['subject'] ?? '', body: a['body'] ?? '', messageId: a['mid']!);
          a['status'] = 'sent';
          msg = 'E-Mail an $who gesendet';
          unawaited(logActivity(Activity(kind: 'mail', title: 'E-Mail an $who gesendet', detail: a['subject'] ?? '',
              approval: approval, conversationId: conv?.id)));
        } else {
          await deviceBridge.composeEmail(a['to'] ?? '', a['subject'] ?? '', a['body'] ?? '');
          a['status'] = 'opened';
          msg = acc == null ? 'Mail-App geöffnet – dort nur noch senden' : 'Mail-App geöffnet (Empfänger fehlt)';
          unawaited(logActivity(Activity(kind: 'mail', title: 'E-Mail an $who in der Mail-App geöffnet',
              detail: a['subject'] ?? '', approval: approval, conversationId: conv?.id)));
        }
      } else {
        await deviceBridge.whatsapp(a['to'] ?? '', a['body'] ?? '');
        a['status'] = 'opened';
        msg = 'WhatsApp geöffnet – dort nur noch senden';
        unawaited(logActivity(Activity(kind: 'whatsapp', title: 'WhatsApp an $who geöffnet', detail: a['body'] ?? '',
            approval: approval, conversationId: conv?.id)));
      }
    } on SmtpException catch (e) {
      if (e.uncertain) {
        a['status'] = 'unklar';
        a['error'] = '';
        msg = '${tr('Unklar, ob die E-Mail hinausging')}: ${e.message}. ${tr('Schau bitte nach, bevor du sie nochmals sendest.')}';
        appLog('Mail', 'Unklar, ob gesendet: ${e.message}', error: true);
        unawaited(logActivity(Activity(kind: 'mail', title: 'E-Mail an $who: unklar, ob gesendet', detail: '${a['subject'] ?? ''} · ${e.message}', approval: approval, conversationId: conv?.id)));
      } else {
        a['status'] = 'pending';
        msg = 'Nicht gesendet: ${e.message}';
        a['error'] = e.message;
      }
    } catch (e) {
      // Fehler vor dem Versand (z. B. Tresor): sicher nichts gesendet
      if (a['status'] == 'sending') a['status'] = 'pending';
      msg = 'Fehler: $e';
      a['error'] = '$e';
    }
    if (conv != null) await storage.saveConversation(conv);
    notifyListeners();
    return msg;
  }

  /// Vorherige Fassung desselben Entwurfs in diesem Chat (gleiche Art, gleicher Empfänger, anderer Text).
  String? previousDraft(ChatEntry entry, Map<String, String> a) {
    final conv = conversations.where((c) => c.entries.contains(entry)).firstOrNull;
    if (conv == null) return null;
    String who(Map<String, String> x) => ((x['to'] ?? '').isNotEmpty ? x['to']! : x['name'] ?? '').trim().toLowerCase();
    for (var i = conv.entries.indexOf(entry) - 1; i >= 0; i--) {
      for (final x in conv.entries[i].actions.reversed) {
        if (x['type'] != a['type'] || who(x) != who(a) || (x['body'] ?? '').trim().isEmpty) continue;
        // schon verschickt = eine andere Nachricht, keine frühere Fassung
        if (x['status'] == 'sent' || x['status'] == 'opened' || x['body'] == a['body']) return null;
        return x['body'];
      }
    }
    return null;
  }

  Future<void> updateAction(ChatEntry entry, int index, Map<String, String> changes) async {
    entry.actions[index].addAll({...changes, if (changes.containsKey('status')) 'sa': DateTime.now().toUtc().toIso8601String()});
    final conv = conversations.where((c) => c.entries.contains(entry)).firstOrNull;
    if (conv != null) await storage.saveConversation(conv);
    notifyListeners();
    if (conv != null && changes.containsKey('status')) {
      settleNotes(conv);
      _syncInboxSoon();
    }
  }

  /// Offene Aktion der letzten Antwort im aktuellen Chat (für „Ja“ im Gespräch).
  (ChatEntry, int)? get pendingAction => pendingActionIn(current);

  (ChatEntry, int)? pendingActionIn(Conversation? c) {
    final e = c?.entries.lastOrNull;
    if (e == null || e.role != 'assistant') return null;
    final i = e.actions.indexWhere((a) => a['status'] == 'pending');
    return i < 0 ? null : (e, i);
  }

  // ------------------------------------------------------- Termin-Vorbereitung & Nachbereitung

  static const meetingPrepId = 'builtin-meeting-prep';

  /// Geplante Aufgabe „Termine vorbereiten“ anlegen (läuft wie andere geplante Prompts).
  Future<SavedPrompt> createMeetingPrep({int hour = 7, int minute = 30}) async {
    final existing = prompts.where((p) => p.id == meetingPrepId).firstOrNull;
    final p = SavedPrompt(
      id: meetingPrepId,
      title: 'Termine vorbereiten',
      text: 'Bereite meine heutigen Termine vor: pro Termin eine einseitige Notiz mit Infos zu Firma und Webseite.',
      schedule: ScheduleKind.weekdays,
      hour: hour,
      minute: minute,
      allowInternet: true,
      notify: true,
      lastRun: existing?.lastRun,
    );
    await savePrompt(p);
    return p;
  }

  static final _urlInText = RegExp(r'https?://[^\s<>"]+|\b(?:www\.)?[a-z0-9-]+\.(?:at|de|com|ch|io|net|org|eu|studio|ai|co)\b(?:/[^\s<>"]*)?',
      caseSensitive: false);
  static const _freeMail = {'gmail.com', 'gmx.at', 'gmx.net', 'gmx.de', 'outlook.com', 'hotmail.com', 'icloud.com', 'yahoo.com', 'web.de', 'aon.at', 'a1.net'};

  /// Webseite eines Termins: Link in Notizen/Ort, sonst Firmen-Domain einer E-Mail-Adresse.
  static String? meetingWebsite(CalendarEvent e) {
    final text = '${e.notes} ${e.location} ${e.title}';
    for (final m in RegExp(r'[\w.+-]+@([\w-]+\.[\w.-]+)').allMatches(text)) {
      final d = m.group(1)!.toLowerCase();
      if (!_freeMail.contains(d)) return 'https://$d';
    }
    final u = _urlInText.firstMatch(text.replaceAll(RegExp(r'[\w.+-]+@[\w.-]+'), ' '))?.group(0);
    if (u == null) return null;
    if (RegExp(r'(zoom\.us|teams\.microsoft|meet\.google|webex)', caseSensitive: false).hasMatch(u)) return null;
    return u.startsWith('http') ? u : 'https://$u';
  }

  /// Für jeden heutigen Termin eine einseitige Notiz (Dokument-Karte) im Chat „Termine …“.
  Future<Conversation?> prepareMeetings({bool automated = false}) async {
    if (!DeviceBridge.supported) return null;
    final now = DateTime.now();
    final events = (await deviceBridge.calendarList(DateTime(now.year, now.month, now.day), DateTime(now.year, now.month, now.day + 1)))
        .where((e) => !e.allDay && e.end.isAfter(now))
        .take(6)
        .toList();
    scheduleFollowUps(events);
    if (!await _ensureEngine()) return null;
    // Geplant: in die Sammlung „Ergebnisse“; von Hand gestartet: eigener Chat
    final Conversation conv;
    if (automated) {
      conv = feed;
    } else {
      conv = Conversation(id: newId(), title: 'Termine ${now.day}.${now.month}.');
      conversations.insert(0, conv);
      current = conv;
    }
    ChatEntry tagged(ChatEntry e) => automated
        ? (e
          ..origin = '⏱ Termine vorbereiten'
          ..originId = 'prompt:$meetingPrepId')
        : e;
    if (events.isEmpty) {
      conv.entries.add(tagged(ChatEntry(role: 'assistant', text: 'Heute stehen keine Termine im Kalender – nichts vorzubereiten.')));
      await storage.saveConversation(conv);
      notifyListeners();
      return conv;
    }
    if (!automated) conv.internetAllowed = true; // Internet für die Firmen-Webseiten freigegeben (geplant: ohnehin ohne Rückfrage)
    final fetch = tools.whereType<WebFetchTool>().firstOrNull;
    for (final e in events) {
      final site = meetingWebsite(e);
      var page = '';
      if (site != null && fetch != null) {
        try {
          final r = await fetch.run({'url': site}, ToolContext(requestNetwork: (_) async => true));
          final cut = r.indexOf(moreCardsMarker);
          page = (cut < 0 ? r : r.substring(0, cut));
          if (page.length > 2500) page = page.substring(0, 2500);
        } catch (err) {
          page = '(Webseite nicht erreichbar: $err)';
        }
      }
      final time = '${e.begin.hour.toString().padLeft(2, '0')}:${e.begin.minute.toString().padLeft(2, '0')}';
      final prompt = 'Schreib eine einseitige Vorbereitung (Markdown, Stichpunkte) für meinen Termin heute um $time: „${e.title}“'
          '${e.location.isEmpty ? '' : ', Ort: ${e.location}'}.\n'
          '${e.notes.trim().isEmpty ? '' : 'Notizen zum Termin: ${e.notes.trim()}\n'}'
          '${page.isEmpty ? 'Keine Webseite bekannt – arbeite nur mit den Termin-Infos.\n' : 'Inhalt der Webseite $site:\n$page\n'}'
          'Gliederung: ## Worum es geht${page.isEmpty ? '' : ' · ## Wer/Was ist die Firma'} · ## Mögliche Fragen · ## Ziele für das Gespräch. '
          'Erfinde nichts, was nicht in den Infos steht: keine Namen, Firmen, Orte oder Rollen. Weißt du zu wenig, schreib nur die Fragen.';
      final checked = dropUngrounded(await _generateText(prompt), '${e.title}\n${e.location}\n${e.notes}\n$page');
      if (checked.dropped.isNotEmpty) appLog('Fakten', 'Terminvorbereitung – ohne Beleg weggelassen: ${checked.dropped.join(', ')}');
      final text = checked.text;
      final file = File('${outputsDir.path}/Vorbereitung ${e.title.replaceAll(RegExp(r'[^\w äöüÄÖÜß-]'), '').trim()} '
          '${now.day}.${now.month}.md');
      await file.writeAsString('# ${e.title} – $time\n\n$text\n');
      conv.entries.add(tagged(ChatEntry(
        role: 'assistant',
        text: '**$time ${e.title}**${site == null ? '' : ' · $site'}\n\n${text.split('\n').where((l) => l.trim().isNotEmpty).take(6).join('\n')}',
        files: [file.path],
      )));
      if (automated) trimFeed();
      await storage.saveConversation(conv);
      notifyListeners();
    }
    unawaited(logActivity(Activity(kind: 'calendar', title: '${events.length} Termin(e) vorbereitet', conversationId: conv.id,
        approval: automated ? 'Geplante Aufgabe „Termine vorbereiten“' : 'Von dir gestartet')));
    if (automated) {
      unawaited(notifyUser(NotifyKind.ergebnis, 'Deine Termine sind vorbereitet', events.map((e) => e.title).join(' · '),
          target: conv.id, source: 'meetings'));
    }
    return conv;
  }

  /// Text ohne Werkzeuge erzeugen (für Hintergrund-Aufgaben).
  Future<String> _generateText(String prompt) async {
    final eng = engine;
    if (eng == null) return '';
    final r = _makeRunner(eng, _systemText(voice: false, tools: const []), tools: const []);
    var out = '';
    await for (final ev in r.run(history: const [], userInput: prompt, context: ToolContext())) {
      if (ev is FinalAnswer) out = ev.text;
    }
    return cleanModelText(out).trim();
  }

  /// Nach jedem Termin (Ende + 2 min) eine Push-Nachricht: „Folgemail entwerfen?“
  void scheduleFollowUps(List<CalendarEvent> events) {
    if (!settings.meetingFollowUp) return;
    final now = DateTime.now();
    for (final e in events) {
      if (e.allDay || !e.end.isAfter(now)) continue;
      final id = 'followup:${base64Url.encode(utf8.encode(e.title)).replaceAll('=', '')}:${e.end.millisecondsSinceEpoch}';
      unawaited(BackgroundWork.notify('Termin vorbei: ${e.title}', 'Soll ich eine Folgemail mit den Zusagen entwerfen?',
          conversationId: id, at: e.end.add(const Duration(minutes: 2)), kind: 'erinnerung'));
    }
  }

  Future<void> setMeetingFollowUp(bool v) async {
    settings.meetingFollowUp = v;
    await storage.saveSettings(settings);
    notifyListeners();
    if (v) unawaited(_planFollowUps());
  }

  /// Termine von heute holen und Folgemail-Erinnerungen setzen (beim Start, ohne Rückfrage).
  Future<void> _planFollowUps() async {
    if (!settings.meetingFollowUp || !DeviceBridge.supported) return;
    // Nur wenn der Kalender schon freigegeben wurde (Morgen-Übersicht oder Termin-Vorbereitung) – beim Start nicht fragen
    if (!prompts.any((p) => p.id == meetingPrepId || p.title == 'Morgen-Übersicht')) return;
    try {
      final now = DateTime.now();
      final ev = await deviceBridge.calendarList(DateTime(now.year, now.month, now.day), DateTime(now.year, now.month, now.day + 1));
      scheduleFollowUps(ev);
    } catch (_) {}
  }

  /// Kurze Nachfrage („wien“, „und morgen?“, „nein, Sport“) – keine neue, eigenständige Frage.
  /// Reine Zusage auf ein Angebot: „ja“, „ja bitte“, „gerne“, „mach das“, „okay, mach“.
  static bool isAffirmation(String input) => RegExp(
          r'^\s*(ja+|jo|jep|jup|yes|ok(ay)?|gern(e)?|bitte|klar|genau|passt|super|unbedingt|mach( das| es| mal)?|tu das|los|sehr gern(e)?)'
          r'([\s,.!]+(ja|bitte|gern(e)?|klar|danke|mach( das| es| mal)?|unbedingt|so|genau|passt|super|dir))*[\s,.!]*$',
          caseSensitive: false)
      .hasMatch(input);

  /// Unbeantwortete oder abgebrochene Fragen aus dem Verlauf nehmen – sonst beantwortet ein kleines Modell
  /// die alte Frage statt der neuen (Gespräch: „Wie geht's dir?“ → Antwort auf die abgebrochene Chat-Frage).
  static List<ChatMessage> dropUnanswered(List<ChatMessage> h) {
    final out = <ChatMessage>[];
    var i = 0;
    while (i < h.length) {
      final m = h[i];
      if (m.role != 'user') {
        if (!(m.role == 'assistant' && (m.content.contains('(gestoppt') || m.content.contains('(stopped')))) out.add(m);
        i++;
        continue;
      }
      // Fragen hintereinander (z. B. Frage + Kommentar während der Arbeit) zählen zusammen
      var j = i;
      while (j < h.length && h[j].role == 'user') {
        j++;
      }
      final answer = j < h.length ? h[j] : null;
      if (answer != null && answer.role == 'assistant' && !(answer.content.contains('(gestoppt') || answer.content.contains('(stopped'))) {
        out.addAll(h.sublist(i, j + 1));
      }
      i = j + 1;
    }
    return out;
  }

  static bool looksLikeFollowUp(String input) {
    final w = input.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    if (w.isEmpty) return false;
    // Bezug auf vorher („weitere Ergebnisse dazu“, „mehr davon“, „nochmal“)
    if (w.length <= 10 &&
        RegExp(r'\b(dazu|davon|darüber|daraus|weitere\w*|mehr|nochmal|noch mal|nochmals|erneut|dort|damit|denen|'
                r'diese[nmrs]?|das gleiche|dasselbe|wieder)\b',
                caseSensitive: false)
            .hasMatch(input)) {
      return true;
    }
    if (w.length > 5) return false;
    final first = w.first.toLowerCase().replaceAll(RegExp(r'[^a-zäöüß]'), '');
    if (w.length >= 3 &&
        RegExp(r'^(wer|wie|was|wo|woher|wohin|wann|warum|wieso|weshalb|welche\w*|kannst|könntest|kann|gibt|ist|sind|'
                r'hast|mach\w*|erstell\w*|schreib\w*|zeig\w*|such\w*|öffne\w*|erklär\w*|sag\w*|nenn\w*|übersetz\w*|'
                r'berechne\w*|rechne\w*|ruf\w*|schick\w*)$')
            .hasMatch(first)) {
      return false;
    }
    return true;
  }

  static final _otherIntent = RegExp(
      r'kalender|termin|e-?mail|mail |whatsapp|anruf|ruf .* an|amazon|shop|kauf|bestell|browser|öffne|datei|dokument|'
      r'präsentation|folien|bild|foto|erinner|und dann|außerdem',
      caseSensitive: false);
  static final _weatherIntent = RegExp(
      r'wetter|\bregen\b|regnet|\bschnee\b|schneit|temperatur|\d+\s*grad\b|sonnig|gewitter|\bschirm\b|wird es (warm|kalt|heiß)|vorhersage',
      caseSensitive: false);
  static final _newsIntent =
      RegExp(r'\b(nachrichten|news|schlagzeilen|meldungen|neuigkeiten|was gibt.s neues)\b', caseSensitive: false);
  static const _placeStop = {
    'heute', 'morgen', 'übermorgen', 'der', 'die', 'das', 'den', 'dem', 'diesem', 'dieser', 'diese', 'nächster',
    'nächsten', 'nächste', 'kommenden', 'kommende', 'zukunft', 'montag', 'dienstag', 'mittwoch', 'donnerstag',
    'freitag', 'samstag', 'sonntag', 'woche', 'tagen', 'tage', 'früh', 'abend', 'nacht', 'mittag', 'zeit', 'ordnung',
    'grad', 'celsius', 'meinem', 'meiner', 'unserer', 'unserem', 'ein', 'einer', 'einem', 'zwei', 'drei',
  };

  /// Ort aus „Wetter in Graz“, „für Linz“ – zuerst aus der neuen Nachricht, sonst aus der vorigen.
  static String weatherPlace(String input, String gate) {
    String? find(String t) {
      String? hit;
      for (final m in RegExp(r'\b(?:in|für|fuer|bei|nach|von)\s+([a-zäöüß][\wäöüß.-]*(?:\s+(?:am|an der|im|bei)\s+[\wäöüß-]+)?)',
              caseSensitive: false)
          .allMatches(t)) {
        final p = m.group(1)!.replaceAll(RegExp(r'[.?!,]+$'), '');
        if (!_placeStop.contains(p.toLowerCase().split(' ').first)) hit = p;
      }
      return hit;
    }

    final w = input.trim().replaceAll(RegExp(r'[.?!]+$'), '');
    if (!w.contains(' ') && w.isNotEmpty && !_placeStop.contains(w.toLowerCase()) && !_weatherIntent.hasMatch(w)) return w;
    return find(input) ?? (identical(input, gate) ? null : find(gate)) ?? '';
  }

  static String _newsSourceOf(String t) {
    final l = t.toLowerCase();
    for (final s in newsSources) {
      if (RegExp('\\b${RegExp.escape(s.id)}\\b').hasMatch(l) || l.contains(s.name.toLowerCase())) return s.id;
    }
    if (l.contains('standard')) return 'derstandard';
    return 'auto';
  }

  static String _newsTopicOf(String input, String gate) {
    final m = RegExp(r'\b(?:über|zum thema|zu|zur|zum|rund um)\s+([\wäöüß -]{2,40})', caseSensitive: false).firstMatch(input);
    var topic = m?.group(1)?.trim() ?? '';
    if (topic.isNotEmpty && _newsSourceOf(topic) != 'auto') topic = '';
    final section = newsSection(input) ?? (topic.isEmpty ? newsSection(gate) : null);
    if (section != null && newsSection(topic) == null) topic = topic.isEmpty ? section : '$section $topic';
    return topic;
  }

  /// Welches Werkzeug ohne Planungsschritt sofort laufen kann (Wetter, Nachrichten).
  (AgentTool, Map<String, dynamic>)? directTool(String input, String gate, List<AgentTool> tools) {
    AgentTool? find(String n) => tools.where((t) => t.name == n).firstOrNull;
    // „Suche auf amazon.de nach Brotdosen“ / „such nach X auf willhaben“ → Seite direkt durchsuchen
    final shop = shopSearchOf(input);
    if (shop != null) {
      final browser = find('browser'), site = find('site_search');
      if (browser != null) return (browser, {'action': 'search', 'target': shop.$1, 'text': shop.$2});
      if (site != null) return (site, {'site': shop.$1, 'query': shop.$2});
    }
    // Adresse genannt („geh auf rtb.li/p/ainews …“, „Sportnews auf krone.at“) → diese Seite öffnen
    final page = pageAddressOf(input);
    if (page != null) {
      final browser = find('browser'), fetch = find('web_fetch');
      // Thema nur, wenn ausdrücklich genannt („… zu Anthropic“, „über KI“, „nach Design tools“)
      final rest = input.replaceAll(page.$2, ' ');
      final focus = RegExp(r'\b(?:zu|zum thema|über|nach|bezüglich|rund um)\s+([^.!?]{2,60})', caseSensitive: false)
              .firstMatch(rest)
              ?.group(1)
              ?.trim() ??
          '';
      if (browser != null) return (browser, {'action': 'open', 'target': page.$1, 'text': focus});
      if (fetch != null) return (fetch, {'url': page.$1});
    }
    // „Was habe ich morgen geplant?“, „Hab ich Freitag Zeit?“ → Kalender lesen, nicht im Web suchen
    final cal = find('calendar_list');
    if (cal != null && isCalendarQuestion(input)) {
      final (day, days) = calendarDayOf(input);
      return (cal, {'day': day, 'days': days});
    }
    if (_otherIntent.hasMatch(input)) return null;
    final weather = find('weather'), news = find('news');
    bool isWeather(String t) => weather != null && _weatherIntent.hasMatch(t);
    bool isNews(String t) => news != null && _newsIntent.hasMatch(t);
    // Erst die neue Nachricht, nur bei Nachfragen auch die vorige
    final w = isWeather(input), n = isNews(input);
    // Ging es vorher um eine bestimmte Webseite, bleibt die Nachfrage dort (Browser), nicht im News-Feed
    final gateOk = input != gate && pageAddressOf(gate) == null;
    final useWeather = w || (!n && gateOk && isWeather(gate) && !isNews(gate));
    final useNews = !useWeather && (n || (gateOk && isNews(gate)));
    if (useWeather) return (weather!, {'location': weatherPlace(input, gate), 'days': 7});
    if (useNews) {
      return (news!, {'topic': _newsTopicOf(input, gate), 'source': _newsSourceOf(input) == 'auto' ? _newsSourceOf(gate) : _newsSourceOf(input), 'count': 6});
    }
    // Kurze Frage nach einem aktuellen Wert (Kurs, Preis, Ergebnis, Lottozahlen) → sofort suchen;
    // das Modell schreibt nur noch die Antwort aus den Auszügen (kein langer Planungsschritt)
    final search = find('web_search');
    if (search != null && isLookupQuestion(input)) {
      return (search, {'query': input.trim().replaceAll(RegExp(r'[?!.]+$'), '')});
    }
    return null;
  }

  /// Frage nach den eigenen Terminen (lesen, nicht ändern): „Was habe ich morgen geplant?“, „Was steht heute an?“,
  /// „Hab ich Freitag Zeit?“, „Meine Termine diese Woche“.
  static bool isCalendarQuestion(String input) {
    final t = input.trim();
    if (t.isEmpty || t.length > 160) return false;
    // Ändern, eintragen, verschieben macht der Agent mit den passenden Werkzeugen
    if (RegExp(r'\b(trag\w*|eintrag\w*|erstell\w*|anleg\w*|leg\b|verschieb\w*|absag\w*|sag\b.*\bab\b|lösch\w*|add|create|move|cancel|delete|schedule a)\b',
            caseSensitive: false)
        .hasMatch(t)) {
      return false;
    }
    if (_weatherIntent.hasMatch(t) || _newsIntent.hasMatch(t)) return false;
    if (RegExp(r'\b(mein\w* (termin\w*|kalender)|my (calendar|appointments|schedule))\b', caseSensitive: false).hasMatch(t)) return true;
    if (RegExp(r'\b(termin\w*|kalender)\b', caseSensitive: false).hasMatch(t) && _askForm.hasMatch(t) && _personal.hasMatch(t)) return true;
    final personal = RegExp(r'\b(ich|mir|mich|mein\w*|wir|uns|i|me|my|we)\b', caseSensitive: false).hasMatch(t);
    final when = RegExp(
            r'\b(heute|morgen|übermorgen|montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag|wochenende|woche|vormittag|nachmittag|abend|'
            r'today|tomorrow|tonight|monday|tuesday|wednesday|thursday|friday|saturday|sunday|weekend|week)\b',
            caseSensitive: false)
        .hasMatch(t);
    final plan = RegExp(r'\b(geplant|vor|ansteh\w*|steht|stehen|frei|zeit|verabredet|eingetragen|los|planned|scheduled|free|busy|plans)\b',
            caseSensitive: false)
        .hasMatch(t);
    return personal && when && plan && _askForm.hasMatch(t);
  }

  /// Tag und Anzahl Tage für calendar_list aus der Frage.
  static (String, int) calendarDayOf(String input) {
    final t = input.toLowerCase();
    if (RegExp(r'nächste[nr]? woche|next week').hasMatch(t)) return ('nächste Woche', 7);
    if (RegExp(r'diese[nr]? woche|this week|\bwoche\b|\bweek\b').hasMatch(t)) return ('diese Woche', 7);
    if (RegExp(r'wochenende|weekend').hasMatch(t)) return ('Samstag', 2);
    if (RegExp(r'übermorgen|day after tomorrow').hasMatch(t)) return ('übermorgen', 1);
    if (RegExp(r'morgen|tomorrow').hasMatch(t)) return ('morgen', 1);
    const de = ['montag', 'dienstag', 'mittwoch', 'donnerstag', 'freitag', 'samstag', 'sonntag'];
    const en = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
    for (var i = 0; i < 7; i++) {
      if (t.contains(de[i]) || t.contains(en[i])) return (de[i][0].toUpperCase() + de[i].substring(1), 1);
    }
    return ('heute', 1);
  }

  static final _personal = RegExp(r'\b(mein\w*|ich|mir|mich|wir|uns|unser\w*|my|me|our)\b', caseSensitive: false);
  static final _timely = RegExp(
      r'\b(aktuell\w*|heute|heutig\w*|jetzt|gerade|morgen|gestern|neueste\w*|neuigkeit\w*|derzeit|momentan|zurzeit|'
      r'diese[nrs]? (woche|monat|jahr)|letzte[nrs]? (woche|tag|monat|jahr)|20[2-9]\d|today|now|latest|current\w*|tomorrow|yesterday)\b',
      caseSensitive: false);
  static final _actionVerb = RegExp(
      r'^(schreib|erstell|mach|such|öffne|schick|send|plan|übersetz|fass|analysier|berechne|rechne|formulier|korrigier|'
      r'write|create|make|search|open|send|translate|summari)|\b(schreib|erstelle|übersetze|zusammenfass|tabelle|präsentation|dokument)\b',
      caseSensitive: false);
  static final _askForm = RegExp(
      r'^(was|wie|wer|wo|wann|warum|wieso|weshalb|welche\w*|gibt es|ist|sind|kann|können|erklär\w*|what|how|who|where|when|why|which|is|are|can)\b|\?\s*$',
      caseSensitive: false);

  /// Passt ein eigener Skill zur Anfrage? (Name/Befehl genannt oder mehrere Stichwörter aus der Beschreibung)
  /// Sonst bleibt das Skill-Werkzeug weg – kleine Modelle halten es sonst für eine Suche.
  bool _skillFits(String input) {
    final l = input.toLowerCase();
    final words = {for (final w in l.split(RegExp(r'[^\p{L}\d]+', unicode: true))) if (w.length >= 5) w.substring(0, 5)};
    for (final sk in skillLoadTool.catalog) {
      if (l.contains(sk.name.toLowerCase()) || l.contains(sk.command.toLowerCase().replaceFirst('/', ''))) return true;
      final d = {
        for (final w in '${sk.name} ${sk.specDescription}'.toLowerCase().split(RegExp(r'[^\p{L}\d]+', unicode: true)))
          if (w.length >= 5) w.substring(0, 5)
      };
      if (d.intersection(words).length >= 2) return true;
    }
    return false;
  }

  /// Seiten für /recherche: in der Anfrage genannte („site:heise.de“, „auf golem.de und heise.de“) haben Vorrang,
  /// sonst die gespeicherte Liste.
  static List<String> researchSitesFor(String input, List<String> saved) {
    final found = <String>{};
    for (final m in RegExp(r'(?:site:)?\b((?:[a-z0-9-]+\.)+(?:at|de|com|ch|org|net|io|eu|info|gv\.at|ac\.at|co\.uk|fr|it|nl|ai|dev))\b',
            caseSensitive: false)
        .allMatches(input)) {
      final d = m.group(1)!.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
      if (!d.contains('@')) found.add(d);
    }
    if (found.isNotEmpty) return found.toList();
    return [for (final s in saved) if (s.trim().isNotEmpty) s.trim().toLowerCase().replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceAll(RegExp(r'/.*$'), '')];
  }

  /// Allgemeine Wissensfrage (keine aktuellen Daten, nichts Persönliches, kein Auftrag) – das Modell kann sie direkt beantworten.
  static bool isKnowledgeQuestion(String input) {
    final t = input.trim();
    if (t.isEmpty || t.length > 200 || t.startsWith('/') || t.contains('http')) return false;
    if (!_askForm.hasMatch(t)) return false;
    if (_personal.hasMatch(t) || _timely.hasMatch(t) || _actionVerb.hasMatch(t) || _otherIntent.hasMatch(t)) return false;
    if (isLookupQuestion(t) || _weatherIntent.hasMatch(t) || _newsIntent.hasMatch(t)) return false;
    return true;
  }

  /// Faktenfrage, die nachgeschlagen gehört, statt sie aus dem Gedächtnis zu beantworten (Filme, Personen, Jahre, Zahlen …).
  static bool needsSource(String input) {
    final t = input.trim();
    return needsLookup(t) && !_otherIntent.hasMatch(t) && !_actionVerb.hasMatch(t) &&
        !_weatherIntent.hasMatch(t) && !_newsIntent.hasMatch(t);
  }

  /// Letzte Antwort nachprüfen lassen (Knopf „Nachprüfen“ und Daumen runter mit „Falsch“).
  Future<void> recheckLast({bool wrong = false, String comment = ''}) async {
    if (running || current == null) return;
    final ask = wrong
        ? (isEnglish ? 'That is not correct. Please check that with sources.' : 'Das stimmt nicht. Bitte prüf das mit Quellen nach.')
        : (isEnglish ? 'Please check that with sources.' : 'Bitte prüf das mit Quellen nach.');
    await send(comment.trim().isEmpty ? ask : '$ask ${comment.trim()}');
  }

  /// Titel, Namen, Jahre und Zahlen der Antwort mit den Fundstellen abgleichen. Fehlt etwas, einmal ausbessern lassen;
  /// was danach noch fehlt, wird im Text als „nicht bestätigt“ gekennzeichnet.
  Future<void> _factCheck(AgentBackend eng, String task, ChatEntry answer, String evidence, {String previous = '', String said = ''}) async {
    List<FactClaim> check(String t) => withoutSaid(checkFacts(t, evidence), said);
    final sw = Stopwatch()..start();
    var claims = check(answer.text);
    var open = [for (final c in claims) if (!c.confirmed) c.text];
    final repeated = previous.isNotEmpty && sameAnswer(answer.text, previous);
    if (open.isNotEmpty) {
      statusMessage = isEnglish ? 'Checking facts …' : 'Prüfe Fakten …';
      notifyListeners();
      try {
        final found = [for (final st in answer.steps) if (st.isError != true && (st.observation ?? '').isNotEmpty) st.observation!].join('\n');
        final again = stripMetaPreamble(await _plainAsk(eng, factFixPrompt(task: task, answer: answer.text, open: open, evidence: found), maxTokens: 900)).trim();
        final c2 = check(again);
        final o2 = [for (final c in c2) if (!c.confirmed) c.text];
        // nur übernehmen, wenn es wirklich besser ist
        if (again.length >= 20 && !deniesCapability(again) && o2.length < open.length) {
          answer.text = stripInventedLinks(again, evidence);
          claims = check(answer.text);
          open = [for (final c in claims) if (!c.confirmed) c.text];
        }
      } catch (e) {
        appLog('Fakten', 'Ausbessern nicht möglich: $e', error: true);
      } finally {
        statusMessage = null;
      }
    }
    // Nach einem Widerspruch nie dieselbe Antwort noch einmal
    if (repeated && open.isNotEmpty) {
      final st = answer.steps.where((x) => x.tool == 'web_search' && x.isError != true).lastOrNull;
      answer.text = '${isEnglish ? 'I could not confirm my previous answer.' : 'Meine vorige Antwort konnte ich nicht belegen.'} '
          '${_searchFallbackText('${st?.args?['query'] ?? task}', st?.observation ?? '')}';
      open = const [];
      claims = const [];
    }
    answer.text = markUnconfirmed(answer.text, claims, english: isEnglish);
    answer.facts = open.isEmpty ? (claims.isEmpty ? null : {'state': 'ok', 'n': claims.length}) : {'state': 'open', 'open': open.take(8).toList()};
    appLog('Fakten', '${claims.length} Angaben geprüft, ${open.length} nicht bestätigt${open.isEmpty ? '' : ': ${open.join(' | ')}'} (${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s)');
  }

  static final _unsure = RegExp(
      r'^\W*SUCHE\b|keine (spezifischen |genauen |aktuellen |verlässlichen )?(daten|informationen|angaben)|'
      r'(weiß|kenne) ich (leider )?nicht|nicht (in meinem|verfügbar|bekannt)|kann ich (leider )?nicht (sagen|beantworten|sicher)|'
      r'keinen zugriff|i (don.t|do not) (know|have)|not sure|no (specific |current )?(data|information)',
      caseSensitive: false);

  /// Wissensfrage ohne Werkzeuge beantworten (streamt in [answer]). false = Modell unsicher → suchen.
  Future<bool> _askKnowledge(AgentBackend eng, List<ChatMessage> history, String input, ChatEntry answer,
      void Function(String, bool)? onAnswer) async {
    final mem = memory.promptBlock(canRecall: false);
    final sys = '${activeProfile.systemPrompt.trim()}\n\n${agentIdentity(online: deviceOnline)}${mem.isEmpty ? '' : '\n\n$mem'}\n\n'
        '${isEnglish ? 'Answer in English.' : 'Antworte auf Deutsch.'} Passt ein Wort nicht in den Satz, ist es wohl ein Tippfehler oder die Autokorrektur: '
        'Deute es aus dem Zusammenhang und sag kurz, wie du es verstanden hast. Kennst du eine Person nicht sicher, beschreib sie nicht. '
        'Beantworte die Frage direkt aus deinem Wissen – '
        'konkret, mit Zahlen und Namen, knapp (1–5 Sätze). Keine Werkzeuge, kein Nachdenken in der Antwort. '
        'Bist du dir nicht sicher oder braucht die Antwort aktuelle Daten (Preise, Kurse, Ergebnisse, Nachrichten, Termine), '
        'antworte nur mit dem Wort SUCHE. Nenne nur Titel, Namen, Jahre und Zahlen, die du sicher weißt – lieber weniger als etwas Erfundenes.';
    final msgs = [
      ChatMessage('system', sys),
      ...history.length > 6 ? history.sublist(history.length - 6) : history,
      ChatMessage('user', input.trim()),
    ];
    final buf = StringBuffer();
    try {
      await for (final ev in eng.generate(skipThinking(await eng.formatChat(msgs)),
          sampling: const SamplingParams(temperature: 0.1), maxTokens: 350)) {
        if (ev is TokenEvent) {
          buf.write(ev.text);
          final t = cleanModelText(buf.toString(), streaming: true).trim();
          // erst anzeigen, wenn klar ist, dass es nicht „SUCHE“ wird
          if (t.length > 12 && !_unsure.hasMatch(t)) {
            answer.text = t;
            onAnswer?.call(t, false);
            notifyListeners();
          }
        }
      }
    } catch (e) {
      appLog('Agent', 'Wissensfrage: $e', error: true);
      answer.text = '';
      return false;
    }
    final t = cleanModelText(buf.toString()).trim();
    // „Ich kann nicht im Internet suchen“ ist keine Antwort – dann sucht Belvin selbst
    if (t.length < 3 || _unsure.hasMatch(t) || deniesCapability(t) || isMetaAnswer(t)) {
      answer.text = '';
      onAnswer?.call('', false);
      notifyListeners();
      return false;
    }
    answer.text = t;
    return true;
  }

  /// Das Modell hat abgesagt („kann nicht suchen“): Belvin sucht selbst und lässt das Modell nur noch
  /// aus den Treffern antworten. Klappt auch das nicht, bleibt eine ehrliche Antwort statt der Absage.
  Future<void> _answerFromSearch(AgentBackend eng, List<ChatMessage> history, String input, ChatEntry answer,
      void Function(String, bool)? onAnswer, AgentTool search, ToolContext ctx) async {
    final q = searchQueryFrom(input, [for (final m in history) if (m.role == 'user') m.content]);
    appLog('Agent', 'Modell hat abgesagt – suche selbst: $q');
    final log = StepLog(step: answer.steps.length + 1)
      ..tool = search.name
      ..args = {'query': q}
      ..thought = isEnglish ? 'The model declined – I search the web myself.' : 'Das Modell wollte absagen – ich suche selbst im Web.';
    answer.steps.add(log);
    final old = answer.text;
    answer.text = '';
    notifyListeners();
    final sw = Stopwatch()..start();
    try {
      final out = await search.run({'query': q}, ctx).timeout(const Duration(seconds: 60));
      log
        ..observation = out
        ..durationMs = sw.elapsedMilliseconds;
      final cut = out.indexOf(moreCardsMarker);
      final data = cut < 0 ? out : out.substring(0, cut);
      final sys = '${_systemText(tools: const [])}\n\nUnter der Nachricht des Nutzers stehen nach „---“ frische Ergebnisse einer Websuche. '
          'Beantworte damit, was der Nutzer will – konkret, mit Namen, Zahlen und Adressen aus den Ergebnissen. '
          'Sag nicht, dass du nicht suchen kannst: Die Suche ist erledigt. Stehen die Antworten nicht darin, sag das in einem Satz '
          'und nenne die besten Fundstellen.';
      final msgs = [
        ChatMessage('system', sys),
        ...history.length > 4 ? history.sublist(history.length - 4) : history,
        ChatMessage('user', '${input.trim()}\n\n---\nErgebnis (Websuche nach „$q“):\n$data'),
      ];
      final buf = StringBuffer();
      await for (final ev in eng.generate(skipThinking(await eng.formatChat(msgs)), sampling: const SamplingParams(temperature: 0.3), maxTokens: 900)) {
        if (ev is TokenEvent) {
          buf.write(ev.text);
          final t = cleanModelText(buf.toString(), streaming: true);
          if (t.length > 12) {
            answer.text = t;
            onAnswer?.call(t, false);
            notifyListeners();
          }
        }
      }
      final t = fixSelfIdentity(stripMetaPreamble(cleanModelText(buf.toString())), english: isEnglish);
      answer.text = t.isEmpty || deniesCapability(t) ? _searchFallbackText(q, data) : t;
    } catch (e) {
      log
        ..observation = 'Fehler: $e'
        ..isError = true;
      answer.text = old;
    }
    onAnswer?.call(answer.text, true);
    notifyListeners();
  }

  /// Letzter Ausweg: die Treffer selbst zeigen statt einer Absage.
  String _searchFallbackText(String q, String data) {
    final cards = parseResultCards(data).take(5).toList();
    if (cards.isEmpty) return isEnglish ? 'I searched for „$q“ but found nothing useful.' : 'Ich habe nach „$q“ gesucht, aber nichts Brauchbares gefunden.';
    return [
      isEnglish ? 'Here is what I found for „$q“:' : 'Das habe ich zu „$q“ gefunden:',
      for (final c in cards) '- ${c.title}${c.link.isEmpty ? '' : ' – ${c.link}'}',
    ].join('\n');
  }

  static final _lookupNoun = RegExp(
      r'\b(kurs\w*|aktie\w*|börse\w*|preis\w*|kostet|spielstand|zahlen|gewinnzahlen|ergebnis\w*|gewonnen|'
      r'gewinner|tabelle|lotto|euromillion\w*|wechselkurs|bitcoin|benzinpreis|öffnungszeit\w*|'
      r'price|stock|score|result\w*|won|winner|exchange rate)\b',
      caseSensitive: false);
  static final _questionForm =
      RegExp(r'^(was|wie|wer|wo|wann|welche\w*|gibt es|hat|ist|sind|what|how|who|where|when|which|is|are|did)\b|\?\s*$', caseSensitive: false);

  /// Kurze Frage nach einem aktuellen Wert, die eine Websuche direkt beantwortet.
  static bool isLookupQuestion(String input) {
    final t = input.trim();
    return t.length <= 120 && _lookupNoun.hasMatch(t) && _questionForm.hasMatch(t) && !_otherIntent.hasMatch(t);
  }

  static const _siteWord = r'([a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:de|at|com|ch|net|org|eu|io|fyi|li|info|app|dev|ai|co|shop)|amazon|ebay|willhaben|geizhals|idealo|'
      r'otto|mediamarkt|thalia|chefkoch|wikipedia|youtube|ikea|zalando)';

  /// (Seite, Suchbegriffe) aus „suche auf X nach Y“ oder „such nach Y auf X“ – sonst null.
  static (String, String)? shopSearchOf(String input) {
    final t = input.trim().replaceAll(RegExp(r'[.!?]+$'), '');
    final a = RegExp('(?:such\\w*|schau\\w*|find\\w*|geh\\w*)?\\s*(?:auf|bei|in)\\s+$_siteWord\\s+(?:und\\s+such\\w*\\s+)?(?:nach|für)\\s+(.{2,120}?)(?:\\s+(?:suchen|finden))?\$',
            caseSensitive: false)
        .firstMatch(t);
    // „brotdosen die spülmaschinenfest sind“ → „brotdosen spülmaschinenfest“
    String q(String x) => x
        .replaceAll(RegExp(r'\b(die|welche|der|das|einen?|eine)\b\s*', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\s+(sind|ist|sein sollen|sein soll|haben)\s*$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (a != null) return (a.group(1)!.toLowerCase(), q(a.group(2)!));
    final b = RegExp('such\\w*\\s+(?:mir\\s+)?(?:nach\\s+)?(.{2,120}?)\\s+(?:auf|bei)\\s+$_siteWord\$', caseSensitive: false).firstMatch(t);
    if (b != null) return (b.group(2)!.toLowerCase(), q(b.group(1)!));
    return null;
  }

  /// (Adresse, gefundener Text) einer genannten Webseite – sonst null. E-Mail-Adressen zählen nicht.
  static (String, String)? pageAddressOf(String input) {
    final u = RegExp(r'https?://[^\s<>"]+', caseSensitive: false).firstMatch(input);
    if (u != null) return (u.group(0)!.replaceAll(RegExp(r'[.,;:!?)]+$'), ''), u.group(0)!);
    final d = RegExp(r'(?<![@\w.-])((?:www\.)?[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:at|de|com|ch|li|net|org|io|eu|info|fyi|app|dev|ai|co|shop)(?:/[^\s<>"]*)?)',
            caseSensitive: false)
        .firstMatch(input);
    if (d == null) return null;
    final addr = d.group(1)!.replaceAll(RegExp(r'[.,;:!?)]+$'), '');
    return ('https://$addr', d.group(0)!);
  }

  /// Titel für eine Karte aus einer nackten Adresse: „amazon.de – Suche: brotdosen“.
  static String _linkTitle(String url) {
    final u = Uri.tryParse(cleanLink(url));
    if (u == null || u.host.isEmpty) return url;
    final host = u.host.replaceFirst(RegExp(r'^www\.'), '');
    final q = u.queryParameters['k'] ?? u.queryParameters['q'] ?? u.queryParameters['query'] ??
        u.queryParameters['search_query'] ?? u.queryParameters['fs'] ?? u.queryParameters['s'];
    if (q != null && q.trim().isNotEmpty) return '$host – Suche: ${q.trim()}';
    final seg = u.pathSegments.where((p) => p.isNotEmpty && p != 'dp' && !RegExp(r'^[A-Z0-9]{10}$').hasMatch(p)).firstOrNull;
    if (seg == null) return host;
    final name = Uri.decodeComponent(seg).replaceAll(RegExp(r'[-_+]+'), ' ').replaceAll(RegExp(r'\.(html?|php|aspx?)$'), '');
    return '$host – ${name.length > 60 ? '${name.substring(0, 59)}…' : name}';
  }

  /// Kategorie einer Karte: Thema der Nachrichten, Suchbegriff, Seite.
  static String cardTag(String tool, Map<String, dynamic>? args) {
    String a(String k) => '${args?[k] ?? ''}'.trim();
    return switch (tool) {
      'news' => a('topic').isEmpty ? 'Top-Meldungen' : a('topic'),
      'web_search' => a('query').isEmpty ? 'Websuche' : 'Suche: ${a('query')}',
      'site_search' => a('site').isEmpty ? 'Shop' : a('site'),
      'web_fetch' => Uri.tryParse(a('url'))?.host.replaceFirst('www.', '') ?? 'Webseite',
      'browser' => 'Browser',
      'scan_code' || 'product_info' => 'Produkt',
      _ => tool,
    };
  }

  /// Entfernt Links mit Pfad, die in keiner Quelle (Werkzeug, Dokument, Frage) vorkamen –
  /// also vom Modell erfunden wurden. Der Linktext bleibt, „(Beispiel-Link)“ verschwindet.
  static String stripInventedLinks(String text, String known) {
    bool real(String url) {
      final u = Uri.tryParse(url.trim());
      if (u == null || u.host.isEmpty) return false;
      if (u.path.length <= 1 && u.query.isEmpty) return true; // nur Domain: harmlos
      return knownUrl(url, known) || knownUrl(cleanLink(url), known);
    }

    var t = text.replaceAllMapped(RegExp(r'\[([^\]]+)\]\((https?://[^)\s]+)\)'), (m) => real(m.group(2)!) ? m.group(0)! : m.group(1)!);
    t = t.replaceAllMapped(RegExp(r'(?<![\(\w])https?://[^\s<>()\[\]]*[^\s<>()\[\].,;:!?\x27"]'), (m) => real(m.group(0)!) ? m.group(0)! : '');
    t = t.replaceAll(RegExp(r'\s*\((Beispiel-?Link|Beispiel|Link)\)', caseSensitive: false), '');
    t = t.replaceAll(RegExp(r'(Link|Quelle):\s*(?=\n|$)', caseSensitive: false), '');
    return t;
  }

  /// Entfernt nackte Adressen und „(Quellen: …)“-Anhänge – die Karten zeigen die Links.
  static String _stripCardLinks(String text) {
    var t = text.replaceAll(RegExp(r'\s*\((Quellen?|Quelle|Links?):[^)]*https?://[^)]*\)', caseSensitive: false), '');
    t = t.replaceAllMapped(RegExp(r'(?<!\]\()https?://[^\s<>()\[\]]{60,}'), (m) => '„${_linkTitle(m.group(0)!)}“ (Karte unten)');
    return t.replaceAll(RegExp(r'[ \t]+\n'), '\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  /// Reine Rechenfrage („Was ist 15 % von 2.340 €?“) sofort ausrechnen.
  static String? quickCalc(String input) {
    var e = input.trim().toLowerCase();
    if (!RegExp(r'\d').hasMatch(e) || e.length > 120) return null;
    e = e
        .replaceFirst(RegExp(r'^(hey |hi |bitte )?(was|wie ?viel|wieviel) (ist|sind|ergibt|macht|gibt)\s+'), '')
        .replaceFirst(RegExp(r'^(rechne|berechne|kalkuliere)( mal| bitte)?:?\s+'), '')
        .replaceAll(RegExp(r'[?!=]+\s*$'), '')
        .replaceAll(RegExp(r'\bmal\b'), '*')
        .replaceAll(RegExp(r'\bgeteilt durch\b|\bdurch\b'), '/')
        .replaceAll(RegExp(r'\bplus\b'), '+')
        .replaceAll(RegExp(r'\bminus\b'), '-')
        .trim();
    if (!RegExp(r'^[\d\s.,+\-*/^()%€$a-zäöü]*$').hasMatch(e)) return null;
    if (!RegExp(r'[+\-*/^%]|prozent|von').hasMatch(e)) return null;
    if (RegExp(r'[a-zäöü]{3,}').allMatches(e).any((m) => !const {'von', 'prozent', 'eur', 'euro', 'of'}.contains(m.group(0)))) {
      return null;
    }
    try {
      final v = CalculatorTool.evaluate(e);
      if (v.isNaN || v.isInfinite) return null;
      return '$e = ${CalculatorTool.format(v)}';
    } catch (_) {
      return null;
    }
  }

  /// true, solange der System-Prompt nach dem Laden vorgerechnet wird
  bool warming = false;
  bool _warmStopped = false;

  /// Eine Frage geht vor: das Vorrechnen abbrechen, statt sie warten zu lassen. Was schon gerechnet ist, bleibt nutzbar.
  void _stopWarming() {
    if (!warming || _warmStopped) return;
    _warmStopped = true;
    engine?.stop();
    appLog('Modell', 'Vorrechnen abgebrochen – deine Frage geht vor');
  }

  /// Rechnet nach dem Laden den System-Prompt vor (oder lädt ihn von der Platte),
  /// damit die erste Antwort sofort beginnt.
  Future<void> warmUp({bool voice = false, LlamaEngine? on, StoredModel? model}) async {
    final eng = on ?? engine;
    final m = on != null ? model : loadedModel;
    if (eng == null || m == null || running || (warming && on == null)) return;
    // Im Hintergrund nicht auf Vorrat rechnen (Android beendet die App sonst wegen Rechenzeit)
    if (_backgroundSince != null && on == null) return;
    unawaited(BackgroundWork.begin('warm', isEnglish ? 'Belvin is getting ready …' : 'Belvin macht sich bereit …'));
    try {
      await _warmUp(voice: voice, on: on, model: model, eng: eng, m: m);
    } finally {
      unawaited(BackgroundWork.end('warm'));
    }
  }

  Future<void> _warmUp({required bool voice, LlamaEngine? on, StoredModel? model, required LlamaEngine eng, required StoredModel m}) async {
    final main = on == null;
    if (main) {
      warming = true;
      _warmStopped = false;
      notifyListeners();
    }
    try {
      final r = voice
          ? _makeRunner(eng, _systemText(voice: true, tools: const []), tools: const [])
          // dieselbe Auswahl wie bei einer gewöhnlichen Frage – mit allen Werkzeugen passte der Anfang später nicht
          : _makeRunner(eng, _systemText(tools: toolsFor('Hallo')), tools: toolsFor('Hallo'));
      final prompt = await eng.formatChat([ChatMessage('system', r.buildSystemPrompt(ToolContext()))]);
      var h = 0xcbf29ce484222325;
      for (final c in '${m.path}|${m.sizeBytes}|${eng.contextSize}|${device.quantizeKv}|$prompt'.codeUnits) {
        h = ((h ^ c) * 0x100000001b3) & 0x7FFFFFFFFFFFFFFF;
      }
      final dir = Directory('${storage.root.path}/kvcache')..createSync(recursive: true);
      final f = File('${dir.path}/${h.toRadixString(16)}.bin');
      var ok = false;
      if (f.existsSync()) {
        ok = await eng.loadState(f.path) > 0;
        if (ok) f.setLastModifiedSync(DateTime.now());
      }
      bool live() => engine == eng || voiceEngine == eng;
      if (!ok && live() && !(main && _warmStopped)) {
        await eng.prefill(prompt);
        if (live() && !(main && _warmStopped) && await eng.saveState(f.path) > 0) {
          // höchstens 4 Zustände behalten
          final all = dir.listSync().whereType<File>().toList()
            ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
          for (final old in all.skip(4)) {
            try {
              old.deleteSync();
            } catch (_) {}
          }
        }
      }
    } catch (e) {
      debugPrint('Vorberechnung: $e');
    } finally {
      if (main) {
        warming = false;
        notifyListeners();
      }
    }
  }

  // ------------------------------------------------- Bearbeiten / Wiederholen

  /// Sendet die Nutzernachricht an [index] erneut (optional mit neuem Text);
  /// alles danach im Chat wird verworfen.
  Future<void> resendFrom(int index, {String? newText, bool cloud = false, bool strong = false}) async {
    final conv = current;
    if (conv == null || running || index < 0 || index >= conv.entries.length) return;
    final entry = conv.entries[index];
    if (entry.role != 'user') return;
    final text = (newText ?? entry.text).trim();
    if (text.isEmpty) return;
    conv.entries.removeRange(index, conv.entries.length);
    await storage.saveConversation(conv);
    notifyListeners();
    await send(text, voice: entry.viaVoice, forceCloud: cloud, forceStrong: strong);
  }

  /// „Mit Cloud/On-Prem beantworten“ unter einer Antwort: bei Cloud mit Freigabe, dann neu beantworten.
  Future<void> answerWithCloud(int answerIndex) async {
    final conv = current;
    final p = escalationProvider(conv);
    if (conv == null || running || p == null) return;
    if (escalatesToCloud(conv) && !conv.cloudAllowed) {
      final ask = cloudConsentHandler;
      if (ask == null) return;
      final choice = await ask('Diese Frage mit ${p.name} (${p.model}) beantworten?');
      if (choice == NetworkChoice.deny) return;
      await _logCloudConsent(conv, choice);
    }
    for (var i = answerIndex - 1; i >= 0; i--) {
      if (conv.entries[i].role == 'user') return resendFrom(i, cloud: true);
    }
  }

  Future<void> _logCloudConsent(Conversation conv, NetworkChoice choice) async {
    unawaited(logActivity(Activity(
        kind: 'internet',
        title: choice == NetworkChoice.chat ? 'Cloud-Anbieter für einen Chat freigegeben' : 'Eine Frage an den Cloud-Anbieter',
        detail: '${cloudProvider?.name ?? ''} · ${cloudProvider?.model ?? ''}',
        approval: choice == NetworkChoice.chat ? 'Du hast „Ganzer Chat“ gewählt' : 'Du hast „Einmal“ gewählt',
        conversationId: conv.id)));
    if (choice == NetworkChoice.chat) {
      conv.cloudAllowed = true;
      await storage.saveConversation(conv);
      notifyListeners();
    }
  }

  /// Cloud-Freigabe für diesen Chat zurücknehmen.
  Future<void> revokeCloud() async {
    final conv = current;
    if (conv == null) return;
    conv.cloudAllowed = false;
    await storage.saveConversation(conv);
    notifyListeners();
  }

  // ------------------------------------------------- KI-Anbieter (On-Prem / Cloud)

  /// Fragt, ob die Cloud benutzt werden darf (Nein / Einmal / Ganzer Chat).
  Future<NetworkChoice> Function(String reason)? cloudConsentHandler;

  List<ProviderConfig> get providers => [for (final m in settings.providers) ProviderConfig.fromJson(m)];

  ProviderConfig? providerById(String? id) => id == null ? null : providers.where((p) => p.id == id).firstOrNull;

  ProviderConfig? get onPremProvider =>
      providerById(settings.onPremId) ?? providers.where((p) => p.onPrem && p.enabled).firstOrNull;

  ProviderConfig? get cloudProvider =>
      providerById(settings.cloudId) ?? providers.where((p) => !p.onPrem && p.enabled).firstOrNull;

  Future<void> saveProvider(ProviderConfig p, {String? apiKey}) async {
    final list = providers;
    final i = list.indexWhere((x) => x.id == p.id);
    if (i >= 0) {
      list[i] = p;
    } else {
      list.add(p);
    }
    if (apiKey != null) await Vault.write('provider:${p.id}', apiKey.trim().isEmpty ? null : apiKey.trim());
    settings.providers = [for (final x in list) x.toJson()];
    if (p.onPrem && settings.onPremId == null) settings.onPremId = p.id;
    if (!p.onPrem && settings.cloudId == null) settings.cloudId = p.id;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  // ------------------------------------------------------------ Magnitude (schnelle Engine auf diesem Rechner)

  /// Magnitude-Anbieter, über den der Belvin-Rechner seine Geräte bedient (null = eigenes geladenes Modell).
  RemoteBackend? _magnitudeHost;

  ProviderConfig? get magnitudeProvider => providers.where((p) => p.kind == ProviderKind.magnitude && p.enabled).firstOrNull;

  /// Magnitude läuft hier (zuletzt geprüft) – Modelle, leer = nicht gefunden, ['?'] = braucht Schlüssel.
  List<String> magnitudeModels = const [];

  /// Am Rechner nachsehen, ob Magnitude läuft; einmal anbieten, es einzubinden.
  Future<void> detectMagnitude({bool offer = true}) async {
    if (!(Platform.isMacOS || Platform.isLinux || Platform.isWindows)) return;
    final p = magnitudeProvider;
    magnitudeModels = await probeMagnitude(apiKey: p == null ? null : await Vault.read('provider:${p.id}'));
    await _refreshMagnitudeHost();
    notifyListeners();
    if (magnitudeModels.isEmpty || p != null || !offer || settings.magnitudeOffered) return;
    settings.magnitudeOffered = true;
    await saveSettingsNow();
    await notifyUser(NotifyKind.info, tr('Magnitude gefunden'),
        tr('Auf diesem Rechner läuft Magnitude. Einbinden? Belvin nutzt es dann als schnellen Rechner – auch für deine anderen Geräte, verschlüsselt.'),
        source: 'magnitude', actions: [(tr('Einbinden'), 'magnitude:add')]);
  }

  /// Magnitude als Anbieter anlegen (nur 127.0.0.1) und als Rechner-Quelle nutzen.
  Future<ProviderConfig?> addMagnitude({String? apiKey}) async {
    final models = await probeMagnitude(apiKey: apiKey);
    if (models.isEmpty) return null;
    final model = models.firstWhere((m) => m != '?' && RegExp('qwen4|hermes|qwen3', caseSensitive: false).hasMatch(m),
        orElse: () => models.firstWhere((m) => m != '?', orElse: () => ''));
    final p = magnitudeProvider ??
        ProviderConfig(
            id: 'magnitude', kind: ProviderKind.magnitude, name: 'Magnitude', baseUrl: ProviderKind.magnitude.defaultUrl, model: model, contextSize: 65536);
    if (p.model.isEmpty) p.model = model;
    await saveProvider(p, apiKey: apiKey);
    settings.onPremId ??= p.id;
    settings.computeViaMagnitude = true;
    await saveSettingsNow();
    magnitudeModels = models;
    await _refreshMagnitudeHost();
    appLog('Magnitude', 'Eingebunden: ${p.model}');
    notifyListeners();
    return p;
  }

  Future<void> setComputeViaMagnitude(bool on) async {
    settings.computeViaMagnitude = on;
    await saveSettingsNow();
    await _refreshMagnitudeHost();
    notifyListeners();
  }

  Future<void> _refreshMagnitudeHost() async {
    final p = magnitudeProvider;
    _magnitudeHost = p != null && settings.computeViaMagnitude && magnitudeModels.isNotEmpty && !magnitudeModels.contains('?')
        ? RemoteBackend(p, apiKey: await Vault.read('provider:${p.id}'))
        : null;
  }

  // ------------------------------------------------------------ Belvin-Rechner (z. B. Mac mini)

  ComputeHost? computeHost;
  String? computeHostError;

  /// Kopplungscode dieses Rechners (liegt im Tresor; wird beim ersten Mal erzeugt).
  Future<String> computeCode() async {
    var c = await Vault.read('compute:code');
    if (c == null || c.isEmpty) {
      c = ComputeKeys.newCode();
      await Vault.write('compute:code', c);
    }
    return c;
  }

  Future<void> startComputeHost() async {
    if (computeHost?.running ?? false) return;
    try {
      final code = await computeCode();
      final h = ComputeHost(
        code: code,
        name: Platform.localHostname.replaceAll('.local', ''),
        // Mit Magnitude auf diesem Rechner rechnet Magnitude (schneller) – Magnitude selbst bleibt auf 127.0.0.1,
        // die Geräte kommen nur verschlüsselt über den Belvin-Rechner dran
        engine: () => _magnitudeHost ?? engine,
        modelName: () => _magnitudeHost != null ? 'Magnitude · ${_magnitudeHost!.config.model}' : loadedModel?.displayName ?? '',
        onLog: (t, {error = false}) => appLog('Rechner', t, error: error),
      );
      await h.start();
      computeHost = h;
      computeHostError = null;
      // solange er bereitsteht, im Hintergrund wach bleiben
      unawaited(BackgroundWork.begin('rechner', 'Belvin-Rechner ist bereit'));
    } catch (e) {
      computeHostError = '$e';
      appLog('Rechner', 'Start fehlgeschlagen: $e', error: true);
    }
    notifyListeners();
  }

  Future<void> setComputeHosting(bool on) async {
    settings.computeHost = on;
    await storage.saveSettings(settings);
    if (on) {
      await startComputeHost();
    } else {
      await computeHost?.stop();
      computeHost = null;
      unawaited(BackgroundWork.end('rechner'));
      notifyListeners();
    }
  }

  /// Neuer Kopplungscode – alle bisher gekoppelten Geräte müssen neu koppeln.
  Future<void> renewComputeCode() async {
    await Vault.write('compute:code', ComputeKeys.newCode());
    final was = computeHost?.running ?? false;
    await computeHost?.stop();
    computeHost = null;
    if (was) await startComputeHost();
    notifyListeners();
  }

  /// Mit einem Belvin-Rechner koppeln: Verbindung prüfen, als eigenen Server eintragen und für Chats nutzen.
  /// Gibt null zurück oder eine Fehlermeldung.
  Future<String?> connectCompute(String address, String code, {bool useNow = true}) async {
    try {
      final info = await computeInfo(address, code);
      final p = ProviderConfig(
        id: 'rechner-${address.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '-')}',
        kind: ProviderKind.junels,
        name: 'Rechner ${info.name}',
        baseUrl: address,
        model: info.model.isEmpty ? 'Modell des Rechners' : info.model,
        onPrem: true,
        contextSize: info.contextSize,
      );
      await saveProvider(p, apiKey: ComputeKeys.normalize(code));
      if (useNow) {
        settings.onPremId = p.id;
        settings.routing = 'onprem'; // ab jetzt rechnet der Rechner (umstellbar unter KI-Modus)
        await storage.saveSettings(settings);
        notifyListeners();
      }
      appLog('Rechner', 'Gekoppelt mit ${info.name} ($address) – ${info.model}');
      return info.model.isEmpty ? 'Verbunden – auf dem Rechner ist aber gerade kein Modell geladen.' : null;
    } catch (e) {
      appLog('Rechner', 'Koppeln mit $address: $e', error: true);
      return '$e'.contains('403') || '$e'.contains('Kopplungscode')
          ? 'Der Kopplungscode passt nicht zu diesem Rechner.'
          : 'Rechner nicht erreichbar ($address). Läuft dort Belvin mit „Als Rechner bereitstellen“ und seid ihr im selben Netz?';
    }
  }

  Future<void> removeProvider(String id) async {
    settings.providers = [for (final x in providers) if (x.id != id) x.toJson()];
    if (settings.onPremId == id) settings.onPremId = null;
    if (settings.cloudId == id) settings.cloudId = null;
    try {
      await Vault.write('provider:$id', null);
    } catch (_) {}
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setRouting({String? routing, String? hybridFirst, String? hybridTarget, String? onPremId, String? cloudId, bool? hybridDirect}) async {
    if (routing != null) settings.routing = routing;
    if (hybridDirect != null) settings.hybridDirect = hybridDirect;
    if (hybridFirst != null) settings.hybridFirst = hybridFirst;
    if (hybridTarget != null) settings.hybridTarget = hybridTarget;
    if (onPremId != null) settings.onPremId = onPremId;
    if (cloudId != null) settings.cloudId = cloudId;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<String?> providerKey(String id) => Vault.read('provider:$id');

  Future<bool> providerHasKey(String id) async => (await Vault.read('provider:$id'))?.isNotEmpty ?? false;

  Future<RemoteBackend> remoteBackend(ProviderConfig p) async =>
      RemoteBackend(p, apiKey: await Vault.read('provider:${p.id}'));

  // ---- KI-Modus: pro Chat wählbar, sonst aus den Einstellungen
  // Werte im Chat: local | onprem | cloud | hybrid-onprem | hybrid-cloud

  /// local | onprem | cloud | hybrid
  String routingOf(Conversation? c) {
    final r = c?.routing ?? settings.routing;
    return r.startsWith('hybrid') ? 'hybrid' : r;
  }

  /// Hybrid: womit zuerst (local | onprem)
  String hybridFirstOf(Conversation? c) => c?.routing != null ? 'local' : settings.hybridFirst;

  /// Hybrid: wohin danach (onprem | cloud)
  String hybridTargetOf(Conversation? c) {
    final r = c?.routing;
    final t = (r != null && r.startsWith('hybrid-')) ? r.substring(7) : settings.hybridTarget;
    // erst On-Prem, dann On-Prem ergibt keinen Sinn
    return t == 'onprem' && hybridFirstOf(c) != 'onprem' ? 'onprem' : 'cloud';
  }

  bool escalatesToCloud(Conversation? c) => hybridTargetOf(c) == 'cloud';

  /// Wohin „Mit … beantworten“ bzw. der Rückfall im Hybrid-Modus geht.
  ProviderConfig? escalationProvider(Conversation? c) =>
      routingOf(c) != 'hybrid' ? null : (escalatesToCloud(c) ? cloudProvider : onPremProvider);

  /// KI-Modus für den aktuellen Chat setzen (null = wie in den Einstellungen).
  Future<void> setChatRouting(String? mode, {Conversation? conv}) async {
    final c = conv ?? _ensureConversation();
    c.routing = mode;
    // Cloud ausdrücklich für diesen Chat gewählt = Freigabe für diesen Chat
    if (mode == 'cloud') c.cloudAllowed = true;
    await storage.saveConversation(c);
    notifyListeners();
  }

  /// Ablauf-Skill im Chat: Ablauf mit der Eingabe ausführen, Schritte und Ergebnis als Antwort zeigen.
  Future<void> _runFlowSkill(
      Conversation conv, Skill skill, Workflow wf, String input, String task, void Function(String, bool)? onAnswer) async {
    final user = ChatEntry(role: 'user', text: input.trim());
    final answer = ChatEntry(
        role: 'assistant',
        skill: skill.name,
        via: 'Ablauf · ${wf.nodes.length} Bausteine',
        view: skill.output.isEmpty || OutputView.isFile(skill.output) ? null : skill.output);
    answer.steps.add(StepLog(step: 1)
      ..tool = 'Ablauf'
      ..thought = '„${wf.name}“ läuft …');
    conv.entries
      ..add(user)
      ..add(answer);
    conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
    notifyListeners();
    if (flows.isRunning(wf.id)) {
      answer
        ..steps.clear()
        ..error = 'Der Ablauf „${wf.name}“ läuft gerade schon – das Ergebnis steht danach unter Skills & Abläufe.';
      await storage.saveConversation(conv);
      notifyListeners();
      onAnswer?.call('', true);
      return;
    }
    final sw = Stopwatch()..start();
    await flows.run(wf, input: task, event: 'Chat');
    final log = lastFeedEntry('flow:${wf.id}');
    answer.steps
      ..clear()
      ..addAll([for (final s in log?.steps ?? const <StepLog>[]) StepLog.fromJson(s.toJson())]);
    answer
      ..text = log?.text ?? ''
      ..cards = [...?log?.cards]
      ..durationMs = sw.elapsedMilliseconds;
    answer.files.addAll(log?.files ?? const []);
    answer.actions.addAll(log?.actions ?? const []);
    if (answer.view == OutputView.cards && answer.cards.isEmpty) answer.cards = cardsFromText(answer.text);
    await storage.saveConversation(conv);
    notifyListeners();
    onAnswer?.call(answer.text, true);
  }

  /// Ausgabeformat für den aktuellen Chat (null/'' = automatisch). Datei-Formate gelten für die nächste Antwort.
  Future<void> setChatView(String? view) async {
    final c = _ensureConversation();
    c.view = (view ?? '').isEmpty ? null : view;
    await storage.saveConversation(c);
    notifyListeners();
  }

  /// Eine fertige Antwort anders darstellen. Geht es ohne Modell (Karten ↔ Tabelle, Liste ↔ Ablauf), sofort;
  /// sonst wird die Antwort im gewünschten Format neu angefragt. true = sofort umgestellt.
  Future<bool> reshapeAnswer(int index, String view) async {
    final conv = current;
    if (conv == null || index < 0 || index >= conv.entries.length) return false;
    final e = conv.entries[index];
    bool can() => switch (view) {
          OutputView.text || OutputView.auto => true,
          OutputView.cards => e.cards.isNotEmpty || cardsFromText(e.text).isNotEmpty,
          OutputView.table => tableFrom(e.text) != null || e.cards.isNotEmpty,
          OutputView.list => checklistItems(e.text).length >= 2,
          OutputView.steps => stepsFrom(e.text).length >= 2,
          _ => false,
        };
    if (can()) {
      final fromText = view == OutputView.cards && e.cards.isEmpty;
      if (fromText) e.cards = cardsFromText(e.text);
      e.view = view == OutputView.auto ? null : view;
      await storage.saveConversation(conv);
      notifyListeners();
      // Aus Text gebaute Karten haben oft weder Link noch Bild: im Web ergänzen (mit Internet-Freigabe)
      if (view == OutputView.cards) unawaited(enrichCards(conv, e));
      return true;
    }
    if (running) return false;
    final label = OutputView.labels[view] ?? view;
    await send(OutputView.isFile(view) ? 'Mach aus deiner letzten Antwort eine $label-Datei.' : 'Zeig deine letzte Antwort als $label.');
    return false;
  }

  /// Karten ohne Link/Bild ergänzen: Link per Websuche zum Titel, Bild aus der Seite (og:image).
  /// Ohne Internet bekommen Karten ohne Link wenigstens eine Suche als Ziel – der Tipp tut dann etwas.
  Future<void> enrichCards(Conversation conv, ChatEntry e) async {
    final todo = [for (final c in e.cards) if ((c['link'] ?? '').isEmpty || (c['image'] ?? '').isEmpty) c];
    if (todo.isEmpty) return;
    String searchUrl(Map<String, String> c) =>
        'https://duckduckgo.com/?q=${Uri.encodeQueryComponent('${c['title']} ${c['note'] ?? ''}'.trim())}';
    final online = await _requestNetwork(conv, 'Links und Vorschaubilder für die Karten aus dem Web holen');
    if (!online) {
      for (final c in todo) {
        if ((c['link'] ?? '').isEmpty) c['link'] = searchUrl(c);
      }
      await storage.saveConversation(conv);
      notifyListeners();
      return;
    }
    // Thema der Antwort (erster Satz) hilft bei kurzen Titeln
    final topic = e.text.split(RegExp(r'[.\n]')).firstWhere((x) => x.trim().length > 10, orElse: () => '').trim();
    Future<void> one(Map<String, String> c) async {
      try {
        if ((c['link'] ?? '').isEmpty) {
          final q = '${c['title']} ${topic.length > 60 ? '' : topic}'.trim();
          final (hits, _, _) = await WebSearchTool.searchAllEngines(q, httpGetText).timeout(const Duration(seconds: 15));
          final h = hits.where((h) => h.url.startsWith('http')).firstOrNull;
          c['link'] = h?.url ?? searchUrl(c);
          if ((c['note'] ?? '').isEmpty && h != null && h.snippet.isNotEmpty) {
            c['note'] = h.snippet.length > 140 ? '${h.snippet.substring(0, 137)}…' : h.snippet;
          }
        }
        final link = c['link'] ?? '';
        if ((c['image'] ?? '').isEmpty && link.startsWith('http') && !link.contains('duckduckgo.com/?q=')) {
          final u = Uri.parse(link);
          final html = await httpGetText(u).timeout(const Duration(seconds: 12));
          final img = previewImageOf(html, u);
          if (img != null) c['image'] = img;
        }
      } catch (_) {
        if ((c['link'] ?? '').isEmpty) c['link'] = searchUrl(c);
      }
    }

    // höchstens 12 Karten, je 4 gleichzeitig
    final list = todo.take(12).toList();
    for (var i = 0; i < list.length; i += 4) {
      await Future.wait(list.skip(i).take(4).map(one));
      notifyListeners();
    }
    await storage.saveConversation(conv);
    notifyListeners();
  }

  /// Checkliste: Punkt abhaken
  Future<void> toggleChecked(ChatEntry e, int i) async {
    if (!e.checked.remove(i)) e.checked.add(i);
    final c = current;
    if (c != null) await storage.saveConversation(c);
    notifyListeners();
  }

  /// Tabelle einer Antwort als Excel-Datei speichern → Pfad
  Future<String?> tableToExcel(ChatEntry e) async {
    final rows = tableFrom(e.text) ?? (e.cards.isNotEmpty ? cardsToTable(e.cards) : null);
    if (rows == null) return null;
    final title = (current?.title ?? 'Tabelle').replaceAll('…', '').trim();
    final f = OutputSpace(outputsDir).fileFor(title, 'xlsx');
    await f.writeAsBytes(buildXlsx([SheetSpec(sheetName(title), rows)], title: title));
    if (!e.files.contains(f.path)) e.files.add(f.path);
    final c = current;
    if (c != null) {
      c.artifacts.add({'title': f.uri.pathSegments.last, 'kind': 'xlsx', 'content': f.path});
      await storage.saveConversation(c);
    }
    notifyListeners();
    return f.path;
  }

  /// Bezeichnung eines Modus für Menüs.
  static String routingName(String mode) => switch (mode) {
        'local' => 'Am Gerät',
        'onprem' => 'On-Prem',
        'cloud' => 'Cloud',
        'hybrid-onprem' => 'Hybrid: Gerät → On-Prem',
        'hybrid-cloud' => 'Hybrid: Gerät → Cloud',
        'hybrid' => 'Hybrid',
        _ => mode,
      };

  /// Kurzinfo für Kopfzeilen: null = alles lokal.
  String? get routingLabel {
    final c = current;
    return switch (routingOf(c)) {
      'onprem' => onPremProvider == null ? tr('On-Prem nicht eingerichtet') : 'On-Prem · ${onPremProvider!.name}',
      'cloud' => cloudProvider == null ? tr('Cloud nicht eingerichtet') : 'Cloud · ${cloudProvider!.name}',
      'hybrid' => escalatesToCloud(c)
          ? tr(c?.cloudAllowed == true ? 'Gerät → Cloud (freigegeben)' : 'Gerät → Cloud nach Freigabe')
          : tr('Gerät → On-Prem'),
      _ => null,
    };
  }

  // ---------------------------------------------------------------- Senden, während das Modell lädt

  /// Nachrichten, die rausgehen, sobald das Modell geladen ist.
  final pendingSends = <(String, Conversation?)>[];
  bool _flushing = false;

  /// Wird gleich ein Modell bereit sein? (lädt gerade, wird beim Start geladen, wird gewechselt)
  bool get modelComing =>
      status == EngineStatus.loading ||
      warming ||
      modelSwitching != null ||
      (!_initDone.isCompleted && settings.lastModelId != null && status != EngineStatus.error);

  /// Geschätzter Ladefortschritt 0…0,95 (llama.cpp meldet keinen Fortschritt – Schätzung über die Dateigröße).
  double? get loadProgress {
    final t0 = loadStarted;
    if (status != EngineStatus.loading || t0 == null) return null;
    final m = models.where((x) => x.id == settings.lastModelId).firstOrNull;
    final bytes = m == null ? 3e9 : (File(m.path).existsSync() ? File(m.path).lengthSync() : 3e9).toDouble();
    final perSec = Platform.isAndroid || Platform.isIOS ? 350e6 : 1.2e9;
    final est = 1500 + bytes / perSec * 1000;
    return (DateTime.now().difference(t0).inMilliseconds / est).clamp(0.0, 0.95);
  }

  /// Senden, auch wenn das Modell noch lädt: die Nachricht wartet und geht raus, sobald es bereit ist.
  void queueSend(String text) {
    pendingSends.add((text, current));
    appLog('Chat', 'Nachricht wartet auf das Modell');
    notifyListeners();
    unawaited(_flushPending());
  }

  /// Wartende Nachricht zurückholen (zum Bearbeiten).
  String takePending() {
    final t = pendingSends.map((p) => p.$1).join('\n');
    pendingSends.clear();
    notifyListeners();
    return t;
  }

  Future<void> _flushPending() async {
    if (_flushing) return;
    _flushing = true;
    try {
      final t0 = DateTime.now();
      while (pendingSends.isNotEmpty && !canChat) {
        if (!modelComing || DateTime.now().difference(t0).inMinutes >= 10) {
          appLog('Chat', 'Modell nicht bereit – Nachricht bleibt im Eingabefeld', error: true);
          notifyListeners();
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      while (pendingSends.isNotEmpty && canChat) {
        final (text, conv) = pendingSends.removeAt(0);
        notifyListeners();
        if (conv != null && conversations.contains(conv) && current != conv) selectConversation(conv);
        await send(text, target: conv != null && conversations.contains(conv) ? conv : null);
      }
    } finally {
      _flushing = false;
    }
  }

  /// Kann gerade geantwortet werden (lokal oder über einen Anbieter)?
  bool get canChat {
    final c = current;
    return switch (routingOf(c)) {
      'onprem' => onPremProvider != null,
      'cloud' => cloudProvider != null,
      'hybrid' => hybridFirstOf(c) == 'onprem' ? onPremProvider != null : status == EngineStatus.ready,
      _ => status == EngineStatus.ready,
    };
  }

  /// Auswahl für Modell-Vorgaben (Skills, Teilaufgaben, Automatik): (Wert, Anzeige).
  /// [remoteOnly]: nur Arten/Anbieter, die gleichzeitig laufen können (für Teilaufgaben).
  List<(String, String)> modelChoices({String current = '', bool remoteOnly = false}) {
    final out = <(String, String)>[
      ('', tr('Wie eingestellt')),
      if (!remoteOnly) ...[
        ('local', tr('Lokal auf dem Gerät')),
        ('strong', tr('Stärkstes Modell auf dem Gerät')),
      ],
      ('onprem', tr('Eigener Server (On-Prem)')),
      ('cloud', tr('Cloud')),
      if (!remoteOnly) ...[
        ('hybrid-onprem', tr('Hybrid: lokal → eigener Server')),
        ('hybrid-cloud', tr('Hybrid: lokal → Cloud')),
        for (final m in models) ('m:${m.id}', '${tr('Gerät')}: ${m.displayName}'),
      ],
      for (final p in providers) ('p:${p.id}', '${p.kind == ProviderKind.junels ? tr('Rechner') : (p.onPrem ? 'On-Prem' : 'Cloud')}: ${p.name}${p.model.isEmpty ? '' : ' · ${p.model}'}'),
    ];
    // eine gespeicherte Vorgabe, die es nicht mehr gibt, trotzdem anzeigen (sonst Fehler in der Auswahl)
    if (current.isNotEmpty && !out.any((x) => x.$1 == current)) out.add((current, '${tr('Nicht mehr vorhanden')} ($current)'));
    return out;
  }

  /// Anzeige einer Modell-Vorgabe.
  String modelChoiceLabel(String v) => modelChoices(current: v).firstWhere((x) => x.$1 == v, orElse: () => (v, v)).$2;

  /// Ein bestimmtes Modell holen: 'p:<Anbieter>' (Cloud, eigener Server, Belvin-Rechner) oder 'm:<lokales Modell>' (wird geladen,
  /// später geht es zurück zum gewohnten). null = gibt es nicht oder gerade nicht erreichbar.
  Future<(AgentBackend?, String?, bool)?> pinnedBackend(String spec) async {
    if (spec.startsWith('p:')) {
      final p = providerById(spec.substring(2));
      if (p == null || (!p.onPrem && !deviceOnline)) return null;
      return (await remoteBackend(p) as AgentBackend?, '${p.onPrem ? 'On-Prem' : 'Cloud'} · ${p.name} · ${p.model}', !p.onPrem);
    }
    if (spec.startsWith('m:')) {
      final m = models.where((x) => x.id == spec.substring(2)).firstOrNull;
      if (m == null) return null;
      if (strongResident?.id == m.id && strongEngine != null) {
        _touchStrong();
        return (strongEngine as AgentBackend?, _modelLabel(m), false);
      }
      if (loadedModel?.id != m.id) {
        final back = loadedModel;
        statusMessage = 'Lade ${m.displayName} …';
        notifyListeners();
        await loadModel(m, remember: false);
        if (loadedModel?.id != m.id) return null;
        if (back != null) _scheduleSwapBack(back);
      }
      return (engine as AgentBackend?, _modelLabel(m), false);
    }
    return null;
  }

  /// Wählt das Modell für eine Antwort: (Backend, Anzeige, ist Cloud).
  Future<(AgentBackend?, String?, bool)> _backendFor(Conversation conv,
      {bool forceCloud = false,
      String input = '',
      int docChars = 0,
      bool forceStrong = false,
      bool voice = false,
      bool guideCloud = false,
      bool needsTools = false,
      String? routing}) async {
    // Ein bestimmtes Modell als Vorgabe (Skill): 'p:<Anbieter>' oder 'm:<lokales Modell>'
    if (routing != null && (routing.startsWith('p:') || routing.startsWith('m:'))) {
      final pinned = await pinnedBackend(routing);
      if (pinned != null) return pinned;
      appLog('Modellwahl', 'Vorgabe $routing nicht verfügbar – nehme die Einstellung');
      routing = null;
    }
    // routing: Vorgabe eines Skills (local | onprem | cloud | hybrid-onprem | hybrid-cloud)
    final r = routing == null ? routingOf(conv) : (routing.startsWith('hybrid') ? 'hybrid' : routing);
    Future<(AgentBackend?, String?, bool)> remote(ProviderConfig? p, bool cloud) async =>
        p == null ? (null, null, cloud) : (await remoteBackend(p), '${cloud ? 'Cloud' : 'On-Prem'} · ${p.name} · ${p.model}', cloud);
    final toCloud = (routing != null && routing.startsWith('hybrid') ? routing == 'hybrid-cloud' : escalatesToCloud(conv)) && deviceOnline;
    if (!deviceOnline && (r == 'cloud' || forceCloud)) {
      // Offline: Cloud nicht erreichbar → am Gerät antworten
      statusMessage = 'Offline – Antwort kommt vom Modell auf dem Gerät.';
      final (e, v) = await _localFor(conv, input, docChars: docChars, forceStrong: forceStrong, voice: voice);
      return (e, v == null ? null : '$v (offline)', false);
    }
    if (guideCloud && cloudProvider != null) return remote(cloudProvider, true);
    // forceCloud = Rückfall/Knopf „Mit … beantworten“
    if (forceCloud) return toCloud || r == 'cloud' ? remote(cloudProvider, true) : remote(onPremProvider, false);
    // Hybrid heißt immer: zuerst Gerät (bzw. On-Prem), die Cloud nur als Rückfall – auch wenn sie für den Chat
    // freigegeben ist (die Freigabe spart nur die Rückfrage beim Rückfall)
    if (r == 'cloud') return remote(cloudProvider, true);
    if (r == 'onprem' || (r == 'hybrid' && routing == null && hybridFirstOf(conv) == 'onprem')) return remote(onPremProvider, false);
    // Hybrid: Aufwendiges geht gleich ans Hybrid-Ziel – das Gerät beantwortet weiter das Einfache.
    // Nicht im Gespräch (dort zählt der schnelle erste Satz) und nie für private Chats.
    if (r == 'hybrid' && settings.hybridDirect && deviceOnline && !voice && !conv.private) {
      final a = assessTask(input, docChars: docChars, previousComplex: _complexConv[conv.id] ?? false);
      final p = toCloud ? cloudProvider : onPremProvider;
      // Die 2442 API beantwortet kurze Fragen, sie kann keine Werkzeuge bedienen: Suchen, Browser, Dateien macht das Modell am Gerät
      if ((forceStrong || a.complex) && p != null && p.kind == ProviderKind.api2442 && needsTools && (loadedModel != null || modelPair != null)) {
        _complexConv[conv.id] = true;
        appLog('Modellwahl', 'Hybrid: aufwendig ($a), braucht Werkzeuge → bleibt am Gerät statt ${p.name}');
        final (e, v) = await _localFor(conv, input, docChars: docChars, forceStrong: true, voice: voice);
        if (e != null) return (e, v, false);
      }
      if ((forceStrong || a.complex) && p != null) {
        _complexConv[conv.id] = true;
        appLog('Modellwahl', 'Hybrid: aufwendig ($a) → ${toCloud ? 'Cloud' : 'On-Prem'} · ${p.name}');
        _nextSwitchNote ??= 'Mit ${p.name} – aufwendigere Aufgabe (Hybrid)';
        return remote(p, toCloud);
      }
    }
    final (e, v) = await _localFor(conv, input, docChars: docChars, forceStrong: forceStrong, voice: voice);
    return (e, v, false);
  }

  // ------------------------------------------------- Automatische Modellwahl

  /// Großes Modell, wenn es dauerhaft neben dem kleinen geladen bleibt (Speicherplan „beide“).
  LlamaEngine? strongEngine;
  StoredModel? strongResident;

  /// Letzter Speicherplan (für die Anzeige in den Einstellungen).
  ModelPlan? modelPlan;
  final Map<String, bool> _complexConv = {};
  final Map<String, GgufInfo> _infoCache = {};
  Timer? _swapBack;
  Timer? _strongIdle;
  Timer? _typingDebounce;
  bool _loadingStrong = false;

  /// Text für die Anzeige über dem Eingabefeld, solange ein Modell gewechselt/geladen wird.
  String? get modelSwitching {
    if (_loadingStrong) return statusMessage ?? 'Lade Modell für komplexe Aufgaben …';
    if (status == EngineStatus.loading && modelPair != null) return statusMessage ?? 'Modell wird geladen …';
    return null;
  }

  /// Schnelles und starkes Modell (null = keine automatische Wahl möglich/gewünscht).
  static const _slowDense = {'muse-glimmer-30b'};

  (StoredModel, StoredModel)? get modelPair {
    if (!settings.autoModel) return null;
    final f = models.where((m) => m.id == settings.fastModelId).firstOrNull;
    final st = models.where((m) => m.id == settings.strongModelId).firstOrNull;
    if (f != null && st != null && f.id != st.id) return (f, st);
    final budget = device.memoryBudget();
    // Dicht gerechnete Großmodelle (Muse Glimmer) sind viel langsamer als gleich große MoE-Modelle –
    // nie automatisch einplanen (sonst bekommt das „schnelle“ Modell die einfachen Fragen und Skills)
    final pool = models.where((m) => !_slowDense.contains(m.catalogId)).toList();
    final auto = pickModelPair<StoredModel>(pool.length >= 2 ? pool : models, (m) => m.sizeBytes,
        fits: (m) => DeviceProfile.estimateRuntimeBytes(m.sizeBytes) <= budget);
    if (auto == null) return null;
    return (f ?? auto.$1, st ?? auto.$2);
  }

  Future<GgufInfo> _info(StoredModel m) async => _infoCache[m.path] ??= await GgufInfo.read(m.path);

  int _ctxFor(GgufInfo info) {
    var ctx = device.clampContext(contextTarget, info);
    for (final c in [ctx, 8192, 4096, 2048]) {
      if (c <= ctx && device.checkFit(info, c).level == FitLevel.ok) return c;
    }
    return math.min(ctx, 2048);
  }

  Future<ModelPlan?> refreshModelPlan() async {
    final pair = modelPair;
    if (pair == null) {
      modelPlan = null;
      return null;
    }
    try {
      final a = await _info(pair.$1), b = await _info(pair.$2);
      // Bereits geladene Modelle zählen zum verfügbaren Speicher dazu
      final loaded = (engine != null ? DeviceProfile.estimateRuntimeBytes(loadedModel?.sizeBytes ?? 0) : 0) +
          (strongEngine != null ? DeviceProfile.estimateRuntimeBytes(strongResident?.sizeBytes ?? 0) : 0);
      modelPlan = planResidency(device, a, _ctxFor(a), b, _ctxFor(b), available: LlamaEngine.availableMemory() + loaded);
    } catch (e) {
      appLog('Modellwahl', 'Speicherplan: $e', error: true);
      modelPlan = null;
    }
    return modelPlan;
  }

  String _modelLabel(StoredModel? m) => 'Lokal · ${m?.displayName ?? 'Modell'}';

  /// Wählt das lokale Modell für eine Anfrage.
  Future<(AgentBackend?, String?)> _localFor(Conversation conv, String input,
      {int docChars = 0, bool forceStrong = false, bool voice = false}) async {
    // Gespräch: einfache Fragen beantwortet das kleine Gesprächsmodell (schneller erster Satz),
    // komplexe gehen ans Hauptmodell (bzw. das große Modell der Automatik)
    final ve = voiceEngine;
    if (voice && ve != null && !forceStrong && (voiceResident == null || voiceModelHelps(voiceResident!))) {
      final a = assessTask(input, docChars: docChars, previousComplex: _complexConv[conv.id] ?? false);
      _complexConv[conv.id] = a.complex;
      if (!a.complex) {
        _touchVoiceModel();
        appLog('Modellwahl', 'Gespräch – einfach: ${voiceResident?.displayName} ($a)');
        return (ve as AgentBackend?, _modelLabel(voiceResident));
      }
      appLog('Modellwahl', 'Gespräch – komplex: Hauptmodell ($a)');
    }
    // Agent-Profil mit festem Modell: dabei bleiben (sonst lud jede Nachricht erst das eine, dann das andere)
    final fixed = profileFor(conv).modelId;
    if (!voice && !forceStrong && fixed != null && engine != null && loadedModel?.id == fixed) {
      return (engine as AgentBackend?, _modelLabel(loadedModel));
    }
    final pair = modelPair;
    if (pair == null) return (engine as AgentBackend?, null);
    final (fast, strong) = pair;
    final a = assessTask(input, docChars: docChars, previousComplex: _complexConv[conv.id] ?? false);
    final complex = forceStrong || a.complex;
    _complexConv[conv.id] = complex;
    final plan = modelPlan ?? await refreshModelPlan();
    appLog('Modellwahl', '${complex ? 'komplex' : 'einfach'} – $a · Plan ${plan?.residency.name}');
    if (complex && plan != null && plan.residency != Residency.fastOnly) {
      if (plan.residency == Residency.both || strongEngine != null) {
        if (strongEngine == null) await _loadStrongResident(strong);
        if (strongEngine != null) {
          _touchStrong();
          _nextSwitchNote ??= 'Mit ${strong.displayName} – ${forceStrong ? 'stärkeres Modell gewählt' : 'aufwendigere Aufgabe'}';
          return (strongEngine as AgentBackend?, _modelLabel(strong));
        }
      } else if (!voice || loadedModel?.id == strong.id) {
        // Wechsel: kleines Modell freigeben, großes laden; später automatisch zurück
        if (loadedModel?.id != strong.id) {
          statusMessage = 'Komplexe Aufgabe – lade ${strong.displayName} …';
          notifyListeners();
          await loadModel(strong, remember: false);
        }
        if (loadedModel?.id == strong.id) {
          _scheduleSwapBack(fast);
          return (engine as AgentBackend?, _modelLabel(strong));
        }
      }
    }
    if (engine == null) await _ensureEngine();
    // Einfache Frage, während gerade das große Modell geladen ist: einfach damit antworten (kein Hin und Her)
    if (loadedModel?.id == strong.id) _scheduleSwapBack(fast);
    return (engine as AgentBackend?, _modelLabel(loadedModel));
  }

  Future<void> _loadStrongResident(StoredModel m) async {
    if (_loadingStrong || strongResident?.id == m.id) return;
    _loadingStrong = true;
    final prev = statusMessage;
    statusMessage = 'Lade ${m.displayName} für komplexe Aufgaben …';
    notifyListeners();
    try {
      final info = await _info(m);
      final sw = Stopwatch()..start();
      strongEngine = await LlamaEngine.load(device.engineConfig(m.path, _ctxFor(info)));
      strongResident = m;
      appLog('Modellwahl', '${m.displayName} zusätzlich geladen in ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s');
      _touchStrong();
    } catch (e) {
      strongEngine = null;
      strongResident = null;
      appLog('Modellwahl', '${m.displayName} konnte nicht zusätzlich geladen werden: $e', error: true);
    } finally {
      _loadingStrong = false;
      statusMessage = prev;
      _pollMemory();
      notifyListeners();
    }
  }

  Future<void> _disposeStrong() async {
    _strongIdle?.cancel();
    final e = strongEngine;
    strongEngine = null;
    strongResident = null;
    if (e != null) await e.dispose();
  }

  /// Großes Modell nach längerer Pause freigeben (Speicher und Akku schonen).
  void _touchStrong() {
    _strongIdle?.cancel();
    _strongIdle = Timer(Duration(minutes: device.isMobile ? 5 : 60), () async {
      if (running) return _touchStrong();
      appLog('Modellwahl', '${strongResident?.displayName} nach Pause freigegeben');
      await _disposeStrong();
      _pollMemory();
      notifyListeners();
    });
  }

  /// Nach dem Wechsel aufs große Modell: nach einer Pause zurück zum schnellen.
  void _scheduleSwapBack(StoredModel fast) {
    _swapBack?.cancel();
    // Am Rechner bleibt geladen, was geladen ist: kein Hin und Her. Das gewohnte Modell kommt beim nächsten Start.
    if (!device.isMobile) return;
    // Am Handy dauert jeder Wechsel: erst nach einer langen Pause, sonst lädt Belvin bei jeder zweiten Frage um
    _swapBack = Timer(Duration(minutes: 20), () async {
      if (running || status == EngineStatus.loading) return _scheduleSwapBack(fast);
      // Freigegeben oder im Hintergrund: hier nichts laden – beim Zurückkommen kommt das zuletzt genutzte Modell
      if (engine == null || _backgroundSince != null) return;
      if (loadedModel?.id == fast.id) return;
      appLog('Modellwahl', 'Pause – zurück zu ${fast.displayName}');
      await loadModel(fast);
    });
  }

  /// Großes Modell freigeben, wenn es gerade nichts tut (z. B. vor einem Anruf: Speicher für Stimme und Erkennung).
  Future<void> freeStrongModel() async {
    if (strongEngine == null || running) return;
    appLog('Modellwahl', '${strongResident?.displayName} freigegeben (Anruf)');
    await _disposeStrong();
    _pollMemory();
    notifyListeners();
  }

  // ------------------------------------------------- Gesprächsmodell (Sprachmodus)

  /// Kleines Modell, das im Gesprächsmodus neben dem Hauptmodell geladen bleibt.
  LlamaEngine? voiceEngine;
  StoredModel? voiceResident;
  Timer? _voiceIdle;
  bool _loadingVoice = false;

  /// Warum gerade kein eigenes Gesprächsmodell läuft (für die Anzeige), null = läuft oder unnötig.
  final voiceModelNote = ValueNotifier<String?>(null);

  /// Handy: Gesprächsmodell zum Laden anbieten (statt automatisch).
  CatalogEntry? voiceModelOffer;

  Future<void> downloadVoiceModel() async {
    final e = voiceModelOffer ?? voiceModelEntry;
    await startDownload(e);
    voiceModelOffer = null;
    notifyListeners();
    if (conversation.active) await prepareVoiceModel();
  }

  /// Bevorzugte Gesprächsmodelle (klein, schnell, können Werkzeuge).
  static const voiceModelIds = ['qwen3.5-2b'];

  CatalogEntry get voiceModelEntry => modelCatalog.firstWhere((e) => e.id == voiceModelIds.first);

  /// Installiertes Gesprächsmodell (gewählt oder automatisch), null = keins.
  StoredModel? get voiceModel {
    final chosen = models.where((m) => m.id == settings.voiceModelId).firstOrNull;
    if (chosen != null) return chosen;
    for (final id in voiceModelIds) {
      final m = models.where((m) => m.catalogId == id).firstOrNull;
      if (m != null) return m;
    }
    return null;
  }

  /// Wer führt das Gespräch (Voice)? 'main' = das Sprachmodell (die Spracherkennung hört zu),
  /// 'small' = kleines Gesprächsmodell, wenn es hilft, 'omni' = Qwen3-Omni hört direkt und antwortet,
  /// neben dem Sprachmodell geladen.
  String get voiceRole {
    if (!settings.voiceModel) return 'main';
    final vm = models.where((m) => m.id == settings.voiceModelId).firstOrNull;
    if (settings.sttModelId == 'omni' && vm?.catalogId == omniId && omniInstalled) return 'omni';
    return 'small';
  }

  /// Katalog-Eintrag von Qwen3-Omni, falls es auf diesem Gerät als Gesprächsmodell wählbar ist.
  CatalogEntry? get omniChoice => Platform.isMacOS ? setChoices(ModelKind.llm).where((e) => e.id == omniId).firstOrNull : null;

  /// Stellt die Gesprächs-Rolle ein (lädt bei 'omni' Fehlendes). Rückgabe: Fehlertext oder null.
  Future<String?> setVoiceRole(String role, {String? sttId}) async {
    if (role == 'omni') {
      final e = modelCatalog.where((e) => e.id == omniId).firstOrNull;
      if (e == null || !Platform.isMacOS) return tr('Qwen3-Omni läuft nur am Mac.');
      if (installedPath(e) == null) await startDownload(e);
      if (settings.installed['mmproj:$omniId'] == null) await downloadVision(e);
      // Läuft der Projektor-Download schon (vom Modell-Download angestoßen): darauf warten
      for (var i = 0; (downloads['mmproj:$omniId']?.active ?? false) && i < 3600; i++) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      final m = storedModelFor(e);
      if (m == null || !omniInstalled) return tr('Qwen3-Omni konnte nicht geladen werden.');
      settings.voiceModel = true;
      settings.voiceModelId = m.id;
      settings.sttModelId = 'omni';
    } else {
      settings.voiceModel = role == 'small';
      if (voiceModel?.catalogId == omniId) settings.voiceModelId = null;
      if (settings.sttModelId == 'omni') {
        settings.sttModelId = sttId ??
            modelCatalog.where((e) => e.kind == ModelKind.stt && settings.installed[e.id] != null).map((e) => e.id).firstOrNull;
      }
      if (voiceResident != null && (role == 'main' || voiceResident!.catalogId == omniId)) await _disposeVoiceModel();
    }
    await storage.saveSettings(settings);
    appLog('Setup', 'Gespräch: $role');
    if (conversation.active) unawaited(prepareVoiceModel());
    notifyListeners();
    return null;
  }

  /// Gemessenes Tempo der Hauptmodelle (Tokens/s), je Modell.
  final Map<String, double> _mainSpeed = {};

  /// Lohnt ein eigenes Gesprächsmodell? Nur wenn das Hauptmodell deutlich größer ist –
  /// und nicht am Computer, wenn das Hauptmodell ohnehin schnell genug zum Sprechen ist
  /// (das kleine 2B-Modell wiederholt sich und versteht Rückfragen schlecht).
  bool voiceModelHelps(StoredModel vm) {
    final main = loadedModel;
    if (main == null || main.id == vm.id) return false;
    if (vm.catalogId == omniId && voiceRole == 'omni') return true; // ausdrücklich gewählt: Omni führt das Gespräch
    if (!device.isMobile && device.deviceClass.index >= DeviceClass.l.index) return false; // starker Computer: immer das Hauptmodell
    if (!device.isMobile && (_mainSpeed[main.id] ?? settings.modelSpeeds[main.id] ?? 0) >= 6) return false;
    return main.sizeBytes > vm.sizeBytes * 1.4;
  }

  void _noteMainSpeed(double tps) {
    final m = loadedModel;
    if (m == null || tps <= 0 || tps > 1500) return;
    final old = _mainSpeed[m.id];
    final v = old == null ? tps : old * 0.7 + tps * 0.3;
    _mainSpeed[m.id] = v;
    if ((settings.modelSpeeds[m.id] ?? 0).round() != v.round()) {
      settings.modelSpeeds[m.id] = v;
      unawaited(storage.saveSettings(settings));
    }
  }

  /// Zu schwaches Gerät für ein zweites Modell (Grund) – sonst null.
  String? voiceModelBlocker(StoredModel? vm) {
    if (device.deviceClass == DeviceClass.s) return tr('Gerät zu schwach für ein zweites Modell – das Hauptmodell antwortet.');
    if (vm == null) return null;
    final loaded = engine != null ? DeviceProfile.estimateRuntimeBytes(loadedModel?.sizeBytes ?? 0) : 0;
    final need = DeviceProfile.estimateRuntimeBytes(vm.sizeBytes);
    final avail = LlamaEngine.availableMemory();
    // Reserve für Spracherkennung, Stimme und das System
    final reserve = (device.isMobile ? 900 : 1200) * (1 << 20);
    if (avail > 0 && need + reserve > avail) {
      return tr('Zu wenig freier Arbeitsspeicher für ein zweites Modell – das Hauptmodell antwortet.');
    }
    if (loaded + need > device.memoryBudget()) {
      return tr('Zu wenig Arbeitsspeicher für ein zweites Modell – das Hauptmodell antwortet.');
    }
    return null;
  }

  /// Beim Start des Gesprächs: Gesprächsmodell laden (oder einmalig herunterladen).
  Future<void> prepareVoiceModel({bool force = false}) async {
    if (!settings.voiceModel || headless) return;
    if (_loadingVoice) {
      // Lädt schon: wer es sofort braucht (Zuhören), wartet darauf
      for (var i = 0; force && _loadingVoice && i < 600; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      return;
    }
    final vm = voiceModel;
    if (vm == null) {
      final e = voiceModelEntry;
      final big = (loadedModel?.sizeBytes ?? 0) > e.sizeBytes * 1.4;
      if (!big) {
        voiceModelNote.value = null; // Hauptmodell ist schon klein und schnell
        return;
      }
      final blocked = voiceModelBlocker(null);
      if (blocked != null) {
        voiceModelNote.value = blocked;
        return;
      }
      if (!device.isMobile && !downloads.containsKey(e.id) && (freeDisk < 0 || freeDisk > e.sizeBytes * 2)) {
        // Am Desktop automatisch: einmal laden, danach immer verfügbar
        voiceModelNote.value = tr('Lade Gesprächsmodell im Hintergrund …');
        appLog('Modellwahl', 'Gesprächsmodell ${e.name} wird geladen');
        await startDownload(e);
        if (voiceModel != null && conversation.active) return prepareVoiceModel();
        voiceModelNote.value = null;
      } else if (device.isMobile) {
        voiceModelOffer = e; // Handy: nicht ungefragt 1,3 GB laden – Knopf im Gespräch
        notifyListeners();
      }
      return;
    }
    if (!voiceModelHelps(vm)) {
      voiceModelNote.value = null;
      return _disposeVoiceModel();
    }
    if (voiceResident?.id == vm.id && voiceEngine != null) {
      _voiceIdle?.cancel();
      return;
    }
    final blocked = voiceModelBlocker(vm);
    if (blocked != null) {
      appLog('Modellwahl', 'Kein Gesprächsmodell: $blocked');
      voiceModelNote.value = blocked;
      return;
    }
    _loadingVoice = true;
    try {
      final info = await _info(vm);
      // Gespräche brauchen wenig Kontext: spart Speicher und Rechenzeit
      final ctx = math.min(_ctxFor(info), device.isMobile ? 4096 : 8192);
      final sw = Stopwatch()..start();
      final e = await LlamaEngine.load(device.engineConfig(vm.path, ctx));
      if (!conversation.active && !settings.voiceModel) {
        await e.dispose();
        return;
      }
      if (vm.catalogId == omniId) {
        final mm = settings.installed['mmproj:$omniId'];
        if (mm != null) await e.loadVision(mm); // Ton-Eingang gleich mitladen
      }
      await voiceEngine?.dispose();
      voiceEngine = e;
      voiceResident = vm;
      voiceModelNote.value = null;
      appLog('Modellwahl', 'Gesprächsmodell ${vm.displayName} geladen in ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s');
      unawaited(warmUp(voice: true, on: e, model: vm));
    } catch (e) {
      appLog('Modellwahl', 'Gesprächsmodell konnte nicht geladen werden: $e', error: true);
      voiceModelNote.value = tr('Gesprächsmodell konnte nicht geladen werden – das Hauptmodell antwortet.');
    } finally {
      _loadingVoice = false;
      _pollMemory();
      notifyListeners();
    }
  }

  /// Gespräch beendet: Gesprächsmodell nach einer Pause freigeben.
  void releaseVoiceModelLater() => _touchVoiceModel(idle: true);

  void _touchVoiceModel({bool idle = false}) {
    _voiceIdle?.cancel();
    if (!idle && conversation.active) return;
    _voiceIdle = Timer(Duration(minutes: device.isMobile ? 2 : 10), () async {
      if (conversation.active) return;
      if (running) return _touchVoiceModel(idle: true);
      appLog('Modellwahl', 'Gesprächsmodell nach Pause freigegeben');
      await _disposeVoiceModel();
      _pollMemory();
      notifyListeners();
    });
  }

  Future<void> _disposeVoiceModel() async {
    _voiceIdle?.cancel();
    final e = voiceEngine;
    voiceEngine = null;
    voiceResident = null;
    if (e != null) await e.dispose();
  }

  Future<void> setVoiceModelId(String? id) async {
    settings.voiceModelId = id;
    await storage.saveSettings(settings);
    if (voiceResident != null && voiceResident!.id != id) await _disposeVoiceModel();
    if (conversation.active) unawaited(prepareVoiceModel());
    notifyListeners();
  }

  /// Beim Tippen: Sieht die Anfrage komplex aus, das große Modell schon vorbereiten.
  void typingHint(String text) {
    _typingDebounce?.cancel();
    if (text.trim().length < 25 || modelPair == null) return;
    _typingDebounce = Timer(const Duration(milliseconds: 700), () async {
      final pair = modelPair;
      final conv = current;
      if (pair == null || running || status == EngineStatus.loading || _loadingStrong || profileFor(conv).modelId != null) return;
      if (!assessTask(text, previousComplex: conv == null ? false : (_complexConv[conv.id] ?? false)).complex) return;
      final plan = modelPlan ?? await refreshModelPlan();
      if (plan == null || plan.residency == Residency.fastOnly) return;
      if (plan.residency == Residency.both) {
        if (strongEngine == null) await _loadStrongResident(pair.$2);
      } else if (loadedModel?.id != pair.$2.id) {
        appLog('Modellwahl', 'Komplexe Eingabe erkannt – lade ${pair.$2.displayName} schon beim Tippen');
        statusMessage = 'Bereite ${pair.$2.displayName} vor …';
        notifyListeners();
        await loadModel(pair.$2, remember: false);
        _scheduleSwapBack(pair.$1);
      }
    });
  }

  Set<String>? _knowledgeScope;

  /// Anzeige eines zugeteilten Wissens ('graph', '-', Quellen-ID).
  String knowledgeLabel(String k) => switch (k) {
        'graph' => tr('Wissensnetz'),
        '-' => tr('Kein Wissen'),
        _ when k.startsWith('c:') =>
          knowledge.clusters.where((c) => c.id == k.substring(2)).map((c) => '${tr('Cluster')} „${c.name}“').firstOrNull ?? tr('Nicht mehr vorhanden'),
        _ => knowledge.sources.where((s) => s.id == k).map((s) => s.name.isEmpty ? s.origin : s.name).firstOrNull ?? tr('Nicht mehr vorhanden'),
      };

  /// Zugeteiltes Wissen kurz zusammengefasst.
  String knowledgeSummary(List<String> k) =>
      k.isEmpty ? tr('Alles Wissen') : (k.contains('-') ? tr('Kein Wissen') : k.map(knowledgeLabel).join(', '));

  /// Wissen eines Skills festlegen.
  void setSkillKnowledge(Skill s, List<String> k) {
    final c = s.builtin ? s.copy() : s;
    c.knowledgeScope = k;
    skills.upsert(c);
    notifyListeners();
  }

  Future<void> setVoiceKnowledge(List<String> k) async {
    settings.voiceKnowledge = k;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Modelle für Teilaufgaben, Automatik und das Gespräch (Voice) festlegen.
  Future<void> setRoleModels({String? subtasks, String? automation, String? voice}) async {
    if (voice != null) settings.voiceRouting = voice;
    if (subtasks != null) settings.subtaskModel = subtasks;
    if (automation != null) settings.automationModel = automation;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Modell eines Skills festlegen (Basis-Skills werden dabei zur eigenen Anpassung).
  void setSkillModel(Skill s, String model) {
    final c = s.builtin ? s.copy() : s; // Basis-Skill nicht selbst verändern – als Anpassung ablegen
    c.model = model;
    skills.upsert(c);
    notifyListeners();
  }

  Future<void> setAutoModel({bool? enabled, String? fastId, String? strongId}) async {
    if (enabled != null) settings.autoModel = enabled;
    if (fastId != null) settings.fastModelId = fastId.isEmpty ? null : fastId;
    if (strongId != null) settings.strongModelId = strongId.isEmpty ? null : strongId;
    await storage.saveSettings(settings);
    if (!settings.autoModel) await _disposeStrong();
    await refreshModelPlan();
    notifyListeners();
  }

  /// Erzeugt die Antwort an [index] neu.
  Future<void> regenerate(int index) async {
    final conv = current;
    if (conv == null) return;
    for (var i = index - 1; i >= 0; i--) {
      if (conv.entries[i].role == 'user') return resendFrom(i);
    }
  }

  // ------------------------------------------------- Gespeicherte Prompts

  Future<void> savePrompt(SavedPrompt p) async {
    final i = prompts.indexWhere((x) => x.id == p.id);
    final old = i >= 0 ? prompts[i] : null;
    // Neuer oder geänderter Zeitplan: erst ab jetzt zählen (nichts sofort "nachholen")
    if (old == null || old.scheduleLabel != p.scheduleLabel) p.lastRun = DateTime.now();
    if (i >= 0) {
      prompts[i] = p;
    } else {
      prompts.add(p);
    }
    await storage.savePrompts(prompts);
    if (p.schedule != ScheduleKind.off) await adoptScheduledPrompts();
    if (p.schedule != ScheduleKind.off && p.notify) unawaited(BackgroundWork.requestNotifyPermission());
    unawaited(_syncAlarms());
    notifyListeners();
  }

  // ------------------------------------------------- Geplante Aufgaben = Skills mit Zeitplan

  /// Geplante Aufgaben (Prompt mit Zeitplan) werden zu Skills mit Zeitplan: der Inhalt steht im Skill
  /// (Anleitung, Ausgabeformat, Werkzeuge …), der Eintrag hält nur noch Uhrzeit, Benachrichtigung und An/Aus.
  Future<void> adoptScheduledPrompts() async {
    var changed = false;
    for (final p in prompts) {
      if (p.schedule == ScheduleKind.off || p.id == meetingPrepId || skills.forPrompt(p.id) != null) continue;
      if (p.text.trim().startsWith('/')) continue; // ruft schon einen Skill auf
      final s = Skill(
        id: 'plan-${p.id}',
        name: p.title,
        slug: skills.uniqueSlug(p.title),
        instructions: p.text.trim(),
        icon: _planIcon(p.title),
        auto: false,
        notifyKind: p.notifyKind,
        internet: p.allowInternet ? 'allow' : 'ask',
        promptId: p.id,
      );
      skills.upsert(s);
      p.text = '/${s.command}';
      changed = true;
    }
    if (changed) await storage.savePrompts(prompts);
  }

  static String _planIcon(String title) {
    final t = title.toLowerCase();
    if (t.contains('morgen') || t.contains('briefing')) return 'wb_sunny';
    if (t.contains('news') || t.contains('nachricht')) return 'travel_explore';
    if (t.contains('mail')) return 'mail';
    return 'alarm';
  }

  /// Zeitplan eines Skills (null = keiner)
  SavedPrompt? planOf(Skill s) => s.promptId == null ? null : prompts.where((p) => p.id == s.promptId).firstOrNull;

  /// Zeitplan eines Skills setzen bzw. ändern (kind off = Zeitplan entfernen)
  Future<void> setSkillPlan(Skill s,
      {required ScheduleKind kind, int hour = 8, int minute = 0, int weekday = DateTime.monday, bool notify = true, bool enabled = true}) async {
    final old = planOf(s);
    if (kind == ScheduleKind.off) {
      if (old != null) await deletePrompt(old);
      s.promptId = null;
      skills.upsert(s);
      return;
    }
    final p = old ?? SavedPrompt(title: s.name, text: '/${s.command}');
    p
      ..title = s.name
      ..text = '/${s.command}'
      ..schedule = kind
      ..hour = hour
      ..minute = minute
      ..weekday = weekday
      ..notify = notify
      ..notifyKind = s.notifyKind
      ..allowInternet = s.internet == 'allow'
      ..enabled = enabled;
    s.promptId = p.id;
    skills.upsert(s);
    await savePrompt(p);
  }

  /// Skill mitsamt Zeitplan löschen
  Future<void> removeSkillPlan(Skill s) async {
    final p = planOf(s);
    if (p != null) await deletePrompt(p);
  }

  Future<void> deletePrompt(SavedPrompt p) async {
    prompts.removeWhere((x) => x.id == p.id);
    await storage.savePrompts(prompts);
    unawaited(_syncAlarms());
    notifyListeners();
  }

  /// Android: Wecker für die nächsten Termine (auch bei geschlossener App).
  // ------------------------------------------------------------ Gerät

  Future<void> _initDevice() async {
    deviceBridge
      ..onLaunchAction = ((a) {
        // Knopf in einer Mitteilung (Freigeben, Ja, Nein): gleich ausführen, sonst an die Oberfläche
        handleNoticeAction(a).then((done) {
          if (!done) pendingLaunch.value = a;
        });
      })
      ..onShared = receiveShared
      ..onLink = ((u) {
        // junels://open/<ziel> – aus einer angetippten Mitteilung (Mac): direkt ins Thema
        if (u.host == 'open' && u.pathSegments.isNotEmpty) {
          openConversationById(Uri.decodeComponent(u.pathSegments.join('/')));
          return;
        }
        unawaited(sync.handleLink(u));
      })
      ..onNetwork = _setOnline
      ..init();
    await deviceBridge.grantFolders([
      for (final f in [...settings.grantedFolders, ...settings.watchFolders]) f['id']!,
    ]);
    unawaited(refreshOnline());
    final (action, shared) = await deviceBridge.takeLaunch();
    if (shared != null) await receiveShared(shared);
    if (action != null) {
      final a = action;
      unawaited(handleNoticeAction(a).then((done) {
        if (!done) pendingLaunch.value = a;
      }));
    }
    unawaited(updateQuickActions());
    if (settings.watchFolders.isNotEmpty) {
      unawaited(Future<void>.delayed(const Duration(seconds: 20), scanWatchFolders));
    }
    _watchTimer?.cancel();
    _watchTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      if (resting) return;
      scanWatchFolders();
      unawaited(checkGoals());
      unawaited(checkQualityReport());
      unawaited(curateSkills());
    });
    unawaited(Future<void>.delayed(const Duration(minutes: 1), checkGoals));
    unawaited(Future<void>.delayed(const Duration(minutes: 3), checkQualityReport));
    unawaited(Future<void>.delayed(const Duration(minutes: 2), curateSkills));
  }

  /// „Teilen an Belvin“ / Dateien aufs Dock-Symbol: als Anhang bzw. Text ins Eingabefeld.
  Future<void> receiveShared(SharedContent c) async {
    final errors = <String>[];
    for (final (path, name) in c.files) {
      final err = await addAttachment(path, name);
      if (err != null) errors.add(err);
    }
    if (c.send && c.text.isNotEmpty && c.files.isEmpty && !running) {
      // Kurzbefehl/Link junels://frage?text=…: Jede Webseite oder App kann so einen Link auslösen –
      // darum erst zeigen, was gefragt wird, und nur nach Bestätigung abschicken.
      final shown = c.text.length > 600 ? '${c.text.substring(0, 600)} …' : c.text;
      final ok = await deviceBridge.confirm('Frage aus einem Link ausführen?',
          'Ein Link oder Kurzbefehl möchte Belvin diesen Auftrag geben:\n\n$shown\n\nNur bestätigen, wenn du das selbst ausgelöst hast.');
      if (ok && !running) {
        newConversation();
        unawaited(send(c.text));
        appLog('Teilen', 'Frage per Kurzbefehl (bestätigt)');
        return;
      }
      appLog('Teilen', 'Frage per Link nicht bestätigt – nur ins Eingabefeld gelegt');
    }
    if (c.text.isNotEmpty) pendingInput.value = c.text;
    appLog('Teilen', '${c.files.length} Datei(en)${c.text.isEmpty ? '' : ', Text'} empfangen');
    if (errors.isNotEmpty) statusMessage = errors.join('\n');
    notifyListeners();
  }

  /// Schnellstart-Knöpfe (Android: lange auf das Symbol drücken; Mac: Dock-Menü).
  Future<void> updateQuickActions() => deviceBridge.setQuickActions([
        ('conversation', 'Gespräch starten'),
        ('newchat', 'Neuer Chat'),
        for (final p in prompts.take(3)) ('prompt:${p.id}', p.title),
      ]);

  /// Ordner, deren neue PDFs/Texte automatisch in die Wissensbasis kommen.
  Future<void> addWatchFolder() async {
    final f = await deviceBridge.pickFolder(message: 'Ordner überwachen: neue PDFs kommen in die Wissensbasis');
    if (f == null) return;
    settings.watchFolders.add({'id': f['id']!, 'name': f['name'] ?? f['path'] ?? 'Ordner', 'since': '0'});
    await storage.saveSettings(settings);
    notifyListeners();
    await scanWatchFolders();
  }

  Future<void> removeWatchFolder(Map<String, String> f) async {
    settings.watchFolders.removeWhere((x) => x['id'] == f['id']);
    await storage.saveSettings(settings);
    notifyListeners();
  }

  bool _scanning = false;
  Future<void> scanWatchFolders() async {
    if (_scanning || settings.watchFolders.isEmpty) return;
    _scanning = true;
    try {
      var added = 0;
      for (final f in settings.watchFolders) {
        final since = int.tryParse(f['since'] ?? '0') ?? 0;
        var newest = since;
        try {
          for (final (path, name, mod) in await deviceBridge.scanFolder(f['id']!, since)) {
            final err = await addFileSource(path, name);
            if (err == null) {
              added++;
            } else {
              appLog('Ordner', err, error: true);
            }
            if (mod > newest) newest = mod;
          }
        } catch (e) {
          appLog('Ordner', '${f['name']}: $e', error: true);
        }
        f['since'] = '$newest';
      }
      await storage.saveSettings(settings);
      if (added > 0) {
        appLog('Ordner', '$added neue Datei(en) in die Wissensbasis übernommen');
        notifyListeners();
      }
    } finally {
      _scanning = false;
    }
  }

  /// Mac: Ordner für die Dateihilfe freigeben.
  Future<void> addGrantedFolder() async {
    final f = await deviceBridge.pickFolder(message: 'Ordner freigeben: Belvin darf hier Dateien suchen, umbenennen und verschieben');
    if (f == null) return;
    settings.grantedFolders.add({'id': f['id']!, 'name': f['name'] ?? '', 'path': f['path'] ?? ''});
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> removeGrantedFolder(Map<String, String> f) async {
    settings.grantedFolders.removeWhere((x) => x['id'] == f['id']);
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> setHomeCity(String city, {String? countryCode}) async {
    settings.homeCity = city.trim();
    if (countryCode != null && countryCode.trim().isNotEmpty) settings.countryCode = countryCode.replaceAll(RegExp(r'\D'), '');
    await storage.saveSettings(settings);
    notifyListeners();
  }

  /// Morgen-Übersicht als geplanten Prompt anlegen (Termine, Wetter, Nachrichten → Push).
  Future<SavedPrompt> createMorningBriefing({required String city, int hour = 7, int minute = 0, String topics = ''}) async {
    await setHomeCity(city);
    final text = 'Erstelle meine Morgen-Übersicht für heute:\n'
        '1. Rufe meine Termine für heute aus dem Kalender ab (calendar_list).\n'
        '2. Hole das Wetter für $city für heute (weather).\n'
        '3. Hole die wichtigsten Nachrichten${topics.trim().isEmpty ? '' : ' zu: ${topics.trim()}'} (news, 5 Meldungen).\n'
        '4. Schau in meine Ziele (ziele, aktion liste): was steht diese Woche an, was ist überfällig?\n'
        'Fasse alles kurz und übersichtlich zusammen: zuerst Termine, dann Wetter (mit Tipp, z. B. Schirm), $_morningNewsLine';
    final existing = prompts.where((p) => p.title == 'Morgen-Übersicht').firstOrNull;
    final p = SavedPrompt(
      id: existing?.id,
      title: 'Morgen-Übersicht',
      text: text,
      schedule: ScheduleKind.daily,
      hour: hour,
      minute: minute,
      allowInternet: true,
      notify: true,
      lastRun: existing?.lastRun,
    );
    await savePrompt(p);
    // Kalender-Zugriff gleich jetzt erfragen – morgens im Hintergrund ginge das nicht
    if (DeviceBridge.supported) {
      try {
        final now = DateTime.now();
        await deviceBridge.calendarList(DateTime(now.year, now.month, now.day), DateTime(now.year, now.month, now.day + 1));
      } catch (e) {
        appLog('Gerät', 'Kalender-Zugriff: $e', error: true);
      }
    }
    return p;
  }

  /// Nach einem Abgleich: Prompts speichern und Wecker neu setzen.
  Future<void> promptsChangedExternally() async {
    await adoptScheduledPrompts();
    await storage.savePrompts(prompts);
    unawaited(_syncAlarms());
    notifyListeners();
  }

  /// Oberfläche nach Änderungen von außen (Abgleich) neu zeichnen.
  void refreshUi() => notifyListeners();

  Future<void> _syncAlarms() async {
    unawaited(updateQuickActions());
    final now = DateTime.now();
    final watchAt = watchlist.nextDue;
    await BackgroundWork.schedule([
      for (final p in prompts)
        if (p.nextAfter(now) case final at?) (id: p.id, title: p.title, at: at),
      for (final f in flows.flows)
        if (f.nextAfter(now) case final at?) (id: 'flow:${f.id}', title: f.name, at: at),
      if (watchAt != null) (id: '__watch__', title: 'Beobachtungen', at: watchAt.isBefore(now) ? now.add(const Duration(minutes: 1)) : watchAt),
    ]);
  }

  Future<void> syncAutomationAlarms() => _syncAlarms();

  /// Weckruf bzw. Hintergrundlauf für Watchlist ('__watch__') oder Prozess ('flow:<id>').
  Future<bool> runAutomation(String id) async {
    if (id == '__watch__') {
      await watchlist.checkDue();
      unawaited(_syncAlarms());
      return true;
    }
    if (id.startsWith('flow:')) {
      final wf = flows.flows.where((f) => f.id == id.substring(5)).firstOrNull;
      if (wf != null) await flows.run(wf);
      unawaited(_syncAlarms());
      return true;
    }
    return false;
  }

  /// Chat, in dem Prozess-Läufe protokolliert werden.
  Conversation automationConversation() => feed;

  /// Modell für Hintergrund-Aufgaben: folgt der Einstellung „Wer antwortet?“,
  /// fragt aber nie nach Cloud-Freigabe (dafür ist niemand da).
  Future<AgentBackend?> _automationBackend() async {
    switch (settings.routing) {
      case 'cloud':
        final p = cloudProvider;
        if (p != null) return remoteBackend(p);
      case 'onprem':
        final p = onPremProvider;
        if (p != null) return remoteBackend(p);
      case 'hybrid':
        if (settings.hybridFirst == 'onprem' && onPremProvider != null) return remoteBackend(onPremProvider!);
    }
    if (!await _ensureEngine()) return null;
    return engine;
  }

  Future<T> _exclusive<T>(String convId, Future<T> Function() body) async {
    // Lokales Modell kann nur eine Sache gleichzeitig – auf laufende Antworten warten
    for (var i = 0; i < 1800 && running; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    running = true;
    runningConvId = convId;
    runStarted = DateTime.now();
    notifyListeners();
    unawaited(BackgroundWork.begin('modell-$convId', isEnglish ? 'Belvin is working …' : 'Belvin arbeitet …'));
    try {
      return await body();
    } finally {
      unawaited(BackgroundWork.end('modell-$convId'));
      running = false;
      runningConvId = null;
      runStarted = null;
      notifyListeners();
      _drainQueue();
    }
  }

  /// Anruf-Assistent: eine Antwort am Telefon – immer mit dem Modell am Gerät (privat, ohne Werkzeuge).
  Future<String> callTurn(List<ChatMessage> msgs, void Function(String text, bool done) onText) async {
    if (!await _ensureEngine()) throw Exception('Kein Sprachmodell geladen.');
    final eng = engine!;
    return _exclusive('anruf', () async {
      final buf = StringBuffer();
      try {
        await for (final ev in eng.generate(skipThinking(await eng.formatChat(msgs)),
            sampling: const SamplingParams(temperature: 0.4, topP: 0.9), maxTokens: 220)) {
          if (ev is TokenEvent) {
            buf.write(ev.text);
            onText(cleanModelText(buf.toString()), false);
          }
        }
      } catch (e) {
        appLog('Anruf', 'Antwort: $e', error: true);
      }
      final t = cleanModelText(buf.toString()).trim();
      onText(t, true);
      return t;
    });
  }

  /// Öffnet den Anruf-Assistenten (von der Oberfläche gesetzt).
  void Function(CallBrief brief)? openCallAssistant;

  /// „Öffne die Einstellungen“: Bereich der App öffnen (setzt die Hauptseite); false = geht gerade nicht.
  bool Function(String section)? openPage;

  /// Selbsttest des Interactive-Bauers (von der Oberfläche gesetzt): Fehlerliste, leer = bestanden, null = kein Test möglich
  Future<List<String>?> Function(String html, List<String> hosts)? gadgetTester;

  /// Einfache Textantwort für Hintergrund-Aufgaben (Zusammenfassen, Prozesse erzeugen).
  Future<String> automationText(String prompt, {String? grammar, int maxTokens = 600}) async {
    final eng = await _automationBackend();
    if (eng == null) return '';
    return _exclusive('automatik', () async {
      final msgs = [ChatMessage('system', _systemText(voice: false, tools: const [])), ChatMessage('user', prompt)];
      final buf = StringBuffer();
      try {
        await for (final ev in eng.generate(skipThinking(await eng.formatChat(msgs)),
            grammar: grammar, sampling: const SamplingParams(temperature: 0.3), maxTokens: maxTokens)) {
          if (ev is TokenEvent) buf.write(ev.text);
        }
      } catch (e) {
        appLog('Automatik', 'Text: $e', error: true);
      } finally {
        if (eng is RemoteBackend) eng.close();
      }
      return cleanModelText(buf.toString()).trim();
    });
  }

  /// Was ohne dich läuft, arbeitet als allgemeiner Assistent (gilt für alles, was [job] anstößt).
  Future<T> asGeneral<T>(Future<T> Function() job) => runZoned(job, zoneValues: {#agentProfile: 'assistant'});

  /// Agenten-Auftrag aus einem Prozess (mit Werkzeugen).
  Future<String> automationAgent(String prompt,
      {required bool allowInternet,
      required Conversation conv,
      required ChatEntry entry,
      void Function(String line)? onProgress,
      Future<void>? cancel,
      Skill? skill,
      String provider = '',
      RunMeter? meter,
      String source = 'flow',
      String output = '',
      HarnessBudget? budget,
      bool noTools = false,
      bool withBrowser = false,
      List<String> knowledge = const []}) async {
    Future<String> go(String prompt) => asGeneral(() => _automationRun(prompt,
        allowInternet: allowInternet,
        conv: conv,
        entry: entry,
        onProgress: onProgress,
        cancel: cancel,
        skill: skill,
        provider: provider,
        meter: meter,
        source: source,
        output: output,
        budget: budget,
        noTools: noTools,
        withBrowser: withBrowser,
        knowledge: knowledge));
    var out = await go(prompt);
    // Niemand sitzt davor: Bittet das Modell um ein Dokument oder eine Angabe, hat es den Auftrag nicht verstanden
    if (!withBrowser && asksForInput(out, prompt)) {
      appLog('Prozesse', 'Antwort bittet um Unterlagen statt den Auftrag zu erledigen – neuer Versuch');
      out = await go('$prompt\n\n[Du läufst automatisch, niemand liest mit und niemand kann etwas nachreichen. Alles, was du brauchst, steht oben. Erledige genau diesen Auftrag jetzt.]');
      if (asksForInput(out, prompt)) throw Exception('Das Modell hat nach Unterlagen gefragt, statt den Auftrag zu erledigen.');
    }
    // Feste Regeln auch für Abläufe, Zeitpläne und Ziele (nicht für maschinenlesbare Ausgaben)
    if (out.trim().isEmpty || RegExp(r'^\s*[{\[]').hasMatch(out)) return out;
    final r = checkOutput(prompt, out, now: DateTime.now(), english: isEnglish,
        evidence: [for (final st in entry.steps) if (st.isError != true) st.observation ?? ''].join('\n'), linked: entry.sources.isNotEmpty || entry.cards.isNotEmpty);
    if (r.clean) return out;
    appLog('Endkontrolle', '${r.fixed.length} berichtigt, ${r.open.length} offen: ${[...r.fixed, ...r.open].join(' | ')}');
    entry.review = {'ok': false, 'notes': r.open.isEmpty ? r.fixed : r.open, 'fixed': r.open.isEmpty};
    return r.text;
  }

  Future<String> _automationRun(String prompt,
      {required bool allowInternet,
      required Conversation conv,
      required ChatEntry entry,
      void Function(String line)? onProgress,
      Future<void>? cancel,
      Skill? skill,
      String provider = '',
      RunMeter? meter,
      String source = 'flow',
      String output = '',
      HarnessBudget? budget,
      bool noTools = false,
      bool withBrowser = false,
      List<String> knowledge = const []}) async {
    // „Stopp“ gilt auch, während noch auf das Modell gewartet wird
    var cancelled = false;
    unawaited(cancel?.then((_) => cancelled = true));
    // Zugeteiltes Wissen (Quellen/Cluster) eines Bausteins bzw. Team-Mitglieds – sonst das des Skills
    final kAssign = knowledge.isNotEmpty ? knowledge : (skill?.knowledgeScope ?? const <String>[]);
    // Web-Job-Skill (oder vorgemacht) in einem Ablauf: als Job ausführen und auf das Ergebnis warten
    if (!withBrowser && !noTools && skill != null && (skill.job || skill.macro.isNotEmpty) && !headless) {
      onProgress?.call('🧭 Web-Job „${skill.name}“ läuft – Fortschritt unter Ergebnisse');
      final rest = prompt.trim();
      return webJobs.runAndWait(
          goal: rest.isEmpty ? (skill.when.isNotEmpty ? skill.when : skill.name) : rest,
          skill: skill,
          output: output,
          params: skill.macro.isEmpty ? const {} : parseParams(rest, [...skill.macroParams.keys], defaults: skill.macroParams));
    }
    // Ausgabeformat: Baustein > Skill
    final view = output.isNotEmpty ? output : (skill?.output ?? '');
    onProgress?.call(skill == null ? 'Modell wird vorbereitet …' : 'Skill „${skill.name}“: Modell wird vorbereitet …');
    // Skill-Vorgaben: Modell (wenn der Baustein keins festlegt) und Internet
    // Vorgabe: Skill vor Automatik-Einstellung
    final pinSpec = skill != null && skill.model.isNotEmpty ? skill.model : (provider.isEmpty ? settings.automationModel : '');
    if (provider.isEmpty && pinSpec.startsWith('p:')) provider = pinSpec.substring(2);
    if (provider.isEmpty && (pinSpec.startsWith('m:') || pinSpec == 'strong')) {
      final spec = pinSpec == 'strong' ? (modelPair == null ? '' : 'm:${modelPair!.$2.id}') : pinSpec;
      if (spec.isNotEmpty && await pinnedBackend(spec) != null) provider = 'local';
    }
    if (skill != null && provider.isEmpty && skill.model.isNotEmpty) {
      provider = switch (skill.model) {
        'local' || 'hybrid-onprem' || 'hybrid-cloud' => 'local',
        'onprem' => onPremProvider?.id ?? 'local',
        'cloud' => cloudProvider?.id ?? '',
        _ => '',
      };
    }
    if (skill?.internet == 'block') allowInternet = false;
    final AgentBackend? picked;
    if (provider.isEmpty) {
      picked = await _automationBackend();
    } else if (provider == 'local') {
      picked = await _ensureEngine() ? engine : null;
    } else {
      final p = providerById(provider);
      if (p == null) throw Exception('Gewähltes Modell gibt es nicht mehr – im Baustein neu wählen.');
      if (!p.onPrem && !allowInternet) throw Exception('„${p.name}“ ist ein Cloud-Modell – der Prozess darf nicht ins Internet.');
      picked = await remoteBackend(p);
    }
    final eng = picked;
    if (eng == null) throw Exception('Kein Modell bereit (Systemcheck oder KI-Anbieter einrichten).');
    final AgentBackend be = eng;
    meter?.models.add(eng is RemoteBackend ? eng.config.name : 'Lokal');
    if (running) onProgress?.call('Wartet, bis die laufende Antwort im Chat fertig ist …');
    return _exclusive(conv.id, () async {
      if (cancelled) throw Exception('Gestoppt.');
      // Einheitliche Harness-Regeln: ohne Internet-Freigabe keine Netz-Werkzeuge, kein Browser ohne Nutzer
      final viewTool = OutputView.requiredTool(view);
      final sendTool = skill == null || skill.requiredTool.isNotEmpty ? null : ToolRouter.sendToolFor('${skill.name}. ${skill.instructions}', skill: true);
      final prep = AgentHarness.prepare(
        available: flowTools,
        input: prompt,
        only: skill == null ? null : {...skill.tools, if (viewTool != null) viewTool, if (sendTool != null) sendTool},
        requiredTool: viewTool ?? sendTool ?? skill?.requiredTool,
        network: allowInternet,
        exclude: withBrowser ? const {'begleiten'} : const {'browser', 'begleiten'},
      );
      final tools = noTools
          ? <AgentTool>[]
          : [
              ...prep.tools,
              if (withBrowser && !prep.tools.any((t) => t.name == 'browser')) browserTool,
              if (skill != null && skill.files.isNotEmpty) skillLoadTool,
              // Zugeteiltes Wissen: gezielt nachschlagen können
              if (kAssign.isNotEmpty && !kAssign.contains('-') && !prep.tools.any((t) => t.name == 'knowledge_search'))
                ...flowTools.where((t) => t.name == 'knowledge_search'),
            ];
      if (skill != null) prompt = '${skill.brief()}\nAufgabe: ${prompt.trim().isEmpty ? '(siehe Anleitung)' : prompt}';
      if (!withBrowser && wantsGuide(prompt)) {
        prompt = '$prompt\n\n[Hinweis: Dieser Prozess läuft ohne den Nutzer – Anmeldung, Formulare absenden und Zahlungen gehen hier nicht. '
            'Liefere eine kurze Schritt-für-Schritt-Anleitung mit dem Link und schreib am Ende: „Gemeinsam erledigen: im Chat '
            '„Begleite mich: <Link>“ schreiben.“]';
      }
      final req = noTools || (skill == null && viewTool == null) ? null : prep.requiredTool;
      if (view.isNotEmpty) {
        prompt = '$prompt\n\n${OutputView.instruction(view)}';
        if (!OutputView.isFile(view) && view != OutputView.chart) entry.view = view;
      }
      // Wissen: nur das Zugeteilte durchsuchen (automatisch als Auszug und über knowledge_search)
      if (kAssign.isNotEmpty && !kAssign.contains('-')) {
        final only = resolveKnowledgeScope(this.knowledge, kAssign);
        final ctx = only.isEmpty ? '' : this.knowledge.contextFor(prompt, maxChars: 3000, only: only);
        if (ctx.isNotEmpty) prompt = '$ctx\n\n$prompt';
        _knowledgeScope = only;
        onProgress?.call('Wissen: ${kAssign.map(knowledgeLabel).join(', ')}');
      } else {
        _knowledgeScope = kAssign.contains('-') ? <String>{} : null;
      }
      final system = _systemText(voice: false, tools: tools, neutral: true);
      AgentRunner mk() => _makeRunner(be, system, tools: tools, requiredTool: req);
      final harness = AgentHarness(backend: be);
      var answer = '';
      final used = <StepLog>[]; // Werkzeug-Aufrufe dieses Laufs – daraus werden die Quellen
      Map<String, dynamic>? lastArgs;
      String? error;
      final ctx = ToolContext(
        requestNetwork: (purpose) async => allowInternet || alwaysAllowed(purpose),
        propose: (a) {
          entry.actions.add(a);
          notifyListeners();
        },
        onArtifact: (a) {
          conv.artifacts.add(a.toJson());
          if (const {'pdf', 'pptx', 'docx', 'xlsx', 'image', 'file'}.contains(a.kind)) entry.files.add(a.content);
          notifyListeners();
        },
      );
      unawaited(cancel?.then((_) => harness.stop()));
      // Rechenzeit begrenzen – gezählt wird erst ab hier (nicht das Warten auf den Chat oder das Laden), und das Modell
      // hört dann wirklich auf. Früher lief es nach „Zeitüberschreitung“ weiter und blockierte alles Weitere.
      final limit = budget ?? harnessBudget;
      final maxWork = withBrowser ? const Duration(minutes: 60) : limit.maxTime + limit.maxTime ~/ 3 + const Duration(minutes: 4);
      var timedOut = false;
      String? budgetHit;
      final watchdog = Timer(maxWork, () {
        timedOut = true;
        harness.stop();
      });
      final toolTitles = {for (final t in tools) t.name: t.title};
      try {
        await for (final ev in harness.run(
            first: mk(),
            again: mk,
            history: const [],
            input: prompt,
            context: ctx,
            options: HarnessOptions(
                source: source,
                budget: budget ?? harnessBudget,
                plan: activeProfile.verify && !_noPlanFor(eng) ? CheckMode.auto : CheckMode.off,
                verify: activeProfile.verify ? CheckMode.auto : CheckMode.off))) {
          switch (ev) {
            case PlanMade(:final steps):
              onProgress?.call('🗺 Plan: ${steps.join(' → ')}');
            case AnswerChecked(:final ok, :final feedback):
              onProgress?.call(ok ? '✓ geprüft: Auftrag erfüllt' : '↺ Nachbessern: $feedback');
            case BudgetHit(:final what):
              budgetHit = what;
              onProgress?.call('⏱ Budget erreicht: $what');
            case StepStarted(:final step):
              onProgress?.call('💭 denkt nach (Runde $step) …');
            case ToolCalled(:final tool, :final args):
              lastArgs = args;
              final a = [for (final v in args.values) if ('$v'.trim().isNotEmpty) '$v'.trim()].join(' · ');
              onProgress?.call('🔧 ${toolTitles[tool] ?? tool}${a.isEmpty ? '' : ': ${a.length > 80 ? '${a.substring(0, 80)}…' : a}'}');
            case FinalAnswer(:final text):
              answer = text;
              onProgress?.call('✓ Antwort fertig');
            case MetricsUpdate(:final stats):
              meter?.metrics(stats);
            case ToolResult(:final output, :final isError, :final tool, :final duration):
              meter?.tool(isError);
              onProgress?.call('${isError ? '✗' : '✓'} ${toolTitles[tool] ?? tool} (${(duration.inMilliseconds / 1000).toStringAsFixed(1)} s)'
                  '${isError ? ': ${output.length > 100 ? '${output.substring(0, 100)}…' : output}' : ''}');
              used.add(StepLog(step: used.length + 1, tool: tool, args: lastArgs, observation: output, isError: isError));
              if (!isError) {
                final cards = parseResultCards(output);
                if (cards.isNotEmpty) entry.cards = [...entry.cards, for (final c in cards) c.toJson()].take(40).toList();
              }
            case AgentFinished(:final reason, :final message):
              if (reason == AgentStopReason.error) error = message;
            default:
              break;
          }
        }
      } finally {
        watchdog.cancel();
        if (be is RemoteBackend) be.close();
      }
      if (answer.trim().isEmpty && error != null) throw Exception(error);
      // Ohne Antwort abgebrochen: als Fehler melden statt einen leeren Text weiterzugeben (leere Push-Nachricht)
      if (answer.trim().isEmpty && !cancelled && (timedOut || budgetHit != null)) {
        throw Exception('Zeitüberschreitung: Das Modell hat in ${timedOut ? maxWork.inMinutes : limit.maxTime.inMinutes} Minuten Rechenzeit keine Antwort geschafft.');
      }
      final result = stripAnswerPreamble(cleanModelText(answer), prompt) ?? cleanModelText(answer);
      if (view == OutputView.cards && entry.cards.isEmpty) entry.cards = cardsFromText(result);
      addSources(entry, used, result, question: prompt);
      return result;
    });
  }

  /// Quellen aus den Werkzeug-Aufrufen eines Ablaufs unter das Ergebnis schreiben (ohne Doppelte).
  void addSources(ChatEntry entry, List<StepLog> used, String text, {String question = ''}) {
    if (used.isEmpty) return;
    final probe = ChatEntry(role: 'assistant', text: text)..steps.addAll(used);
    final found = _collectSources(probe, const [], const [], question: question).where((r) => r.kind != 'model');
    final known = {for (final r in entry.sources) r.url == null ? r.label : SourceRef.sameUrlKey(r.url!)};
    for (final r in found) {
      if (known.length < 12 && known.add(r.url == null ? r.label : SourceRef.sameUrlKey(r.url!))) entry.sources.add(r);
    }
  }

  /// Nächster Termin von heute fürs Startbild – nur aus dem Kalender am Gerät, und erst, wenn der Zugriff schon
  /// einmal erteilt wurde (das Startbild fragt nie selbst nach einer Berechtigung).
  CalendarEvent? nextEvent;
  DateTime? _nextEventAt;
  bool _nextEventBusy = false;

  Future<void> refreshNextEvent() async {
    if (headless || !initialized || _nextEventBusy) return;
    if (!settings.calendarOk || !settings.enabledTools.contains('calendar_list')) {
      if (nextEvent != null) {
        nextEvent = null;
        notifyListeners();
      }
      return;
    }
    final now = DateTime.now();
    if (_nextEventAt != null && now.difference(_nextEventAt!) < const Duration(minutes: 5)) return;
    _nextEventBusy = true;
    try {
      final list = await deviceBridge.calendarList(now, DateTime(now.year, now.month, now.day + 1), withAbos: false).timeout(const Duration(seconds: 8));
      _nextEventAt = now;
      final next = nextEventOf(list, now);
      if (next?.title != nextEvent?.title || next?.begin != nextEvent?.begin) {
        nextEvent = next;
        notifyListeners();
      }
    } catch (_) {
      _nextEventAt = now;
    } finally {
      _nextEventBusy = false;
    }
  }

  // ------------------------------------------------------------ Wächter an Terminen

  DateTime? _eventWatchAt;
  bool _eventWatchBusy = false;
  final Set<String> _eventWatchSent = {};
  final Map<String, EventHint> _eventHints = {};
  Map<DateTime, int>? _rainHours;
  DateTime? _rainAt;

  /// Alle 5 Minuten: Überschneidungen, Zeit loszufahren, Regen zur Termin-Zeit – nur melden, wenn es etwas zu tun gibt.
  Future<void> _checkEventWatch() async {
    if (headless || !initialized || _eventWatchBusy || !settings.eventWatch) return;
    if (!settings.calendarOk || !settings.enabledTools.contains('calendar_list')) return;
    final now = DateTime.now();
    if (_eventWatchAt != null && now.difference(_eventWatchAt!) < const Duration(minutes: 5)) return;
    _eventWatchAt = now;
    _eventWatchBusy = true;
    try {
      if (_eventWatchSent.isEmpty) {
        try {
          final f = File('${storage.root.path}/event_watch.json');
          if (f.existsSync()) _eventWatchSent.addAll((jsonDecode(f.readAsStringSync()) as List).cast<String>());
        } catch (_) {}
      }
      final list = await deviceBridge.calendarList(now, now.add(const Duration(hours: 24))).timeout(const Duration(seconds: 15));
      await _refreshRainHours(list, now);
      final hints = eventHints(list, now,
          travel: Duration(minutes: settings.travelMinutes.clamp(5, 240)),
          rainAt: _rainHours == null ? null : (h) => _rainHours![h]);
      var changed = false;
      for (final h in hints) {
        if (!_eventWatchSent.add(h.key)) continue;
        changed = true;
        final id = '${h.key.hashCode & 0x7fffffff}';
        _eventHints[id] = h;
        appLog('Wächter', '${h.title} – ${h.body}');
        await notifyUser(h.kind == 'conflict' ? NotifyKind.aktion : NotifyKind.erinnerung, h.title, h.body,
            source: 'watch:event',
            actions: switch (h.kind) {
              'conflict' => [('Ja, verschieben', 'calmove:$id'), ('So lassen', 'calkeep:$id')],
              'leave' => [('Route öffnen', 'route:$id')],
              _ => const <(String, String)>[],
            });
      }
      if (changed) {
        final keep = _eventWatchSent.toList();
        try {
          File('${storage.root.path}/event_watch.json')
              .writeAsStringSync(jsonEncode(keep.length > 80 ? keep.sublist(keep.length - 80) : keep));
        } catch (_) {}
      }
    } catch (e) {
      appLog('Wächter', '$e');
    } finally {
      _eventWatchBusy = false;
    }
  }

  /// Regenwahrscheinlichkeit je Stunde (Open-Meteo) – nur wenn bald ein Termin mit Ort ansteht, höchstens alle 30 Minuten.
  Future<void> _refreshRainHours(List<CalendarEvent> list, DateTime now) async {
    final soon = list.any((e) => !e.allDay && isPhysicalPlace(e.location) && e.begin.isAfter(now) && e.begin.isBefore(now.add(const Duration(hours: 4))));
    if (!soon || !deviceOnline) return;
    if (_rainAt != null && now.difference(_rainAt!) < const Duration(minutes: 30)) return;
    _rainAt = now;
    final m = RegExp(r'^(-?[\d.]+),(-?[\d.]+)\|').firstMatch(settings.skyPlace);
    if (m == null) return; // Standort bzw. Heimatort noch nie ermittelt (Wetter auf dem Startbild aus)
    try {
      final w = jsonDecode(await httpGetText(Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': m.group(1)!,
        'longitude': m.group(2)!,
        'hourly': 'precipitation_probability',
        'timezone': 'auto',
        'forecast_days': '2',
      })).timeout(const Duration(seconds: 15))) as Map<String, dynamic>;
      final times = ((w['hourly'] as Map?)?['time'] as List?) ?? const [];
      final probs = ((w['hourly'] as Map?)?['precipitation_probability'] as List?) ?? const [];
      _rainHours = {
        for (var i = 0; i < times.length && i < probs.length; i++)
          if (DateTime.tryParse('${times[i]}') != null && probs[i] is num) DateTime.parse('${times[i]}'): (probs[i] as num).round()
      };
    } catch (e) {
      appLog('Wächter', 'Regen: $e');
    }
  }

  /// Verschiebe-Vorschlag zu einer Mitteilung (solange die App ihn noch kennt): Kennung, Titel und Vorher/Nachher.
  ({String id, String detail})? moveProposal(InboxItem i) {
    if (i.source != 'watch:event') return null;
    for (final MapEntry(:key, value: h) in _eventHints.entries) {
      final e = h.event, to = h.moveTo;
      if (h.kind != 'conflict' || e == null || to == null || h.title != i.title || h.body != i.body) continue;
      final moved = CalendarEvent(e.title, to, to.add(e.end.difference(e.begin)), allDay: e.allDay, location: e.location);
      return (id: key, detail: '→ ${formatEvent(e)}  ⇒  ${formatEvent(moved)}');
    }
    return null;
  }

  Future<void> acceptMove(String id) => _eventHintAction('calmove', id);

  /// Antwort auf einen Wächter-Hinweis aus der Mitteilung
  Future<void> _eventHintAction(String what, String id) async {
    final h = _eventHints[id];
    if (h == null) return;
    if (what == 'route' && h.place != null) {
      await NativeFiles.openUrl('https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(h.place!)}');
      return;
    }
    if (what == 'calmove' && h.event != null && h.moveTo != null) {
      final e = h.event!;
      try {
        await deviceBridge.calendarChange(e, newBegin: h.moveTo, newEnd: h.moveTo!.add(e.end.difference(e.begin)));
        unawaited(logActivity(Activity(kind: 'calendar', title: 'Termin verschoben', detail: '${e.title} → ${h.moveTo}',
            approval: 'Du hast in der Mitteilung „Ja, verschieben“ getippt')));
        await notifyUser(NotifyKind.ergebnis, 'Verschoben: ${e.title}', h.body.split('Vorschlag:').last.trim(), source: 'watch:event');
      } catch (x) {
        await notifyUser(NotifyKind.warnung, 'Nicht verschoben: ${e.title}', '$x', source: 'watch:event');
      }
    }
  }

  /// Der nächste Termin mit Uhrzeit, der noch nicht vorbei ist (ganztägige zählen nicht).
  static CalendarEvent? nextEventOf(Iterable<CalendarEvent> list, DateTime now) {
    CalendarEvent? best;
    for (final e in list) {
      if (e.allDay || e.title.trim().isEmpty || !e.end.isAfter(now)) continue;
      if (e.begin.year != now.year || e.begin.month != now.month || e.begin.day != now.day) continue;
      if (best == null || e.begin.isBefore(best.begin)) best = e;
    }
    return best;
  }

  /// Wetter für den Standort des Geräts – fürs Startbild, ohne Chat-Eintrag.
  Map<String, dynamic>? skyWeather;
  DateTime? skyWeatherAt;
  bool _skyBusy = false;
  DateTime? _skyTried;

  /// Standort auf zwei Nachkommastellen (rund 1 km) – genauer geht er nie aus dem Gerät hinaus.
  static (double, double) roundPlace(double lat, double lon) => ((lat * 100).round() / 100, (lon * 100).round() / 100);

  /// Holt das Wetter für den Standort. Läuft von selbst nur, wenn der Nutzer es eingeschaltet hat
  /// ([AppSettings.autoWeather]) und höchstens alle 30 Minuten. [ask]: darf die Standort-Berechtigung erfragen.
  /// Rückgabe: Fehlertext oder null.
  Future<String?> refreshSkyWeather({bool ask = false}) async {
    if (headless || !initialized || _skyBusy) return null;
    if (!settings.autoWeather && !ask) return null;
    final now = DateTime.now();
    if (!ask && _skyTried != null && now.difference(_skyTried!) < const Duration(minutes: 30)) return null;
    _skyBusy = true;
    _skyTried = now;
    try {
      (double, double)? pos;
      try {
        pos = await deviceBridge.location(ask: ask).timeout(const Duration(seconds: 30));
      } catch (e) {
        if (ask || settings.homeCity.trim().isEmpty) rethrow;
      }
      // Kein Standort (drinnen, Standort aus): Wetter für den Heimatort statt alle 30 Minuten ein Fehler
      var home = false;
      if (pos == null && settings.homeCity.trim().isNotEmpty) {
        final g = await geocodePlace((u) => httpGetText(u).timeout(const Duration(seconds: 10)), settings.homeCity, lang: appLang == 'en' ? 'en' : 'de');
        if (g != null) {
          pos = ((g['latitude'] as num).toDouble(), (g['longitude'] as num).toDouble());
          home = true;
          if (!settings.skyPlace.startsWith('${roundPlace(pos.$1, pos.$2).$1},')) {
            final (la, lo) = roundPlace(pos.$1, pos.$2);
            settings.skyPlace = '$la,$lo|${g['name'] ?? settings.homeCity}';
          }
        }
      }
      if (pos == null) return 'Der Standort ist gerade nicht verfügbar.';
      if (home) appLog('Wetter', 'Kein Standort – Wetter für den Heimatort ${settings.homeCity}');
      final (lat, lon) = roundPlace(pos.$1, pos.$2);
      final en = appLang == 'en';
      final key = '$lat,$lon';
      var name = settings.skyPlace.startsWith('$key|') ? settings.skyPlace.substring(key.length + 1) : '';
      if (name.isEmpty) {
        try {
          final g = jsonDecode(await httpGetText(Uri.https('api.bigdatacloud.net', '/data/reverse-geocode-client',
                  {'latitude': '$lat', 'longitude': '$lon', 'localityLanguage': en ? 'en' : 'de'}))
              .timeout(const Duration(seconds: 10))) as Map<String, dynamic>;
          name = '${g['city'] ?? ''}'.trim().isNotEmpty ? '${g['city']}'.trim() : '${g['locality'] ?? ''}'.trim();
        } catch (_) {}
        if (name.isNotEmpty) {
          settings.skyPlace = '$key|$name';
          unawaited(storage.saveSettings(settings));
        }
      }
      final w = jsonDecode(await httpGetText(Uri.https('api.open-meteo.com', '/v1/forecast', weatherQuery(lat, lon)))
          .timeout(const Duration(seconds: 15))) as Map<String, dynamic>;
      skyWeather = weatherCardData({'name': name.isEmpty ? (en ? 'Your location' : 'Dein Standort') : name}, w, 0, english: en).cast<String, dynamic>();
      skyWeatherAt = DateTime.now();
      appLog('Wetter', 'Wetter für den Standort aktualisiert (Startbild)');
      notifyListeners();
      return null;
    } on PlatformException catch (e) {
      // im Hintergrund kein Fehler (Standort aus/drinnen ist normal) – nur wenn du selbst fragst
      appLog('Wetter', 'Standort: ${e.message}', error: ask);
      return e.message ?? 'Der Standort ist nicht verfügbar.';
    } catch (e) {
      appLog('Wetter', 'Standort-Wetter: $e', error: ask);
      return 'Der Wetterdienst ist gerade nicht erreichbar.';
    } finally {
      _skyBusy = false;
    }
  }

  /// Schaltet das Wetter für den Standort ein (fragt dabei einmal nach der Berechtigung) oder aus.
  Future<String?> setAutoWeather(bool on) async {
    settings.autoWeather = on;
    unawaited(storage.saveSettings(settings));
    if (!on) {
      skyWeather = null;
      skyWeatherAt = null;
      notifyListeners();
      return null;
    }
    notifyListeners();
    return refreshSkyWeather(ask: true);
  }

  /// Aktion aus einer Mitteilung („Freigeben“, „Ja“, „Nein“). true = erledigt, false = keine solche Aktion.
  Future<bool> handleNoticeAction(String a) async {
    final i = a.indexOf(':');
    if (i < 0) return false;
    final what = a.substring(0, i);
    if (what == 'pilotyes' || what == 'pilotno') {
      // Antwort auf „Soll ich … klicken?“ aus der Mitteilung
      final c = _pilotConfirm;
      if (c != null && !c.isCompleted) c.complete(what == 'pilotyes');
      return true;
    }
    if (what == 'calmove' || what == 'calkeep' || what == 'route') {
      if (what != 'calkeep') unawaited(_eventHintAction(what, a.substring(i + 1)));
      return true;
    }
    if (what == 'flowok' || what == 'flowno') {
      flows.answerApproval(a.substring(i + 1), ok: what == 'flowok');
      return true;
    }
    if (what == 'magnitude') {
      unawaited(addMagnitude().then((p) => notifyUser(
          NotifyKind.info,
          'Magnitude',
          p == null
              ? tr('Magnitude antwortet nicht – läuft die App bzw. „magnitude serve“?')
              : '${tr('Eingebunden')}: ${p.model}. ${tr('Deine anderen Geräte nutzen es verschlüsselt über den Belvin-Rechner.')}',
          source: 'magnitude')));
      return true;
    }
    if (what == 'quality') {
      pendingLaunch.value = 'quality';
      return true;
    }
    if (what == 'goalwork' || what == 'goaltalk' || what == 'goalplan') {
      final g = goals.goals.where((x) => x.id == a.substring(i + 1)).firstOrNull;
      if (g == null) return true;
      pendingLaunch.value = what == 'goalplan' ? 'goals' : 'showchat';
      if (what == 'goaltalk') {
        unawaited(discussGoal(g));
      } else if (what == 'goalplan') {
        unawaited(replanGoal(g));
      } else {
        final st = g.steps.where((x) => !x.done && x.agent && x.note.isEmpty).firstOrNull ?? g.next;
        if (st != null) unawaited(workOnStep(g, st));
      }
      return true;
    }
    if (!const {'approve', 'yes', 'no'}.contains(what)) return false;
    final conv = conversations.where((c) => c.id == a.substring(i + 1)).firstOrNull;
    if (conv == null || isLocked(conv)) return true;
    selectConversation(conv);
    final entry = conv.entries.lastOrNull;
    if (entry == null || entry.role != 'assistant') return true;
    if (what == 'approve') {
      final idx = entry.actions.indexWhere((x) => x['status'] == 'pending');
      if (idx >= 0) await runAction(entry, idx, approval: 'Du hast in der Mitteilung „Freigeben“ getippt');
    } else if (yesNoQuestion(entry.text) && !running) {
      unawaited(send(what == 'yes' ? tr('Ja') : tr('Nein'), target: conv));
    }
    return true;
  }

  /// Knöpfe für die Mitteilung zu einer fertigen Antwort: Freigeben bei offener Aktion, Ja/Nein bei einer Ja-Nein-Frage.
  static List<(String, String)> noticeActions(Conversation conv, ChatEntry answer) {
    if (answer.actions.any((x) => x['status'] == 'pending')) return [('Freigeben', 'approve:${conv.id}')];
    if (yesNoQuestion(answer.text)) return [('Ja', 'yes:${conv.id}'), ('Nein', 'no:${conv.id}')];
    return const [];
  }

  /// Was als Nächstes von selbst läuft: geplante Aufgabe oder Ablauf mit Zeitplan (Titel, Zeitpunkt).
  (String, DateTime)? nextAutomatic([DateTime? at]) {
    final now = at ?? DateTime.now();
    (String, DateTime)? best;
    void take(String title, DateTime? d) {
      if (d != null && (best == null || d.isBefore(best!.$2))) best = (title, d);
    }

    for (final p in prompts) {
      take(tr(p.title), p.nextAfter(now));
    }
    for (final f in flows.flows) {
      take(f.name, f.nextAfter(now));
    }
    return best;
  }

  void _checkSchedule() {
    if (!initialized || resting) return;
    _checkSnoozed();
    unawaited(refreshNextEvent());
    unawaited(_checkEventWatch());
    unawaited(refreshSkyWeather());
    unawaited(_syncFeedFromDisk());
    // Watchlist braucht kein Modell (Zusammenfassen wartet selbst auf eine freie Engine); offline pausiert
    if (deviceOnline) unawaited(watchlist.checkDue());
    if (running || status == EngineStatus.loading) return;
    flows.checkDue();
    final now = DateTime.now();
    for (final p in prompts) {
      if (p.isDue(now)) {
        unawaited(_runDueOnBestDevice(p, now));
        return; // einer nach dem anderen
      }
    }
    if (deviceOnline && canChat) {
      final d = liveDocs.docs.where((x) => x.isDue(now) && File(x.path).existsSync()).firstOrNull;
      if (d != null) {
        unawaited(refreshLiveDoc(d));
        return;
      }
    }
    if (_promptQueue.isNotEmpty) {
      // erst herausnehmen, dann suchen (früher lief removeAt je Eintrag der Liste → RangeError)
      final id = _promptQueue.removeAt(0);
      final p = prompts.where((x) => x.id == id).firstOrNull;
      if (p != null) unawaited(runPrompt(p, automated: true));
    }
  }

  // ------------------------------------------------------------ Herzschlag → Ablauf „Aufpassen“

  /// Früherer eigener Herzschlag (1.100.0): einmalig in einen Ablauf „Aufpassen“ umwandeln.
  Future<void> _migrateHeartbeat() async {
    final h = settings.heartbeat;
    if (h.isEmpty) return;
    final list = '${h['list'] ?? ''}';
    if (h['on'] == true || list.trim().isNotEmpty) {
      final wf = flows.guardFlow(
        name: 'Aufpassen',
        list: list,
        every: (h['every'] as num?)?.toInt() ?? 60,
        fromHour: (h['from'] as num?)?.toInt() ?? 7,
        toHour: (h['to'] as num?)?.toInt() ?? 22,
        on: h['on'] == true,
      );
      await flows.upsert(wf);
      appLog('Prozesse', 'Herzschlag als Ablauf „Aufpassen“ übernommen');
    }
    h.clear();
    await storage.saveSettings(settings);
  }

  /// Wartet auf ein geladenes Modell (lädt bei Bedarf das zuletzt genutzte).
  Future<bool> _ensureEngine() async {
    for (var i = 0; i < 600 && status == EngineStatus.loading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (engine != null) return true;
    final m = models.where((x) => x.id == settings.lastModelId).firstOrNull ?? models.firstOrNull;
    if (m == null) return false;
    await loadModel(m);
    return engine != null;
  }

  /// Führt einen gespeicherten Prompt in einem neuen Chat aus.
  bool _claiming = false;

  /// Geplante Aufgabe auf dem passenden Gerät: Mac (großes Modell, Strom) zuerst; das Handy wartet ein paar Minuten
  /// und übernimmt nur, wenn kein anderes Gerät sie schon hat. Ohne Server-Absprache läuft sie wie bisher hier.
  Future<void> _runDueOnBestDevice(SavedPrompt p, DateTime now) async {
    if (_claiming) return;
    final due = p.lastDueBefore(now) ?? now;
    if (device.isMobile && sync.canShare && now.difference(due) < const Duration(minutes: 3)) return; // Mac hat Vorrang
    _claiming = true;
    try {
      final r = await sync.claimRun('prompt:${p.id}:${due.toIso8601String()}');
      if (r != null && !r.mine) {
        p.lastRun = now;
        p.lastDevice = r.owner;
        await storage.savePrompts(prompts);
        appLog('Prompts', '„${p.title}“ läuft auf „${r.owner}“ – Ergebnis kommt über den Abgleich');
        notifyListeners();
        return;
      }
      p.lastDevice = r == null ? null : (sync.config.deviceName.isEmpty ? null : sync.config.deviceName);
    } finally {
      _claiming = false;
    }
    final conv = await runPrompt(p, automated: true);
    if (conv != null) {
      unawaited(sync.claimRun('prompt:${p.id}:${due.toIso8601String()}', done: true));
      if (sync.canShare) unawaited(sync.syncServer(quiet: true)); // Ergebnis gleich zu den anderen Geräten
    }
  }

  Future<Conversation?> runPrompt(SavedPrompt p, {bool automated = false}) async {
    if (running) {
      if (automated && !_promptQueue.contains(p.id)) _promptQueue.add(p.id);
      return null;
    }
    if (p.id == meetingPrepId) {
      p.lastRun = DateTime.now();
      await storage.savePrompts(prompts);
      return prepareMeetings(automated: automated);
    }
    p.lastRun = DateTime.now();
    await storage.savePrompts(prompts);
    unawaited(_syncAlarms());
    // Skill mit Zeitplan: den Skill aufrufen (Anleitung, Format, Werkzeuge kommen aus dem Skill)
    final planSkill = skills.forPrompt(p.id);
    final title = planSkill?.name ?? p.title;
    final runText = planSkill != null ? '/${planSkill.command}' : p.text;
    if (planSkill != null && !planSkill.enabled) {
      planSkill.enabled = true;
      skills.upsert(planSkill);
    }
    if (!await _ensureEngine()) {
      if (automated && p.notify) {
        await notifyUser(NotifyKind.warnung, '${p.title} fehlgeschlagen', 'Kein Sprachmodell geladen – ohne Modell läuft der Prompt nicht.',
            source: 'prompt:${p.id}');
      }
      statusMessage = 'Kein Sprachmodell für „${p.title}“.';
      notifyListeners();
      return null;
    }
    // Während auf das Modell gewartet wurde, hast du etwas gefragt: dann später – nie in deinen offenen Chat
    if (running) {
      if (!_promptQueue.contains(p.id)) _promptQueue.add(p.id);
      appLog('Prompts', '„${p.title}“ wartet, bis die laufende Antwort fertig ist');
      return null;
    }
    final now = DateTime.now();
    final stamp = '${now.day}.${now.month}. ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    // Routine (mit Zeitplan): immer derselbe Chat, nur die Ergebnisse. Vorlage ohne Zeitplan: neuer Chat.
    final routine = p.schedule != ScheduleKind.off;
    final Conversation conv;
    if (routine) {
      conv = planConversation(p, title);
    } else {
      current = null;
      conv = _ensureConversation();
      conv.title = '${p.title} · $stamp';
    }
    // Der Agent dieser Aufgabe gilt nur hier. Früher wurde dafür der Standard umgestellt – brach die App dabei ab, blieb er so.
    final own = profiles.any((x) => x.id == p.profileId) ? p.profileId : null;
    if (own != null || routine) conv.profileId = own ?? 'assistant';
    if (p.allowInternet) conv.internetAllowed = true;
    // von Hand gestartet: den Routinen-Chat zeigen
    if (routine && !automated) {
      current = conv;
      notifyListeners();
    }
    final before = conv.entries.length;
    await send(runText, target: routine ? conv : null, noHistory: routine);
    if (routine) _keepOnlyOutput(conv, before, 'Ergebnis $stamp', origin: '⏱ $title', originId: 'prompt:${p.id}');
    // Ergebnis immer in die Benachrichtigungen (von dort als Chat zu öffnen); „Benachrichtigen“ aus = ohne Push
    if (automated) {
      final answer = conv.entries.lastOrNull;
      final text = answer?.error ?? answer?.text ?? '';
      final short = text.replaceAll(RegExp(r'[#*_`>|]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
      final kind = answer?.error != null
          ? NotifyKind.warnung
          : (p.notifyKind == 'auto' ? NotifyKind.ergebnis : NotifyKindX.parse(p.notifyKind, fallback: NotifyKind.ergebnis));
      final head = answer?.error != null ? '$title fehlgeschlagen' : title;
      final body = short.length > 240 ? '${short.substring(0, 240)}…' : short;
      if (p.notify) {
        await notifyUser(kind, head, body, target: conv.id, source: 'prompt:${p.id}');
      } else {
        await notifier.send(kind, head, body, target: conv.id, source: 'prompt:${p.id}', inboxOnly: true);
      }
    }
    notifyListeners();
    return conv;
  }

  // ------------------------------------------------------------ Routinen-Chats

  static const _morningNewsLine = 'dann Nachrichten: 2–3 Sätze Überblick ohne Links und ohne Liste der Meldungen – '
      'die Meldungen sieht der Nutzer als Karten nach Thema. Erfinde keine Meldungen oder Links.';

  /// Die zentrale Sammlung: alles, was von selbst läuft (Abläufe, geplante Aufgaben, Beobachtungen, externe Aufrufe)
  /// und Gespräche, die ohne offenen Chat begonnen werden – statt je einem eigenen Chat.
  static const feedId = 'ergebnisse';
  static const feedTitle = '📥 Ergebnisse';
  static const feedMax = 300;

  /// Chats, die von selbst laufen (Sammlung, geplante Aufgaben wie die Morgen-Übersicht, Abläufe, Automatik):
  /// erscheinen nie zwischen deinen Chats (Reiter, Startbild, Liste) – nur über Benachrichtigungen, Verlauf „Automatisch“
  /// und die Aufgaben-Seite.
  static bool isRoutineChat(Conversation c) =>
      c.id == feedId ||
      c.id.startsWith('routine-') ||
      c.id.startsWith('plan-') ||
      c.id.startsWith('live-') ||
      c.id.startsWith('flowrun-') ||
      c.id == 'automatik' ||
      c.id == 'mcp-extern';

  Conversation get feed {
    var c = conversations.where((x) => x.id == feedId).firstOrNull;
    if (c == null) {
      c = Conversation(id: feedId, title: feedTitle);
      conversations.insert(0, c);
    }
    return c;
  }

  /// Live-Dokument neu erstellen: Auftrag im eigenen Hintergrund-Chat, neue Datei über die alte kopieren
  /// (Name und Ort bleiben), Ergebnis in die Benachrichtigungen.
  Future<String> refreshLiveDoc(LiveDoc d) async {
    if (running) return isEnglish ? 'Busy – try again in a moment.' : 'Gerade beschäftigt – gleich nochmal.';
    final id = 'live-${d.id}';
    var conv = conversations.where((x) => x.id == id).firstOrNull;
    if (conv == null) {
      conv = Conversation(id: id, title: 'Live: ${d.name}', internetAllowed: true);
      conversations.insert(0, conv);
    }
    d.lastRun = DateTime.now(); // auch bei Fehler nicht sofort wiederholen
    await liveDocs.save();
    final before = conv.entries.length;
    await send(liveDocPrompt(d, english: isEnglish), target: conv, noHistory: true);
    final answer = conv.entries.length > before ? conv.entries.last : null;
    final ext = d.name.split('.').last.toLowerCase();
    final fresh = answer?.files.where((f) => f.toLowerCase().endsWith('.$ext') && f != d.path).lastOrNull;
    if (fresh == null || !File(fresh).existsSync()) {
      d.lastError = answer?.error ?? (isEnglish ? 'No new file was created.' : 'Es wurde keine neue Datei erstellt.');
      await liveDocs.save();
      await notifier.send(NotifyKind.warnung, isEnglish ? 'Live document not updated' : 'Live-Dokument nicht aktualisiert',
          '${d.name}: ${d.lastError}', target: conv.id, source: 'live:${d.id}', inboxOnly: true);
      return d.lastError!;
    }
    try {
      // alte Fassung als Schnappschuss (Rückgängig), dann ersetzen
      final snap = await EditFileTool.snapshot(File(d.path), File(d.path).parent);
      await File(fresh).copy(d.path);
      final meta = File('${File(fresh).parent.path}/.${fresh.split(Platform.pathSeparator).last}.junels.json');
      if (await meta.exists()) await meta.copy('${File(d.path).parent.path}/.${d.name}.junels.json');
      if (snap != null) {
        unawaited(logActivity(Activity(
            kind: 'file',
            title: isEnglish ? 'Live document updated' : 'Live-Dokument aktualisiert',
            detail: d.name,
            approval: isEnglish ? 'Keep up to date' : 'Aktuell halten',
            conversationId: conv.id,
            undo: {'op': 'snapshot', 'file': d.path, 'snap': snap})));
      }
    } catch (e) {
      d.lastError = '$e';
      await liveDocs.save();
      return d.lastError!;
    }
    d.lastError = null;
    await liveDocs.save();
    final what = (answer?.text ?? '').replaceAll(RegExp(r'[#*_`>|]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    await notifyUser(NotifyKind.ergebnis, isEnglish ? 'Updated: ${d.name}' : 'Aktualisiert: ${d.name}',
        what.length > 200 ? '${what.substring(0, 200)}…' : what,
        target: conv.id, source: 'live:${d.id}');
    notifyListeners();
    return isEnglish ? 'Updated.' : 'Aktualisiert.';
  }

  /// Früher: ein Chat je Routine. Jetzt landet alles in der Sammlung „Ergebnisse“ (Name bleibt für alte Aufrufer).
  Conversation routineConversation(String id, String title) => feed;

  /// Geplanter Prompt (z. B. Morgen-Übersicht): ein eigener, fortlaufender Chat – immer derselbe.
  Conversation planConversation(SavedPrompt p, String title) {
    final id = 'plan-${p.id}';
    var c = conversations.where((x) => x.id == id).firstOrNull;
    if (c == null) {
      c = Conversation(id: id, title: title);
      conversations.insert(0, c);
    } else if (c.title != title) {
      c.title = title;
    }
    return c;
  }

  /// Herkunft für Gespräche, die in der Sammlung laufen (Gesprächsmodus ohne offenen Chat)
  ({String origin, String id})? feedTag;

  /// Beginn deines letzten gesprochenen Satzes (Zeit im Verlauf).
  DateTime? voiceSpokenAt;

  /// Schnellantworten (Wetter, Kurs, Link …) gehören auch zum laufenden Gespräch, nicht als lose Karten daneben.
  void tagVoice(Conversation c, DateTime from) {
    final tag = feedTag;
    if (tag == null) return;
    var changed = false;
    for (final e in c.entries.reversed.take(12)) {
      if (e.originId != null || e.time.isBefore(from.subtract(const Duration(seconds: 1)))) continue;
      e
        ..origin = tag.origin
        ..originId = tag.id;
      changed = true;
    }
    if (changed) unawaited(storage.saveConversation(c));
  }

  /// Filter der Sammlung (originId-Präfix wie 'flow:', 'prompt:', 'voice:', 'watch:', 'mcp') – null = alles
  final feedFilter = ValueNotifier<String?>(null);

  /// Noch nicht angesehenes Ergebnis? Was älter als eine Woche ist, drängt sich nicht mehr auf.
  bool feedIsNew(ChatEntry e) {
    final seen = settings.feedSeen;
    return e.role == 'assistant' &&
        (seen == null || e.time.isAfter(seen)) &&
        !settings.feedRead.contains(e.time.microsecondsSinceEpoch) &&
        DateTime.now().difference(e.time) < const Duration(days: 7);
  }

  int get feedUnread => conversations.where((x) => x.id == feedId).firstOrNull?.entries.where(feedIsNew).length ?? 0;

  /// Einzelne Ergebnisse angesehen – gilt nach dem Abgleich auf allen Geräten.
  void markFeedRead(Iterable<ChatEntry> entries) {
    final fresh = [for (final e in entries) if (feedIsNew(e)) e];
    if (fresh.isEmpty) return;
    settings.feedRead = {...settings.feedRead, for (final e in fresh) e.time.microsecondsSinceEpoch};
    unawaited(storage.saveSettings(settings));
    _syncInboxSoon();
    scheduleMicrotask(() => notifier.settle(
          read: (i) => (i.target == feedId || fresh.any((e) => e.originId != null && i.source == e.originId)) && fresh.any((e) => i.at.difference(e.time).abs() < const Duration(minutes: 15)),
          done: (_) => false,
        ));
    notifyListeners();
  }

  /// Alle Ergebnisse gelten als angesehen.
  void markFeedSeen() {
    if (feedUnread == 0) return;
    settings
      ..feedSeen = DateTime.now()
      ..feedRead = {};
    unawaited(storage.saveSettings(settings));
    _syncInboxSoon();
    scheduleMicrotask(_settleFeedNotes);
    notifyListeners();
  }

  /// „Alles gelesen“ im Zeitlauf: Ergebnisse, Meldungen und Chats mit neuer Antwort. Was auf dich wartet, bleibt.
  void markAllSeen() {
    markFeedSeen();
    for (final c in conversations) {
      if (c.id != feedId && c.updated.isAfter(c.seen) && const {ChatHint.answer, ChatHint.question, ChatHint.error}.contains(chatHint(c))) _markSeen(c);
    }
    notifier.markAllRead();
    notifyListeners();
  }

  void openFeed([String? filter]) {
    feedFilter.value = filter;
    current = feed;
    notifyListeners();
  }

  /// Kürzen auf die neuesten Einträge
  void trimFeed() {
    final f = feed;
    if (f.entries.length > feedMax) f.entries.removeRange(0, f.entries.length - feedMax);
  }

  /// Einmalig: alte Routinen-Chats in die Sammlung übernehmen (Herkunft = alter Chat-Titel)
  Future<void> _mergeRoutineChats() async {
    final old = conversations.where((c) => c.id != feedId && isRoutineChat(c)).toList();
    if (old.isEmpty) return;
    final f = feed;
    for (final c in old) {
      for (final e in c.entries) {
        e.origin ??= c.title;
        if (c.id.startsWith('flowrun-')) e.originId ??= 'flow:${c.id.substring(8)}';
        if (c.id.startsWith('routine-')) e.originId ??= 'prompt:${c.id.substring(8)}';
      }
      f.entries.addAll(c.entries);
      conversations.remove(c);
      await storage.deleteConversation(c.id);
    }
    f.entries.sort((a, b) => a.time.compareTo(b.time));
    trimFeed();
    f.updated = DateTime.now();
    await storage.saveConversation(f);
  }

  /// Android: geplante Aufgaben laufen auch im Hintergrund-Prozess und schreiben die Sammlung auf die Platte.
  /// Neue Einträge von dort übernehmen, bevor die offene App sie mit ihrem Stand überschreibt.
  DateTime? _feedDiskSeen;
  Future<void> _syncFeedFromDisk() async {
    if (headless) return;
    try {
      final f = File('${storage.chatsDir.path}/$feedId.json');
      if (!await f.exists()) return;
      final m = await f.lastModified();
      if (_feedDiskSeen != null && !m.isAfter(_feedDiskSeen!)) return;
      _feedDiskSeen = m;
      final disk = Conversation.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
      final mine = feed;
      String key(ChatEntry e) => '${e.role}|${e.time.microsecondsSinceEpoch}';
      final have = {for (final e in mine.entries) key(e)};
      final add = [for (final e in disk.entries) if (!have.contains(key(e)) && e.text.trim().isNotEmpty) e];
      if (add.isEmpty) return;
      mine.entries
        ..addAll(add)
        ..sort((a, b) => a.time.compareTo(b.time));
      trimFeed();
      mine.updated = DateTime.now();
      await storage.saveConversation(mine);
      _feedDiskSeen = await f.lastModified();
      notifyListeners();
    } catch (_) {}
  }

  /// Letzter Eintrag einer Herkunft in der Sammlung (z. B. Ergebnis eines Ablaufs)
  ChatEntry? lastFeedEntry(String originId) => feed.entries.where((e) => e.originId == originId && e.role == 'assistant').lastOrNull;

  /// Nur das Ergebnis behalten: die Frage (Prompt) der Routine entfernen, Zeitpunkt vermerken, ältere Läufe kürzen.
  void _keepOnlyOutput(Conversation conv, int before, String label, {String? origin, String? originId}) {
    final added = conv.entries.sublist(before.clamp(0, conv.entries.length));
    for (final e in added.where((e) => e.role == 'user').toList()) {
      conv.entries.remove(e);
    }
    for (final e in added.where((e) => e.role == 'assistant')) {
      e
        ..via = label
        ..origin = origin ?? e.origin
        ..originId = originId ?? e.originId;
    }
    if (conv.id == feedId) {
      trimFeed();
    } else if (conv.entries.length > 40) {
      conv.entries.removeRange(0, conv.entries.length - 40);
    }
    conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
    unawaited(storage.saveConversation(conv));
    notifyListeners();
  }

  void openConversationById(String id) {
    for (final i in notifier.items) {
      if (i.target == id && !i.read) notifier.markRead(i);
    }
    if (id.startsWith('watch:') || id.startsWith('flow:') || id == 'selftest') {
      // direkt ins Thema: die Beobachtung bzw. den Prozess öffnen, nicht nur die Übersicht
      pendingLaunch.value = id;
      return;
    }
    if (id.startsWith('followup:')) {
      // Push „Termin vorbei“ angetippt → neuer Chat mit vorbereiteter Bitte
      final parts = id.split(':');
      var title = '';
      try {
        title = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      } catch (_) {}
      current = null;
      pendingInput.value = 'Schreib eine kurze Folgemail zum Termin „$title“. Zusagen und nächste Schritte: ';
      notifyListeners();
      return;
    }
    final c = conversations.where((x) => x.id == id).firstOrNull;
    if (c == null && (id.startsWith('routine-') || id.startsWith('flowrun-') || id == 'automatik' || id == 'mcp-extern')) {
      openFeed(id.startsWith('routine-') ? 'prompt:${id.substring(8)}' : id.startsWith('flowrun-') ? 'flow:${id.substring(8)}' : null);
      return;
    }
    if (c != null && !running) {
      current = c;
      notifyListeners();
    }
  }

  // ----------------------------------------------------------- Agenten-Lauf

  /// Schickt eine Nachricht an den Agenten.
  /// [voice]: Gesprächsmodus (kurze, gesprochene Antworten).
  /// [onAnswer]: bekommt den wachsenden Antworttext (für Vorlesen während des Schreibens).
  /// Welche Quellen eine Antwort hatte: Wissensbasis, Anhänge, Web-Tools – sonst das Modell.
  /// Wonach ein Schritt gesucht hat (Suchbegriffe – keine Adressen und keine Element-Nummern)
  static String _searchWords(StepLog st) => [
        for (final k in const ['query', 'text', 'suche', 'topic', 'thema'])
          if ('${st.args?[k] ?? ''}' case final v when v.isNotEmpty && !v.startsWith('http')) v,
      ].join(' ');

  List<SourceRef> _collectSources(ChatEntry answer, List<Attachment> docs, List<KnowledgeHit> ragHits, {String question = ''}) {
    final out = <SourceRef>[];
    final seen = <String>{};
    void add(SourceRef r) {
      // https://seite.at und https://seite.at/ sind dieselbe Quelle
      final key = '${r.kind}|${r.url != null && r.url!.startsWith('http') ? SourceRef.sameUrlKey(r.url!) : (r.url ?? r.label)}';
      if (seen.add(key)) out.add(r);
    }

    final urlRe = RegExp(r'https?://[^\s)\]>"]+');
    void addKb(String title, String url) =>
        url.startsWith('http') ? add(SourceRef('web', title.isEmpty ? url : title, url)) : add(SourceRef('doc', title.isEmpty ? url : title));

    // Wissensbasis nur, wenn die Antwort den Auszug wirklich benutzt hat – nicht jeder Treffer ist eine Quelle
    for (final h in ragHits) {
      if (knowledgeUsed(answer.text, question, h.chunk)) addKb(h.chunk.title, h.chunk.url);
    }
    for (final d in docs) {
      add(SourceRef('doc', d.name));
    }
    for (final st in answer.steps) {
      if (st.isError == true) continue;
      final obs = st.observation ?? '';
      switch (st.tool) {
        case 'web_fetch':
          final u = st.args?['url']?.toString();
          if (u != null && u.isNotEmpty) add(SourceRef('web', u, u));
        case 'web_search':
          // nur Treffer, die die Antwort auch nennt; sonst die ersten drei
          final urls = urlRe.allMatches(obs).map((m) => m.group(0)!).toList();
          final cited = urls.where((u) => answer.text.contains(Uri.tryParse(u)?.host ?? '\u0000')).toList();
          for (final u in (cited.isNotEmpty ? cited : urls.take(3))) {
            add(SourceRef('web', u, u));
          }
        case 'knowledge_search':
          for (final m in RegExp(r'\[\d+\] (.+?) – (\S+)').allMatches(obs)) {
            addKb(m.group(1)!, m.group(2)!);
          }
        case 'calculator':
          add(SourceRef('tool', 'Rechner'));
        case 'weather':
          add(SourceRef('web', 'Open-Meteo', 'https://open-meteo.com'));
        case 'browser':
          // Quelle ist die Seite, die Belvin gelesen hat – nicht, was dort sonst noch verlinkt war, und nie die Suchmaschine
          final page = pageOf(obs);
          if (page != null && !isSearchEngine(page.url)) add(SourceRef('web', page.title.isEmpty ? page.url : page.title, page.url));
        case 'news' || 'site_search':
          for (final c in contextCards(obs, tool: st.tool!, asked: question, answer: answer.text).where((c) => c.link.isNotEmpty).take(4)) {
            add(SourceRef('web', c.link, c.link));
          }
        case 'calendar_list' || 'calendar_add' || 'calendar_change':
          add(SourceRef('tool', 'Kalender'));
        case 'contacts_search' || 'compose_email' || 'compose_whatsapp' || 'call_phone':
          add(SourceRef('tool', 'Adressbuch'));
        case 'file_search' || 'file_rename' || 'file_move':
          add(SourceRef('tool', 'Dateien'));
        case 'datetime':
          add(SourceRef('tool', 'Uhr des Geräts'));
        case 'read_file' || 'text_search' || 'json_query':
          final n = st.args?['name']?.toString() ?? st.args?['file']?.toString();
          if (n != null && n.isNotEmpty) add(SourceRef('doc', n));
      }
    }
    if (out.isEmpty) {
      add(SourceRef('model', loadedModel?.displayName ?? 'Sprachmodell'));
    }
    return out;
  }

  Future<void> send(String input,
      {bool voice = false,
      void Function(String text, bool done)? onAnswer,
      void Function(String tool)? onToolStart,
      Conversation? target,
      bool noHistory = false,
      List<Attachment>? withDocs,
      bool forceCloud = false,
      bool forceStrong = false,
      String? shown}) async {
    _stopWarming();
    if (!canChat && !forceCloud || input.trim().isEmpty) {
      onAnswer?.call('', true);
      return;
    }
    final stepHelp = voice || headless || noHistory || onAnswer != null || withDocs != null || attachments.isNotEmpty || (target ?? current) == null || running
        ? null
        : wantsStepHelp(input, guideTextIn(target ?? current)?.steps ?? const []);
    if (stepHelp == null && !voice && onAnswer == null && target == null && withDocs == null && attachments.isEmpty && _openPageOf(input)) return;
    // Gespräch: nichts vorlesen, was nicht Antwort ist – keine Gedanken über Anweisungen, nichts aus dem
    // Systemprompt, kein Nachsprechen dessen, was du gerade gesagt hast
    if (voice && onAnswer != null) {
      final raw = onAnswer;
      onAnswer = (t, done) => raw(cleanSpokenAnswer(t, userInput: input, hidden: [voiceTurnHint(), _voiceHidden ?? '']), done);
    }
    // Belvin zieht sich passend zur Anfrage an – und nach der Antwort eine Weile später wieder um
    final wear = settings.costumeByTask && !noHistory ? costumeForRequest(input) : null;
    if (wear != null) {
      _costumeTimer?.cancel();
      junelsTaskCostume.value = wear;
    }
    // Vertippt oder von der Autokorrektur verdreht („US Case“, „Uwe Case“)? Richtig verstehen und es dazusagen
    final meant = shown == null && stepHelp == null ? fixGarbledTerm(input) : null;
    if (meant != null) {
      appLog('Eingabe', 'Verstanden als: $meant');
      shown = input.trim();
      _understood[meant.trim()] = input.trim();
      input = meant;
    }
    _shown = shown == null ? null : (input.trim(), shown);
    try {
      await _send(input,
          voice: voice, onAnswer: onAnswer, onToolStart: onToolStart, target: target, noHistory: noHistory, withDocs: withDocs, forceCloud: forceCloud, forceStrong: forceStrong);
      if (computerTool.touched && !float.busy && !headless && !running) unawaited(float.finished());
      // Chat: Hat Belvin im Web gesucht und rät dann doch nur zum Selbersuchen, macht er im Browser weiter
      final conv = target ?? current;
      final last = conv?.entries.lastOrNull;
      if (!voice && onAnswer == null && !noHistory && !headless && !running && conv != null && last != null && last.role == 'assistant' &&
          last.error == null && last.originId == null && conv.internetAllowed && !isRoutineChat(conv) && !_longWork.contains(conv.id) &&
          !_carrying && !last.text.contains('_(gestoppt') &&
          last.steps.any((st) => const {'web_search', 'web_fetch', 'site_search', 'browser'}.contains(st.tool)) && handsBack(last.text, strict: true)) {
        _carrying = true;
        try {
          await _carryOn(conv, input.trim());
        } finally {
          _carrying = false;
        }
      }
    } finally {
      _shown = null;
      if (wear != null) {
        _costumeTimer?.cancel();
        _costumeTimer = Timer(const Duration(seconds: 45), () {
          if (junelsTaskCostume.value == wear) junelsTaskCostume.value = null;
        });
      }
    }
  }

  Timer? _costumeTimer;

  /// Skill aus einer Anweisung (Prompt) – Eingaben werden beim Aufruf abgefragt (Webseite, Text …).
  /// So entstehen auch „Bau mir ein Interactive: <Anweisung>“ und das Schnell-Anlegen bei den Skills.
  Skill skillFromPrompt(String prompt, {String? title, List<MiniField>? inputs}) {
    final p = prompt.trim();
    final name = (title ?? '').trim().isEmpty ? promptTitle(p) : title!.trim();
    final ins = inputs ?? promptInputs(p);
    final firstSentence = p.split(RegExp(r'(?<=[.!?])\s|\n')).firstWhere((x) => x.trim().length > 15, orElse: () => p).trim();
    final s = Skill(
      id: 'u-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      slug: skills.uniqueSlug(name),
      when: firstSentence.length > 180 ? '${firstSentence.substring(0, 180)}…' : firstSentence,
      instructions: p,
      inputs: ins.map((f) => f.type == 'text' ? f.name : '${f.name}:${f.type}').join(', '),
      icon: 'play_circle',
      auto: false,
    );
    skills.upsert(s);
    return s;
  }

  /// Frühere Auftrags-Interactives (Mini-Apps mit Anweisung) sind jetzt Skills mit Eingaben – einmalig umziehen.
  Future<void> _migratePromptGadgets() async {
    final old = [for (final a in miniApps.apps) if (a.isPrompt) a];
    for (final a in old) {
      final builtin = switch (a.source) { 'junels:ux-check' => true, 'junels:text-polish' => true, _ => false };
      if (!builtin) skillFromPrompt(a.prompt!, title: a.title, inputs: a.fields);
      await miniApps.remove(a);
    }
    if (old.isNotEmpty) appLog('Skills', '${old.length} Auftrags-Gadget(s) in Skills mit Eingaben umgewandelt');
  }

  /// Anzeige für den nächsten Auftrag (Interactive-Aufruf): (Text an das Modell, was im Chat steht)
  (String, String)? _shown;
  /// Korrigierte Eingabe → was wirklich getippt wurde
  final _understood = <String, String>{};
  final _links = LinkChecker();

  static const _webTools = {'web_search', 'web_fetch', 'browser', 'site_search', 'news'};
  static bool _lookedUp(ChatEntry a) => a.steps.any((st) => _webTools.contains(st.tool) && st.isError != true &&
      (st.observation ?? '').isNotEmpty && !st.observation!.startsWith('Websuche ohne Ergebnis'));

  /// Alles, was eine Person belegen kann – ohne die Frage selbst: Fundstellen, Gedächtnis, frühere Nachrichten des Nutzers.
  String _peopleEvidence(Conversation conv, String input, ChatEntry answer, String extra) => [
        for (final st in answer.steps) if (st.isError != true) st.observation ?? '',
        extra,
        memory.promptBlock(canRecall: false),
        for (final e in conv.entries)
          if (e.role == 'user' && e.text.trim() != input.trim() && personAsked(e.text) == null && !RegExp(r'^\s*(gib|erklär|nenn|zeig|sag|erzähl|beschreib|infos?|tell|give|explain|describe)\b', caseSensitive: false).hasMatch(e.text)) e.text,
      ].join('\n');

  /// Letzte Kontrolle vor der Anzeige: unbekannte Personen nicht ausgeben, jeden Link aufrufen, Vertipper-Hinweis.
  /// Feste Regeln über jede Antwort: Datum, Fristen, Rechnungen, Anzahl, Doppeltes, Preisgrenze, Quellen.
  /// Eindeutiges wird richtiggestellt; den Rest bessert das Modell einmal nach, was dann noch offen ist, steht sichtbar darunter.
  Future<void> _outputCheck(AgentBackend? eng, String task, ChatEntry answer, String evidence, {bool voice = false}) async {
    final sw = Stopwatch()..start();
    OutputCheck look(String t) => checkOutput(task, t, now: DateTime.now(), evidence: evidence, english: isEnglish, linked: answer.sources.isNotEmpty || answer.cards.isNotEmpty);
    var r = look(answer.text);
    if (r.clean) return;
    final fixed = [...r.fixed];
    answer.text = r.text;
    var open = r.open;
    if (open.isNotEmpty && eng != null && !voice && answer.files.isEmpty && !answer.actions.any((a) => a['status'] == 'pending')) {
      statusMessage = isEnglish ? 'Correcting errors …' : 'Berichtige Fehler …';
      notifyListeners();
      try {
        final again = stripMetaPreamble(await _plainAsk(eng,
            outputFixPrompt(task: task, answer: answer.text, issues: open, now: DateTime.now(), evidence: relevantEvidence(answer.text, evidence, 4000)), maxTokens: 1800)).trim();
        final next = look(again);
        // nur übernehmen, wenn wirklich weniger falsch ist und nichts Unbelegtes dazukommt
        int loose(String t) => openClaims(t, '$evidence\n${answer.text}', said: task, now: DateTime.now()).where((c) => !c.confirmed).length;
        if (again.length >= answer.text.trim().length * 0.5 && !deniesCapability(again) && next.open.length < open.length && loose(again) == 0) {
          fixed.addAll([for (final o in open) if (!next.open.contains(o)) o]);
          answer.text = stripInventedLinks(next.text, '$task\n$evidence\n${answer.text}');
          open = next.open;
        }
      } catch (e) {
        appLog('Endkontrolle', 'Ausbessern nicht möglich: $e', error: true);
      } finally {
        statusMessage = null;
      }
    }
    appLog('Endkontrolle', '${fixed.length} berichtigt, ${open.length} offen: ${[...fixed, ...open].join(' | ')} (${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s)');
    if (voice) return;
    final before = answer.review;
    final earlier = [if (before?['ok'] == false) for (final n in before!['notes'] as List? ?? const []) '$n'];
    answer.review = open.isEmpty
        ? {'ok': false, 'notes': before?['fixed'] == false ? earlier : [...earlier, ...fixed], 'fixed': before?['fixed'] != false}
        : {'ok': false, 'notes': [...open, if (before?['fixed'] == false) ...earlier], 'fixed': false};
  }

  /// Land des Nutzers laut Einstellungen (Vorwahl): at, de, ch oder ''.
  String get homeCountry => countryOfDialCode(settings.countryCode);

  /// Nennt die Antwort Stellen aus dem falschen Land (z. B. „Deutsche Rentenversicherung“ für Österreich)?
  /// Mit Fundstellen wird sie einmal neu geschrieben, ohne Fundstellen zurückgehalten – falsche Regeln schaden mehr als keine.
  Future<void> _countryCheck(AgentBackend? eng, Conversation conv, String input, ChatEntry answer, String evidence) async {
    final said = [for (final e in conv.entries) if (e.role == 'user') e.text].reversed.take(2).join(' ');
    final q = '$input $said';
    final land = countryFor(q, homeCountry);
    final bad = foreignTraces(answer.text, q, land);
    if (bad.isEmpty) return;
    final name = countryNames[land]!;
    appLog('Fakten', 'Falsches Land: ${bad.take(5).join(', ')} – gefragt war $name', error: true);
    if (eng != null && evidence.trim().length > 400) {
      final proof = evidence.length > 6000 ? evidence.substring(0, 6000) : evidence;
      final again = cleanModelText(await _plainAsk(eng,
              'Frage: $input\n\nFUNDSTELLEN:\n$proof\n\n${countryRule(land)}\n'
              'Beantworte die Frage neu und nur mit den Fundstellen. Nicht vorkommen dürfen: ${bad.take(5).join(', ')}. Schreib nur die Antwort.',
              maxTokens: 900))
          .trim();
      if (again.length > 80 && foreignTraces(again, q, land).isEmpty) {
        answer.text = again;
        appLog('Fakten', 'Antwort für $name neu geschrieben');
        return;
      }
    }
    final place = officialPlace(q, land);
    answer
      ..text = isEnglish
          ? 'My draft contained rules from another country (${bad.take(3).join(', ')}). They do not apply in $name, so I am not showing it.'
              '${place == null ? '' : ' The right place is [${place.$1}](${place.$2}).'} Allow internet access for this chat and I will look it up there.'
          : 'Mein Entwurf enthielt Regeln aus einem anderen Land (${bad.take(3).join(', ')}). Die gelten in $name nicht, darum zeige ich ihn nicht.'
              '${place == null ? '' : ' Zuständig ist: [${place.$1}](${place.$2}).'} Gib das Internet für diesen Chat frei, dann schlage ich dort nach.'
      ..facts = null;
    answer.cards = [];
  }

  Future<void> _truthGate(AgentBackend? eng, Conversation conv, String input, ChatEntry answer,
      {String extra = '', bool voice = false, bool routine = false}) async {
    if (answer.error != null || answer.reaction != null || answer.text.trim().isEmpty) return;
    try {
      final evidence = [for (final st in answer.steps) if (st.isError != true) st.observation ?? '', extra].join('\n');
      if (!voice && answer.files.isEmpty) await _countryCheck(eng, conv, input, answer, evidence);
      await _outputCheck(eng, input, answer, evidence, voice: voice);
      // Nachgeschlagen: Zahlen und Namen, die in keiner Fundstelle stehen, werden genannt
      if (answer.facts == null && !voice && answer.files.isEmpty && _lookedUp(answer)) {
        final claims = openClaims(answer.text, evidence, said: [for (final e in conv.entries) if (e.role == 'user') e.text].join('\n'), now: DateTime.now());
        final loose = [for (final c in claims) if (!c.confirmed) c.text];
        if (claims.isNotEmpty) answer.facts = loose.isEmpty ? {'state': 'ok', 'n': claims.length} : {'state': 'open', 'open': loose.take(8).toList()};
        if (loose.isNotEmpty) appLog('Fakten', '${claims.length} Angaben geprüft, nicht belegt: ${loose.join(' | ')}');
      }
      // 1. Person ohne jeden Beleg
      final ghost = answer.files.isEmpty && answer.actions.isEmpty
          ? unsupportedPerson(input, answer.text, _peopleEvidence(conv, input, answer, extra))
          : null;
      if (ghost != null) {
        final looked = _lookedUp(answer);
        String? meant;
        if (eng != null && !voice) {
          final said = [for (final e in conv.entries) if (e.role == 'user') e.text].reversed.take(4).join(' | ');
          final g = (await _plainAsk(eng, 'Jemand hat „$ghost“ getippt. Eine Person dieses Namens ist nicht bekannt, vermutlich ein Tippfehler oder die Autokorrektur. '
                  'Seine letzten Nachrichten: $said\nWelcher Begriff war gemeint? Antworte nur mit dem Begriff, oder mit NEIN, wenn es keinen naheliegenden gibt.', maxTokens: 20))
              .replaceAll(RegExp(r'[„“".*]'), '').trim();
          if (looksLikeTypo(ghost, g)) meant = g;
        }
        appLog('Fakten', 'Antwort zurückgehalten: „$ghost“ steht in keiner Quelle${meant == null ? '' : ' – gemeint wohl „$meant“'}');
        answer
          ..text = isEnglish
              ? '${looked ? 'I found no reliable source for a person called “$ghost”' : 'I have no verified source for a person called “$ghost”'}, so I am not saying anything about them.'
                  '${meant != null ? ' Did you mean “$meant”?' : looked ? ' Is the spelling correct?' : ' Allow internet access for this chat and I will look it up – or check the spelling.'}'
              : '${looked ? 'Zu einer Person namens „$ghost“ finde ich keine verlässliche Quelle' : 'Zu einer Person namens „$ghost“ habe ich keine geprüfte Quelle'} – darum sage ich nichts über sie.'
                  '${meant != null ? ' Meintest du „$meant“?' : looked ? ' Stimmt die Schreibweise?' : ' Gib das Internet für diesen Chat frei, dann schlage ich nach – oder prüf die Schreibweise.'}'
          ..facts = null;
        answer.cards = [];
      } else if (routine) {
        // Routine ohne Zuschauer: Namen und Firmen, die nirgends stehen, weglassen
        final d = dropUngrounded(answer.text, '$input\n${_peopleEvidence(conv, input, answer, extra)}');
        if (d.dropped.isNotEmpty) {
          appLog('Fakten', 'Ohne Beleg weggelassen: ${d.dropped.join(', ')}');
          answer.text = '${d.text.trim()}\n\n_${isEnglish ? 'Left out because there is no source' : 'Ohne Beleg weggelassen'}: ${d.dropped.length}_';
        }
      } else if (answer.facts == null && !voice && !_lookedUp(answer) && describedPeople(answer.text).isNotEmpty) {
        answer.facts = {'state': 'memory'};
      }
      // 2. Links aufrufen
      await _checkLinks(conv, answer);
    } catch (e) {
      appLog('Fakten', 'Letzte Kontrolle nicht möglich: $e', error: true);
    }
    // 3. Vertipper: sagen, wie es verstanden wurde
    final typed = _understood.remove(input.trim());
    if (typed != null && !voice) {
      answer.text = '_${isEnglish ? 'Understood as' : 'Verstanden als'}: „${input.trim()}“_\n\n${answer.text}';
    }
  }

  Future<void> _checkLinks(Conversation conv, ChatEntry answer) async {
    if (conv.internetOff || !deviceOnline || !(conv.internetAllowed || _turnInternetAllowed || _lookedUp(answer))) return;
    final inText = linksIn(answer.text);
    final urls = <String>{
      ...inText,
      for (final s in answer.sources) if ((s.url ?? '').startsWith('http')) s.url!,
      for (final c in answer.cards.take(24)) if ((c['link'] ?? '').startsWith('http')) c['link']!,
    }.take(40).toList();
    if (urls.isEmpty) return;
    final sw = Stopwatch()..start();
    statusMessage = isEnglish ? 'Checking links …' : 'Prüfe Links …';
    notifyListeners();
    try {
      final res = await _links.checkAll(urls);
      final dead = {for (final e in res.entries) if (e.value == LinkState.dead) e.key};
      // Aus der Suche: Die Seite gibt es, sie lässt nur keine automatische Prüfung zu – kein Grund für einen Hinweis
      final known = {for (final s in answer.sources) if (s.url != null) SourceRef.sameUrlKey(s.url!), for (final c in answer.cards) if (c['link'] != null) SourceRef.sameUrlKey(c['link']!)};
      final open = [for (final u in inText) if (res[u] == LinkState.unknown && !known.contains(SourceRef.sameUrlKey(u))) Uri.parse(u).host.replaceFirst('www.', '')].toSet();
      final gone = [for (final u in inText) if (dead.contains(u)) u];
      answer.text = withoutLinks(answer.text, dead);
      answer.cards = [for (final c in answer.cards) if (!dead.contains(c['link'])) c];
      answer.sources.removeWhere((s) => s.url != null && dead.contains(s.url));
      final notes = [
        if (gone.isNotEmpty) isEnglish ? '${gone.length} link(s) removed – the page does not exist' : '${gone.length} Link(s) entfernt – die Seite gibt es nicht',
        if (open.isNotEmpty) isEnglish ? 'could not be checked: ${open.take(3).join(', ')}' : 'nicht prüfbar: ${open.take(3).join(', ')}',
      ];
      if (notes.isNotEmpty) answer.text = '${answer.text}\n\n_${notes.join(' · ')}_'.trim();
      appLog('Quellen', '${urls.length} Links aufgerufen, ${dead.length} tot${dead.isEmpty ? '' : ' (${dead.take(5).join(', ')})'}, '
          '${res.values.where((s) => s == LinkState.unknown).length} nicht prüfbar (${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s)');
    } finally {
      statusMessage = null;
    }
  }

  String? _shownFor(String input) {
    final s = _shown;
    if (s == null || s.$1 != input.trim()) return null;
    _shown = null;
    return s.$2;
  }

  Future<void> _send(String input,
      {bool voice = false,
      void Function(String text, bool done)? onAnswer,
      void Function(String tool)? onToolStart,
      Conversation? target,
      bool noHistory = false,
      List<Attachment>? withDocs,
      bool forceCloud = false,
      bool forceStrong = false}) async {
    // Hier arbeitet gerade ein Team: Der Text lenkt es um, statt daneben eine eigene Antwort zu beginnen
    final team = teamHere;
    if (team != null && target == null && !voice && onAnswer == null && withDocs == null && attachments.isEmpty && input.trim().isNotEmpty && !input.trim().startsWith('/')) {
      _steerTeam(team, current!, input.trim());
      return;
    }
    // In diesem Chat läuft schon eine parallele Antwort (der Hauptlauf ist frei): nicht doppelt antworten – vormerken
    final busyConv = target ?? current;
    if (!running && busyConv != null && _side.containsKey(busyConv.id)) {
      if (voice || onAnswer != null) {
        onAnswer?.call('', true);
        return;
      }
      final docs = List<Attachment>.of(withDocs ?? attachments);
      if (withDocs == null) _attachments.remove(busyConv.id);
      final ph = ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input), attachments: docs.map((d) => d.name).toList());
      busyConv.entries.add(ph);
      _queue.add((conv: busyConv, text: input.trim(), docs: docs, placeholder: ph));
      notifyListeners();
      return;
    }
    if (running) {
      // Im selben Chat: als Kommentar an den laufenden Auftrag geben – der Agent berücksichtigt ihn sofort
      final r = _runner, ans = _runningAnswer, here = current;
      if (!voice && onAnswer == null && r != null && ans != null && here != null && runningConvId == here.id &&
          withDocs == null && attachments.isEmpty && (_pilotRunning || ((pausedHere || !wantsRecheck(input)) && r.addNote(input.trim())))) {
        if (_pilotRunning) {
          // Web-Pilot: die Nachricht geht direkt in den Verlauf; wartet er gerade auf dich, macht er damit weiter
          _pilotNotes.add(input.trim());
          browser.finishHandOver(true);
        }
        final note = ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input));
        final i = here.entries.indexOf(ans);
        here.entries.insert(i < 0 ? here.entries.length : i, note);
        _noteEntries.add(note);
        appLog('Agent', 'Kommentar während der Arbeit: ${input.trim()}');
        // angehalten und umgelenkt: mit der neuen Vorgabe geht es gleich weiter
        if (pausedHere) resumeHere();
        notifyListeners();
        return;
      }
      // Läuft schon eine Antwort (in einem anderen Chat): Nachricht vormerken
      if (voice || onAnswer != null) {
        onAnswer?.call('', true);
        return;
      }
      // … außer dieser Chat läuft über Cloud/On-Prem: dann gleich parallel antworten
      if (target == null && withDocs == null && !noHistory && await _trySideSend(input.trim())) return;
      // Auftrag für einen bestimmten Chat (Routine, Ziel, Automatik): dort vormerken, nicht im gerade offenen Chat
      final c = target ?? _ensureConversation();
      final docs = List<Attachment>.of(target != null ? const <Attachment>[] : attachments);
      _attachments.remove(c.id);
      final ph = ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input), attachments: docs.map((d) => d.name).toList());
      c.entries.add(ph);
      _queue.add((conv: c, text: input.trim(), docs: docs, placeholder: ph));
      statusMessage = 'Wartet, bis die laufende Antwort fertig ist';
      notifyListeners();
      return;
    }
    // In der Sammlung getippt: eigener Chat zur Nachfrage, mit dem zuletzt angezeigten Ergebnis als Zusammenhang
    if (target == null && !voice && current?.id == feedId) {
      final f = feedFilter.value;
      final ctx = feed.entries
          .where((e) => e.role == 'assistant' && e.text.trim().isNotEmpty && (f == null || (e.originId ?? '').startsWith(f)))
          .lastOrNull;
      final c = Conversation(id: newId(), title: ctx?.origin == null ? 'Neuer Chat' : 'Nachfrage: ${ctx!.origin}');
      if (ctx != null) c.entries.add(ChatEntry.fromJson(ctx.toJson()));
      conversations.insert(0, c);
      current = c;
    }
    final conv = target ?? _ensureConversation();
    _sendConv = conv;
    // Hilfe bei einem Schritt der Anleitung in diesem Chat („Hilf mir bei Schritt 3“, „hilf mir dabei“)
    final guideText = voice || headless || noHistory || onAnswer != null || withDocs != null || attachments.isNotEmpty ? null : guideTextIn(conv);
    final wish = guideText == null ? null : wantsStepHelp(input, guideText.steps);
    if (wish != null && wish.step == null) {
      conv.entries
        ..add(ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input)))
        ..add(ChatEntry(role: 'assistant', text: isEnglish ? 'Gladly. Which step should I help you with?' : 'Gern. Bei welchem Schritt soll ich dir helfen?')..helpStep = 0);
      conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
      await storage.saveConversation(conv);
      notifyListeners();
      return;
    }
    final help = wish?.step;
    // Sofortbefehl (Uhrzeit, Timer, Erinnerung, Musik, App öffnen, Rechnen, Termine): kein Sprachmodell nötig
    if (help == null && !headless && !noHistory && !forceCloud && !forceStrong && (voice || onAnswer == null) && withDocs == null && attachments.isEmpty &&
        !isRoutineChat(conv) && !(Guide.of(conv)?.active ?? false) && skills.match(input) == null &&
        await _quickInstant(conv, input, onAnswer, voice: voice)) {
      return;
    }
    if (withDocs == null && attachments.isEmpty && !headless && profileSource(conv) == 'default' &&
        (conv.entries.isEmpty || pageAddressOf(input) != null || parseAppOrder(input) != null) && !_fitsDefaultProfile(input)) {
      final general = profiles.where((p) => p.id == 'assistant').firstOrNull;
      if (general != null) {
        appLog('Profil', '„${defaultProfile.name}“ passt nicht zu dieser Nachricht – „${general.name}“ übernimmt diesen Chat');
        conv.profileId = general.id;
      }
    }
    // Neuer Chat in einem Ordner mit Profil: dessen Internet-Vorgabe übernehmen
    if (conv.entries.isEmpty && conv.profileId == null && profileSource(conv) == 'folder') _applyProfileInternet(conv, profileFor(conv));
    if (!voice && !forceCloud) await _applyProfileModel(profileFor(conv));
    // „/job <Auftrag>“: beliebigen Auftrag als Web-Job erledigen lassen
    final jobCmd = RegExp(r'^/(job|erledige)\s+(.+)$', caseSensitive: false, dotAll: true).firstMatch(input.trim());
    if (jobCmd != null && !headless && !voice) {
      final job = webJobs.start(goal: jobCmd.group(2)!.trim());
      if (conv.id != feedId) {
        conv.entries
          ..add(ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input)))
          ..add(ChatEntry(
              role: 'assistant',
              originId: 'job:${job.id}',
              text: '🧭 Läuft als Web-Job – du kannst inzwischen weitermachen. Fortschritt hier und unter **Ergebnisse**.'));
        conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
        await storage.saveConversation(conv);
      }
      notifyListeners();
      return;
    }
    // „Danke“, „passt“, „ok“ nach einer Antwort: nur reagieren, kein Modell nötig
    final ack = voice || onAnswer != null || headless || noHistory ? null : ackReaction(input);
    if (ack != null && conv.entries.isNotEmpty && conv.entries.last.role == 'assistant' && attachments.isEmpty && withDocs == null) {
      conv.entries.add(ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input), reaction: ack));
      conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
      await storage.saveConversation(conv);
      notifyListeners();
      return;
    }
    // Skill: /befehl am Anfang oder automatisch erkannt (eigene Skills)
    // Amtsweg/Lebenslage ohne Adresse → Begleiten (offizielle Infos, dann gemeinsam durchs Formular)
    // „/team Auftrag“ geht immer an das Team, auch wenn ein Skill ähnlich heißt
    final toTeam = switch (teamCommandOf(input)) { final t? => teams.byCommand(t.$1) != null, _ => false };
    // Mehrere Dinge nachschlagen: kein selbst gewählter Skill dazwischen (außer du nennst den Ort: „auf Amazon“)
    final plainItems = !input.trimLeft().startsWith('/') && itemSearch(input) != null && !RegExp(r'\b(auf|bei|in|on) (google|amazon|geizhals|willhaben|ebay)', caseSensitive: false).hasMatch(input);
    // „/begleiten finde die besten TV …“ ohne Seite: das ist eine Recherche, kein Formular – normal im Web suchen
    final looseSearch = help == null && isLooseSearch(input) && !(Guide.of(conv)?.active ?? false);
    if (looseSearch) appLog('Agent', 'Begleiten ohne Seite – ich suche im Web');
    final skillHit = toTeam || help != null || plainItems || looseSearch ? null : skills.match(input) ??
        (voice ? skills.matchSpoken(input) : null) ??
        (wantsAmtsweg(input) && (skills.byCommand('begleiten')?.enabled ?? false) ? (skills.byCommand('begleiten')!, input) : null);
    final skill = skillHit?.$1;
    final skillTask = skillHit?.$2 ?? '';
    // Skill ist ein Ablauf: den Ablauf mit der Eingabe starten, Ergebnis kommt in diesen Chat
    if (skill != null && skill.runsFlow) {
      final wf = flows.flows.where((f) => f.id == skill.flowId).firstOrNull;
      if (wf != null) {
        await _runFlowSkill(conv, skill, wf, input, skillTask, onAnswer);
        return;
      }
    }
    // Mitschrift: ohne weiteren Auftrag die Aufnahme öffnen (mit Auftrag: normal, z. B. „/mitschrift als Word“)
    if (skill != null && skill.id == 'b-mitschrift' && skillTask.trim().isEmpty && !headless && !voice) {
      openTranscriberRequest.value++;
      return;
    }
    if (skill != null && skill.id == 'b-mitschrift' && voice) {
      onAnswer?.call(
          isEnglish
              ? 'To transcribe, end the conversation and start the transcription from the lightning menu.'
              : 'Für eine Mitschrift beende das Gespräch und starte sie im Blitz-Menü mit „Mitschrift starten“.',
          true);
      return;
    }
    // „Bau mir eine Mini-App / ein Interactive / einen Skill: <Anweisung>“ – ist das eine fertige Anweisung (Prompt), wird daraus
    // sofort ein Skill mit Eingaben. Er fragt erst beim Aufruf nach Webseite, Text …, statt jetzt danach zu fragen.
    if (help == null && !voice && !headless && conv.id != feedId) {
      final m = RegExp(r'^\s*(?:bau|erstell|mach|leg)\w*\s+(?:mir\s+)?(?:(?:eine?n?|ein)\s+)?(?:neue[sn]?\s+)?(mini-?app|gadget|interactive|skill)\s*[:\-–]\s*(.+)$',
              caseSensitive: false, dotAll: true)
          .firstMatch(input);
      final kind = m?.group(1)?.toLowerCase() ?? '';
      final body = m?.group(2)?.trim().replaceAll(RegExp(r'''^["'„“]+|["'“”]+$'''), '').trim();
      // GPX-/Touren-Karte: fertiges Interactive statt das Modell eine Seite schreiben zu lassen
      final gpxWanted = wantsGpxGadget(m == null ? input : body!) &&
          (m != null && kind != 'skill' || RegExp(r'gadget|interactive|mini-?app|tool|werkzeug', caseSensitive: false).hasMatch(input));
      if (gpxWanted) {
        final a = await miniApps.install(builtinMiniApps['gpx-tour']!, source: 'junels:gpx-tour', version: 1);
        conv.entries
          ..add(ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input)))
          ..add(ChatEntry(
              role: 'assistant',
              text: isEnglish
                  ? '🗺 Here is the gadget **${a.title}**: choose a GPX file – it shows the tour on OpenStreetMap with kilometres, '
                      'elevation gain, duration and an elevation profile; start and finish open in Google Maps. '
                      'The first time, allow the map tiles (tile.openstreetmap.org).'
                  : '🗺 Dafür gibt es das Interactive **${a.title}**: GPX-Datei wählen – es zeigt die Tour auf OpenStreetMap mit Kilometern, '
                      'Höhenmetern, Dauer und Höhenprofil; Start und Ziel öffnest du in Google Maps. '
                      'Beim ersten Öffnen die Kartenkacheln (tile.openstreetmap.org) freigeben.')
            ..apps = [a.id]);
        if (conv.title == 'Neuer Chat' || conv.title.length > 40) conv.title = '🗺 ${a.title}';
        conv.updated = DateTime.now();
        if (identical(conv, current)) conv.seen = conv.updated;
        await storage.saveConversation(conv);
        notifyListeners();
        onAnswer?.call('', true);
        return;
      }
      // Eine Anweisung (Prompt) wird ein Skill – beschreibt sie aber ein Werkzeug mit Oberfläche, baut Belvin ein Interactive
      if (body != null && looksLikePrompt(body) && (kind == 'skill' || !looksLikeApp(body))) {
        final sk = skillFromPrompt(body);
        final names = sk.inputNames;
        conv.entries
          ..add(ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input) ?? '🧩 ${isEnglish ? 'New skill' : 'Neuer Skill'}: ${sk.name}'))
          ..add(ChatEntry(
              role: 'assistant',
              skill: sk.name,
              text: isEnglish
                  ? '🧩 I saved this as the skill **${sk.name}** (`/${sk.command}`). When you start it, it asks for: $names – then I get to work. '
                      'You find it under Agent → Skills; you can also give it a schedule there.'
                  : '🧩 Daraus habe ich den Skill **${sk.name}** gemacht (`/${sk.command}`). Beim Starten fragt er nach: $names – dann lege ich los. '
                      'Du findest ihn unter Agent → Skills; dort kannst du ihm auch einen Zeitplan geben.'));
        if (conv.title == 'Neuer Chat' || conv.title.length > 40) conv.title = '🧩 ${sk.name}';
        conv.updated = DateTime.now();
        if (identical(conv, current)) conv.seen = conv.updated;
        await storage.saveConversation(conv);
        notifyListeners();
        onAnswer?.call('', true);
        return;
      }
    }
    // Web-Job-Skill: läuft selbstständig im Browser, Fortschritt als Karte (hier und in „Ergebnisse“)
    if (skill != null && (skill.job || skill.macro.isNotEmpty) && !headless) {
      final task = skillTask.trim();
      final job = webJobs.start(
          goal: task.isEmpty ? (skill.when.isNotEmpty ? skill.when : skill.name) : '$task${skill.when.isEmpty ? '' : ' (${skill.when})'}',
          skill: skill,
          params: skill.macro.isEmpty ? const {} : parseParams(task, [...skill.macroParams.keys], defaults: skill.macroParams));
      if (conv.id != feedId) {
        conv.entries
          ..add(ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input)))
          ..add(ChatEntry(
              role: 'assistant',
              skill: skill.name,
              originId: 'job:${job.id}',
              text: '🧭 **${skill.name}** läuft als Web-Job – du kannst inzwischen weitermachen. '
                  'Fortschritt hier und unter **Ergebnisse**.'));
        conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
        await storage.saveConversation(conv);
      }
      notifyListeners();
      // Im Gespräch: kurz sagen, dass es läuft (Ergebnis kommt in „Ergebnisse“ und als Mitteilung)
      onAnswer?.call(
          isEnglish
              ? 'Okay, I\'m running ${skill.name} as a web job. You\'ll find the result under Results – I\'ll let you know.'
              : 'Okay, ich starte ${skill.name} als Web-Job. Das Ergebnis findest du unter Ergebnisse, ich sage Bescheid.',
          true);
      return;
    }
    // Gedächtnis: Erinnerungen, die zur Frage passen, zählen als gebraucht – oft gebrauchte rücken in den Systemprompt
    if (!headless) unawaited(memory.noteUsage(input));
    // „Ruf beim … an und mach einen Termin“ → Anruf-Assistent (vorausgefüllt, der Nutzer bestätigt)
    final callAsk = skill == null && !headless && openCallAssistant != null ? parseCallRequest(input) : null;
    if (callAsk != null) {
      callAsk.myName = settings.callName;
      final txt = isEnglish
          ? 'I opened the call assistant. Check the details and when it suits you – then dial, and I\'ll do the talking.'
          : 'Ich habe den Anruf-Assistenten geöffnet. Prüf kurz Anliegen und Zeitfenster – dann wählen, und ich übernehme das Gespräch.';
      conv.entries
        ..add(ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input)))
        ..add(ChatEntry(role: 'assistant', text: txt));
      conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
      await storage.saveConversation(conv);
      notifyListeners();
      onAnswer?.call(txt, true);
      openCallAssistant!(callAsk);
      return;
    }
    // „/teamname Auftrag“: ein Agent-Team übernimmt (auch aus Zeitplan und Ablauf)
    if (help == null && skill == null && withDocs == null && attachments.isEmpty && await _quickTeam(conv, input, onAnswer)) return;
    // Einfache Wetterfrage: direkt Open-Meteo, fertiger Satz – kein Sprachmodell, ~1 s statt Minuten
    if (help == null && skill == null && !headless && withDocs == null && attachments.isEmpty && await _quickLink(conv, input, onAnswer, voice: voice)) return;
    if (help == null && skill == null && !headless && withDocs == null && attachments.isEmpty && await _quickWeather(conv, input, onAnswer)) return;
    // Gescannter Produkt-Barcode: direkt Open Food Facts + Abgleich mit der Meide-Liste – kein Sprachmodell
    if (help == null && skill == null && !headless && withDocs == null && attachments.isEmpty && await _quickProduct(conv, input, onAnswer)) return;
    // Grundstück, Haus, Wohnung gesucht: selbst auf den Portalen nachsehen
    if (help == null && skill == null && !headless && !voice && onAnswer == null && withDocs == null && attachments.isEmpty && !isRoutineChat(conv) &&
        !_longWork.contains(conv.id) && !(Guide.of(conv)?.active ?? false) && await _quickListings(conv, input)) return;
    if (!headless) _learnGraph(input);
    if (help == null && skill == null && !headless && withDocs == null && attachments.isEmpty && await _quickGraph(conv, input, onAnswer)) return;
    if (help == null && skill == null && !headless && withDocs == null && attachments.isEmpty && await _quickAgents(conv, input, onAnswer)) return;
    if (help == null && skill == null && !headless && withDocs == null && attachments.isEmpty && await _quickGoal(conv, input, onAnswer)) return;
    if (help == null && skill == null && !headless && withDocs == null && attachments.isEmpty && await _quickLearned(conv, input, onAnswer)) return;
    // Börsenkurs: direkt Yahoo Finance, fertiger Satz – kein Sprachmodell, keine Websuche
    if (help == null && skill == null && !headless && withDocs == null && attachments.isEmpty && await _quickQuote(conv, input, onAnswer)) return;
    notifier.doneFor(conv.id); // offene Aktionen dieses Chats gelten als erledigt, sobald du weitermachst
    // Begleit-Modus: Webseite gemeinsam erledigen (URL + „mach mit mir …“ oder laufende Begleitung)
    final guideNow = help != null || !voice && !headless && onAnswer == null && (wantsGuide(input) || (Guide.of(conv)?.active ?? false));
    final guideCloud = guideNow && !forceCloud && await _guideWantsCloud(conv);
    runningConvId = conv.id;
    // Gespräch: ein Datei-Auftrag (auch als Zusage auf ein Angebot) geht ans Hauptmodell, nicht ans kleine Gesprächsmodell
    if (voice && !forceStrong) {
      final lastA = conv.entries.lastWhere((e) => e.role == 'assistant' && e.text.trim().isNotEmpty, orElse: () => ChatEntry(role: 'assistant')).text;
      final probe = isAffirmation(input) ? '${lastA.substring(math.max(0, lastA.length - 400))} $input' : input;
      if (requiredToolFor(probe)?.contains('create_') ?? false) forceStrong = true;
    }
    // Interactive-Bauer: neues Interactive mit Oberfläche – oder Änderung am Interactive dieses Chats bzw. per Name
    MiniApp? gadgetTarget;
    String gadgetChange = '';
    var gadgetNew = false;
    if (!voice && !headless && help == null && skill == null && conv.id != feedId && attachments.isEmpty && withDocs == null) {
      final byName = gadgetChangeByName(input);
      final named = byName == null ? null : miniApps.find(byName.$1);
      if (byName != null && named != null && named.custom) {
        gadgetTarget = named;
        gadgetChange = byName.$2;
      } else if (wantsGadgetBuild(input)) {
        gadgetNew = true;
      } else {
        final lastA = conv.entries.lastWhere((e) => e.role == 'assistant', orElse: () => ChatEntry(role: 'assistant'));
        final id = (lastA.skill == gadgetBuilderName || lastA.skill == 'Gadget-Bauer') ? lastA.apps?.firstOrNull : null;
        final last = id == null ? null : miniApps.byId(id);
        if (last != null && last.custom && isGadgetHowToQuestion(input)) {
          // „Wo kann ich den Code ansehen?“ – feste Antwort statt einer erfundenen
          conv.entries
            ..add(ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input)))
            ..add(ChatEntry(role: 'assistant', text: gadgetHowToAnswer(last.title, en: isEnglish), skill: gadgetBuilderName)..apps = [last.id]);
          conv.updated = DateTime.now();
          await storage.saveConversation(conv);
          notifyListeners();
          onAnswer?.call('', true);
          return;
        }
        // Im Chat des Interactives ist fast alles eine Änderung – außer ein ganz anderer Auftrag (Mail, Suche, Datei …)
        if (last != null && last.custom && looksLikeGadgetChange(input) && requiredToolFor(input) == null) {
          gadgetTarget = last;
          gadgetChange = input.trim();
        }
      }
      // Bauen braucht das stärkste Modell, das verfügbar ist
      if (gadgetNew || gadgetTarget != null) forceStrong = true;
    }
    // Vorgabe: Skill vor Gesprächs-Modell (Voice) – ein gerufener Skill behält sein eigenes Modell
    final pin = (skill?.model ?? '').isNotEmpty ? skill!.model : (voice ? settings.voiceRouting : '');
    if (pin == 'strong') forceStrong = true;
    // Mehrere Dinge nachzuschlagen („Testberichte für diese neun Fernseher“)?
    final manyItems = help == null && (skill == null || skill.tools.isEmpty || skill.tools.contains('web_search'))
        ? itemSearch(input, [for (final e in conv.entries) if (e.role == 'user') e.text])
        : null;
    final (eng0, via, usedCloud) = await _backendFor(conv,
        needsTools: manyItems != null || wantsWebSearch(input) || (skill?.tools.isNotEmpty ?? false) || requiredToolFor(input) != null,
        routing: pin.isEmpty || pin == 'strong' ? null : pin,
        guideCloud: guideCloud,
        forceCloud: forceCloud,
        input: input,
        docChars: (withDocs ?? attachments).fold<int>(0, (n, d) => n + d.content.length),
        forceStrong: forceStrong,
        voice: voice);
    if (statusMessage != null && statusMessage!.startsWith('Komplexe Aufgabe')) statusMessage = null;
    if (eng0 == null) {
      runningConvId = null;
      conv.entries
        ..add(ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input)))
        ..add(ChatEntry(role: 'assistant', error: usedCloud ? 'Kein Cloud-Anbieter eingerichtet (Einstellungen → Cloud & eigene Server).' : 'Kein Modell bereit.'));
      notifyListeners();
      onAnswer?.call('', true);
      return;
    }
    final AgentBackend eng = eng0;
    if (gadgetNew || gadgetTarget != null) {
      try {
        await _gadgetTurn(conv, input, eng, via ?? '', target: gadgetTarget, change: gadgetChange, onAnswer: onAnswer);
      } finally {
        if (eng is RemoteBackend) eng.close();
      }
      return;
    }

    // In der Sammlung zählt nur das eigene Gespräch als Verlauf (nicht die Ergebnisse der Abläufe)
    final inFeed = conv.id == feedId;
    var history = <ChatMessage>[
      for (final e in conv.entries)
        if ((!inFeed || (feedTag != null && e.originId == feedTag!.id)) && !(e.role == 'user' && e.reaction != null && ackReaction(e.text) != null))
          if (e.text.trim().isNotEmpty && e.error == null)
            ChatMessage(e.role, e.role == 'assistant' ? cleanModelText(e.text) : e.text)
          else if (e.role == 'assistant' && e.reaction != null)
            ChatMessage('assistant', e.reaction!),
    ];
    history = dropUnanswered(history);
    // kurze Nachfrage („wien“, „und morgen?“): Werkzeuge auch nach der vorigen Frage wählen
    final prevUser = conv.entries.lastWhere((e) => e.role == 'user', orElse: () => ChatEntry(role: 'user')).text;
    // Design-Vorschläge/Links zur vorigen Präsentation („hier sind Design-Vorschläge …“) gehören dazu
    final designFollowUp = (designReferencesIn(input).isNotEmpty || wantsDesign(input)) &&
        !ToolRouter.deckWord.hasMatch(input) &&
        (requiredToolFor(prevUser)?.contains(RegExp('create_|edit_file')) ?? false);
    // „Ja, bitte.“ auf ein Angebot („Soll ich dir das als Textdatei speichern?“): das Angebot bestimmt die Werkzeuge mit
    final lastAnswer = conv.entries.lastWhere((e) => e.role == 'assistant' && e.text.trim().isNotEmpty, orElse: () => ChatEntry(role: 'assistant')).text;
    final offer = isAffirmation(input) && !isThanksOnly(input) && lastAnswer.isNotEmpty
        ? lastAnswer.substring(math.max(0, lastAnswer.length - 400))
        : '';
    // „Wir haben 2027, nutze das Internet“: gemeint ist weiter die vorige Frage
    final meant = help != null || skill != null ? '' : meantQuestion(input, [for (final e in conv.entries) if (e.role == 'user') e.text]);
    final gateText = help != null
        ? help.text
        : meant.isNotEmpty
        ? '$meant $input'
        : offer.isNotEmpty
        ? '$prevUser $offer $input'
        : (looksLikeFollowUp(input) || designFollowUp ? '$prevUser $input' : input);
    var requiredTool = requiredToolFor(gateText,
        hasFiles: conv.artifacts.any((a) => const {'pptx', 'pdf', 'docx', 'xlsx'}.contains(a['kind'])) ||
            attachments.any((a) => RegExp(r'\.(docx|xlsx|pptx)$', caseSensitive: false).hasMatch(a.name)));
    if (skill != null) {
      requiredTool = skill.requiredTool.isNotEmpty
          ? skill.requiredTool
          : ToolRouter.sendToolFor('${skill.name}. ${skill.instructions}', skill: true) ?? (skill.tools.isEmpty ? requiredToolFor(skill.instructions) : null);
    }
    // Ausgabeformat: in der Nachricht verlangt („als Tabelle“) > Skill > Einstellung des Chats
    final view = voice
        ? ''
        : (OutputView.detect(input) ?? ((skill?.output ?? '').isNotEmpty ? skill!.output : null) ?? conv.view ?? '');
    if (OutputView.isFile(view) && conv.view == view) conv.view = null; // Datei-Format gilt nur für die nächste Antwort
    final viewTool = OutputView.requiredTool(view);
    if (viewTool != null) requiredTool = viewTool;
    // Gesprächsmodus: gleicher Verlauf und gleicher System-Prompt wie im Chat – so bleibt der
    // vorgerechnete Teil (Cache) gültig und die erste Antwort kommt ohne langes Vorrechnen.
    // Routinen: jede Ausführung für sich (kein Verlauf).
    if (noHistory) history = [];
    var docs = List<Attachment>.of(withDocs ?? attachments);
    var runTools = toolsFor(gateText,
        hasImages: docs.any((d) => isImageFile(d.name)), hasDocs: docs.any((d) => !isImageFile(d.name)));
    if (conv.internetOff) runTools = [for (final t in runTools) if (!t.requiresNetwork) t];
    await refreshOnline();
    if (!deviceOnline) {
      runTools = [for (final t in runTools) if (!t.requiresNetwork && t.name != 'browser' && !t.name.contains('__')) t];
    }
    // Links sind hier Design-Vorlagen: die übernimmt das Präsentations-Tool – kein Browser nötig
    if (requiredTool != null) {
      final urls = RegExp(r'https?://\S+').allMatches(input).map((m) => m.group(0)!).toList();
      if (urls.isNotEmpty && urls.every((u) => designReferencesIn(u).isNotEmpty)) {
        runTools = [for (final t in runTools) if (!const {'browser', 'web_fetch', 'site_search', 'web_search'}.contains(t.name)) t];
      }
      for (final name in requiredTool.split('|')) {
        if (runTools.any((t) => t.name == name)) continue;
        final t = activeTools.where((t) => t.name == name).firstOrNull;
        if (t != null) runTools = [...runTools, t];
      }
    }
    // Begleitung: Browser + begleiten statt nur zusammenfassen
    if (guideNow && deviceOnline && !conv.internetOff) {
      // bei einem Schritt der Anleitung bleiben Suche und Nachlesen dabei – nicht jeder Schritt geht im Browser
      runTools = [for (final t in runTools) if (!(help != null ? const {'begleiten', 'browser'} : const {'web_fetch', 'web_search', 'site_search', 'begleiten', 'browser'}).contains(t.name)) t];
      for (final name in const ['begleiten', 'browser']) {
        final t = activeTools.where((t) => t.name == name).firstOrNull;
        if (t != null) runTools = [...runTools, t];
      }
    }
    // Browser nur im Chat mit offener App; dann ersetzt er die einfache Shop-Suche
    if (voice || headless) {
      runTools = [for (final t in runTools) if (t.name != 'browser') t];
    } else if (runTools.any((t) => t.name == 'browser')) {
      runTools = [for (final t in runTools) if (t.name != 'site_search') t];
    }
    // Skill: nur seine Werkzeuge (weniger Auswahl = verlässlicher, gerade für kleine Modelle am Gerät)
    if (skill != null && skill.tools.isEmpty) {
      // Skill ohne feste Werkzeugliste: Werkzeuge wie im Chat, passend zur Anleitung
      var list = toolsFor('${skill.instructions} $input');
      if (conv.internetOff || !deviceOnline || skill.internet == 'block') list = [for (final t in list) if (!t.requiresNetwork) t];
      if (voice || headless) list = [for (final t in list) if (t.name != 'browser') t];
      if (skill.files.isNotEmpty) list = [...list, skillLoadTool];
      runTools = list;
    } else if (skill != null) {
      var list = [for (final t in activeTools) if (skill.tools.contains(t.name)) t];
      if (conv.internetOff || !deviceOnline || skill.internet == 'block') list = [for (final t in list) if (!t.requiresNetwork) t];
      if (voice || headless) list = [for (final t in list) if (t.name != 'browser') t];
      // Zusatzdateien des Skills (references/ …) erst bei Bedarf lesen
      if (skill.files.isNotEmpty) list = [...list, skillLoadTool];
      runTools = list;
    } else if (quickCalc(input) == null && !runTools.any((t) => t.name == 'skill')) {
      // Passende Skills (eigene und mitgelieferte; nur Name + Zweck) – die Anleitung lädt das Modell, wenn eine hilft
      final fits = relevantSkills(skills.enabled, input);
      if (fits.isNotEmpty) {
        // samt den Werkzeugen, die seine Anleitung braucht – sonst kann Belvin sie nicht befolgen
        final offline = conv.internetOff || !deviceOnline || fits.first.internet == 'block';
        runTools = [
          ...runTools,
          for (final t in activeTools)
            if (fits.first.tools.contains(t.name) &&
                !runTools.any((x) => x.name == t.name) &&
                !(offline && t.requiresNetwork) &&
                !((voice || headless) && t.name == 'browser'))
              t,
          SkillLoadTool(skills, only: fits),
        ];
      } else if (_skillFits(input)) {
        runTools = [...runTools, skillLoadTool];
      }
    }
    // Der Skill soll eine WhatsApp vorlegen: das Werkzeug gehört dazu, auch wenn es in seiner Liste fehlt (gesendet wird nie von selbst)
    if (skill != null && requiredTool == 'compose_whatsapp' && !runTools.any((t) => t.name == 'compose_whatsapp')) {
      runTools = [...runTools, ...activeTools.where((t) => t.name == 'compose_whatsapp')];
    }
    // Nur ein Dank: kurz reagieren – keine Werkzeuge, keine Internet-Frage
    final thanksOnly = skill == null && isThanksOnly(input);
    if (thanksOnly) {
      runTools = const [];
      requiredTool = null;
    }
    // Liste gewünscht: die Liste schreiben, nicht jeden Punkt im Web nachschlagen
    final listWanted = skill == null && !thanksOnly && wantsList(input) && (requiredTool == null || !requiredTool.contains('create_'));
    if (listWanted) {
      runTools = [for (final t in runTools) if (!const {'web_search', 'site_search', 'web_fetch', 'browser', 'news', 'product_info', 'weather'}.contains(t.name)) t];
      if (requiredTool != null && !runTools.any((t) => requiredTool!.split('|').contains(t.name))) requiredTool = null;
    }
    // Format verlangt eine Datei/ein Diagramm: das Werkzeug muss dabei sein (auch bei Skills)
    if (viewTool != null && !runTools.any((t) => t.name == viewTool)) {
      final t = activeTools.where((t) => t.name == viewTool).firstOrNull;
      if (t != null) runTools = [...runTools, t];
    }
    final user = ChatEntry(
        role: 'user',
        text: input.trim(),
        attachments: docs.map((d) => d.name).toList(),
        viaVoice: voice,
        time: voice ? voiceSpokenAt : null,
        files: [for (final d in docs) if (d.path != null && isImageFile(d.name)) d.path!]);
    final answer = ChatEntry(role: 'assistant', via: via, skill: skill?.name, view: view.isEmpty || OutputView.isFile(view) ? null : view);
    answer.helpStep = help?.nr;
    answer.switchNote = _nextSwitchNote;
    _nextSwitchNote = null;
    if (inFeed && !noHistory && feedTag != null) {
      for (final e in [user, answer]) {
        e
          ..origin = feedTag!.origin
          ..originId = feedTag!.id;
      }
    }
    // Im Gespräch kann Haru schon ein „Mhm“ gesagt haben, bevor die Frage erkannt war – die Frage steht trotzdem davor
    var at = conv.entries.length;
    while (voice && voiceSpokenAt != null && at > 0 && conv.entries[at - 1].fast == 'haru' && conv.entries[at - 1].time.isAfter(voiceSpokenAt!)) {
      at--;
    }
    conv.entries..insert(at, user)..add(answer);
    if (inFeed) trimFeed();
    _runningAnswer = answer;
    _noteEntries.clear();
    if (conv.title == 'Neuer Chat') {
      final t = input.trim().replaceAll('\n', ' ');
      conv.title = t.length > 40 ? '${t.substring(0, 40)}…' : t;
    }
    conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;

    final ctxSize = eng.contextSize;
    var turnInput = input.trim();
    // reine Rechenfrage: exakt ausrechnen, Modell formuliert nur noch die Antwort
    final calc = docs.isEmpty ? quickCalc(turnInput) : null;
    if (calc != null) {
      runTools = const [];
      turnInput = 'Exakt berechnet (Rechner): $calc\n\nFrage des Nutzers: $turnInput\n'
          'Antworte kurz mit diesem Ergebnis.';
    }
    if (help == null && guideNow && runTools.any((t) => t.name == 'begleiten')) {
      final g = Guide.of(conv);
      final newUrl = firstUrl(input);
      if (g != null && g.active && (newUrl == null || newUrl == g.url)) {
        turnInput = '${g.brief()}\n\nNachricht des Nutzers: $turnInput';
      } else {
        turnInput = '$turnInput\n\n[BEGLEITMODUS: Der Nutzer will das gemeinsam mit dir auf der Webseite erledigen, Schritt für Schritt. '
            'Rufe zuerst begleiten mit aktion start auf (url, ziel). Fasse die Seite nicht nur zusammen und verweise nicht bloß auf den Link.]';
      }
    }
    if (skill != null) {
      final rest = turnInput.replaceFirst(RegExp(r'^\s*/[a-z0-9äöüß-]+\s*', caseSensitive: false), '').trim();
      turnInput = '${skill.brief()}\nAufgabe des Nutzers: '
          '${rest.isEmpty || skillTask.isEmpty ? (noHistory ? '(geplanter Lauf – niemand kann antworten: leg direkt mit der Anleitung los, ohne Rückfragen)' : '(keine weiteren Angaben – frag nach dem Nötigen oder leg mit der Anleitung los)\n$rest') : rest}';
    }
    // /recherche: nur bestimmte Seiten (in der Anfrage genannt oder unter Einstellungen → Browser & Recherche)
    if (skill?.slug == 'recherche') {
      final sites = researchSitesFor(input, settings.researchSites);
      if (sites.isNotEmpty) {
        turnInput = '$turnInput\n\n[NUR DIESE SEITEN DURCHSUCHEN: ${sites.join(', ')}. Suche je Seite mit site_search (site, query) '
            'oder web_search mit „site:<domain> …“. Andere Quellen nicht verwenden. Lies die besten Treffer mit web_fetch '
            'und nenne zu jeder Angabe die Seite. Findet sich auf diesen Seiten nichts, sag das.]';
        appLog('Recherche', 'Nur auf: ${sites.join(', ')}');
      }
    }
    if (view.isNotEmpty && calc == null) turnInput = '$turnInput\n\n${OutputView.instruction(view)}';
    // Team: Fachrolle passend zum Auftrag (Büro, Finanzen, Übersetzung, Recherche, Text) – Regeln hängen am Auftrag,
    // nicht am System-Prompt (der bleibt im Cache)
    final crew = settings.teamRoles && !voice && calc == null && skill == null && !guideNow && !thanksOnly ? crewFor(input) : null;
    if (crew != null) {
      turnInput = '$turnInput\n\n[${crew.brief}]';
      answer.crew = crew.id;
    }
    // Gespräch: Gesprächsregeln im System-Prompt (vorgerechnet beim Start des Gesprächs) statt bei jeder Frage neu
    final system = _systemText(voice: voice, tools: runTools);
    _voiceHidden = system;
    // Zugeteiltes Wissen: Skill vor Gespräch; leer = alles wie bisher
    final kAssign = (skill?.knowledgeScope.isNotEmpty ?? false) ? skill!.knowledgeScope : (voice ? settings.voiceKnowledge : const <String>[]);
    final kNone = kAssign.contains('-');
    // Cluster („c:<id>“) werden hier zu ihren Quellen aufgelöst
    final kOnly = kAssign.isEmpty ? null : resolveKnowledgeScope(knowledge, kAssign);
    _knowledgeScope = kNone ? <String>{} : kOnly;
    final ragOff = knowledge.isEmpty || kNone || (kOnly != null && kOnly.isEmpty);
    final rag = ragOff
        ? ''
        : knowledge.contextFor(turnInput, maxChars: ctxSize >= 8192 ? 4000 : (voice ? 700 : 2000), only: kOnly);
    final ragHits = rag.isEmpty
        ? const <KnowledgeHit>[]
        : knowledge.search(turnInput, only: kOnly).where((h) => rag.contains(h.chunk.url)).toList();
    if (rag.isNotEmpty) turnInput = '$rag\n\nFrage des Nutzers: $turnInput';
    // Fragen zu Belvin selbst („wie funktioniert die Selbstanalyse?“): mit der eingebauten Hilfe beantworten
    final helpCtx = calc == null && skill == null && isAppQuestion(input) ? appKnowledgeFor(input) : '';
    if (helpCtx.isNotEmpty) {
      turnInput = 'Aus der Belvin-Hilfe (so funktioniert die App, in der du läufst – erkläre es dem Nutzer kurz in eigenen Worten, '
          'Du-Form, mit dem Weg in der App):\n$helpCtx\n\nFrage des Nutzers: $turnInput';
      appLog('Agent', 'Frage zur App – Hilfe-Artikel als Zusammenhang');
    }
    if (!kNone && kAssign.contains('graph') && graph.nodes.isNotEmpty) {
      final gc = graphContext(graph, input, max: ctxSize >= 8192 ? 2500 : 1200);
      if (gc.isNotEmpty) {
        turnInput = 'Auszug aus dem Wissensnetz des Nutzers (Projekte, Produkte, Funktionen und ihre Verbindungen – nutze ihn, wenn er passt):\n$gc\n\n$turnInput';
        appLog('Wissen', 'Wissensnetz-Auszug für ${skill?.name ?? 'Gespräch'}: ${gc.length} Zeichen');
      }
    }
    if (kAssign.isNotEmpty) appLog('Wissen', 'Zugeteilt: ${kNone ? 'kein Wissen' : kAssign.map(knowledgeLabel).join(', ')}');

    // Sprache des Nutzers ausdrücklich vorgeben (kleine Modelle rutschen sonst ins Deutsche)
    final lang = detectLanguage(input) ?? (isEnglish ? 'en' : null);
    if (lang != null && lang != 'de') turnInput = '$turnInput\n\n[${languageHint(lang)}]';
    if (!deviceOnline) {
      turnInput = '$turnInput\n\n[Hinweis: Das Gerät ist gerade offline. Antworte mit deinem Wissen und sag kurz dazu, '
          'wenn aktuelle Informationen (Wetter, Nachrichten, Preise) erst wieder online abrufbar sind.]';
    }
    // Reine Mitteilung: merken (wenn wichtig) und nur reagieren – nachfragen nur, wenn wirklich etwas fehlt
    // Korrektur oder Nachsatz („Ich meinte das BRZ in Wien“, „Nein, …“) ist keine Mitteilung – sonst kommt nur „Alles klar.“
    final correction = RegExp(r'^\W*(ich (mein(t)?e|wollte)|gemeint|nein\b|doch\b|eigentlich|aber\b|nicht\b|no\b|i meant)', caseSensitive: false).hasMatch(input);
    // vorige Runde (vor deiner Frage und der neuen Antwort) liegt keine 3 Minuten zurück
    final recentTurn = conv.entries.length >= 3 && DateTime.now().difference(conv.entries[conv.entries.length - 3].time).inMinutes < 3;
    final infoGiven = meant.isEmpty && !wantsWebSearch(input) && skill == null && !guideNow && calc == null && docs.isEmpty && view.isEmpty && !correction && !(voice && recentTurn) && !asksSomething(input) && !listWanted && !thanksOnly && isInfoOnly(input);
    if (meant.isNotEmpty) {
      final n = DateTime.now();
      turnInput = '$turnInput\n\n[Das ist eine Vorgabe zur vorigen Frage des Nutzers: „$meant“. Beantworte genau diese Frage jetzt neu und vollständig, '
          'nach dieser Vorgabe. Heute ist der ${n.day}.${n.month}.${n.year}. Verlass dich nicht auf deine vorige Antwort, sie kann veraltet sein.]';
      appLog('Agent', 'Vorgabe zur vorigen Frage: $meant');
    }
    if (looseSearch) turnInput = turnInput.replaceFirst(RegExp(r'^\s*/begleiten\s*', caseSensitive: false), '');
    if (infoGiven) {
      turnInput = '$turnInput\n\n[Das ist eine Mitteilung, keine Frage. Ist sie für später wichtig, speichere sie mit remember. '
          '${voice ? 'Antworte dann nur mit „Alles klar.“' : 'Antworte dann NUR mit einem passenden Emoji (meist 👍), ohne weiteren Text.'} '
          'Frag nur nach, wenn etwas Wesentliches fehlt, das du später brauchst.]';
    }
    if (listWanted) {
      turnInput = '$turnInput\n\n[Der Nutzer will eine Liste. Schreib sie direkt als Antwort: als Checkliste (eine Zeile je Punkt mit „- [ ] “), '
          'jeden genannten Punkt übernehmen (Erkennungsfehler sinnvoll korrigieren), bei Bedarf kurz ergänzen. Nichts im Internet nachschlagen.'
          '${voice ? ' Sag dazu nur kurz, dass die Liste im Chat steht, und nenne die Punkte knapp.' : ''}]';
    }
    // Eben nach Internet gefragt und abgelehnt: das soll das Modell wissen (steht sonst nirgends im Verlauf)
    final denied = _internetDeniedAt[conv.id];
    if (denied != null && DateTime.now().difference(denied) < const Duration(minutes: 15)) {
      turnInput = '$turnInput\n\n[Du hattest vorhin gefragt, ob du ins Internet darfst – der Nutzer hat Nein gesagt. '
          'Frag nicht noch einmal, antworte mit deinem eigenen Wissen.]';
    }
    // Recht, Pension, Steuer, Behörde: dem Modell sagen, welches Land gilt
    if (isOfficialTopic(gateText)) {
      final rule = countryRule(countryFor(gateText, homeCountry));
      if (rule.isNotEmpty) turnInput = '$turnInput\n\n$rule';
    }
    if (voice) turnInput = '$turnInput\n\n${voiceTurnHint()}';
    // Guardrails: Themen (nur allgemein oder gar nicht)
    final gLevel = guardLevelFor(conv);
    _guardRunLevel = gLevel;
    if (gLevel != 'off' && guard.topics.isNotEmpty) {
      final hits = GuardTopic.hits(input, guard.topics);
      if (hits.isNotEmpty) {
        final names = hits.map((h) => tr(h.label)).join(', ');
        if (guard.topicMode == 'block') {
          answer.text = isEnglish
              ? 'I don\'t answer questions about $names here – the guardrails are set to “don\'t answer” for this topic. Please ask a professional.'
              : 'Zu $names antworte ich hier nicht – die Guardrails stehen für dieses Thema auf „nicht beantworten“. Bitte wende dich an eine Fachperson.';
          _guardLog('output', 'Thema nicht beantwortet: $names');
          conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
          await storage.saveConversation(conv);
          notifyListeners();
          onAnswer?.call(answer.text, true);
          return;
        }
        turnInput = '$turnInput\n\n[GUARDRAILS: Thema $names – nur allgemeine Informationen, keine persönliche Beratung; '
            'am Ende kurz auf eine Fachperson verweisen.]';
        _guardLog('output', 'Thema nur allgemein beantwortet: $names');
      }
    }
    var runner = _makeRunner(eng, system, tools: runTools, requiredTool: requiredTool, conv: conv, interactive: !noHistory);
    _runner = runner;
    running = true;
    runStarted = DateTime.now();
    unawaited(BackgroundWork.begin('agent', 'Agent schreibt eine Antwort …'));
    statusMessage = null;
    notifyListeners();
    try {
      await WakelockPlus.enable();
    } catch (_) {}

    // Skill mit „Internet erlaubt“: in dieser Runde ohne Rückfrage (ein im Chat ausgeschaltetes Internet bleibt aus)
    _turnInternetAllowed = skill?.internet == 'allow';
    void propose(Map<String, String> a) {
      answer.actions.add(a);
      notifyListeners();
    }

    final ctx = ToolContext(
      attachments: docs,
      requestNetwork: (purpose) => _requestNetwork(conv, purpose),
      propose: propose,
      onArtifact: (a) {
        // gezielt geänderte Datei: alten Eintrag ersetzen statt verdoppeln
        conv.artifacts.removeWhere((x) => x['content'] == a.content && x['kind'] == a.kind);
        conv.artifacts.add(a.toJson());
        if (const {'pdf', 'pptx', 'docx', 'xlsx', 'image', 'file'}.contains(a.kind)) {
          if (!answer.files.contains(a.content)) answer.files.add(a.content);
        } else {
          inspectorAttention = true;
        }
        notifyListeners();
      },
    );
    ctx.userRequest = gateText.trim();
    ctx.country = homeCountry;

    // Begleiten: Der Web-Pilot erledigt es selbstständig – das Modell entscheidet jeden Schritt im Browser,
    // bis das Ziel erreicht ist oder es den Nutzer braucht (Frage, Anmeldung, Bestätigung).
    var pilotDone = false;
    if (guideNow && runTools.any((t) => t.name == 'begleiten') && !runner.isStopped) {
      try {
        final page = help == null ? null : await _findStepPage(help, guideText!.task, guideText.entry, answer, eng, ctx);
        if (help == null) {
          pilotDone = await _runPilot(conv, input, answer, eng, ctx);
        } else if (page != null && !runner.isStopped) {
          final team = teams.byId('${guideText!.entry.team?['id'] ?? ''}');
          pilotDone = await _runPilot(conv, input, answer, eng, ctx, startAt: page, goal: help.short, background: [
            'Schritt ${help.nr} der Anleitung im Wortlaut: ${help.text}',
            if (guideText.task.isNotEmpty) 'Ursprünglicher Auftrag: ${guideText.task.length > 400 ? guideText.task.substring(0, 400) : guideText.task}',
            if ((team?.briefing ?? '').trim().isNotEmpty) 'Eckdaten: ${team!.briefing.trim()}',
          ]);
        }
      } catch (e) {
        appLog('Pilot', '$e', error: true);
      }
    }
    if (!pilotDone && help != null && !runner.isStopped) {
      // Kein Fall für den Browser: trotzdem Arbeit abnehmen statt die Anleitung zu wiederholen
      final briefing = teams.byId('${guideText!.entry.team?['id'] ?? ''}')?.briefing.trim() ?? '';
      turnInput = '[HILFE BEIM UMSETZEN] Der Nutzer will Hilfe bei Schritt ${help.nr} einer Anleitung: „${help.text}“\n'
          '${guideText.task.isEmpty ? '' : 'Auftrag dazu: ${guideText.task}\n'}${briefing.isEmpty ? '' : 'Eckdaten: $briefing\n'}'
          'Eine Webseite, auf der sich der Schritt direkt erledigen lässt, wurde nicht gefunden – erfinde keine. Hilf konkret bei genau diesem Schritt und nimm Arbeit ab: '
          'liefere etwas Fertiges (Entwurf für Brief oder Mail, ausgefüllte Checkliste, Text fürs Telefonat, Termin oder Erinnerung) und sag kurz, '
          'was der Nutzer selbst tun muss. Wiederhole nicht die ganze Anleitung. Fehlt etwas Wichtiges, stell höchstens EINE Frage.\n\n'
          'Nachricht des Nutzers: ${input.trim()}';
      runTools = [for (final t in runTools) if (!const {'begleiten', 'browser'}.contains(t.name)) t];
      runner = _makeRunner(eng, system, tools: runTools, requiredTool: requiredTool, conv: conv, interactive: !noHistory);
      _runner = runner;
    }
    if (!pilotDone && help == null && guideNow && runTools.any((t) => t.name == 'begleiten')) {
      final g0 = Guide.of(conv);
      final url = firstUrl(input);
      if (url != null && !(g0 != null && g0.active && g0.url == url)) {
        final log = StepLog(step: 0)
          ..tool = 'begleiten'
          ..args = {'aktion': 'start', 'url': url}
          ..thought = 'Ich öffne die Seite im Browser und lese das Formular.';
        answer.steps.add(log);
        notifyListeners();
        final sw = Stopwatch()..start();
        try {
          final obs = await guideTool.run({'aktion': 'start', 'url': url, 'ziel': ''}, ctx);
          log.observation = obs;
          turnInput = '${turnInput.replaceAll(RegExp(r'\[BEGLEITMODUS:[^\]]*\]'), '').trim()}\n\n'
              'BEREITS ERLEDIGT (begleiten start – nicht nochmal aufrufen, die Seite ist im Browser offen):\n$obs';
        } catch (e) {
          log
            ..observation = 'Fehler: $e'
            ..isError = true;
        }
        log.durationMs = sw.elapsedMilliseconds;
        notifyListeners();
      }
    }

    // Angehängte Bilder einmal ansehen (Bildverständnis), die Beschreibung bekommt der Agent als Text
    final unseen = [for (final d in docs) if (d.path != null && isImageFile(d.name) && !_imageNotes.containsKey(d.path)) d];
    if (unseen.isNotEmpty && canSeeImages) {
      final log = StepLog(step: 0)
        ..tool = 'look_at_image'
        ..args = {'name': unseen.map((d) => d.name).join(', ')}
        ..thought = 'Ich sehe mir ${unseen.length == 1 ? 'das Bild' : 'die Bilder'} an.';
      answer.steps.add(log);
      notifyListeners();
      final sw = Stopwatch()..start();
      for (final d in unseen) {
        try {
          final note = await _visionQuery([d.path!],
              'Der Nutzer schreibt dazu: "${input.trim()}"\n'
              'Beschreibe das Bild ausführlich auf Deutsch: Was ist zu sehen? Gib alle lesbaren Texte, Zahlen und '
              'Tabellen wörtlich wieder. Beantworte, soweit möglich, die Frage des Nutzers.');
          _imageNotes[d.path!] = note;
        } catch (e) {
          _imageNotes[d.path!] = 'Bild konnte nicht ausgewertet werden: $e';
          log.isError = true;
        }
        if (runner.isStopped) break;
      }
      log
        ..observation = unseen.map((d) => '${d.name}: ${_imageNotes[d.path!] ?? ''}').join('\n\n')
        ..durationMs = sw.elapsedMilliseconds;
      notifyListeners();
    }
    docs = [
      for (final d in docs)
        if (d.path != null && _imageNotes.containsKey(d.path))
          Attachment(
              name: d.name,
              path: d.path,
              content: 'Bild "${d.name}" – Inhalt (vom Modell erkannt):\n${_imageNotes[d.path]}\n'
                  'Einbinden in Dokumente/Folien mit ![](${d.name}).')
        else
          d,
    ];
    // Schnellweg: reine Wetter-, Nachrichten- oder Nachschlagefrage → Werkzeug sofort, das Modell schreibt nur noch die Antwort
    var direct = calc == null && docs.isEmpty && !runner.isStopped ? directTool(input.trim(), gateText, runTools) : null;
    // Erst das Modell fragen: reine Wissensfrage → ohne Werkzeuge, kurzer Prompt, sofort Antwort.
    // Weiß es das nicht sicher, gezielt suchen (Websuche mit Auszügen) – kein langes Herumprobieren.
    var knowledgeDone = pilotDone;
    if (pilotDone) direct = null;
    // Ausdrücklicher Such-Wunsch („such mir …“, „recherchier das“, „du suchst sonst auch“): sofort suchen –
    // kleine Modelle entscheiden sich sonst gegen das Werkzeug und sagen ab
    if (!pilotDone && direct == null && calc == null && docs.isEmpty && skill == null && !guideNow && !runner.isStopped &&
        deviceOnline && !conv.internetOff && !listWanted && !thanksOnly && !_recentlyDenied(conv) && (wantsWebSearch(input) || looseSearch || meant.isNotEmpty)) {
      final search = activeTools.where((t) => t.name == 'web_search').firstOrNull;
      if (search != null) {
        final q = searchQueryFrom(input, [for (final m in history) if (m.role == 'user') m.content]);
        direct = (search, {'query': q});
        appLog('Agent', 'Such-Wunsch erkannt – suche direkt: $q');
      }
    }
    // Je Eintrag eine eigene Suche – auch bei einem Such-Skill
    if (manyItems != null && !pilotDone && calc == null && docs.isEmpty && !guideNow && !runner.isStopped && deviceOnline && !conv.internetOff &&
        skill?.internet != 'block' && !_recentlyDenied(conv) && settings.enabledTools.contains('web_search')) {
      final many = ItemSearchTool(manyItems.items, manyItems.topic, perItem: eng.contextSize < 10000 ? 1 : 3, onProgress: (n, of) {
        statusMessage = isEnglish ? 'Searching: $n of $of' : 'Suche: $n von $of';
        notifyListeners();
      });
      direct = (many, {'query': manyItems.topic, 'je Eintrag': manyItems.items.join(', ')});
      appLog('Agent', 'Suche je Eintrag: „${manyItems.topic}“ für ${manyItems.items.join(', ')}');
    }
    // Amtliches, Giftiges, Links: nie aus dem Gedächtnis – auch nicht im Gespräch
    final risky = needsSafetySource(gateText);
    if (!pilotDone && direct == null && calc == null && docs.isEmpty && skill == null && !guideNow && !runner.isStopped &&
        deviceOnline && !conv.internetOff && !_recentlyDenied(conv) && (risky || needsOfficialSource(gateText) || wantsLink(gateText))) {
      final search = activeTools.where((t) => t.name == 'web_search').firstOrNull;
      if (search != null) {
        // „Sind die giftig?“ – gemeint sind die Dinge aus der letzten Aufzählung
        final things = risky ? listedThings([for (final m in history.reversed.take(6)) if (m.role == 'assistant') m.content].join('\n')).take(7).toList() : const <String>[];
        final q = [searchQueryFrom(input, [for (final m in history) if (m.role == 'user') m.content]), for (final t in things) if (!input.contains(t)) t].join(' ');
        direct = (search, {'query': q});
        appLog('Agent', 'Muss nachgeschlagen werden – suche direkt: $q');
      }
    }
    if (risky) turnInput = '$turnInput\n\n${safetyRule(homeCountry)}';
    // Faktenfrage (Filme, Personen, Jahre, Zahlen) oder Widerspruch („das stimmt nicht“): nachschlagen, nicht aus dem Gedächtnis.
    // Ohne Freigabe fürs Internet wird bei Faktenfragen nicht extra gefragt – die Antwort ist dann als ungeprüft gekennzeichnet.
    // Im Gespräch bleibt es bei der schnellen Antwort, außer du widersprichst.
    final turns = [for (final m in history) if (m.role == 'user' || m.role == 'assistant') (m.role == 'user', m.content)];
    final before = conv.entries.where((e) => e.role == 'assistant' && !identical(e, answer)).lastOrNull;
    final asked = turns.where((t) => t.$1 && !wantsRecheck(t.$2)).lastOrNull?.$2 ?? '';
    // dieselbe Frage nochmal, nachdem du die Antwort als falsch bewertet hast: wie ein Widerspruch behandeln
    final again = before != null && before.rating == -1 && (turns.where((t) => t.$1).lastOrNull?.$2.trim().toLowerCase().replaceAll(RegExp(r'[.!?\s]+$'), '') ?? '') ==
        input.trim().toLowerCase().replaceAll(RegExp(r'[.!?\s]+$'), '');
    final recheck = (wantsRecheck(input) || again) && before != null && before.files.isEmpty && before.actions.isEmpty && before.text.trim().isNotEmpty &&
        (before.facts != null || needsSource(asked) || again || describedPeople(before.text).isNotEmpty);
    var factHint = '';
    if (!pilotDone && direct == null && calc == null && docs.isEmpty && skill == null && !guideNow && !runner.isStopped && helpCtx.isEmpty &&
        rag.isEmpty && deviceOnline && !conv.internetOff && !listWanted && !thanksOnly && !_recentlyDenied(conv) &&
        (recheck || (!voice && personAsked(input) != null) || (!voice && needsSource(input) && (conv.internetAllowed || _turnInternetAllowed || alwaysAllowed('Websuche nach „x“'))))) {
      final search = activeTools.where((t) => t.name == 'web_search').firstOrNull;
      if (search != null) {
        final q = factQuery(input, turns);
        direct = (search, {'query': q});
        factHint = ' Nenne nur Titel, Namen, Jahre und Zahlen, die in den Daten stehen – was dort fehlt, lässt du weg.'
            '${recheck ? ' Der Nutzer zweifelt deine vorige Antwort an. Prüfe sie anhand der Daten: Sag in einem Satz, was daran falsch oder nicht belegt war, '
                'und beantworte dann die ursprüngliche Frage („$asked“) neu. Wiederhole die alte Antwort nicht.' : ''}';
        appLog('Fakten', '${recheck ? 'Widerspruch' : 'Faktenfrage'} – schlage nach: $q');
      }
    }
    // Geräte, Preise, Tarife, Amtsinhaber, „aktuell“: Das Wissen des Modells ist dafür zu alt. Belvin fragt von sich aus nach dem Internet.
    final fresh = !pilotDone && calc == null && docs.isEmpty && skill == null && !guideNow && !headless && helpCtx.isEmpty && rag.isEmpty &&
        !listWanted && !thanksOnly && !infoGiven && !_actionVerb.hasMatch(input.trim()) && !_weatherIntent.hasMatch(input) && !_newsIntent.hasMatch(input) && needsFresh(input);
    if (fresh && direct == null && !runner.isStopped && deviceOnline && !conv.internetOff && !_recentlyDenied(conv) &&
        (!voice || conv.internetAllowed || _turnInternetAllowed || alwaysAllowed('Websuche nach „x“'))) {
      final search = activeTools.where((t) => t.name == 'web_search').firstOrNull;
      if (search != null) {
        final q = searchQueryFrom(input, [for (final m in history) if (m.role == 'user') m.content]);
        if (await _askFresh(conv, q, tr('Dafür ist mein eingebautes Wissen zu alt. Mit dem Internet bekommst du den heutigen Stand.'))) {
          direct = (search, {'query': q});
          appLog('Agent', 'Braucht den heutigen Stand – suche: $q');
        } else {
          turnInput = '$turnInput\n\n[Der Nutzer möchte dafür nicht ins Internet. Antworte mit deinem Wissen und sag in einem Satz dazu, dass Preise und Modelle inzwischen anders sein können.]';
        }
      }
    }
    if (!pilotDone && direct == null && calc == null && docs.isEmpty && skill == null && !runner.isStopped && helpCtx.isEmpty && isKnowledgeQuestion(input) &&
        !runTools.any((t) => t.name == 'computer' || t.name == 'browser' || t.name == 'control_app')) {
      final kSw = Stopwatch()..start();
      if (await _askKnowledge(eng, history, input, answer, onAnswer)) {
        knowledgeDone = true;
        answer.fast = 'wissen';
        answer.steps.add(StepLog(step: 1)
          ..thought = isEnglish ? 'Answered from the model\'s own knowledge.' : 'Aus dem Wissen des Modells beantwortet.'
          ..durationMs = kSw.elapsedMilliseconds);
        appLog('Agent', 'Wissensfrage direkt beantwortet in ${kSw.elapsedMilliseconds} ms');
      } else {
        final search = runTools.where((t) => t.name == 'web_search').firstOrNull;
        if (search != null) direct = (search, {'query': input.trim().replaceAll(RegExp(r'[?!.]+$'), '')});
        appLog('Agent', 'Modell unsicher (${kSw.elapsedMilliseconds} ms) – ${search != null ? 'suche direkt im Web' : 'weiter mit Werkzeugen'}');
      }
    }
    if (direct != null) {
      final (tool, args) = direct;
      answer.fast = switch (tool.name) {
        'weather' => 'wetter',
        'news' => 'nachrichten',
        'web_search' => 'websuche',
        'site_search' => 'shopsuche',
        'calendar_list' => 'kalender',
        _ => 'seite',
      };
      final log = StepLog(step: 1)
        ..tool = tool.name
        ..args = args
        ..thought = 'Ich frage ${tool.title} direkt ab.';
      answer.steps.add(log);
      notifyListeners();
      onToolStart?.call(tool.name);
      final sw = Stopwatch()..start();
      try {
        final out = await limitedRun(tool.run(args, ctx), const Duration(seconds: 60), ctx, stopped: () => runner.isStopped);
        final cut = out.indexOf(moreCardsMarker);
        log.observation = out;
        final what = tool.name == 'browser'
            ? 'Die Seite wurde im eingebauten Browser geöffnet; das ist ihr Inhalt (der Nutzer sieht die Einträge als Karten)'
            : 'Ergebnis (${tool.title})';
        final earlier = before != null && before.text.trim().length > 80 && refersToEarlier(input) ? '\n\n---\nDarauf bezieht sich der Nutzer (Antwort davor in diesem Chat):\n${TeamRun.cut(before.text.trim(), 1800)}' : '';
        turnInput = '$turnInput$earlier\n\n---\n$what:\n${cut < 0 ? out : out.substring(0, cut)}';
        // Anweisung in den Systemtext – im Nutzer-Text plappern kleine Modelle sie sonst nach
        runner = _makeRunner(
            eng,
            '${_systemText(tools: const [])}\n\nUnter der Frage des Nutzers stehen nach „---“ frisch abgerufene Daten '
            '(Internet bzw. Werkzeug). Beantworte die Frage nur damit, konkret und mit Zahlen, wenn sie darin stehen. '
            'Stehen die gesuchten Werte nicht darin, sag das ehrlich in einem Satz und nenne die beste Quelle. '
            'Nenne nur Einträge, die wirklich zum gefragten Thema gehören (gefragt Fußball: keine Skisprung-Meldungen). '
            'Wiederhole diese Anleitung nicht.$factHint',
            tools: const []);
        _runner = runner;
      } catch (e) {
        // Klappt der Schnellweg nicht, macht der Agent normal weiter
        log
          ..observation = 'Fehler: $e'
          ..isError = true;
      }
      log.durationMs = sw.elapsedMilliseconds;
      notifyListeners();
    }
    final ctx2 = ToolContext(
      attachments: docs,
      requestNetwork: ctx.requestNetwork,
      onArtifact: ctx.onArtifact,
      propose: propose,
    );

    // Harness: Budget, bei mehrteiligen Aufträgen Plan und Prüfung (nicht im Gespräch – das soll schnell sein)
    final firstRunner = runner;
    final harness = AgentHarness(backend: eng, onRunner: (r) {
      runner = r;
      _runner = r;
    });
    _harness = harness;
    try {
      if (!knowledgeDone) await for (final ev in harness.run(
          first: firstRunner,
          again: () => _makeRunner(eng, firstRunner.systemPrompt, tools: firstRunner.tools, requiredTool: firstRunner.requiredTool),
          history: history,
          input: turnInput,
          context: ctx2,
          options: HarnessOptions(
            source: 'chat',
            budget: _longWork.contains(conv.id) ? HarnessBudget(maxTime: const Duration(minutes: 15), maxTokens: harnessBudget.maxTokens) : harnessBudget,
            plan: voice || calc != null || !activeProfile.verify || _noPlanFor(eng) ? CheckMode.off : CheckMode.auto,
            verify: voice || calc != null || !activeProfile.verify ? CheckMode.off : CheckMode.auto,
          ))) {
        switch (ev) {
          case PlanMade(:final steps):
            answer.steps.add(StepLog(step: answer.steps.length + 1)
              ..thought = 'Mein Plan:\n${[for (var i = 0; i < steps.length; i++) '${i + 1}. ${steps[i]}'].join('\n')}'
              ..observation = 'Plan erstellt');
          case AnswerChecked(:final ok, :final feedback):
            answer.steps.add(StepLog(step: answer.steps.length + 1)
              ..thought = ok ? 'Ich prüfe, ob alles erledigt ist.' : 'Ich prüfe, ob alles erledigt ist – es fehlt noch: $feedback'
              ..observation = ok ? 'Geprüft: Auftrag erfüllt' : 'Ich bessere nach.');
          case BudgetHit(:final what):
            answer.steps.add(StepLog(step: answer.steps.length + 1)
              ..thought = 'Zeit- bzw. Rechenbudget erreicht ($what) – ich höre hier auf.'
              ..isError = true);
          case NoteApplied(:final text):
            answer.steps.add(StepLog(step: answer.steps.length + 1)
              ..thought = 'Dein Kommentar wird berücksichtigt: „$text“'
              ..observation = 'Kommentar übernommen');
            statusMessage = null;
          case StepStarted(step: final n):
            if (runner.agentMode) answer.steps.add(StepLog(step: n));
          case StepStreaming(thought: final liveThought, answer: final liveAnswer):
            if (runner.agentMode && liveThought != null) {
              final last = answer.steps.lastOrNull;
              if (last != null) last.thought = liveThought;
            }
            if (liveAnswer != null) {
              // wiederholte Frage / lautes Denken am Anfang nicht anzeigen
              answer.text = stripAnswerPreamble(liveAnswer, input, done: false) ?? '';
              onAnswer?.call(liveAnswer, false);
            }
          case ToolCalled(:final tool, :final args, thought: final callThought):
            onToolStart?.call(tool);
            if (tool == 'browser' || tool == 'begleiten') browser.setActivity(browserActivityLabel(tool, args));
            final last = answer.steps.lastOrNull;
            if (last != null) {
              last
                ..tool = tool
                ..args = args
                ..thought = callThought;
            }
          case ToolResult(:final output, :final isError, :final duration, :final tool):
            final last = answer.steps.lastOrNull;
            if (last != null) {
              last
                ..observation = output
                ..isError = isError
                ..durationMs = duration.inMilliseconds;
            }
            // Aktionen mit Wirkung im Verlauf festhalten
            const acts = {
              'calendar_add': ('calendar', 'Termin eingetragen'),
              'calendar_change': ('calendar', 'Termine geändert'),
              'call_phone': ('call', 'Anruf gestartet'),
              'file_rename': ('file', 'Datei umbenannt'),
              'file_move': ('file', 'Datei verschoben'),
              'browser': ('browser', 'Im Browser gearbeitet'),
            };
            final act = acts[tool];
            if (act != null && !isError) {
              final detail = output.split('\n').first;
              // Umbenennen und Verschieben lassen sich zurücknehmen: alter und neuer Pfad
              final from = '${answer.steps.lastOrNull?.args?['path'] ?? ''}';
              final now = detail.contains(': ') ? detail.substring(detail.indexOf(': ') + 2).trim() : '';
              final undo = (tool == 'file_rename' || tool == 'file_move') && from.isNotEmpty && now.isNotEmpty ? {'op': tool, 'from': from, 'now': now} : null;
              unawaited(logActivity(Activity(
                  undo: undo,
                  kind: act.$1,
                  title: act.$2,
                  detail: detail.length > 160 ? '${detail.substring(0, 160)}…' : detail,
                  approval: tool == 'browser' ? 'Im Chat beauftragt' : 'Im Chat beauftragt, auf dem Gerät bestätigt',
                  conversationId: conv.id)));
            }
          case MetricsUpdate(:final stats):
            lastStats = stats;
            // Cloud ohne Streaming liefert unsinnige Raten (z. B. 175000 Tokens/s) → nicht anzeigen
            if (stats.generatedTokens > 2) lastTokensPerSecond = stats.tokensPerSecond > 1500 ? null : stats.tokensPerSecond;
            if (stats.generatedTokens > 8 && identical(eng0, engine)) _noteMainSpeed(stats.tokensPerSecond);
            answer.tokensPerSecond = lastTokensPerSecond;
          case FinalAnswer(:final text, :final truncated, thought: final finalThought):
            answer
              ..text = (stripAnswerPreamble(text, input) ?? text)
                  // Werkzeug-Namen, die ein Modell als Überschrift schreibt („begleiten aktion plan“), gehören nicht in die Antwort
                  .replaceAll(RegExp(r'^\s*[*#]*\s*(begleiten|browser)\s+(aktion|action)\s+\w+\s*[*:]*\s*$\n?', multiLine: true, caseSensitive: false), '')
                  .trim()
              ..truncated = truncated;
            if (truncated) answer.text = trimToSentence(answer.text);
            onAnswer?.call(text, true);
            final last = answer.steps.lastOrNull;
            if (last != null && finalThought != null && finalThought.isNotEmpty) {
              last.thought = finalThought;
            }
          case AgentFinished(:final reason, :final message):
            if (browser.activity.isNotEmpty) browser.setActivity('');
            switch (reason) {
              case AgentStopReason.error:
                answer.error = message ?? 'Unbekannter Fehler';
              case AgentStopReason.stepLimit:
                if (answer.text.isEmpty) answer.error = message ?? 'Schrittlimit erreicht';
              case AgentStopReason.stopped:
                if (answer.text.isEmpty) answer.text = (message ?? '').startsWith('Budget aufgebraucht') ? unfinishedText(answer.steps) : _stoppedText(message);
              case AgentStopReason.answered:
                break;
            }
        }
        notifyListeners();
      }
    } catch (e) {
      answer.error = e.toString();
    } finally {
      // Denk-Vorspann („Der Benutzer drängt erneut … Strategie: …“) und „Ich bin Gemma …“ gehören nicht in die Antwort
      if (answer.text.isNotEmpty) answer.text = fixSelfIdentity(stripMetaSentences(stripMetaPreamble(answer.text)), english: isEnglish);
      // Nur „Alles klar 👍“ / „Alles“ auf eine Frage oder einen Auftrag: einmal ohne Werkzeuge inhaltlich antworten lassen
      if (answer.error == null && !runner.isStopped && !infoGiven && !thanksOnly && isAckOnly(answer.text) &&
          !answer.steps.any((st) => st.tool == 'remember' || st.tool == 'send_notification' || st.tool == 'calendar_add' || st.tool == 'calendar_change')) {
        final before = answer.text;
        appLog('Agent', 'Nur „${before.trim()}“ auf „${input.length > 60 ? '${input.substring(0, 60)}…' : input}“ – antworte inhaltlich');
        answer.text = '';
        final obs = answer.steps.where((st) => st.tool != null && (st.observation ?? '').trim().isNotEmpty).map((st) => st.observation!).lastOrNull;
        final seen = obs == null ? '' : '\n\n[Was dein Werkzeug gerade geliefert hat:\n${obs.length > 1500 ? obs.substring(0, 1500) : obs}]';
        final ok = await _askKnowledge(eng, history,
            '$input$seen\n\n[Antworte jetzt inhaltlich auf diese Nachricht – im Zusammenhang des bisherigen Gesprächs '
                '(kurze Nachrichten wie „van !!“ oder „??“ beziehen sich auf deine letzte Antwort). Nicht nur „Alles klar“ oder ein Emoji.]',
            answer, onAnswer);
        if (!ok || answer.text.trim().isEmpty) answer.text = before;
      }
      // Absage statt Agent („ich kann nicht im Internet suchen“): selbst suchen und mit den Treffern antworten
      if (answer.error == null && !runner.isStopped && deniesCapability(answer.text)) {
        _complexConv[conv.id] = true; // nächste Runde: stärkeres Modell, wenn eines da ist
        final searched = answer.steps.any((st) => const {'web_search', 'web_fetch', 'browser', 'site_search'}.contains(st.tool));
        final search = activeTools.where((t) => t.name == 'web_search').firstOrNull;
        if (!searched && search != null && deviceOnline && !conv.internetOff && !ToolRouter.wantsSkill(input) &&
            !listWanted && !thanksOnly && !_recentlyDenied(conv)) {
          await _answerFromSearch(eng, history, input, answer, onAnswer, search, ctx);
        }
      }
      // Die Antwort nennt selbst einen alten Stand („Mein Wissensstand …“, „Stand 2024“): fragen, ob Belvin nachsehen darf. Sie bleibt dabei stehen.
      if (answer.error == null && !runner.isStopped && !voice && !headless && !_lookedUp(answer) && calc == null && docs.isEmpty && rag.isEmpty && helpCtx.isEmpty &&
          deviceOnline && !conv.internetOff && skill?.internet != 'block' && !_recentlyDenied(conv) && looksOutdated(answer.text)) {
        final search = activeTools.where((t) => t.name == 'web_search').firstOrNull;
        final q = searchQueryFrom(input, [for (final m in history) if (m.role == 'user') m.content]);
        if (search != null && await _askFresh(conv, q, tr('Diese Antwort ist nicht auf dem heutigen Stand. Soll ich nachsehen und sie neu schreiben?'))) {
          await _answerFromSearch(eng, history, input, answer, onAnswer, search, ctx);
        }
      }
      // Beschreibt die Antwort eine erfragte Person, die in keinem Beleg steht: selbst nachschlagen, bevor sie erscheint
      if (answer.error == null && !runner.isStopped && !voice && !_lookedUp(answer) && deviceOnline && !conv.internetOff && !_recentlyDenied(conv) &&
          unsupportedPerson(input, answer.text, _peopleEvidence(conv, input, answer, '$rag\n$helpCtx\n${[for (final d in docs) d.content].join('\n')}')) != null) {
        final search = activeTools.where((t) => t.name == 'web_search').firstOrNull;
        if (search != null) await _answerFromSearch(eng, history, input, answer, onAnswer, search, ctx);
      }
      if (answer.error != null) appLog('Agent', 'Antwort fehlgeschlagen: ${answer.error}', error: true);
      for (final st in answer.steps) {
        if (st.isError == true) {
          // Doppelter Aufruf ist nur eine Schleifenbremse, kein Fehler
          appLog('Tool', st.tool == null ? 'Schritt ohne Werkzeug: ${st.observation ?? st.thought ?? ''}' : '${st.tool}: ${st.observation ?? ''}',
              error: !isRepeatNotice(st.observation));
        }
      }
      final ms = lastStats;
      appLog('Agent', '${voice ? 'Gespräch' : 'Chat'}: ${answer.steps.length} Schritt(e)'
          '${ms == null ? '' : ', Prompt ${ms.promptTokens} neu/${ms.reusedTokens} aus Cache, '
              'erstes Token ${(ms.timeToFirstTokenMs / 1000).toStringAsFixed(1)} s, ${ms.tokensPerSecond.toStringAsFixed(1)} Tokens/s'}');
      answer.sources
        ..clear()
        ..addAll(_collectSources(answer, docs, ragHits, question: input));
      // Adressen, die in keiner Quelle vorkamen, hat das Modell erfunden → entfernen
      final known = [
        input,
        for (final st in answer.steps) st.observation ?? '',
        for (final d in docs) d.content,
        rag,
      ].join('\n');
      answer.text = stripInventedLinks(answer.text, known);
      // Guardrails: KI-Prüfung der Antwort (optional)
      if (gLevel != 'off' && guard.aiCheck && answer.error == null && answer.text.isNotEmpty) {
        final why = await _guardJudge(eng, input, answer.text);
        if (why != null) {
          _guardLog('output', 'Antwort ${gLevel == 'strict' ? 'zurückgehalten' : 'markiert'}: $why');
          answer.text = gLevel == 'strict'
              ? (isEnglish ? '⚠️ Guardrails: answer withheld ($why).' : '⚠️ Guardrails: Antwort zurückgehalten ($why).')
              : '${isEnglish ? '⚠️ Guardrails note' : '⚠️ Hinweis der Guardrails'}: $why\n\n${answer.text}';
        }
      }
      _guardRunLevel = 'off';
      // Ergebnisse (Produkte, Meldungen) als Karten fürs Karussell – mit Kategorie (Thema bzw. Suche)
      answer.cards = [
        for (final st in answer.steps)
          if (st.isError != true && const {'site_search', 'news', 'web_fetch', 'web_search', 'browser', 'scan_code', 'product_info'}.contains(st.tool))
            for (final c in contextCards(st.observation ?? '', tool: st.tool!, asked: '$input ${_searchWords(st)}', answer: answer.text)) {...c.toJson(), 'tag': cardTag(st.tool!, st.args)},
        // Links, die das Modell in die Antwort geschrieben hat (und die es wirklich gibt), ebenfalls als Karte
        for (final m in RegExp(r'https?://[^\s<>()\[\]]*[^\s<>()\[\].,;:!?\x27"]').allMatches(answer.text))
          if ((Uri.tryParse(m.group(0)!)?.path ?? '').length > 1)
            {'title': _linkTitle(m.group(0)!), 'link': cleanLink(m.group(0)!)},
      ].fold<List<Map<String, String>>>([], (acc, c) {
        // doppelte Links nur einmal (auch mit/ohne Tracking-Anhang)
        final l = c['link'] == null ? null : cleanLink(c['link']!);
        if (!acc.any((x) => x['link'] != null && cleanLink(x['link']!) == l)) acc.add(c);
        return acc;
      }).take(60).toList();
      // Karussell gewünscht, aber keine Treffer-Karten: Karten aus der Aufzählung der Antwort
      if (answer.view == OutputView.cards && answer.cards.isEmpty) {
        answer.cards = cardsFromText(answer.text);
        // ohne Link/Bild: nach der Antwort im Web ergänzen
        if (answer.cards.isNotEmpty && !headless && !voice) {
          final c0 = conv, e0 = answer;
          Future<void>.delayed(const Duration(milliseconds: 300), () => enrichCards(c0, e0));
        }
      }
      // Hat das Modell lange Adressen geschrieben, die schon als Karte da sind: aus dem Text nehmen
      if (answer.cards.isNotEmpty) answer.text = _stripCardLinks(answer.text);
      if (calc != null) answer.sources.insert(0, SourceRef('tool', 'Rechner'));
      // Nur eine Reaktion (👍): als Reaktion an deiner Nachricht zeigen statt als eigene Antwort
      if (!voice && answer.error == null && answer.cards.isEmpty && !isStoppedText(answer.text) &&
          !answer.steps.any((st) => const {'create_document', 'create_word', 'create_text', 'create_excel', 'create_presentation', 'create_chart', 'generate_image'}.contains(st.tool))) {
        final r = reactionOf(answer.text, infoGiven: infoGiven);
        if (r != null) {
          user.reaction = r;
          answer
            ..reaction = r
            ..text = '';
        }
      }
      // Quellen nur nennen, wenn sie in diesem Auftrag wirklich vorkamen (Suche, Seite, Wissen, deine Nachricht)
      if (answer.error == null && answer.text.isNotEmpty) {
        final evidence = [
          input,
          turnInput,
          for (final st in answer.steps) ...[st.observation ?? '', '${st.args}'],
          for (final src in answer.sources) '${src.label} ${src.url ?? ''}',
          for (final c in answer.cards) c.values.join(' '),
        ].join('\n');
        final chk = stripUnverifiedSources(answer.text, evidence);
        if (chk.removed.isNotEmpty) {
          appLog('Quellen', 'Nicht belegte Quellen entfernt: ${chk.removed.join(', ')}');
          answer.text = voice
              ? chk.text
              : '${chk.text}\n\n_${isEnglish ? 'Source not verified (${chk.removed.join(', ')}) – removed. Ask me to look it up and I\'ll search for real sources.' : 'Nicht geprüfte Quelle entfernt (${chk.removed.join(', ')}). Sag „Such Quellen dazu“, dann recherchiere ich echte.'}_';
        }
      }
      // Fakten-Check: nachgeschlagen → Angaben abgleichen; sonst als „aus dem Gedächtnis“ kennzeichnen
      if (answer.error == null && !runner.isStopped && answer.reaction == null && answer.text.trim().isNotEmpty && calc == null &&
          docs.isEmpty && rag.isEmpty && helpCtx.isEmpty && (factHint.isNotEmpty || fresh || needsSource(input))) {
        const web = {'web_search', 'web_fetch', 'browser', 'site_search', 'news'};
        final looked = answer.steps.any((st) => web.contains(st.tool) && st.isError != true &&
            (st.observation ?? '').isNotEmpty && !st.observation!.startsWith('Websuche ohne Ergebnis'));
        final any = answer.steps.any((st) => st.tool != null && st.isError != true);
        if (looked && !voice) {
          await _factCheck(eng, recheck ? asked : input, answer,
              [for (final st in answer.steps) if (st.isError != true) st.observation ?? ''].join('\n'),
              said: [input, for (final t in turns) if (t.$1) t.$2].join('\n'),
              previous: recheck ? before.text : '');
        } else if (!looked && (!any || factHint.isNotEmpty)) {
          answer.facts = {'state': 'memory'};
        }
      }
      // Team: Die Kontrolle prüft Arbeitsergebnisse und Entwürfe, bevor du sie siehst – bei Mängeln einmal zurück an den Agenten
      if (settings.teamControl && !voice && answer.error == null && !runner.isStopped && answer.reaction == null) {
        await _controlCheck(eng, input, answer, docs, crewById(answer.crew));
      }
      if (!runner.isStopped) {
        await _truthGate(eng, conv, input, answer,
            extra: '$rag\n$helpCtx\n${[for (final d in docs) d.content].join('\n')}', voice: voice, routine: noHistory);
      }
      if (voice) {
        final cleaned = cleanSpokenAnswer(answer.text, userInput: input, hidden: [voiceTurnHint(), _voiceHidden ?? '']);
        if (cleaned != answer.text.trim()) {
          appLog('Gespräch', 'Antwort gesäubert: ${answer.text.length - cleaned.length} Zeichen (Anweisungen/Systemprompt/Nachsprechen) entfernt');
          answer.text = cleaned;
        }
      }
      // Gespräch: nie stumm bleiben – kam vom Modell nichts Brauchbares, das ehrlich sagen
      if (voice && answer.error == null && answer.text.trim().isEmpty && answer.reaction == null && answer.files.isEmpty && !runner.isStopped) {
        try {
          final last = [for (final m in history.length > 6 ? history.sublist(history.length - 6) : history) if (m.role != 'system') '${m.role == 'user' ? 'Nutzer' : 'Belvin'}: ${m.content}'].join('\n');
          answer.text = cleanSpokenAnswer(cleanModelText(await _plainAsk(eng, 'Gespräch bisher:\n$last\nNutzer: ${input.trim()}\n\n'
              'Antworte als Belvin in ein bis zwei Sätzen auf die letzte Nachricht. Weißt du etwas nicht, sag das.', maxTokens: 160)), userInput: input).trim();
          appLog('Gespräch', answer.text.isEmpty ? 'Zweiter Versuch ebenfalls leer' : 'Leere Antwort – zweiter Versuch hat geklappt');
        } catch (_) {}
      }
      if (voice && answer.error == null && answer.text.trim().isEmpty && answer.reaction == null && answer.files.isEmpty) {
        appLog('Gespräch', 'Modell gab keine Antwort (${via ?? 'Modell'}) – sage es dem Nutzer');
        answer.text = isEnglish
            ? 'Sorry, I didn\'t get an answer from the model just now. Please ask again – or switch the model for conversations.'
            : 'Da ist gerade keine Antwort vom Modell gekommen. Frag bitte noch einmal – oder stell fürs Gespräch ein anderes Modell ein.';
      }
      if (runStarted != null) answer.durationMs = DateTime.now().difference(runStarted!).inMilliseconds;
      onAnswer?.call(answer.text, true);
      running = false;
      runningConvId = null;
      runStarted = null;
      unawaited(BackgroundWork.end('agent'));
      // Kommentare, die zu spät kamen (Antwort war schon fertig): als eigene Nachricht beantworten
      final late = runner.pendingNotes;
      for (final text in late) {
        final e = _noteEntries.where((x) => x.text == text).firstOrNull;
        if (e != null) _queue.add((conv: conv, text: text, docs: const <Attachment>[], placeholder: e));
      }
      _noteEntries.clear();
      _runningAnswer = null;
      _runner = null;
      try {
        await WakelockPlus.disable();
      } catch (_) {}
      conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
      conversations
        ..remove(conv)
        ..insert(0, conv);
      await storage.saveConversation(conv);
      _pollMemory();
      notifyListeners();
    }
    if (!voice && settings.autoSpeak && answer.error == null && answer.text.trim().isNotEmpty && ttsVoicePath != null) {
      unawaited(speakText(answer.text, key: answer).catchError((_) {}));
    }
    // Nicht dabei (App im Hintergrund oder anderer Chat offen) → Push-Nachricht, wenn fertig
    final away = WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed || current?.id != conv.id;
    if (!voice && !headless && away && answer.text.trim().isNotEmpty && !(inFeed && noHistory)) {
      final body = cleanModelText(answer.text).replaceAll(RegExp(r'[*_#>`]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
      // Wartet die Antwort auf dich, steht der Knopf gleich in der Mitteilung (Android)
      final acts = answer.error == null ? noticeActions(conv, answer) : const <(String, String)>[];
      final waits = acts.isNotEmpty;
      unawaited(notifyUser(answer.error != null ? NotifyKind.warnung : (waits ? NotifyKind.aktion : NotifyKind.ergebnis),
          answer.error != null ? 'Fehler in „${conv.title}“' : (waits ? 'Belvin wartet auf dich: ${conv.title}' : 'Antwort ist fertig: ${conv.title}'),
          body.length > 200 ? '${body.substring(0, 200)}…' : body,
          target: conv.id, source: 'chat:${conv.id}', actions: acts));
    }
    if (eng is RemoteBackend) eng.close();
    // Schnelles Modell ist gescheitert → automatisch mit dem starken Modell wiederholen
    final pairNow = modelPair;
    if (!usedCloud && !forceStrong && !voice && !headless && pairNow != null && via == _modelLabel(pairNow.$1) &&
        current?.id == conv.id && !isStoppedText(answer.text) && answer.reaction == null && (answer.error != null || answer.text.trim().isEmpty || deniesCapability(answer.text))) {
      final i = conv.entries.indexOf(answer);
      if (i > 0) {
        appLog('Modellwahl', 'Schnelles Modell ohne Antwort – wiederhole mit ${pairNow.$2.displayName}');
        _nextSwitchNote = 'Weiter mit ${pairNow.$2.displayName} – ${pairNow.$1.displayName} hatte keine brauchbare Antwort';
        await resendFrom(i - 1, strong: true);
        return;
      }
    }
    // Hybrid: Gerät hat nicht geklappt → On-Prem direkt bzw. Cloud nach Freigabe
    final esc = escalationProvider(conv);
    if (!usedCloud && via?.startsWith('On-Prem') != true && esc != null && !headless) {
      // „gescheitert“ = Fehler, leer – oder das Modell sagt selbst, dass es die Antwort nicht weiß
      final head = answer.text.trim().length > 300 ? answer.text.trim().substring(0, 300) : answer.text.trim();
      // Nur wirklich gescheitert: Fehler, leer, oder die Antwort BESTEHT aus „weiß ich nicht“/Absage
      // (früher reichte „keine Daten“ irgendwo in den ersten 300 Zeichen – dann ging fast jede Antwort in die Cloud)
      final first = RegExp(r'^[^.!?\n]*[.!?]?').stringMatch(head) ?? head;
      final searched = answer.steps.any((st) => const {'web_search', 'web_fetch', 'browser', 'site_search'}.contains(st.tool) && !st.isError);
      final failed = answer.error != null ||
          head.isEmpty ||
          (answer.reaction == null && !searched && answer.text.trim().length < 400 && (_unsure.hasMatch(first) || deniesCapability(head)));
      answer.cloudOffer = true;
      final toCloud = escalatesToCloud(conv);
      final ask = cloudConsentHandler;
      if (failed && !isStoppedText(answer.text) && !voice && current?.id == conv.id && (!toCloud || ask != null)) {
        var choice = NetworkChoice.once;
        if (toCloud && !conv.cloudAllowed) {
          choice = await ask!('Das Modell am Gerät konnte die Frage nicht beantworten. Mit ${esc.name} (${esc.model}) beantworten?');
          if (choice != NetworkChoice.deny) await _logCloudConsent(conv, choice);
        }
        if (choice != NetworkChoice.deny) {
          final i = conv.entries.indexOf(answer);
          if (i > 0) {
            appLog('KI-Modus', 'Gerät ohne Antwort (${answer.error != null ? 'Fehler: ${answer.error}' : head.isEmpty ? 'leer' : 'unsicher/Absage: ${first.length > 80 ? first.substring(0, 80) : first}'}) – weiter mit ${esc.name}');
            _nextSwitchNote = 'Weiter mit ${esc.name}${esc.onPrem ? '' : ' (Cloud)'} – das Gerät ${answer.error != null ? 'hatte einen Fehler' : head.isEmpty ? 'gab keine Antwort' : 'war sich nicht sicher'}';
            await resendFrom(i - 1, cloud: true);
            return;
          }
        }
      }
      notifyListeners();
    }
    // Vorgemerkte Nachricht aus einem anderen Chat jetzt beantworten
    _drainQueue();
  }

  /// Über welchen Anbieter dieser Chat parallel laufen kann (null = braucht das Modell am Gerät).
  ProviderConfig? _sideProvider(Conversation c) {
    final r = routingOf(c);
    if (r == 'cloud') return deviceOnline ? cloudProvider : null;
    if (r == 'onprem' || (r == 'hybrid' && hybridFirstOf(c) == 'onprem')) return onPremProvider;
    return null;
  }

  /// Nachricht in einem anderen Chat, während schon eine Antwort läuft: parallel beantworten, wenn der Chat
  /// über Cloud/On-Prem läuft (oder – im Hybrid-Modus – der Nutzer dem Ausweichen in die Cloud zustimmt).
  /// false = nicht möglich → die Nachricht wartet wie bisher.
  Future<bool> _trySideSend(String input) async {
    final conv = current;
    if (conv == null || conv.id == feedId || conv.id == runningConvId || _side.containsKey(conv.id)) return false;
    if (1 + _side.length >= maxParallelChats) {
      statusMessage = 'Es laufen schon $maxParallelChats Antworten – diese wartet, bis eine fertig ist';
      return false;
    }
    // Skills (/befehl), Begleiten und Anhänge brauchen den vollen Ablauf (Browser, Dateien) → einzeln
    if (input.startsWith('/') || wantsGuide(input) || attachments.isNotEmpty || isLocked(conv)) return false;
    // Suchen und Werkzeuge gehen nicht über die 2442 API: lieber kurz warten, als „kann ich nicht“ zu hören
    if ((_sideProvider(conv) ?? cloudProvider)?.kind == ProviderKind.api2442 && (wantsWebSearch(input) || requiredToolFor(input) != null)) {
      statusMessage = isEnglish ? 'Waits until the running answer is finished' : 'Wartet, bis die laufende Antwort fertig ist';
      return false;
    }
    var p = _sideProvider(conv);
    var cloud = p != null && !p.onPrem;
    if (p == null && routingOf(conv) == 'hybrid' && cloudProvider != null && deviceOnline) {
      // Hybrid: Das Modell am Gerät ist belegt – in die Cloud nur mit Nachfrage
      final cp = cloudProvider!;
      final ok = await deviceBridge.confirm(
          'Jetzt über die Cloud beantworten?',
          'Das Modell auf dem Gerät arbeitet gerade an einer anderen Antwort.\n\n'
              'Diese Frage jetzt über „${cp.name}“ beantworten? Dabei geht der Inhalt dieses Chats an den Cloud-Anbieter.\n\n'
              '„Nein“ = die Frage wartet, bis das Gerät frei ist.');
      if (!ok) return false;
      if (running == false) return false; // inzwischen frei → normaler Weg
      p = cp;
      cloud = true;
    }
    if (p == null) return false;
    final provider = p;
    final label = '${cloud ? 'Cloud' : 'On-Prem'} · ${provider.name} · ${provider.model}';

    final history = <ChatMessage>[
      for (final e in conv.entries)
        if (!(e.role == 'user' && e.reaction != null && ackReaction(e.text) != null))
          if (e.text.trim().isNotEmpty && e.error == null)
            ChatMessage(e.role, e.role == 'assistant' ? cleanModelText(e.text) : e.text)
          else if (e.role == 'assistant' && e.reaction != null)
            ChatMessage('assistant', e.reaction!),
    ];
    final user = ChatEntry(role: 'user', text: input);
    final answer = ChatEntry(role: 'assistant', via: label);
    conv.entries..add(user)..add(answer);
    if (conv.title == 'Neuer Chat') {
      final t = input.replaceAll('\n', ' ');
      conv.title = t.length > 40 ? '${t.substring(0, 40)}…' : t;
    }
    conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;

    // Werkzeuge wie im Chat – ohne Browser/Begleiten/Computer (davon gibt es nur einen)
    var tools = [
      for (final t in toolsFor(input, hasImages: false, hasDocs: false))
        if (!const {'browser', 'begleiten', 'computer'}.contains(t.name)) t,
    ];
    if (conv.internetOff || !deviceOnline) tools = [for (final t in tools) if (!t.requiresNetwork && !t.name.contains('__')) t];
    var required = requiredToolFor(input);
    if (required != null && !required.split('|').any((n) => tools.any((t) => t.name == n))) required = null;

    final AgentBackend be;
    try {
      be = await remoteBackend(provider);
    } catch (e) {
      answer.error = '$e';
      await storage.saveConversation(conv);
      notifyListeners();
      return true;
    }
    final system = _systemText(tools: tools);
    AgentRunner mk() => _makeRunner(be, system, tools: tools, requiredTool: required, conv: conv, interactive: true);
    final harness = AgentHarness(backend: be);
    final started = DateTime.now();
    _side[conv.id] = (harness: harness, started: started);
    statusMessage = null;
    appLog('Agent', 'Paralleler Chat über $label (${1 + _side.length} Antworten gleichzeitig)');
    unawaited(BackgroundWork.begin('side-${conv.id}', 'Agent schreibt eine Antwort …'));
    notifyListeners();

    var netOnce = false;
    Future<bool> net(String purpose) async {
      if (conv.internetOff) return false;
      if (conv.internetAllowed || netOnce) return true;
      if (alwaysAllowed(purpose)) return true;
      final ask = consentHandler;
      if (ask == null) return false;
      switch (await ask('$purpose\n(Chat „${conv.title}“)')) {
        case NetworkChoice.once:
          netOnce = true;
          return true;
        case NetworkChoice.chat:
          conv.internetAllowed = true;
          await storage.saveConversation(conv);
          return true;
        case NetworkChoice.always:
          final s = onlineServiceOf(purpose);
          if (s != null) await setAlwaysOnline(s.id, true);
          return true;
        case NetworkChoice.deny:
          return false;
      }
    }

    final ctx = ToolContext(
      requestNetwork: net,
      propose: (a) {
        answer.actions.add(a);
        notifyListeners();
      },
      onArtifact: (a) {
        conv.artifacts.add(a.toJson());
        if (const {'pdf', 'pptx', 'docx', 'xlsx', 'image', 'file'}.contains(a.kind)) answer.files.add(a.content);
        notifyListeners();
      },
    );
    ctx
      ..userRequest = input
      ..country = homeCountry;
    unawaited(() async {
      var agentMode = false;
      try {
        final first = mk();
        agentMode = first.agentMode;
        await for (final ev in harness.run(
            first: first,
            again: mk,
            history: history,
            input: isOfficialTopic(input) ? '$input\n\n${countryRule(countryFor(input, homeCountry))}'.trim() : input,
            context: ctx,
            options: HarnessOptions(
              source: 'chat',
              budget: harnessBudget,
              plan: activeProfile.verify ? CheckMode.auto : CheckMode.off,
              verify: activeProfile.verify ? CheckMode.auto : CheckMode.off,
            ))) {
          switch (ev) {
            case PlanMade(:final steps):
              answer.steps.add(StepLog(step: answer.steps.length + 1)
                ..thought = 'Mein Plan:\n${[for (var i = 0; i < steps.length; i++) '${i + 1}. ${steps[i]}'].join('\n')}'
                ..observation = 'Plan erstellt');
            case BudgetHit(:final what):
              answer.steps.add(StepLog(step: answer.steps.length + 1)
                ..thought = 'Zeit- bzw. Rechenbudget erreicht ($what) – ich höre hier auf.'
                ..isError = true);
            case StepStarted(step: final n):
              if (agentMode) answer.steps.add(StepLog(step: n));
            case StepStreaming(thought: final liveThought, answer: final liveAnswer):
              if (agentMode && liveThought != null) answer.steps.lastOrNull?.thought = liveThought;
              if (liveAnswer != null) answer.text = stripAnswerPreamble(liveAnswer, input, done: false) ?? '';
            case ToolCalled(:final tool, :final args, thought: final callThought):
              final last = answer.steps.lastOrNull;
              if (last != null) {
                last
                  ..tool = tool
                  ..args = args
                  ..thought = callThought;
              }
            case ToolResult(:final output, :final isError, :final duration):
              final last = answer.steps.lastOrNull;
              if (last != null) {
                last
                  ..observation = output
                  ..isError = isError
                  ..durationMs = duration.inMilliseconds;
              }
            case FinalAnswer(:final text, :final truncated):
              answer
                ..text = (stripAnswerPreamble(text, input) ?? text).trim()
                ..truncated = truncated;
            case AgentFinished(:final reason, :final message):
              switch (reason) {
                case AgentStopReason.error:
                  answer.error = message ?? 'Unbekannter Fehler';
                case AgentStopReason.stepLimit:
                  if (answer.text.isEmpty) answer.error = message ?? 'Schrittlimit erreicht';
                case AgentStopReason.stopped:
                  if (answer.text.isEmpty) answer.text = (message ?? '').startsWith('Budget aufgebraucht') ? unfinishedText(answer.steps) : _stoppedText(message);
                case AgentStopReason.answered:
                  break;
              }
            default:
              break;
          }
          notifyListeners();
        }
      } catch (e) {
        answer.error = e.toString();
      } finally {
        if (answer.error != null) appLog('Agent', 'Paralleler Chat fehlgeschlagen: ${answer.error}', error: true);
        answer.sources
          ..clear()
          ..addAll(_collectSources(answer, const [], const [], question: input));
        final known = [input, for (final st in answer.steps) st.observation ?? ''].join('\n');
        answer.text = stripInventedLinks(answer.text, known);
        answer.cards = [
          for (final st in answer.steps)
            if (st.isError != true && const {'site_search', 'news', 'web_fetch', 'web_search', 'scan_code', 'product_info'}.contains(st.tool))
              for (final c in contextCards(st.observation ?? '', tool: st.tool!, asked: '$input ${_searchWords(st)}', answer: answer.text)) {...c.toJson(), 'tag': cardTag(st.tool!, st.args)},
        ].take(60).toList();
        if (answer.cards.isNotEmpty) answer.text = _stripCardLinks(answer.text);
        await _truthGate(null, conv, input, answer);
        answer.durationMs = DateTime.now().difference(started).inMilliseconds;
        conv.updated = DateTime.now(); if (identical(conv, current)) conv.seen = conv.updated;
        _side.remove(conv.id);
        unawaited(BackgroundWork.end('side-${conv.id}'));
        if (be is RemoteBackend) be.close();
        try {
          await storage.saveConversation(conv);
        } catch (_) {}
        appLog('Agent', 'Paralleler Chat fertig: ${answer.steps.length} Schritt(e), ${(DateTime.now().difference(started).inMilliseconds / 1000).toStringAsFixed(1)} s');
        notifyListeners();
        _drainQueue();
      }
    }());
    return true;
  }

  void _drainQueue() {
    if (_queue.isNotEmpty && !running) {
      final i = _queue.indexWhere((x) => !_side.containsKey(x.conv.id));
      if (i < 0) return;
      final q = _queue.removeAt(i);
      q.conv.entries.remove(q.placeholder);
      statusMessage = null;
      unawaited(send(q.text, target: q.conv, withDocs: q.docs));
    }
  }

  // ------------------------------------------------------------ Web-Pilot (Begleiten)

  bool _pilotRunning = false, _pilotStop = false, _pilotNoGrammar = false;
  Completer<bool>? _pilotConfirm;
  final _pilotNotes = <String>[];

  /// Eine Entscheidung des Modells holen (kurz, ohne Werkzeuge).
  /// Interactive bauen oder ändern: Plan → Seite → Selbsttest → bis zu 3× nachbessern. Gespeichert wird nur, was den
  /// Selbsttest besteht; beim Ändern bleibt sonst die alte Fassung.
  Future<void> _gadgetTurn(Conversation conv, String input, AgentBackend eng, String via,
      {MiniApp? target, String change = '', void Function(String, bool)? onAnswer}) async {
    final user = ChatEntry(role: 'user', text: input.trim(), shown: _shownFor(input));
    final answer = ChatEntry(role: 'assistant', via: via, skill: gadgetBuilderName);
    conv.entries..add(user)..add(answer);
    if (conv.title == 'Neuer Chat') conv.title = target == null ? '🧩 Interactive bauen' : '🧩 ${target.title} ändern';
    runningConvId = conv.id;
    running = true;
    final sw = Stopwatch()..start();
    StepLog step(String what) {
      final l = StepLog(step: answer.steps.length + 1, tool: 'gadget', thought: what, args: {'Schritt': what});
      answer.steps.add(l);
      statusMessage = what;
      notifyListeners();
      return l;
    }

    void done(StepLog l, String obs, {bool error = false, required Stopwatch t}) {
      l
        ..observation = obs
        ..isError = error
        ..durationMs = t.elapsedMilliseconds;
      notifyListeners();
    }

    // Antwortlänge an den Kontext des Modells anpassen (Prompt grob 3 Zeichen je Token)
    int tok(String prompt, int want) => math.max(512, math.min(want, eng.contextSize - prompt.length ~/ 3 - 300));
    Future<String> ask(String prompt, int want) => _plainAsk(eng, prompt, maxTokens: tok(prompt, want));
    final tester = gadgetTester;
    Future<List<String>?> test(String html, List<String> hosts) async {
      final stat = gadgetStaticProblems(html);
      if (stat.isNotEmpty) return stat;
      if (tester == null) return null;
      return tester(html, hosts);
    }

    try {
      var html = '';
      var hosts = <String>[];
      var title = target?.title ?? '';
      var plan = '';
      if (target == null) {
        // 1. Plan
        final t1 = Stopwatch()..start();
        final s1 = step(isEnglish ? 'Planning the gadget' : 'Interactive planen');
        plan = cleanGadgetPlan(await ask(gadgetPlanPrompt(input), 320));
        title = gadgetTitleFromPlan(plan, input);
        done(s1, plan, t: t1);
        // 2. Seite schreiben
        final t2 = Stopwatch()..start();
        final s2 = step(isEnglish ? 'Writing the page' : 'Seite schreiben');
        final reply = await ask(gadgetWritePrompt(input, plan), 9000);
        html = extractGadgetHtml(reply) ?? '';
        hosts = extractGadgetHosts('$plan\n$reply');
        done(s2, html.isEmpty ? 'Keine Seite in der Antwort' : '${html.length} Zeichen', error: html.isEmpty, t: t2);
        if (html.isEmpty) throw StateError(isEnglish ? 'The model did not return a page.' : 'Das Modell hat keine Seite geliefert.');
      } else {
        // Ändern: nur die betroffenen Stellen
        final t2 = Stopwatch()..start();
        final s2 = step(isEnglish ? 'Changing the page' : 'Seite ändern');
        final reply = await ask(gadgetChangePrompt(target.title, target.html, change, request: target.request ?? ''), 9000);
        final edited = applyGadgetEdits(target.html, reply);
        html = edited ?? extractGadgetHtml(reply) ?? '';
        hosts = {...target.hosts, ...extractGadgetHosts(reply)}.toList();
        done(s2, edited != null ? 'Nur betroffene Stellen geändert' : (html.isEmpty ? 'Keine Änderung erkannt' : 'Seite neu geschrieben'),
            error: html.isEmpty, t: t2);
        if (html.isEmpty) throw StateError(isEnglish ? 'The model did not return a change.' : 'Das Modell hat keine Änderung geliefert.');
      }
      // 3. Selbsttest, bis zu 3× nachbessern
      var errors = <String>[];
      var tested = true;
      var designFixed = false;
      for (var round = 0; round <= gadgetMaxFixes; round++) {
        final tt = Stopwatch()..start();
        final st = step(round == 0 ? (isEnglish ? 'Self-test' : 'Selbsttest') : '${isEnglish ? 'Self-test' : 'Selbsttest'} ${round + 1}');
        final r = await test(html, hosts);
        if (r == null) {
          tested = false;
          done(st, isEnglish ? 'Not possible here – skipped' : 'Hier nicht möglich – übersprungen', t: tt);
          errors = [];
        } else {
          errors = r;
          done(st, errors.isEmpty ? (isEnglish ? 'Passed' : 'Bestanden') : errors.join('\n'), error: errors.isNotEmpty, t: tt);
        }
        // Design-Check: einmal nachbessern lassen, gespeichert wird aber auch ohne
        if (errors.isEmpty && !designFixed && round < gadgetMaxFixes) {
          final design = gadgetDesignProblems(html);
          if (design.isEmpty) break;
          designFixed = true;
          final td = Stopwatch()..start();
          final sd = step(isEnglish ? 'Design check' : 'Design-Check');
          final better = extractGadgetHtml(await ask(gadgetFixPrompt(target == null ? input : change, html, design), 9000));
          final ok = better != null && better.length > 80 && gadgetStaticProblems(better).isEmpty;
          done(sd, ok ? '${design.length} ${isEnglish ? 'points improved' : 'Punkte verbessert'}' : design.join('\n'), t: td);
          if (!ok) break;
          final before = html;
          html = better;
          // die verbesserte Fassung muss den Test ebenso bestehen – sonst bleibt die vorige
          final r2 = await test(html, hosts);
          if (r2 != null && r2.isNotEmpty) html = before;
          break;
        }
        if (errors.isEmpty || r == null || round == gadgetMaxFixes) break;
        final tf = Stopwatch()..start();
        final sf = step(isEnglish ? 'Fixing (${round + 1}/$gadgetMaxFixes)' : 'Nachbessern (${round + 1}/$gadgetMaxFixes)');
        final fixed = extractGadgetHtml(await ask(gadgetFixPrompt(target == null ? input : change, html, errors), 9000));
        if (fixed != null && fixed.length > 80) html = fixed;
        done(sf, fixed == null ? 'Keine Seite in der Antwort' : 'Neue Fassung', error: fixed == null, t: tf);
      }
      if (errors.isNotEmpty) {
        answer.error = null;
        answer.text = isEnglish
            ? '⚠️ ${target == null ? 'The gadget' : 'The change'} did not pass the self-test after $gadgetMaxFixes fixes – '
                '${target == null ? 'so I did not save it' : 'your gadget stays as it was'}.\n\nLast errors:\n${errors.map((e) => '- $e').join('\n')}\n\n'
                'Try again with a stronger model (e.g. cloud) or describe it more simply.'
            : '⚠️ ${target == null ? 'Das Interactive' : 'Die Änderung'} hat den Selbsttest auch nach $gadgetMaxFixes Nachbesserungen nicht bestanden – '
                '${target == null ? 'ich habe es deshalb nicht gespeichert' : 'dein Interactive bleibt, wie es war'}.\n\nLetzte Fehler:\n${errors.map((e) => '- $e').join('\n')}\n\n'
                'Versuch es mit einem stärkeren Modell (z. B. Cloud) oder beschreib es einfacher.';
        if (target != null) answer.apps = [target.id];
        return;
      }
      // 4. Speichern
      final MiniApp a;
      if (target == null) {
        a = await miniApps.create(title: title, fields: const [], html: html, convId: conv.id, request: input.trim(), note: isEnglish ? 'Built' : 'Erstellt');
        if (hosts.isNotEmpty) await miniApps.requestHosts(a, hosts);
      } else {
        a = target;
        await miniApps.revise(a, change.length > 60 ? '${change.substring(0, 60)}…' : change, (x) {
          x.html = html;
          x.custom = true;
        });
        final extra = [for (final h in hosts) if (!a.hosts.contains(h)) h];
        if (extra.isNotEmpty) await miniApps.requestHosts(a, extra);
        a.rev++;
      }
      answer.apps = [a.id];
      final secs = (sw.elapsedMilliseconds / 1000).round();
      final check = tested ? (isEnglish ? 'self-test passed' : 'Selbsttest bestanden') : (isEnglish ? 'not tested on this device' : 'hier nicht getestet');
      answer.text = target == null
          ? (isEnglish
              ? '🧩 **${a.title}** is ready – $check ($secs s).\n\n${gadgetPlanSummary(plan)}\n\nWant changes? Just write them here, e.g. “bigger numbers” or “add a reset button”. '
                  'Code and versions: open the gadget → ✏️ Edit.'
              : '🧩 **${a.title}** ist fertig – $check ($secs s).\n\n${gadgetPlanSummary(plan)}\n\nÄnderungen? Schreib sie einfach hier, z. B. „Zahlen größer“ oder „Füg einen Zurück-Knopf hinzu“. '
                  'Code und Fassungen: Interactive öffnen → ✏️ Bearbeiten.')
          : (isEnglish
              ? '🧩 **${a.title}** changed – version ${a.version}, $check ($secs s). Earlier versions: open the gadget → ✏️ Edit → Versions.'
              : '🧩 **${a.title}** geändert – Fassung ${a.version}, $check ($secs s). Frühere Fassungen: Interactive öffnen → ✏️ Bearbeiten → Fassungen.');
      if (hosts.isNotEmpty && target == null) {
        answer.text += isEnglish
            ? '\n\nWhen you open it, it asks to allow: ${hosts.join(', ')}.'
            : '\n\nBeim Öffnen fragt es nach der Freigabe für: ${hosts.join(', ')}.';
      }
      if (target == null && (conv.title == '🧩 Interactive bauen')) conv.title = '🧩 ${a.title}';
    } catch (e) {
      answer.error = '${isEnglish ? 'Interactive builder' : 'Interactive-Bauer'}: ${e is StateError ? e.message : e}';
      if (target != null) answer.apps = [target.id];
    } finally {
      answer.durationMs = sw.elapsedMilliseconds;
      statusMessage = null;
      running = false;
      runningConvId = null;
      conv.updated = DateTime.now();
      if (identical(conv, current)) conv.seen = conv.updated;
      await storage.saveConversation(conv);
      notifyListeners();
      onAnswer?.call(answer.text, true);
    }
  }

  /// Auftrag ans Modell: einen System-Prompt (Agent-Profil) schärfen, ohne den Zweck zu ändern.
  static String improvePromptRequest(String draft, {String name = ''}) =>
      'Verbessere den folgenden System-Prompt für einen KI-Agenten${name.trim().isEmpty ? '' : ' namens „${name.trim()}“'}. '
      'Behalte Zweck und Sprache des Entwurfs bei und erfinde keine neuen Aufgaben. Mach ihn klar und konkret:\n'
      '1. Rolle und Ziel in ein bis zwei Sätzen.\n'
      '2. Vorgehen als kurze, nummerierte Schritte.\n'
      '3. Regeln und Grenzen (was der Agent nie tut, wann er nachfragt oder warnt).\n'
      '4. Form der Antwort (Aufbau, Länge, Ton) – verlangt der Entwurf Quellen, dann immer mit der vollständigen Adresse der genauen Seite.\n'
      'Schreib in der Du-Form an den Agenten („Du bist …“), höchstens etwa 250 Wörter. '
      'Gib NUR den fertigen Prompt aus – ohne Einleitung, ohne Erklärung, ohne Code-Block.\n\nENTWURF:\n${draft.trim()}';

  /// Antwort des Modells auf [improvePromptRequest] säubern (Code-Zaun, „Hier ist …:“-Zeile, Anführungszeichen).
  static String cleanImprovedPrompt(String reply) {
    var t = reply.trim();
    final fence = RegExp(r'^```[a-zA-Z]*\n([\s\S]*?)\n?```$').firstMatch(t);
    if (fence != null) t = fence.group(1)!.trim();
    final lines = t.split('\n');
    if (lines.length > 1 && RegExp(r'^(hier (ist|kommt)|verbessert\w*|here is|here.s|improved)\b.*:\s*$', caseSensitive: false).hasMatch(lines.first.trim())) {
      t = lines.skip(1).join('\n').trim();
    }
    if (t.length > 1 && ((t.startsWith('"') && t.endsWith('"')) || (t.startsWith('„') && t.endsWith('“')))) t = t.substring(1, t.length - 1).trim();
    return t;
  }

  /// Auftrag ans Modell: einen Auftrag an ein Agent-Team schärfen, ohne etwas dazuzuerfinden.
  static String improveTaskRequest(String draft, {String team = '', List<(String name, String duty)> members = const []}) => [
        'Formuliere den folgenden Auftrag an ein Team aus KI-Agenten klarer${team.trim().isEmpty ? '' : ' (Team „${team.trim()}“)'}.',
        if (members.isNotEmpty) 'Im Team: ${[for (final m in members) m.$2.trim().isEmpty ? m.$1 : '${m.$1} (${m.$2.trim()})'].join(', ')}.',
        'Behalte Ziel und Sprache bei und erfinde keine Fakten, Zahlen, Namen oder Fristen dazu. Mach deutlich:',
        '1. Was am Ende vorliegen soll (Ergebnis und Form, z. B. Empfehlung mit Begründung, Tabelle, Entwurf einer Mail).',
        '2. Welche Angaben aus dem Entwurf gelten (Zahlen, Orte, Zeitraum) – unverändert übernehmen.',
        '3. Worauf es ankommt (z. B. Quellen mit vollständiger Adresse, Risiken nennen, Kosten ausrechnen).',
        'Fehlt eine wichtige Angabe, erfinde sie nicht – schreib am Ende eine Zeile „Offen: …“.',
        'Höchstens etwa 120 Wörter, Du-Form an das Team. Gib NUR den fertigen Auftrag aus – ohne Einleitung, ohne Erklärung, ohne Code-Block.',
        '',
        'ENTWURF:',
        draft.trim(),
      ].join('\n');

  /// Eingegebenen Prompt mit KI verbessern: System-Prompt eines Agent-Profils oder ([request] gesetzt) ein anderer
  /// Auftrag, z. B. der Auftrag an ein Team. null = kein Modell erreichbar oder nichts Brauchbares.
  Future<String?> improvePrompt(String draft, {String name = '', String? request}) async {
    if (draft.trim().isEmpty) return null;
    final eng = await _automationBackend();
    if (eng == null) return null;
    final out = await _exclusive('improve-prompt', () => _plainAsk(eng, request ?? improvePromptRequest(draft, name: name), maxTokens: 900));
    final t = cleanImprovedPrompt(out);
    return t.length < 20 ? null : t;
  }

  // ------------------------------------------------- Mitschrift auswerten

  /// Läuft gerade (Chat-Id → Stand, z. B. „Teil 2 von 5“).
  final Map<String, String> meetingRuns = {};

  Future<void> _saveMeeting(Conversation conv, ChatEntry e, MeetingNotes n, {String? original}) async {
    final first = e.text;
    e.meeting = n.toJson();
    e.text = composeMeeting(meetingHead(first), n, original ?? meetingOriginal(first));
    conv.updated = DateTime.now();
    if (current?.id == conv.id) conv.seen = conv.updated;
    await storage.saveConversation(conv);
    notifyListeners();
  }

  /// Zusammenfassung und Todos zur Mitschrift [e]. Das Original bleibt darunter stehen. [extra]: Angaben des Nutzers
  /// (Namen, Zuständige). Lange Gespräche werden Teil für Teil gelesen, damit nichts abgeschnitten wird.
  Future<void> analyseMeeting(Conversation conv, ChatEntry e, {String? extra, String? original}) async {
    if (meetingRuns.containsKey(conv.id)) return;
    final notes = MeetingNotes.fromJson(e.meeting);
    if (extra != null && extra.trim().isNotEmpty) notes.extra = [notes.extra, extra.trim()].where((x) => x.isNotEmpty).join('\n');
    notes.error = '';
    meetingRuns[conv.id] = '';
    await _saveMeeting(conv, e, notes, original: original);
    void at(String s) {
      meetingRuns[conv.id] = s;
      notifyListeners();
    }

    AgentBackend? used;
    try {
      await _exclusive(conv.id, () async {
        // Mitschriften bleiben am Gerät, außer der Chat ist fest auf Cloud oder eigenen Server gestellt
        final (eng, via, _) = await _backendFor(conv, routing: routingOf(conv) == 'hybrid' ? 'local' : null, forceStrong: true);
        if (eng == null) throw Exception(tr('Kein Modell bereit.'));
        used = eng;
        final text = meetingOriginal(e.text);
        final stamps = {for (final b in originalBlocks(text)) if (b.stamp.isNotEmpty) b.stamp};
        MeetingNotes read(String out) => parseMeeting(out, recorded: e.time, stamps: stamps, newId: newId);
        // Platz für Anleitung und Antwort freihalten
        final room = math.max(900, eng.contextSize - 2300);
        final tokens = await eng.countTokens(text);
        MeetingNotes found;
        if (tokens <= room) {
          at(tr('Liest das Gespräch …'));
          found = read(await _plainAsk(eng, meetingPrompt(text, extra: notes.extra), maxTokens: 1500));
        } else {
          final perToken = text.length / math.max(1, tokens);
          final parts = meetingChunks(text, (math.min(room, 6000) * perToken * 0.9).floor());
          final todos = <MeetingTodo>[];
          var sum = <String>[];
          for (final (i, p) in parts.indexed) {
            at('${tr('Liest Teil')} ${i + 1} ${tr('von')} ${parts.length} …');
            final x = read(await _plainAsk(eng, meetingPartPrompt(p, i + 1, parts.length, extra: notes.extra), maxTokens: 1100));
            todos.addAll(mergeTodos(const [], x.todos).where((t) => !todos.any((o) => o.text.toLowerCase() == t.text.toLowerCase())));
            if (x.summary.isNotEmpty) sum.add(x.summary);
          }
          // Sehr lange Gespräche: die Notizen selbst nochmals verdichten, bis sie Platz haben
          for (var round = 0; round < 3 && sum.length > 1 && await eng.countTokens(sum.join('\n\n')) > room; round++) {
            at(tr('Fasst zusammen …'));
            final next = <String>[];
            for (final p in meetingChunks(sum.join('\n\n'), (math.min(room, 6000) * perToken * 0.9).floor())) {
              next.add(read(await _plainAsk(eng, meetingJoinPrompt(p, extra: notes.extra), maxTokens: 900)).summary);
            }
            sum = next;
          }
          at(tr('Fasst zusammen …'));
          found = read(await _plainAsk(eng, meetingJoinPrompt(sum.join('\n\n'), extra: notes.extra), maxTokens: 1200))
            ..todos.clear()
            ..todos.addAll(todos);
        }
        if (found.summary.length < 10) throw Exception(tr('Das Modell hat keine Zusammenfassung geliefert.'));
        final done = MeetingNotes(summary: found.summary, todos: mergeTodos(MeetingNotes.fromJson(e.meeting).todos, found.todos), questions: found.questions, extra: notes.extra);
        e.via = via;
        await _saveMeeting(conv, e, done);
      });
    } catch (x) {
      appLog('Mitschrift', 'Auswertung: $x', error: true);
      await _saveMeeting(conv, e, MeetingNotes.fromJson(e.meeting)..error = '$x'.replaceFirst('Exception: ', ''));
    } finally {
      if (used case final RemoteBackend b) b.close();
      meetingRuns.remove(conv.id);
      notifyListeners();
    }
  }

  /// Todos einer Mitschrift ändern und speichern.
  Future<void> editMeeting(Conversation conv, ChatEntry e, void Function(MeetingNotes n) change) async {
    final n = MeetingNotes.fromJson(e.meeting);
    change(n);
    await _saveMeeting(conv, e, n);
  }

  /// Todo übernehmen (oder ein übernommenes nach dem Bearbeiten auffrischen): steht dann im Zeitlauf, mit Frist als Erinnerung.
  Future<void> takeTodo(Conversation conv, ChatEntry e, MeetingTodo t) async {
    await notifier.addTodo(t.id, t.text, [if (t.who.isNotEmpty) t.who, '${tr('aus')} „${conv.title}“'].join(' · '), due: t.due, target: conv.id);
    await editMeeting(conv, e, (n) {
      final i = n.todos.indexWhere((x) => x.id == t.id);
      t.added = true;
      i < 0 ? n.todos.add(t) : n.todos[i] = t;
    });
  }

  /// Einfache Anfrage ans Modell ohne Werkzeuge (Kontrolle, Nachbessern).
  Future<String> _plainAsk(AgentBackend eng, String prompt, {int maxTokens = 300}) async {
    final buf = StringBuffer();
    await for (final ev in eng.generate(skipThinking(await eng.formatChat([ChatMessage('user', prompt)])),
        sampling: const SamplingParams(temperature: 0.1), maxTokens: maxTokens)) {
      if (ev is TokenEvent) buf.write(ev.text);
    }
    return cleanModelText(buf.toString()).trim();
  }

  /// Kontrolle: prüft Fakten gegen die Belege, ob der Auftrag erfüllt ist, Ton/Anrede und Platzhalter.
  /// Reiner Text wird bei Mängeln einmal nachgebessert; bei Entwürfen und Dateien steht das Urteil an der Freigabe.
  Future<void> _controlCheck(AgentBackend eng, String task, ChatEntry answer, List<Attachment> docs, CrewRole? role) async {
    const fileTools = {'create_document', 'create_word', 'create_text', 'create_excel', 'create_presentation', 'create_chart', 'edit_file'};
    final madeFiles = answer.files.isNotEmpty || answer.steps.any((st) => fileTools.contains(st.tool) && st.isError != true);
    final drafts = [for (final a in answer.actions) if (a['status'] == 'pending') a];
    final usedWeb = answer.steps.any((st) => const {'web_search', 'web_fetch', 'browser', 'site_search', 'news'}.contains(st.tool));
    if (!worthControl(text: answer.text, hasDrafts: drafts.isNotEmpty, madeFiles: madeFiles, usedWeb: usedWeb, hasRole: role != null)) return;
    final evidence = [
      for (final st in answer.steps)
        if ((st.observation ?? '').trim().isNotEmpty && st.isError != true) '[${st.tool ?? 'Schritt'}] ${st.observation!.trim()}',
      for (final d in docs) '[${d.name}] ${d.content}',
    ].join('\n');
    final draftText = [
      for (final a in drafts)
        '${a['type']} an ${(a['name'] ?? '').isNotEmpty ? a['name'] : a['to'] ?? ''}'
            '${(a['subject'] ?? '').isEmpty ? '' : ' · Betreff: ${a['subject']}'}\n${a['body'] ?? ''}',
    ].join('\n---\n');
    final sw = Stopwatch()..start();
    statusMessage = isEnglish ? 'Review is checking …' : 'Kontrolle prüft …';
    notifyListeners();
    try {
      final reply = await _plainAsk(eng,
          controlPrompt(task: task, result: answer.text, drafts: draftText, evidence: evidence, role: role, today: DateTime.now()), maxTokens: 200);
      final (ok, notes) = parseControl(reply);
      if (ok) {
        answer.review = {'ok': true};
        appLog('Kontrolle', 'OK (${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s)');
        return;
      }
      var fixed = false;
      if (drafts.isEmpty && !madeFiles) {
        statusMessage = isEnglish ? 'Review: improving …' : 'Kontrolle: bessere nach …';
        notifyListeners();
        final again = await _plainAsk(eng, revisePrompt(task: task, result: answer.text, notes: notes), maxTokens: 1500);
        final cleaned = stripMetaPreamble(again).trim();
        // Die Überarbeitung darf nichts Unbelegtes dazuerfinden
        final invented = openClaims(cleaned, '$evidence\n${answer.text}', said: task, now: DateTime.now()).where((c) => !c.confirmed).toList();
        if (invented.isNotEmpty) appLog('Kontrolle', 'Überarbeitung verworfen, neu und unbelegt: ${invented.map((c) => c.text).join(' | ')}');
        if (cleaned.length >= answer.text.trim().length * 0.4 && !deniesCapability(cleaned) && invented.isEmpty) {
          answer.text = stripInventedLinks(cleaned, '$task\n$evidence\n${answer.text}');
          fixed = true;
        }
      }
      answer.review = {'ok': false, 'notes': notes, 'fixed': fixed};
      appLog('Kontrolle', '${fixed ? 'Nachgebessert' : 'Hinweise'}: ${notes.join(' | ')} (${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s)');
    } catch (e) {
      appLog('Kontrolle', 'Prüfung nicht möglich: $e', error: true);
    } finally {
      statusMessage = null;
    }
  }

  Future<String> _pilotAsk(AgentBackend eng, String system, String user) async {
    final buf = StringBuffer();
    final prompt = skipThinking(await eng.formatChat([ChatMessage('system', system), ChatMessage('user', user)]));
    Future<void> gen(String? grammar) async {
      buf.clear();
      await for (final ev in eng.generate(prompt, grammar: grammar, sampling: const SamplingParams(temperature: 0.2), maxTokens: 300)) {
        if (ev is TokenEvent) buf.write(ev.text);
      }
    }

    // Lokales Modell: die Grammatik erzwingt gültiges JSON mit einer erlaubten Aktion
    if (eng is LlamaEngine && !_pilotNoGrammar) {
      try {
        await gen(pilotGrammar());
      } catch (e) {
        appLog('Pilot', 'Grammatik nicht nutzbar ($e) – weiter ohne', error: true);
        _pilotNoGrammar = true;
        await gen(null);
      }
    } else {
      await gen(null);
    }
    return cleanModelText(buf.toString()).trim();
  }

  /// Begleiten als autonome Schleife. false = hier nichts zu tun (kein Ziel/keine Adresse) → normaler Agent.
  /// [startAt]: selbst gefundene Seite (Hilfe bei einem Schritt) mit [goal] und dem, was dazu schon bekannt ist.
  Future<bool> _runPilot(Conversation conv, String input, ChatEntry answer, AgentBackend eng, ToolContext ctx,
      {String? startAt, String? goal, List<String> background = const []}) async {
    var g = Guide.of(conv);
    final url = startAt ?? firstUrl(input);
    final said = goal ?? input.replaceFirst(RegExp(r'^\s*/[a-z0-9äöüß-]+\s*', caseSensitive: false), '').trim();
    String? startUrl;
    if (startAt != null || g == null || !g.active || (url != null && url != g.url)) {
      if (url == null) return false;
      g = Guide(goal: said.isEmpty ? 'Vorgang auf ${Uri.tryParse(url)?.host ?? url}' : said, url: url);
      g.history.addAll(background);
      startUrl = url;
      browser.stopWatch();
      _dataChoice.remove(conv.id);
    } else {
      // gehört die Begleitung zu einem Schritt der Anleitung, geht es danach mit dem nächsten weiter
      answer.helpStep ??= conv.entries.reversed.map((e) => e.helpStep).where((n) => (n ?? 0) > 0).firstOrNull;
      g.history.add('Nutzer: ${said.length > 400 ? '${said.substring(0, 400)}…' : said}');
      // Antwort auf die Frage nach einer persönlichen Angabe: in „Meine Daten“ hinterlegen (außer „nicht merken“)
      final asked = _dataAsk.remove(conv.id);
      if (asked != null) {
        final kept = await keepMyData(asked, said);
        if (kept.isNotEmpty) {
          g.log.add({'n': '', 'was': 'In „Meine Daten“ hinterlegt', 'warum': 'Damit ich künftig nicht mehr fragen muss', 'ergebnis': kept.join(', '), 'art': 'du'});
          g.history.add('Hinweis: Der Nutzer hat diese Angabe jetzt hinterlegt – nimm meine_daten, um sie einzutragen.');
        }
      }
      g.log.add({'n': '', 'was': 'Deine Antwort', 'warum': '', 'ergebnis': said.length > 200 ? '${said.substring(0, 200)}…' : said, 'art': 'du'});
    }
    final guide = g;
    // nacheinander speichern – zwei gleichzeitige Schreibvorgänge kämen sich in die Quere
    Future<void> saving = Future.value();
    Future<void> store() {
      conv.guide = guide.toJson();
      notifyListeners();
      return saving = saving.then((_) => storage.saveConversation(conv)).catchError((Object e) {
        appLog('Pilot', 'Speichern: $e', error: true);
      });
    }

    await store();
    _pilotRunning = true;
    _pilotStop = false;
    _pilotNotes.clear();
    appLog('Pilot', 'Start: ${guide.goal}${startUrl == null ? ' (weiter)' : ''}');
    final sw = Stopwatch()..start();
    // Schon einmal geschafft? Dann zuerst den gelernten Weg gehen
    final recipe = startUrl == null ? null : recipes.match(guide.goal, guide.url);
    if (startUrl != null) _pilotLearned[conv.id] = [];
    final learned = _pilotLearned[conv.id] ??= [];
    if (recipe != null) appLog('Pilot', 'Gelernter Weg: ${recipe.name} (${recipe.steps.length} Schritte)');
    try {
      final pilot = WebPilot(
        browser: browserTool,
        recipe: recipe?.steps ?? const [],
        maxSteps: 30,
        maxPageChars: ((eng.contextSize - 2500) * 2.4).clamp(2500, 10000).round(),
        ask: (sys, user) => _pilotAsk(eng, sys, user),
        // im Modus „Nur Schritte“ schickt der Browser dabei selbst eine Mitteilung
        handOver: (m) => browser.handOver('🙋 $m'),
        isStopped: () => _pilotStop,
        hold: () async {
          if (!_pilotPaused) return false;
          while (_pilotPaused && !_pilotStop) {
            await Future<void>.delayed(const Duration(milliseconds: 150));
          }
          return _pilotNotes.isNotEmpty;
        },
        clickedBefore: (label) {
          final hit = guide.pressed.where((p) => label.isEmpty || p.$1 == label).lastOrNull;
          if (hit == null) return '';
          return '${tr('Achtung')}: „${hit.$1}“ ${tr('wurde hier schon einmal gedrückt')} (${hit.$2}). ${tr('Nochmals drücken kann doppelt auslösen.')}';
        },
        beforeBinding: (label) async {
          final now = DateTime.now();
          guide.pressed.add((label, '${now.day}.${now.month}. ${now.hour}:${now.minute.toString().padLeft(2, '0')}'));
          await store();
        },
        confirmSubmit: (button, summary) async {
          // Bist du gerade nicht in der App, kommt die Frage als Mitteilung mit „Ja“/„Nein“ – Belvin wartet im Hintergrund
          final away = WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;
          final viaNotice = _pilotConfirm = Completer<bool>();
          if (!settings.browserShowActions || away) {
            unawaited(notifyUser(NotifyKind.aktion, 'Belvin braucht deine Bestätigung', 'Soll ich „$button“ klicken?\n\n${summary.length > 300 ? '${summary.substring(0, 300)}…' : summary}',
                target: conv.id, source: 'confirm:${conv.id}', actions: [('Ja, „$button“', 'pilotyes:${conv.id}'), ('Nein', 'pilotno:${conv.id}')]));
          }
          final ok = await Future.any([browser.confirm('Jetzt „$button“ klicken?', 'Das löst den Vorgang verbindlich aus.\n\n$summary'), viaNotice.future]);
          _pilotConfirm = null;
          guide.log.add({'n': '', 'was': '„$button“ – deine Entscheidung', 'warum': summary, 'ergebnis': ok ? 'von dir freigegeben' : 'von dir nicht freigegeben', 'art': 'du'});
          return ok;
        },
        userNotes: () {
          final n = [..._pilotNotes];
          _pilotNotes.clear();
          return n;
        },
        onThinking: (n) {
          browser.showActivity('überlegt den nächsten Schritt');
          notifyListeners();
        },
        onStep: (s) {
          appLog('Pilot', '${s.nr}. ${s.line} → ${s.result}${s.thought.isEmpty ? '' : ' (${s.thought})'}', error: s.isError);
          final r = RecipeStep.fromPilot(s);
          if (r != null && !s.result.startsWith('keine sichtbare')) learned.add(r);
          answer.steps.add(StepLog(step: s.nr)
            ..thought = s.thought.isEmpty ? s.line : '${s.line} – ${s.thought}'
            ..tool = s.args.isEmpty ? null : 'browser'
            ..args = s.args.isEmpty ? null : {...s.args}
            ..observation = s.result
            ..isError = s.isError
            ..durationMs = sw.elapsedMilliseconds);
          sw.reset();
          final mine = s.line.startsWith('Übergabe') || s.line.startsWith('Frage');
          guide.log.add({
            'n': '${guide.log.where((x) => x['art'] != 'du' || (x['n'] ?? '').isNotEmpty).length + 1}',
            'was': s.line,
            'warum': s.thought,
            'ergebnis': s.result,
            'art': mine ? 'du' : (s.isError ? 'fehler' : (s.args['action'] == 'click' || s.args['action'] == 'select' || s.args['action'] == 'check' || s.args['action'] == 'type' ? 'wahl' : 'schritt')),
          });
          for (final x in guide.steps) {
            x.status = 'erledigt';
          }
          guide.steps.add(GuideStep(s.line, you: s.line.startsWith('Übergabe') || s.line.startsWith('Frage'), status: 'erledigt'));
          if (guide.steps.length > 40) guide.steps.removeRange(0, guide.steps.length - 40);
          unawaited(store());
        },
      );
      final out = await pilot.run(goal: guide.goal, history: guide.history, startUrl: startUrl, ctx: ctx);
      appLog('Pilot', 'Ende: ${out.kind} nach ${out.steps} Schritten${recipe == null ? '' : ' (${pilot.recipeHits} aus dem gelernten Weg)'}');
      if (recipe != null && out.kind != 'stopp') {
        // Fehlschlag mit Ablauf merken – daraus wird der Fehlerbericht für ein stärkeres Modell
        unawaited(recipes.used(recipe,
            ok: out.kind == 'fertig',
            outcome: out.kind,
            goal: guide.goal,
            url: browserTool.currentHost.isEmpty ? guide.url : 'https://${browserTool.currentHost}',
            steps: [for (final x in guide.log) '${x['was']}${(x['ergebnis'] ?? '').isEmpty ? '' : ' → ${x['ergebnis']}'}'],
            note: out.text,
            recipeHits: pilot.recipeHits));
      }
      var learnedNote = '';
      if (out.kind == 'fertig') {
        final r = await recipes.learn(guide.goal, guide.url, learned, used: recipe);
        _pilotLearned.remove(conv.id);
        if (r != null && recipe == null) {
          learnedNote = '\n\n_${isEnglish ? 'I\'ve learned the way' : 'Den Weg habe ich mir gemerkt'} („${r.name}“) – '
              '${isEnglish ? 'next time it\'s faster.' : 'beim nächsten Mal geht es schneller.'}_';
        } else if (recipe != null && pilot.recipeHits > 0) {
          learnedNote = '\n\n_${isEnglish ? 'Took the learned way' : 'Gelernten Weg genutzt'}: ${pilot.recipeHits} ${isEnglish ? 'steps without asking the model' : 'Schritte ohne das Modell'}._';
        }
      }
      switch (out.kind) {
        case 'fertig':
          guide.state = 'fertig';
          guide.steps.lastOrNull
            ?..proof = out.proof
            ..unsure = out.unconfirmed;
          answer.text = '${out.text.isEmpty ? 'Erledigt.' : out.text}'
              '${out.proof.isNotEmpty && !out.text.contains(out.proof) ? '\n\n**${tr('Beleg auf der Seite')}:** „${out.proof}“' : ''}'
              '${out.unconfirmed ? '\n\n**${tr('Nicht bestätigt')}:** ${tr('Die Seite zeigt keine Bestätigung. Schau bitte nach, ob eine Bestätigungsmail gekommen ist, bevor du es wiederholst.')}' : ''}$learnedNote';
        case 'frage':
          answer.text = out.text;
          if (out.field != null) _dataAsk[conv.id] = out.field!;
        case 'uebergabe':
          answer.text = '🙋 ${out.text}\n\nSchreib „weiter“, sobald du so weit bist – dann mache ich weiter.';
        case 'limit':
          answer.text = 'Ich habe ${out.steps} Schritte gemacht und bin noch nicht am Ziel. Schreib „weiter“, dann mache ich weiter – '
              'oder sag mir, was ich anders machen soll.';
        case 'stopp':
          answer.text = _stoppedText();
        default:
          answer.text = out.text.isEmpty ? 'Das Modell hat keinen nächsten Schritt geliefert. Schreib „weiter“, um es noch einmal zu versuchen.' : out.text;
      }
      // Bericht: alles, was in diesem Vorgang getan und entschieden wurde – zum Aufklappen unter der Antwort
      if (guide.log.isNotEmpty) answer.report = [for (final x in guide.log) {...x}];
      await store();
      return true;
    } finally {
      _pilotRunning = false;
      _pilotPaused = false;
    }
  }

  /// Grund des letzten Stopps – steht dann unter der Antwort („gestoppt: …“), damit klar ist, wer oder was abgebrochen hat.
  String? _stopReason;

  /// „(gestoppt …)“ als Antworttext, mit Grund.
  String _stoppedText([String? message]) {
    final r = _stopReason ?? message;
    _stopReason = null;
    return r == null || r.trim().isEmpty ? (isEnglish ? '_(stopped)_' : '_(gestoppt)_') : (isEnglish ? '_(stopped: $r)_' : '_(gestoppt: $r)_');
  }

  /// Ist das eine abgebrochene Antwort ohne Inhalt?
  static bool isStoppedText(String t) => t.startsWith('_(gestoppt') || t.startsWith('_(stopped');

  /// [reason]: wer oder was stoppt – Standard: du (Stopp-Knopf).
  void stop([String? reason]) {
    if (running) _stopReason = reason ?? (isEnglish ? 'by you (stop button)' : 'von dir (Stopp-Knopf)');
    // Paralleler Chat im Blick: nur diesen stoppen, der Hauptlauf arbeitet weiter
    final side = _side[current?.id];
    if (side != null) {
      side.harness.stop();
      return;
    }
    if (_pilotRunning) {
      _pilotStop = true;
      browser.finishHandOver(false);
    }
    pendingDecision.value?.answer(NetworkChoice.deny);
    _listingStop = true;
    _harness?.stop();
    _runner?.stop();
    _teamStop = true;
    for (final r in _teamRunners) {
      r.stop();
    }
    engine?.stop();
    voiceEngine?.stop();
    strongEngine?.stop();
    _imageEngine?.cancel();
  }
}

/// Top-Level-Funktion: Die Closure für Isolate.run darf nur die beiden Pfade
/// enthalten – eine Closure in einer Methode würde den ganzen AppController
/// (inkl. AudioPlayer) mitschicken, was nicht erlaubt ist.
Future<void> _extractInBackground(String archivePath, String targetDir) =>
    Isolate.run(() => extractFileToDisk(archivePath, targetDir));

/// „Schon gesehen“-Listen für „nur neue Treffer“ (Inserate-Wächter …)
class _SeenFile implements SeenStore {
  _SeenFile(this.app);
  final AppController app;
  File get _f => File('${app.storage.root.path}/seen_links.json');
  Map<String, dynamic>? _cache;

  Future<Map<String, dynamic>> _all() async {
    if (_cache != null) return _cache!;
    try {
      _cache = (jsonDecode(await _f.readAsString()) as Map).cast<String, dynamic>();
    } catch (_) {
      _cache = {};
    }
    return _cache!;
  }

  @override
  Future<Set<String>> load(String key) async => {for (final x in ((await _all())[key] as List? ?? const [])) '$x'};

  @override
  Future<void> save(String key, Set<String> links) async {
    final a = await _all();
    // je Suche höchstens 500 Einträge merken
    a[key] = links.length > 500 ? links.toList().sublist(links.length - 500) : links.toList();
    try {
      await _f.writeAsString(jsonEncode(a));
    } catch (_) {}
  }
}

/// Eine Frage an den Nutzer im Chatverlauf (Internet, Cloud).
class ChatDecision {
  ChatDecision(this.kind, this.text, {this.why = ''});

  /// Warum Belvin fragt („Mein Wissen dazu ist zu alt …“)
  final String why;
  final String kind; // internet | cloud
  final String text;
  final done = Completer<NetworkChoice>();

  /// Die Karte wurde angezeigt (sonst fragt die App per Dialog).
  bool seen = false;

  void answer(NetworkChoice c) {
    if (!done.isCompleted) done.complete(c);
  }
}

/// Der Nutzer hat ein laufendes Team gestoppt.
class _TeamStopped implements Exception {
  const _TeamStopped();
}


/// Zeit um, ohne dass eine Antwort zustande kam: in ganzen Sätzen sagen, woran es lag.
String unfinishedText(List<StepLog> steps) {
  final why = <String>{};
  for (final st in steps) {
    if (st.isError != true || st.tool == null || isRepeatNotice(st.observation)) continue;
    final name = st.tool == 'web_search' ? (isEnglish ? 'web search' : 'Websuche') : st.tool!.replaceAll('_', ' ');
    final msg = (st.observation ?? '').replaceFirst(RegExp(r'^(Fehler:\s*)+'), '').split('\n').first.trim();
    why.add('$name – ${msg.length > 120 ? '${msg.substring(0, 119)}…' : msg}');
  }
  final b = StringBuffer(isEnglish ? 'I did not finish in time on this device.' : 'Ich bin in der Zeit hier am Gerät nicht fertig geworden.');
  if (why.isNotEmpty) {
    b.write('${isEnglish ? ' This did not work:' : ' Das hat nicht geklappt:'}\n\n${why.take(3).map((w) => '- $w').join('\n')}\n\n');
  } else {
    b.write(' ');
  }
  b.write(isEnglish ? 'Try again, or let a stronger model answer.' : 'Versuch es nochmal oder lass ein stärkeres Modell antworten.');
  return b.toString();
}

/// Kein Ergebnis, sondern ein Abbruch-Hinweis? (nicht als Vorarbeit an einem Ziel speichern)
bool isUnfinishedText(String t) =>
    RegExp(r'^_?\((gestoppt|stopped)').hasMatch(t.trim()) || t.startsWith('Ich bin in der Zeit hier am Gerät nicht') || t.startsWith('I did not finish in time on this device');


/// Anleitung des passenden Skills für ein Team-Mitglied (gekürzt, damit sie am Gerät nicht den Platz frisst).
String skillForMember(List<Skill> fits) {
  if (fits.isEmpty) return '';
  final s = fits.first;
  final how = s.instructions.trim();
  return 'Arbeite nach dem Skill „${s.name}“, soweit er zu deinem Teilauftrag passt:\n${how.length > 1400 ? '${how.substring(0, 1400)} …' : how}\n\n';
}


/// Was Team-Mitglieder im Browser dürfen: in Such- und Filterfelder tippen. Absenden, Anmelden, Formulare und „Meine Daten“ nicht.
Future<bool> teamMayBrowse(String host, String kind, String label) async =>
    kind == 'fill' &&
    !label.contains('Meine Daten') &&
    RegExp(r'such|search|find|filter|preis|price|fläche|größe|zimmer|\bort\b|plz|bezirk|region|\bvon\b|\bbis\b|datum|abflug|ziel|sortier', caseSensitive: false).hasMatch(label);

/// Passt [input] zum Fachgebiet eines Assistenten? Verglichen werden Wortanfänge mit Name und Anleitung.
/// [command]: Webseite oder App genannt – dann zählt nur der Name.
bool profileFits(String name, String prompt, String input, {bool command = false}) {
  const filler = {
    'berei', 'neues', 'suche', 'schau', 'bitte', 'öffne', 'seite', 'heute', 'aktue', 'infor', 'nutze', 'antwo', 'frage', 'deuts', 'sprac', 'immer', 'keine',
    'einen', 'einer', 'welch', 'diese', 'mache', 'machs', 'sowie', 'nicht', 'klare', 'konkr', 'kurze', 'texte', 'schre', 'assis', 'erste', 'zeige', 'erklä', 'möcht', 'kanns',
  };
  Set<String> stems(String t) => {
        for (final w in t.toLowerCase().split(RegExp(r'[^a-zäöüß]+')))
          if (w.length >= 5 && !filler.contains(w.substring(0, 5))) w.substring(0, 5),
      };
  final said = stems(input);
  // Sehr kurze Nachricht ohne Inhalt („Hallo“): der gewählte Assistent bleibt
  if (said.isEmpty) return !command;
  return said.intersection(stems(command ? name : '$name $prompt')).isNotEmpty;
}
