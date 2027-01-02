// Datenmodelle der App (persistiert als JSON).

import 'dart:math';

import 'package:agent_engine/agent_engine.dart' show isEngineChrome;

import '../l10n.dart';
import 'agent_face.dart';

String newId() {
  final r = Random();
  return '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${r.nextInt(1 << 32).toRadixString(36)}';
}

/// Ein importiertes GGUF-Modell im App-Verzeichnis.
class StoredModel {
  StoredModel({
    required this.id,
    required this.fileName,
    required this.path,
    required this.sizeBytes,
    required this.displayName,
    required this.architecture,
    required this.quantization,
    this.trainedContext,
    this.catalogId,
    DateTime? imported,
  }) : imported = imported ?? DateTime.now();

  final String id;
  final String fileName;
  final String path;
  final int sizeBytes;
  final String displayName;
  final String architecture;
  final String quantization;
  final int? trainedContext;
  final String? catalogId;
  final DateTime imported;

  String get sizeLabel => '${(sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';

  Map<String, Object?> toJson() => {
        'id': id,
        'fileName': fileName,
        'path': path,
        'sizeBytes': sizeBytes,
        'displayName': displayName,
        'architecture': architecture,
        'quantization': quantization,
        'trainedContext': trainedContext,
        'catalogId': catalogId,
        'imported': imported.toIso8601String(),
      };

  factory StoredModel.fromJson(Map<String, dynamic> j) => StoredModel(
        id: j['id'] as String,
        fileName: j['fileName'] as String,
        path: j['path'] as String,
        sizeBytes: (j['sizeBytes'] as num).toInt(),
        displayName: j['displayName'] as String? ?? j['fileName'] as String,
        architecture: j['architecture'] as String? ?? '?',
        quantization: j['quantization'] as String? ?? '?',
        trainedContext: (j['trainedContext'] as num?)?.toInt(),
        catalogId: j['catalogId'] as String?,
        imported: DateTime.tryParse(j['imported'] as String? ?? ''),
      );
}

/// Agent-Profil: System-Prompt und Verhalten.
class AgentProfile {
  AgentProfile({
    required this.id,
    required this.name,
    required this.systemPrompt,
    this.temperature = 0.3,
    this.maxSteps = 6,
    this.maxMinutes = 8,
    this.maxTokensK = 120,
    this.verify = true,
    this.useTools = true,
    this.builtin = false,
    this.tools,
    this.modelId,
    this.internet,
    this.guard,
    this.face,
    this.faceOk = false,
  });

  final String id;
  String name;
  String systemPrompt;

  /// Name, Stimme und Aussehen der Figur; null = noch niemand (Belvin schlägt beim ersten Anzeigen jemanden vor).
  AgentFace? face;

  /// Von dir bestätigt oder geändert
  bool faceOk;
  double temperature;
  int maxSteps;

  /// Budget je Auftrag: Zeit in Minuten, Tokens in Tausend (alle Modellaufrufe zusammen)
  int maxMinutes;
  int maxTokensK;

  /// Mehrteilige Aufträge planen und am Ende prüfen
  bool verify;
  bool useTools;
  final bool builtin;

  /// Nur diese Werkzeuge (Namen); null = alle eingeschalteten.
  List<String>? tools;

  /// Fester Modell-Wunsch (StoredModel.id); null = automatisch.
  String? modelId;

  /// Internet in Chats mit diesem Profil: true = immer erlaubt, false = immer aus, null = wie eingestellt.
  bool? internet;

  /// Guardrails in Chats mit diesem Profil: 'off', 'standard', 'strict'; null = wie allgemein eingestellt.
  String? guard;

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'systemPrompt': systemPrompt,
        'temperature': temperature,
        'maxSteps': maxSteps,
        'maxMinutes': maxMinutes,
        'maxTokensK': maxTokensK,
        'verify': verify,
        'useTools': useTools,
        'builtin': builtin,
        if (tools != null) 'tools': tools!,
        if (modelId != null) 'modelId': modelId!,
        if (internet != null) 'internet': internet!,
        if (guard != null) 'guard': guard!,
        if (face != null) 'face': face!.toJson(),
        if (faceOk) 'faceOk': true,
      };

  factory AgentProfile.fromJson(Map<String, dynamic> j) => AgentProfile(
        id: j['id'] as String,
        name: j['name'] as String,
        systemPrompt: j['systemPrompt'] as String,
        temperature: (j['temperature'] as num?)?.toDouble() ?? 0.3,
        maxSteps: (j['maxSteps'] as num?)?.toInt() ?? 6,
        maxMinutes: (j['maxMinutes'] as num?)?.toInt() ?? 8,
        maxTokensK: (j['maxTokensK'] as num?)?.toInt() ?? 120,
        verify: j['verify'] as bool? ?? true,
        useTools: j['useTools'] as bool? ?? true,
        builtin: j['builtin'] as bool? ?? false,
        tools: (j['tools'] as List?)?.cast<String>(),
        modelId: j['modelId'] as String?,
        internet: j['internet'] as bool?,
        guard: const {'off', 'standard', 'strict'}.contains(j['guard']) ? j['guard'] as String : null,
        face: AgentFace.fromJson(j['face']),
        faceOk: j['faceOk'] == true,
      );

  static List<AgentProfile> defaults() => [
        AgentProfile(
          id: 'assistant',
          name: 'Allgemeiner Assistent',
          builtin: true,
          systemPrompt:
              'Du bist ein hilfreicher, präziser Assistent, der vollständig offline auf diesem Gerät läuft. '
              'Antworte knapp und korrekt. Wenn dir Informationen fehlen, sag das offen.',
        ),
        AgentProfile(
          id: 'analyst',
          name: 'Datei-Analyst',
          builtin: true,
          maxSteps: 8,
          systemPrompt:
              'Du analysierst angehängte Dateien (Text, CSV, JSON). Lies die relevanten Stellen mit den Tools, '
              'bevor du antwortest, und nenne die Fundstelle (Datei und Zeile). Fasse Ergebnisse strukturiert zusammen; '
              'längere Tabellen oder Berichte legst du mit write_artifact ab.',
        ),
        AgentProfile(
          id: 'calc',
          name: 'Rechen-Assistent',
          builtin: true,
          temperature: 0.1,
          systemPrompt:
              'Du löst Rechen- und Umrechnungsaufgaben. Jede Rechnung führst du mit dem calculator-Tool aus '
              'und zeigst den Rechenweg kurz.',
        ),
        AgentProfile(
          id: 'chat',
          name: 'Nur Chat (ohne Tools)',
          builtin: true,
          temperature: 0.7,
          useTools: false,
          systemPrompt: 'Du bist ein freundlicher Gesprächspartner. Antworte in der Sprache des Nutzers.',
        ),
      ];
}

/// Protokoll eines Agenten-Schritts (für das Thought Log).
/// Ein Satz „Meine Daten“ (z. B. „Privat – alles“, „Nur das Nötigste“, „Firma“).
class DataProfile {
  DataProfile({String? id, required this.name, Map<String, String>? data})
      : id = id ?? newId(),
        data = data ?? {};
  final String id;
  String name;
  Map<String, String> data;

  bool get isEmpty => data.values.every((v) => v.trim().isEmpty);

  /// Welche Angaben drin stehen – nur die Namen der Felder, nie die Werte.
  String summary(String Function(String key) label) {
    final keys = [for (final e in data.entries) if (e.value.trim().isNotEmpty) e.key];
    if (keys.isEmpty) return 'noch leer';
    return keys.map(label).join(', ');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'data': {for (final e in data.entries) if (e.value.trim().isNotEmpty) e.key: e.value.trim()},
      };
  factory DataProfile.fromJson(Map<String, dynamic> j) => DataProfile(
        id: '${j['id'] ?? newId()}',
        name: '${j['name'] ?? 'Meine Daten'}',
        data: {for (final e in ((j['data'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
      );
}

class StepLog {
  StepLog({
    required this.step,
    this.thought = '',
    this.tool,
    this.args,
    this.observation,
    this.isError = false,
    this.durationMs = 0,
  });

  final int step;
  String thought;
  String? tool;
  Map<String, dynamic>? args;
  String? observation;
  bool isError;
  int durationMs;

  Map<String, Object?> toJson() => {
        'step': step,
        'thought': thought,
        'tool': tool,
        'args': args,
        'observation': observation,
        'isError': isError,
        'durationMs': durationMs,
      };

  factory StepLog.fromJson(Map<String, dynamic> j) => StepLog(
        step: (j['step'] as num).toInt(),
        thought: j['thought'] as String? ?? '',
        tool: j['tool'] as String?,
        args: (j['args'] as Map?)?.cast<String, dynamic>(),
        observation: j['observation'] as String?,
        isError: j['isError'] as bool? ?? false,
        durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
      );
}

/// Quelle einer Antwort: Modell, Dokument oder Webseite.
class SourceRef {
  const SourceRef(this.kind, this.label, [this.url]);

  /// Web-Adresse ohne Unterschiede, die keine sind (Schrägstrich am Ende, #anker, www.) – zum Erkennen von Doppelten.
  static String sameUrlKey(String url) {
    final u = Uri.tryParse(url.trim());
    if (u == null || u.host.isEmpty) return url.trim();
    final path = u.path.endsWith('/') ? u.path.substring(0, u.path.length - 1) : u.path;
    return '${u.host.toLowerCase().replaceFirst('www.', '')}$path${u.hasQuery ? '?${u.query}' : ''}';
  }

  /// Was am Quellen-Knopf steht: bei Webseiten immer die direkte Adresse der Seite (ohne https://),
  /// nie nur der Seitentitel oder die Domain einer Unterseite.
  String get display => switch (kind) {
        'model' => 'Modell: $label',
        'web' when url != null && url!.startsWith('http') => sameUrlKey(url!),
        _ => label,
      };

  /// Hinweis beim Darüberfahren: Titel der Seite (falls bekannt) und die volle Adresse.
  String get hint => url == null ? label : (label.isEmpty || label == url ? url! : '$label\n$url');
  final String kind; // model | doc | web
  final String label;
  final String? url;

  Map<String, Object?> toJson() => {'kind': kind, 'label': label, if (url != null) 'url': url};
  factory SourceRef.fromJson(Map<String, dynamic> j) =>
      SourceRef(j['kind'] as String? ?? 'model', j['label'] as String? ?? '', j['url'] as String?);
}

class ChatEntry {
  ChatEntry({
    required this.role,
    this.text = '',
    this.shown,
    List<StepLog>? steps,
    this.attachments = const [],
    this.error,
    this.truncated = false,
    this.tokensPerSecond,
    this.durationMs,
    List<Map<String, String>>? cards,
    this.viaVoice = false,
    List<SourceRef>? sources,
    List<String>? files,
    List<Map<String, String>>? actions,
    DateTime? time,
    this.via,
    this.fast,
    this.cloudOffer = false,
    this.skill,
    this.view,
    List<int>? checked,
    this.origin,
    this.originId,
    this.reaction,
    this.switchNote,
    this.weather,
    this.report,
    this.rating,
    this.feedback,
    this.feedbackTags = const [],
    this.ratedAt,
  })  : steps = steps ?? [],
        checked = checked ?? [],
        actions = actions ?? [],
        sources = sources ?? [],
        files = files ?? [],
        cards = cards ?? [],
        time = time ?? DateTime.now();

  final String role; // user | assistant
  String text;
  final List<StepLog> steps;
  final List<String> attachments;
  String? error;
  bool truncated;
  double? tokensPerSecond;
  int? durationMs; // wie lange die Antwort gedauert hat
  List<Map<String, String>> cards; // Ergebnis-Karten (Produkte, Meldungen) fürs Karussell
  final bool viaVoice; // im Gesprächsmodus gesprochen
  final List<SourceRef> sources;

  /// Dateipfade: beim Nutzer angehängte Bilder, beim Agenten erzeugte Dateien.
  final List<String> files;

  /// Vorgeschlagene Aktionen (E-Mail, WhatsApp) mit Status pending | sent | opened | discarded.
  final List<Map<String, String>> actions;
  final DateTime time;

  /// Wer geantwortet hat, wenn nicht das lokale Modell (z. B. „Cloud · Claude“).
  String? via;

  /// Schnellantwort ohne (bzw. mit verkürztem) Modelldurchlauf: wetter, kurs, websuche, nachrichten …
  String? fast;

  /// Lokale Antwort hat nicht geklappt – „Mit Cloud beantworten“ anbieten.
  bool cloudOffer;

  /// Mit welchem Skill geantwortet wurde (Name).
  String? skill;

  /// Darstellung der Antwort (OutputView: cards, table, list, steps …); null = Text
  String? view;

  /// Checkliste: abgehakte Punkte (Index)
  final List<int> checked;

  /// Herkunft in der Sammlung „Ergebnisse“ (z. B. „⚙ Tech-News“, „⏱ Morgen-Briefing“, „🎙 Gespräch“) und ihre Id
  String? origin;
  String? originId;

  /// Reaktion des Agenten auf eine Nutzer-Nachricht (z. B. 👍) – statt einer Antwort
  String? reaction;

  /// Modellwechsel sichtbar machen: „Weiter mit … (Grund)“ – steht klein über der Antwort.
  String? switchNote;

  /// Daten für die animierte Wetterkarte (Ort, Tag, Temperaturen, Vorschau)
  Map<String, dynamic>? weather;

  /// Auswertung einer Mitschrift (MeetingNotes: Zusammenfassung, Todos, offene Fragen); das Original steht in [text]
  Map<String, dynamic>? meeting;

  /// Bericht eines Begleiten-Laufs: was Belvin getan und entschieden hat ({n, was, warum, ergebnis, art})
  List<Map<String, String>>? report;

  /// „Was ich geändert habe“: Datei-Änderungen dieser Antwort ({file, what, snap, undone}) – mit Rückgängig.
  List<Map<String, String>>? changes;

  /// Team-Antwort: Team, Lauf und Kurzfassung des Laufs {id, run, data} – für die Team-Ansicht im Chat
  Map<String, dynamic>? team;

  /// Mini-Apps, die diese Antwort erstellt, geändert oder befüllt hat (ids) – Karte „Öffnen“
  List<String>? apps;

  /// Anzeige statt [text] (z. B. Interactive-Aufruf: Name und Eingaben statt der ganzen Anweisung) – das Modell bekommt [text]
  String? shown;

  /// Hilfe bei einem Schritt der Anleitung: seine Nummer (0 = noch nicht gewählt)
  int? helpStep;

  /// Fachrolle, die den Auftrag bearbeitet hat (crewRoles: buero, finanzen, uebersetzung, recherche, text)
  String? crew;

  /// Urteil der Kontrolle: {ok: bool, notes: [..], fixed: bool} – null = nicht geprüft
  Map<String, dynamic>? review;

  /// Fakten-Check: {state: 'ok'|'open'|'memory', open: [..]} – memory = aus dem Gedächtnis des Modells, ungeprüft
  Map<String, dynamic>? facts;

  /// Bewertung dieser Antwort durch den Nutzer: 1 = Daumen hoch, -1 = Daumen runter, null = keine
  int? rating;

  /// Freitext zur Bewertung und angekreuzte Gründe (z. B. „falsch“, „unvollständig“)
  String? feedback;
  List<String> feedbackTags;
  DateTime? ratedAt;

  Map<String, Object?> toJson() => {
        'role': role,
        if (via != null) 'via': via,
        if (fast != null) 'fast': fast,
        if (cloudOffer) 'cloudOffer': true,
        if (skill != null) 'skill': skill,
        if (view != null) 'view': view,
        if (checked.isNotEmpty) 'checked': checked,
        if (origin != null) 'origin': origin,
        if (originId != null) 'originId': originId,
        if (reaction != null) 'reaction': reaction,
        if (switchNote != null) 'switchNote': switchNote,
        if (weather != null) 'weather': weather,
        if (report != null && report!.isNotEmpty) 'report': report,
        if (changes != null && changes!.isNotEmpty) 'changes': changes,
        if (team != null) 'team': team,
        if (meeting != null) 'meeting': meeting,
        if (apps != null && apps!.isNotEmpty) 'apps': apps,
        if (crew != null) 'crew': crew,
        if (helpStep != null) 'helpStep': helpStep,
        if (shown != null) 'shown': shown,
        if (review != null) 'review': review,
        if (facts != null) 'facts': facts,
        if (rating != null) 'rating': rating,
        if ((feedback ?? '').isNotEmpty) 'feedback': feedback,
        if (feedbackTags.isNotEmpty) 'feedbackTags': feedbackTags,
        if (ratedAt != null) 'ratedAt': ratedAt!.toIso8601String(),
        'text': text,
        'steps': steps.map((s) => s.toJson()).toList(),
        'attachments': attachments,
        'error': error,
        'truncated': truncated,
        'tps': tokensPerSecond,
        if (durationMs != null) 'ms': durationMs,
        if (cards.isNotEmpty) 'cards': cards,
        'voice': viaVoice,
        if (sources.isNotEmpty) 'sources': sources.map((e) => e.toJson()).toList(),
        if (files.isNotEmpty) 'files': files,
        if (actions.isNotEmpty) 'actions': actions,
        'time': time.toIso8601String(),
      };

  factory ChatEntry.fromJson(Map<String, dynamic> j) => ChatEntry(
        role: j['role'] as String,
        text: j['text'] as String? ?? '',
        steps: [for (final s in (j['steps'] as List? ?? const [])) StepLog.fromJson((s as Map).cast())],
        attachments: (j['attachments'] as List? ?? const []).cast<String>(),
        // frühere Antworten: Anzeigen und Eigenwerbung von Suchmaschinen nicht mehr zeigen
        sources: [
          for (final x in (j['sources'] as List? ?? const []))
            if (!isEngineChrome('${(x as Map)['url'] ?? ''}')) SourceRef.fromJson(x.cast()),
        ],
        files: (j['files'] as List? ?? const []).cast<String>(),
        actions: [for (final a in (j['actions'] as List? ?? const [])) (a as Map).cast<String, String>()],
        error: j['error'] as String?,
        truncated: j['truncated'] as bool? ?? false,
        tokensPerSecond: (j['tps'] as num?)?.toDouble(),
        durationMs: (j['ms'] as num?)?.toInt(),
        cards: [
          for (final c in (j['cards'] as List? ?? const []))
            if (!isEngineChrome('${(c as Map)['link'] ?? ''}')) c.cast<String, String>(),
        ],
        weather: (j['weather'] as Map?)?.cast<String, dynamic>(),
        rating: (j['rating'] as num?)?.toInt(),
        feedback: j['feedback'] as String?,
        feedbackTags: (j['feedbackTags'] as List? ?? const []).cast<String>(),
        ratedAt: DateTime.tryParse(j['ratedAt'] as String? ?? ''),
        report: j['report'] == null ? null : [for (final x in (j['report'] as List)) if (x is Map) x.map((k, v) => MapEntry('$k', '$v'))],
        viaVoice: j['voice'] as bool? ?? false,
        time: DateTime.tryParse(j['time'] as String? ?? ''),
        via: j['via'] as String?,
        fast: j['fast'] as String?,
        skill: j['skill'] as String?,
        cloudOffer: j['cloudOffer'] as bool? ?? false,
        view: j['view'] as String?,
        checked: [for (final x in (j['checked'] as List? ?? const [])) (x as num).toInt()],
        origin: j['origin'] as String?,
        originId: j['originId'] as String?,
        reaction: j['reaction'] as String?,
        switchNote: j['switchNote'] as String?,
      )
        ..changes = j['changes'] == null ? null : [for (final x in (j['changes'] as List)) if (x is Map) x.map((k, v) => MapEntry('$k', '$v'))]
        ..apps = j['apps'] == null ? null : [for (final x in (j['apps'] as List)) '$x']
        ..crew = j['crew'] as String?
        ..helpStep = (j['helpStep'] as num?)?.toInt()
        ..team = (j['team'] as Map?)?.cast<String, dynamic>()
        ..meeting = (j['meeting'] as Map?)?.cast<String, dynamic>()
        ..shown = j['shown'] as String?
        ..review = (j['review'] as Map?)?.cast<String, dynamic>()
        ..facts = (j['facts'] as Map?)?.cast<String, dynamic>();
}

class Conversation {
  Conversation({
    required this.id,
    this.title = 'Neuer Chat',
    List<ChatEntry>? entries,
    List<Map<String, dynamic>>? artifacts,
    DateTime? updated,
    this.internetAllowed = false,
    this.internetOff = false,
    this.cloudAllowed = false,
    this.routing,
    this.hybridTarget,
    this.pinned = false,
    this.private = false,
    this.folder,
    this.icon,
    this.color,
    this.guide,
    this.view,
    this.profileId,
    DateTime? seen,
  })  : entries = entries ?? [],
        artifacts = artifacts ?? [],
        updated = updated ?? DateTime.now(),
        seen = seen ?? updated ?? DateTime.now();

  final String id;
  String title;
  final List<ChatEntry> entries;
  final List<Map<String, dynamic>> artifacts;
  DateTime updated;

  /// Wann du den Chat zuletzt angesehen hast (für „Neue Antwort“ in der Seitenleiste).
  DateTime seen;

  /// Nutzer hat Internet für diesen ganzen Chat freigegeben.
  bool internetAllowed;
  bool internetOff; // Internet in diesem Chat ganz aus (keine Web-Tools)
  bool cloudAllowed; // Cloud-Anbieter für den ganzen Chat freigegeben
  String? routing; // KI-Modus nur für diesen Chat (null = Einstellung)
  String? hybridTarget; // Hybrid: danach onprem | cloud (null = Einstellung)
  bool pinned; // oben angeheftet
  bool private; // privat: Öffnen nur nach Fingerabdruck/Gerätecode
  String? folder; // Ordner/Projekt in der Seitenleiste
  String? icon; // Symbol in der Seitenleiste (Schlüssel aus chatIcons)
  String? color; // Farbmarke (Schlüssel aus tagColors)
  Map<String, dynamic>? guide; // Begleitung durch eine Webseite (Ziel, Plan, aktueller Schritt)
  String? view; // Ausgabeformat für diesen Chat (OutputView), null = automatisch
  String? profileId; // Profil nur für diesen Chat (null = Ordner-Profil bzw. Standard)
  /// Privater Chat, der sich nicht entschlüsseln ließ: Originaldaten unverändert behalten, nie überschreiben.
  String? sealedBlob;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'entries': entries.map((e) => e.toJson()).toList(),
        'artifacts': artifacts,
        'updated': updated.toIso8601String(),
        'internetAllowed': internetAllowed,
        'internetOff': internetOff,
        if (cloudAllowed) 'cloudAllowed': true,
        if (routing != null) 'routing': routing,
        if (hybridTarget != null) 'hybridTarget': hybridTarget,
        if (pinned) 'pinned': true,
        if (private) 'private': true,
        if (folder != null) 'folder': folder,
        if (icon != null) 'icon': icon,
        if (color != null) 'color': color,
        if (guide != null) 'guide': guide,
        if (view != null) 'view': view,
        if (profileId != null) 'profileId': profileId,
        'seen': seen.toIso8601String(),
      };

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        id: j['id'] as String,
        title: j['title'] as String? ?? 'Chat',
        entries: [for (final e in (j['entries'] as List? ?? const [])) ChatEntry.fromJson((e as Map).cast())],
        artifacts: [for (final a in (j['artifacts'] as List? ?? const [])) (a as Map).cast<String, dynamic>()],
        updated: DateTime.tryParse(j['updated'] as String? ?? ''),
        internetAllowed: j['internetAllowed'] as bool? ?? false,
        internetOff: j['internetOff'] as bool? ?? false,
        cloudAllowed: j['cloudAllowed'] as bool? ?? false,
        routing: j['routing'] as String?,
        hybridTarget: j['hybridTarget'] as String?,
        pinned: j['pinned'] as bool? ?? false,
        private: j['private'] as bool? ?? false,
        folder: j['folder'] as String?,
        icon: j['icon'] as String?,
        color: j['color'] as String?,
        guide: (j['guide'] as Map?)?.cast<String, dynamic>(),
        view: j['view'] as String?,
        profileId: j['profileId'] as String?,
        seen: DateTime.tryParse(j['seen'] as String? ?? ''),
      );
}

/// Ein Chat kommt vom anderen Gerät: Der Inhalt mit der jüngeren Änderung gilt, „gesehen“ und der Stand der
/// Freigaben gelten, sobald eines der Geräte es sagt. [theirs] wird dabei angepasst oder verworfen.
/// Liefert (Ergebnis, ob es vom Empfangenen abweicht).
(Conversation, bool) mergeConversation(Conversation mine, Conversation theirs) {
  final keep = theirs.updated.isBefore(mine.updated);
  final (base, other) = keep ? (mine, theirs) : (theirs, mine);
  var differs = keep;
  if (other.seen.isAfter(base.seen)) {
    base.seen = other.seen;
    differs = true;
  }
  final byTime = {for (final e in other.entries) if (e.actions.isNotEmpty) '${e.role}|${e.time.microsecondsSinceEpoch}': e};
  for (final e in base.entries) {
    if (e.actions.isEmpty) continue;
    final o = byTime['${e.role}|${e.time.microsecondsSinceEpoch}'];
    if (o == null) continue;
    for (var i = 0; i < e.actions.length && i < o.actions.length; i++) {
      if (applyActionState(e.actions[i], o.actions[i]['status'], o.actions[i]['sa'])) differs = true;
    }
  }
  return (base, differs);
}

/// Stand einer Freigabe von einem anderen Gerät: gilt, wenn er jünger ist. „sa“ = wann er sich geändert hat.
bool applyActionState(Map<String, String> a, String? status, String? at) {
  final theirs = DateTime.tryParse(at ?? ''), mine = DateTime.tryParse(a['sa'] ?? '');
  if (status == null || theirs == null || (mine != null && !theirs.isAfter(mine))) return false;
  a
    ..['status'] = status
    ..['sa'] = at!;
  return true;
}

/// Wartet eine Aktion auf dich? „unklar“ = Belvin weiß nicht, ob die Mail hinausging – das entscheidest du.
bool actionWaits(Map<String, String> a) => a['status'] == 'pending' || a['status'] == 'unklar';

/// Hinweis neben einem Chat in der Seitenleiste.
enum ChatHint { none, running, queued, action, question, answer, error }

/// Was neben dem Chat stehen soll: Musst du etwas tun, gibt es eine neue Antwort, läuft etwas?
/// [deciding]: der laufende Chat wartet auf eine Entscheidung (Internet/Cloud).
ChatHint chatHint(Conversation c, {bool running = false, bool queued = false, bool deciding = false, bool selected = false}) {
  if (deciding) return ChatHint.action;
  // seit einem Tag unberührt: die Begleitung ruht und zählt nicht mehr
  if (c.guide?['state'] == 'aktiv' && !running && DateTime.now().difference(c.updated) <= const Duration(hours: 24)) return ChatHint.action;
  for (final e in c.entries) {
    if (e.actions.any(actionWaits)) return ChatHint.action;
  }
  if (running) return ChatHint.running;
  if (queued) return ChatHint.queued;
  if (selected || c.entries.isEmpty) return ChatHint.none;
  final last = c.entries.last;
  if (last.role != 'assistant' || !c.updated.isAfter(c.seen)) return ChatHint.none;
  if (last.error != null) return ChatHint.error;
  if (last.cloudOffer) return ChatHint.action;
  final t = last.text.trimRight();
  // selbst gestoppt: daran ist nichts neu und nichts offen
  if (t.startsWith('_(gestoppt: von dir') || t.startsWith('_(stopped: by you')) return ChatHint.none;
  if (t.endsWith('?')) return ChatHint.question;
  if (t.isNotEmpty || last.files.isNotEmpty) return ChatHint.answer;
  return ChatHint.none;
}

class AppSettings {
  AppSettings({
    this.contextSize = 2048,
    this.contextAuto = true,
    this.activeProfileId = 'assistant',
    this.lastModelId,
    this.autoLoadLastModel = true,
    Set<String>? enabledTools,
    this.darkMode,
    this.uiStyle = 'standard',
    this.appLanguage = 'de',
    this.guard,
    this.sttModelId,
    this.ttsVoiceId,
    this.systemVoice = '',
    this.slowVoice = '',
    Map<String, double>? voiceSpeed,
    Map<String, Map<String, dynamic>>? setups,
    List<Map<String, dynamic>>? allowedApps,
    this.sttLanguage = 'auto',
    this.autoSpeak = false,
    this.sendAfterVoice = true,
    this.voiceManualEnd = false,
    this.agentName = 'Belvin',
    this.callName = '',
    this.voiceWakeWord = true,
    this.voiceBargeIn = true,
    this.voiceBargeLevel = 'normal',
    this.voiceRate = 1.0,
    this.memoryConfirm = true,
    this.memorySensitive = false,
    this.meetingFollowUp = true,
    this.smtpHost = '',
    this.smtpPort = 465,
    this.smtpUser = '',
    this.smtpFrom = '',
    this.imapEnabled = false,
    this.imapHost = '',
    this.imapPort = 993,
    this.routing = 'local',
    this.autoModel = true,
    this.fastModelId,
    this.strongModelId,
    this.hybridFirst = 'local',
    this.hybridDirect = true,
    this.mcpServe = false,
    this.mcpServePort = 8765,
    this.mcpServeInternet = false,
    this.hybridTarget = 'cloud',
    this.subtaskModel = '',
    this.voiceRouting = '',
    this.voiceKnowledge = const [],
    this.qualityWeekly = true,
    this.magnitudeOffered = false,
    this.autoFixTypos = true,
    this.spellIgnore = const [],
    this.alwaysOnline = const [],
    this.computeViaMagnitude = false,
    this.qualityLast,
    this.automationModel = '',
    this.onPremId,
    this.cloudId,
    List<Map<String, dynamic>>? providers,
    this.voicePauseMs = 1200,
    this.voiceSmartTurn = true,
    this.voiceBackchannel = true,
    this.voiceAhead = true,
    this.voiceDuplex = true,
    this.voiceModel = true,
    this.voiceModelId,
    this.pocketOffered = false,
    this.voiceHintsHidden = const [],
    this.pocketVoice = '',
    this.voiceEnglish = true,
    this.voiceNearField = true,
    this.voiceSmartVad = true,
    this.homeCity = '',
    this.menuHint = true,
    this.menuHintAt = 0,
    this.menuOpenAt = 0,
    this.junelsDock = '',
    this.junelsDockFull = '',
    this.junelsCostume = '',
    this.tourVersion = '',
    this.graphGithub = '',
    List<Map<String, String>>? graphSources,
    this.computeHost = false,
    this.costumeByTask = true,
    this.floatBelvin = false,
    this.teamRoles = true,
    this.teamControl = true,
    List<String>? avoidIngredients,
    this.notifyPrefs,
    this.countryCode = '43',
    List<Map<String, String>>? watchFolders,
    List<Map<String, String>>? grantedFolders,
    this.lastWatchScan = 0,
    this.systemCheckSeen = false,
    Map<String, String>? installed,
    Map<String, String>? systemPrompts,
    Map<String, String>? folderProfiles,
    Map<String, dynamic>? heartbeat,
    Map<String, String>? pronunciations,
    Map<String, double>? modelSpeeds,
    this.browserRejectCookies = true,
    this.browserShowActions = true,
    this.showSteps = false,
    this.designVersion = 1,
    this.tips = true,
    this.tipsDismissed = '',
    this.calendarOk = false,
    this.autoWeather = false,
    this.eventWatch = true,
    this.travelMinutes = 30,
    this.skyPlace = '',
    List<String>? researchSites,
    List<Map<String, dynamic>>? callTemplates,
  })  : voiceSpeed = voiceSpeed ?? {},
        graphSources = graphSources ?? [],
        callTemplates = callTemplates ?? [],
        researchSites = researchSites ?? [],
        systemPrompts = systemPrompts ?? {},
        folderProfiles = folderProfiles ?? {},
        heartbeat = heartbeat ?? {},
        pronunciations = pronunciations ?? {},
        modelSpeeds = modelSpeeds ?? {},
        setups = setups ?? {},
        allowedApps = allowedApps ?? [],
        enabledTools = enabledTools ??
            {
              'text_search', 'read_file', 'json_query', 'calculator', 'write_artifact', 'datetime',
              'web_search', 'web_fetch', 'remember', 'search_history', 'knowledge_search',
              'create_document', 'create_word', 'create_text', 'create_excel', 'create_presentation', 'edit_file', 'find_loose_ends', 'mail_inbox', 'control_app', 'begleiten', 'skill_erstellen', 'create_chart', 'generate_image', 'look_at_image',
              'send_notification',
              'save_prompt',
              ...AppSettings.deviceTools,
              'site_search',
              'inserate',
              'browser',
              'scan_code', 'product_info', 'ingredient_list',
              'wissensnetz',
            },
        installed = installed ?? {},
        watchFolders = watchFolders ?? [],
        providers = providers ?? [],
        avoidIngredients = avoidIngredients ?? [],
        grantedFolders = grantedFolders ?? [];

  int contextSize;

  /// true = Context automatisch auf das Maximum der Geräteklasse setzen
  bool contextAuto;
  String activeProfileId;
  String? lastModelId;
  bool autoLoadLastModel;
  final Set<String> enabledTools;
  bool? darkMode; // null = System
  Map<String, dynamic>? guard; // Guardrails (siehe state/guardrails.dart)
  String appLanguage; // 'de' | 'en' – Sprache der Oberfläche und des Agenten
  String uiStyle; // 'standard' oder 'junels' (hell & warm wie die Webseite)

  // Sprache
  String? sttModelId; // Katalog-ID des Whisper-Modells
  String? ttsVoiceId; // Katalog-ID der Piper-Stimme ('__system__' = Stimme des Geräts)
  /// Sammlung „Ergebnisse“ zuletzt angesehen (für die Zahl ungelesener Ergebnisse)
  DateTime? feedSeen;

  /// Danach entstandene Ergebnisse, die einzeln schon angesehen wurden (Zeitpunkt in Mikrosekunden)
  Set<int> feedRead = {};

  /// Freigaben je Website (Ausfüllen/Absenden: frei, mit Rückfrage, nie) – siehe SitePolicy
  Map<String, dynamic> sitePolicy = {};

  /// „Meine Daten“ zum Ausfüllen von Formularen (nichts Sensibles)
  Map<String, String> myData = {};

  /// Ordner der Seitenleiste: Name → {pinned, icon, color}
  Map<String, Map<String, dynamic>> folderMeta = {};
  String systemVoice; // Stimme des Geräts: „Name|Locale“ (leer = Standard)
  String slowVoice; // 'own' = gewählte Stimme auch dann, wenn sie hier langsam rechnet
  /// Gemessenes Tempo der lokalen Stimmen (Ordner → ms je Zeichen), fürs Puffern beim Vorlesen.
  final Map<String, double> voiceSpeed;

  /// Freigegebene Apps zum Öffnen/Steuern (je Gerät, siehe app_control.dart).
  final List<Map<String, dynamic>> allowedApps;

  /// Geräte-Setups („Desktop“, „Handy“ …): gespeicherte gerätebezogene Einstellungen.
  final Map<String, Map<String, dynamic>> setups;

  /// Diese Schlüssel gehören zum Gerät (Modelle, Stimme, Werkzeuge, KI-Modus) – nicht zu dir als Person.
  static const deviceKeys = [
    'contextSize', 'contextAuto', 'lastModelId', 'autoLoadLastModel', 'enabledTools', 'darkMode', 'uiStyle', 'designVersion', 'appLanguage', 'guard', 'sttModelId',
    'ttsVoiceId', 'systemVoice', 'sttLanguage', 'autoSpeak', 'sendAfterVoice', 'voiceManualEnd', 'voiceWakeWord',
    'voiceBargeIn', 'voiceBargeLevel', 'voiceRate', 'routing', 'autoModel', 'hybridFirst', 'hybridDirect', 'hybridTarget', 'voicePauseMs', 'voiceSmartTurn', 'voiceBackchannel', 'voiceAhead', 'voiceDuplex', 'voiceModel', 'voiceModelId', 'pocketOffered', 'voiceHintsHidden', 'pocketVoice', 'voiceEnglish', 'voiceNearField',
    'voiceSmartVad', 'activeProfileId', 'allowedApps', 'modelSpeeds', 'heartbeat', 'fastModelId', 'strongModelId', 'subtaskModel', 'automationModel', 'voiceRouting', 'qualityLast', 'magnitudeOffered', 'computeViaMagnitude',
  ];

  /// Momentaufnahme der gerätebezogenen Einstellungen.
  Map<String, dynamic> deviceSnapshot() {
    final j = toJson();
    return {for (final k in deviceKeys) if (j.containsKey(k)) k: j[k]};
  }
  String sttLanguage; // auto | de | en
  bool autoSpeak; // Antworten automatisch vorlesen
  bool sendAfterVoice; // nach Spracheingabe sofort senden
  bool voiceManualEnd; // Gesprächsmodus: Ende per "Fertig"-Taste statt Sprechpause
  String agentName; // Name, auf den der Agent im Gespräch hört
  String callName; // Anruf-Assistent: in wessen Auftrag (zuletzt verwendet)
  bool voiceWakeWord; // Gesprächsmodus: nur reagieren, wenn der Name fällt
  String voiceBargeLevel; // Reinreden: 'leicht' | 'normal' | 'deutlich' (wie viel Stimme es braucht)
  double voiceRate; // Sprechtempo der Stimme (0,8 … 1,4)
  bool voiceBargeIn; // Gesprächsmodus: Reinreden unterbricht die Antwort (sonst nur Tipp/Name)
  bool memoryConfirm; // neue Gedächtnis-Einträge erst nach Bestätigung verwenden
  bool memorySensitive; // Gesundheit, Finanzen, Religion … merken erlaubt
  bool meetingFollowUp; // nach Terminen eine Folgemail vorschlagen (Push)
  // Mailversand direkt aus Belvin (Passwort liegt im Tresor, nicht hier)
  String smtpHost;
  int smtpPort;
  String smtpUser;
  String smtpFrom;
  bool get smtpReady => smtpHost.isNotEmpty && smtpUser.isNotEmpty;

  /// Posteingang lesen (IMAP, nur Kopfzeilen) – mit demselben Konto wie der Versand.
  bool imapEnabled;
  String imapHost;
  int imapPort;
  bool get imapReady => imapEnabled && imapHost.isNotEmpty && smtpUser.isNotEmpty;

  /// Automatische Modellwahl: einfache Fragen → schnelles, komplexe → starkes Modell
  bool autoModel;
  String? fastModelId;
  String? strongModelId;

  /// Wer antwortet: local | onprem | cloud | hybrid (erst lokal/On-Prem, Cloud nach Freigabe)
  String routing;

  /// Bei hybrid: zuerst „local“ (Gerät) oder „onprem“ (eigener Server)
  String hybridFirst;

  /// Hybrid: als aufwendig erkannte Aufgaben gleich ans Hybrid-Ziel geben (statt erst am Gerät zu versuchen)
  bool hybridDirect;

  /// Belvin als MCP-Server (nur auf diesem Gerät erreichbar, mit Schlüssel)
  bool mcpServe;
  int mcpServePort;

  /// Darf ein externer Aufruf ins Internet (Websuche usw.)?
  bool mcpServeInternet;

  /// Bei hybrid: danach „cloud“ (mit Freigabe) oder „onprem“ (eigener Server, ohne Freigabe)
  String hybridTarget;

  /// Modell für Teilaufgaben (Sub-Agenten): '' = wie eingestellt, sonst 'p:<Anbieter>'
  String subtaskModel;

  /// Modell fürs Gespräch (Voice): '' = wie der Chat, sonst wie bei Skills (local, strong, cloud, 'm:…', 'p:…')
  String voiceRouting;

  /// Zugeteiltes Wissen fürs Gespräch (wie bei Skills: leer = alles, Quellen-IDs, 'graph', '-')
  List<String> voiceKnowledge;

  /// Einmal pro Woche: Chats und Fehler prüfen, Unbeantwortetes zusammenfassen (Qualitätsbericht)
  bool qualityWeekly;

  /// Magnitude auf diesem Rechner: schon angeboten / Belvin-Rechner rechnet damit
  bool magnitudeOffered;

  /// Tippfehler beim Senden automatisch korrigieren; Wörter, die nie korrigiert werden
  bool autoFixTypos;
  List<String> spellIgnore;

  /// Feste Dienste, die immer ins Internet dürfen (ohne Rückfrage), z. B. 'open-meteo' – siehe online_services.dart
  List<String> alwaysOnline;
  bool computeViaMagnitude;
  DateTime? qualityLast;

  /// Modell für Automatik (geplante Aufgaben, Abläufe ohne eigene Wahl): '' = wie eingestellt, 'strong', 'm:…', 'p:…'
  String automationModel;
  String? onPremId;
  String? cloudId;

  /// Angebundene Anbieter (ohne Schlüssel – die liegen im Tresor)
  List<Map<String, dynamic>> providers;
  bool voiceSmartTurn; // Gesprächsmodus: Satzende erkennen → schneller antworten, bei „und …“ länger warten
  bool voiceBackchannel; // kurze Rückmeldung („Okay, Moment.“), wenn die Antwort dauert
  bool voiceDuplex; // Mac mit Apple-Chip, sobald geladen: Haru-4B hört und spricht gleichzeitig, Belvin erledigt die Aufträge
  bool voiceAhead; // Gesprächsmodus: Wetter, Kurse, Nachrichten und Termine schon holen, während du noch sprichst
  bool voiceModel; // Gesprächsmodus: eigenes kleines Modell für schnelle Antworten (komplexe Fragen → Hauptmodell)
  String? voiceModelId; // gewähltes Gesprächsmodell (null = automatisch)
  String pocketVoice; // eingebaute Pocket-TTS-Stimme ('' = Vorgabe des Pakets)
  bool voiceEnglish; // englische Passagen in deutschem Text mit dem englischen Pocket-Paket sprechen
  bool pocketOffered; // neue Standardstimme (Pocket TTS) wurde schon eingerichtet/angeboten
  List<String> voiceHintsHidden; // im Gespräch weggewischte Vorschläge (z. B. „faster-voice:piper-de-thorsten“)
  int voicePauseMs; // Gesprächsmodus: so lange Pause beendet die Äußerung
  bool voiceNearField; // Gesprächsmodus: leisere Stimmen im Hintergrund ignorieren
  bool voiceSmartVad; // Gesprächsmodus: Silero-Spracherkennung statt nur Lautstärke
  String homeCity; // Heimatort für Wetter und Morgen-Übersicht
  bool computeHost; // dieses Gerät stellt sein Modell als Belvin-Rechner bereit
  /// Angebundene Quellen des Wissensnetzes (zum Aktualisieren): {kind: github|folder|mcp, …}
  List<Map<String, String>> graphSources;
  String graphGithub; // zuletzt eingelesenes GitHub-Konto/Repo fürs Wissensnetz
  bool floatBelvin; // Belvin als Symbol über allen Apps (Android) bzw. Fenstern (Mac)
  bool costumeByTask; // Belvin zieht sich passend zur Anfrage an

  /// Team: Belvin wählt je Auftrag eine Fachrolle (Büro, Finanzen, Übersetzung, Recherche, Text)
  bool teamRoles;

  /// Team: Die Kontrolle prüft Arbeitsergebnisse und Entwürfe, bevor du sie siehst
  bool teamControl;
  String tourVersion; // bis zu welcher Version die geführte Tour gezeigt/übersprungen wurde (leer = noch nie)
  String junelsCostume; // gewähltes Kostüm der Figur (leer = nach Jahreszeit und Wetter)
  String junelsDockFull; // Platz der Figur auf Vollbild-Seiten (Gespräch, Anruf, Mitschrift): '' = links oben in der Kopfleiste, sonst "x,y"
  bool menuHint; // ab und zu zeigen, dass das Schnellmenü in Belvin steckt
  int menuHintAt, menuOpenAt; // zuletzt gezeigt / Schnellmenü zuletzt geöffnet (ms, 0 = nie)
  String junelsDock; // Platz der schwebenden Figur (Ergebnisse, Unterseiten): "x,y" mit x 0/1, y 0…1
  List<String> avoidIngredients; // Meide-Liste: beim Scannen von Produkten davor warnen (z. B. Magermilchpulver)
  /// Auf später verschoben: Kennung → {u: bis wann, a: seit wann}
  Map<String, dynamic> snoozed = {};

  /// Websites, die nur „Zustimmen“ anbieten: deine Antwort je Website.
  Map<String, bool> cookieWalls = {};

  /// Startseite: „Dein Tag“ ist eingeklappt.
  bool dayClosed = false;

  /// Geführter erster Auftrag: Chat, in dem er läuft ('' = keiner).
  String firstTask = '';
  Map<String, dynamic>? notifyPrefs; // Benachrichtigungen: Arten aus, Ruhezeit, Infos gesammelt
  String countryCode; // Landesvorwahl für WhatsApp (ohne +)
  List<Map<String, String>> watchFolders; // überwachte Ordner → Wissensbasis {id, name}
  List<Map<String, String>> grantedFolders; // Mac: freigegebene Ordner für Dateihilfe {id, name, path}
  int lastWatchScan;
  bool systemCheckSeen;

  /// Installierte Sprach-Modelle: Katalog-ID → Pfad (Datei oder Ordner)
  final Map<String, String> installed;

  /// Eigener Systemprompt je Profil (Profil-ID → Text); fehlt der Eintrag, gilt der Standard.
  final Map<String, String> systemPrompts;
  /// Ordner → Profil: Chats im Ordner nutzen dieses Profil (wenn sie kein eigenes haben).
  final Map<String, String> folderProfiles;
  /// Herzschlag: Belvin prüft regelmäßig von selbst eine Liste (on, every, from, to, list, profile, last, reports).
  final Map<String, dynamic> heartbeat;
  /// Eigene Aussprache für die Stimme: Wort → so sprechen.
  final Map<String, String> pronunciations;
  /// Gemessenes Tempo je Modell (Tokens/s) – entscheidet, ob im Gespräch ein kleineres Modell nötig ist.
  final Map<String, double> modelSpeeds;

  /// Browser: Cookie-Banner automatisch ablehnen.
  bool browserRejectCookies;

  /// Browser: Zeiger, Klicks, Tippen, Scrollen sichtbar machen (Seite klappt dabei auf).
  bool browserShowActions;

  /// Denkschritte (Überlegungen und Werkzeug-Aufrufe) unter jeder Antwort zeigen; aus = nur auf Wunsch über „Mehr“.
  bool showSteps;

  /// Stand des Designs auf diesem Gerät (2 = „Begleiter“ wurde einmal eingeschaltet).
  int designVersion;

  /// Belvin macht von sich aus Vorschläge (höchstens einen auf dem Startbild).
  bool tips;

  /// Abgelehnte Vorschläge (Schlüssel, durch Komma getrennt) – die kommen nicht wieder.
  String tipsDismissed;

  /// Der Kalender des Geräts wurde schon einmal gelesen (Zugriff erteilt) – erst dann zeigt das Startbild den nächsten Termin.
  bool calendarOk;

  /// Das Startbild holt das Wetter für den Standort des Geräts von selbst (vom Nutzer eingeschaltet).
  bool autoWeather;

  /// Wächter an Terminen: Überschneidungen, Zeit loszufahren, Regen zur Termin-Zeit
  bool eventWatch;

  /// Übliche Fahrzeit zu Terminen mit Ort (Minuten) – für „Zeit loszufahren“
  int travelMinutes;

  /// Zuletzt ermittelter Ortsname zum gerundeten Standort: „lat,lon|Name“ – spart die Ortsabfrage, solange du am selben Ort bist.
  String skyPlace;

  /// /recherche: nur diese Seiten durchsuchen (leer = ganzes Web).
  final List<String> researchSites;

  /// Anruf-Assistent: gespeicherte Vorlagen ({label, who, number, goal, windows, myName, details, durationMinutes})
  final List<Map<String, dynamic>> callTemplates;

  Map<String, Object?> toJson() => {
        'contextSize': contextSize,
        if (feedSeen != null) 'feedSeen': feedSeen!.toIso8601String(),
        if (feedRead.isNotEmpty) 'feedRead': feedRead.toList(),
        if (sitePolicy.isNotEmpty) 'sitePolicy': sitePolicy,
        if (myData.isNotEmpty) 'myData': myData,
        if (folderMeta.isNotEmpty) 'folderMeta': folderMeta,
        'contextAuto': contextAuto,
        'activeProfileId': activeProfileId,
        'lastModelId': lastModelId,
        'autoLoadLastModel': autoLoadLastModel,
        'enabledTools': enabledTools.toList(),
        'darkMode': darkMode,
        'uiStyle': uiStyle,
        'appLanguage': appLanguage,
        if (guard != null) 'guard': guard,
        'sttModelId': sttModelId,
        'ttsVoiceId': ttsVoiceId,
        'systemVoice': systemVoice,
        if (voiceSpeed.isNotEmpty) 'voiceSpeed': voiceSpeed,
        if (setups.isNotEmpty) 'setups': setups,
        if (allowedApps.isNotEmpty) 'allowedApps': allowedApps,
        'sttLanguage': sttLanguage,
        'autoSpeak': autoSpeak,
        'sendAfterVoice': sendAfterVoice,
        'voiceManualEnd': voiceManualEnd,
        'agentName': agentName,
        if (callName.isNotEmpty) 'callName': callName,
        'voiceWakeWord': voiceWakeWord,
        'voiceBargeIn': voiceBargeIn,
        'voiceBargeLevel': voiceBargeLevel,
        'voiceRate': voiceRate,
        'bargeInV2': true,
        'memoryConfirm': memoryConfirm,
        'memorySensitive': memorySensitive,
        'meetingFollowUp': meetingFollowUp,
        'smtpHost': smtpHost,
        'smtpPort': smtpPort,
        'smtpUser': smtpUser,
        'smtpFrom': smtpFrom,
        'imapEnabled': imapEnabled,
        'imapHost': imapHost,
        'imapPort': imapPort,
        'routing': routing,
        'autoModel': autoModel,
        if (fastModelId != null) 'fastModelId': fastModelId,
        if (strongModelId != null) 'strongModelId': strongModelId,
        'hybridFirst': hybridFirst,
        'hybridDirect': hybridDirect,
        'mcpServe': mcpServe,
        'mcpServePort': mcpServePort,
        'mcpServeInternet': mcpServeInternet,
        'hybridTarget': hybridTarget,
        if (subtaskModel.isNotEmpty) 'subtaskModel': subtaskModel,
        if (voiceRouting.isNotEmpty) 'voiceRouting': voiceRouting,
        if (voiceKnowledge.isNotEmpty) 'voiceKnowledge': voiceKnowledge,
        if (!qualityWeekly) 'qualityWeekly': false,
        if (magnitudeOffered) 'magnitudeOffered': true,
        if (!autoFixTypos) 'autoFixTypos': false,
        if (spellIgnore.isNotEmpty) 'spellIgnore': spellIgnore,
        if (alwaysOnline.isNotEmpty) 'alwaysOnline': alwaysOnline,
        if (computeViaMagnitude) 'computeViaMagnitude': true,
        if (qualityLast != null) 'qualityLast': qualityLast!.toIso8601String(),
        if (automationModel.isNotEmpty) 'automationModel': automationModel,
        if (onPremId != null) 'onPremId': onPremId,
        if (cloudId != null) 'cloudId': cloudId,
        'providers': providers,
        'voicePauseMs': voicePauseMs,
        'voiceSmartTurn': voiceSmartTurn,
        'voiceBackchannel': voiceBackchannel,
        'voiceAhead': voiceAhead,
        'voiceDuplex': voiceDuplex,
        'voiceModel': voiceModel,
        'voiceModelId': voiceModelId,
        'pocketOffered': pocketOffered,
        'voiceHintsHidden': voiceHintsHidden,
        'pocketVoice': pocketVoice,
        'voiceEnglish': voiceEnglish,
        'voiceNearField': voiceNearField,
        'voiceSmartVad': voiceSmartVad,
        'homeCity': homeCity,
        'avoidIngredients': avoidIngredients,
        'menuHint': menuHint,
        'menuHintAt': menuHintAt,
        'menuOpenAt': menuOpenAt,
        'junelsDock': junelsDock,
        'junelsDockFull': junelsDockFull,
        'junelsCostume': junelsCostume,
        'tourVersion': tourVersion,
        'graphGithub': graphGithub,
        'graphSources': graphSources,
        'computeHost': computeHost,
        'costumeByTask': costumeByTask,
        'floatBelvin': floatBelvin,
        'teamRoles': teamRoles,
        'teamControl': teamControl,
        if (snoozed.isNotEmpty) 'snoozed': snoozed,
        if (firstTask.isNotEmpty) 'firstTask': firstTask,
        if (dayClosed) 'dayClosed': true,
        if (cookieWalls.isNotEmpty) 'cookieWalls': cookieWalls,
        if (notifyPrefs != null) 'notifyPrefs': notifyPrefs,
        'countryCode': countryCode,
        'watchFolders': watchFolders,
        'grantedFolders': grantedFolders,
        'lastWatchScan': lastWatchScan,
        'systemCheckSeen': systemCheckSeen,
        'installed': installed,
        'systemPrompts': systemPrompts,
        'folderProfiles': folderProfiles,
        'heartbeat': heartbeat,
        'pronunciations': pronunciations,
        'modelSpeeds': modelSpeeds,
        'browserRejectCookies': browserRejectCookies,
        'browserShowActions': browserShowActions,
        'showSteps': showSteps,
        'designVersion': designVersion,
        'tips': tips,
        'tipsDismissed': tipsDismissed,
        'calendarOk': calendarOk,
        'autoWeather': autoWeather,
        'eventWatch': eventWatch,
        'travelMinutes': travelMinutes,
        'skyPlace': skyPlace,
        'researchSites': researchSites,
        if (callTemplates.isNotEmpty) 'callTemplates': callTemplates,
        'toolsVersion': toolsVersion,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings._fromJson(j)
    ..feedSeen = DateTime.tryParse(j['feedSeen'] as String? ?? '')
    ..feedRead = {for (final x in (j['feedRead'] as List? ?? const [])) if (x is num) x.toInt()}
    ..sitePolicy = ((j['sitePolicy'] as Map?) ?? const {}).cast<String, dynamic>()
    ..myData = {for (final e in ((j['myData'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'}
    ..folderMeta = {
      for (final e in ((j['folderMeta'] as Map?) ?? const {}).entries) '${e.key}': (e.value as Map).cast<String, dynamic>(),
    };
  factory AppSettings._fromJson(Map<String, dynamic> j) => AppSettings(
        contextSize: (j['contextSize'] as num?)?.toInt() ?? 2048,
        contextAuto: j['contextAuto'] as bool? ?? true,
        activeProfileId: j['activeProfileId'] as String? ?? 'assistant',
        lastModelId: j['lastModelId'] as String?,
        autoLoadLastModel: j['autoLoadLastModel'] as bool? ?? true,
        enabledTools: (j['enabledTools'] as List?)?.cast<String>().toSet(),
        darkMode: j['darkMode'] as bool?,
        uiStyle: j['uiStyle'] as String? ?? 'standard',
        appLanguage: j['appLanguage'] as String? ?? 'de',
        guard: (j['guard'] as Map?)?.cast<String, dynamic>(),
        sttModelId: j['sttModelId'] as String?,
        ttsVoiceId: j['ttsVoiceId'] as String?,
        systemVoice: j['systemVoice'] as String? ?? '',
        allowedApps: [for (final a in (j['allowedApps'] as List? ?? const [])) (a as Map).cast<String, dynamic>()],
        setups: {
          for (final e in ((j['setups'] as Map?) ?? const {}).entries) '${e.key}': (e.value as Map).cast<String, dynamic>(),
        },
        voiceSpeed: {for (final e in ((j['voiceSpeed'] as Map?) ?? const {}).entries) '${e.key}': (e.value as num).toDouble()},
        sttLanguage: j['sttLanguage'] as String? ?? 'auto',
        autoSpeak: j['autoSpeak'] as bool? ?? false,
        sendAfterVoice: j['sendAfterVoice'] as bool? ?? true,
        voiceManualEnd: j['voiceManualEnd'] as bool? ?? false,
        callName: (j['callName'] as String?) ?? '',
        // ab 1.232 heißt der Agent Belvin – wer den alten Vorgabenamen gespeichert hat, bekommt den neuen
        agentName: (j['agentName'] as String?)?.trim().isNotEmpty == true && (j['agentName'] as String).trim() != 'Junels' ? (j['agentName'] as String).trim() : 'Belvin',
        voiceWakeWord: j['voiceWakeWord'] as bool? ?? true,
        // ab 1.164 an: Reinreden unterbricht erst bei anhaltender Stimme (früher aus, weil Geräusche abbrachen)
        voiceBargeIn: j['bargeInV2'] == true ? (j['voiceBargeIn'] as bool? ?? true) : true,
        voiceBargeLevel: j['voiceBargeLevel'] as String? ?? 'normal',
        voiceRate: ((j['voiceRate'] as num?) ?? 1.0).toDouble().clamp(0.8, 1.4),
        memoryConfirm: j['memoryConfirm'] as bool? ?? true,
        memorySensitive: j['memorySensitive'] as bool? ?? false,
        meetingFollowUp: j['meetingFollowUp'] as bool? ?? true,
        smtpHost: j['smtpHost'] as String? ?? '',
        smtpPort: (j['smtpPort'] as num?)?.toInt() ?? 465,
        smtpUser: j['smtpUser'] as String? ?? '',
        smtpFrom: j['smtpFrom'] as String? ?? '',
        imapEnabled: j['imapEnabled'] as bool? ?? false,
        imapHost: j['imapHost'] as String? ?? '',
        imapPort: (j['imapPort'] as num?)?.toInt() ?? 993,
        routing: j['routing'] as String? ?? 'local',
        autoModel: j['autoModel'] as bool? ?? true,
        fastModelId: j['fastModelId'] as String?,
        strongModelId: j['strongModelId'] as String?,
        hybridFirst: j['hybridFirst'] as String? ?? 'local',
        hybridDirect: j['hybridDirect'] as bool? ?? true,
        mcpServe: j['mcpServe'] as bool? ?? false,
        mcpServePort: (j['mcpServePort'] as num?)?.toInt() ?? 8765,
        mcpServeInternet: j['mcpServeInternet'] as bool? ?? false,
        hybridTarget: j['hybridTarget'] as String? ?? 'cloud',
        subtaskModel: j['subtaskModel'] as String? ?? '',
        voiceRouting: j['voiceRouting'] as String? ?? '',
        voiceKnowledge: [for (final k in (j['voiceKnowledge'] as List?) ?? const []) '$k'],
        qualityWeekly: j['qualityWeekly'] != false,
        magnitudeOffered: j['magnitudeOffered'] == true,
        autoFixTypos: j['autoFixTypos'] != false,
        spellIgnore: [for (final w in (j['spellIgnore'] as List?) ?? const []) '$w'],
        alwaysOnline: [for (final w in (j['alwaysOnline'] as List?) ?? const []) '$w'],
        computeViaMagnitude: j['computeViaMagnitude'] == true,
        qualityLast: DateTime.tryParse('${j['qualityLast'] ?? ''}'),
        automationModel: j['automationModel'] as String? ?? '',
        onPremId: j['onPremId'] as String?,
        cloudId: j['cloudId'] as String?,
        providers: [for (final m in (j['providers'] as List? ?? const [])) (m as Map).cast<String, dynamic>()],
        voicePauseMs: (j['voicePauseMs'] as num?)?.toInt() ?? 1200,
        voiceSmartTurn: j['voiceSmartTurn'] as bool? ?? true,
        voiceBackchannel: j['voiceBackchannel'] as bool? ?? true,
        voiceAhead: j['voiceAhead'] as bool? ?? true,
        voiceDuplex: j['voiceDuplex'] as bool? ?? true,
        voiceModel: j['voiceModel'] as bool? ?? true,
        voiceModelId: j['voiceModelId'] as String?,
        pocketOffered: j['pocketOffered'] as bool? ?? false,
        voiceHintsHidden: (j['voiceHintsHidden'] as List?)?.cast<String>() ?? const [],
        pocketVoice: j['pocketVoice'] as String? ?? '',
        voiceEnglish: j['voiceEnglish'] as bool? ?? true,
        voiceNearField: j['voiceNearField'] as bool? ?? true,
        voiceSmartVad: j['voiceSmartVad'] as bool? ?? true,
        homeCity: j['homeCity'] as String? ?? '',
        menuHint: j['menuHint'] as bool? ?? true,
        menuHintAt: (j['menuHintAt'] as num?)?.toInt() ?? 0,
        menuOpenAt: (j['menuOpenAt'] as num?)?.toInt() ?? 0,
        junelsDock: j['junelsDock'] as String? ?? '',
        junelsDockFull: j['junelsDockFull'] as String? ?? '',
        junelsCostume: j['junelsCostume'] as String? ?? '',
        tourVersion: j['tourVersion'] as String? ?? '',
        graphGithub: j['graphGithub'] as String? ?? '',
        graphSources: [for (final x in (j['graphSources'] as List? ?? const [])) (x as Map).map((k, v) => MapEntry('$k', '$v'))],
        computeHost: j['computeHost'] as bool? ?? false,
        costumeByTask: j['costumeByTask'] as bool? ?? true,
        floatBelvin: j['floatBelvin'] as bool? ?? false,
        teamRoles: j['teamRoles'] as bool? ?? true,
        teamControl: j['teamControl'] as bool? ?? true,
        avoidIngredients: (j['avoidIngredients'] as List?)?.map((e) => '$e').toList(),
        notifyPrefs: (j['notifyPrefs'] as Map?)?.cast<String, dynamic>(),
        countryCode: j['countryCode'] as String? ?? '43',
        watchFolders: [for (final m in (j['watchFolders'] as List? ?? const [])) (m as Map).cast<String, String>()],
        grantedFolders: [for (final m in (j['grantedFolders'] as List? ?? const [])) (m as Map).cast<String, String>()],
        lastWatchScan: (j['lastWatchScan'] as num?)?.toInt() ?? 0,
        systemCheckSeen: j['systemCheckSeen'] as bool? ?? false,
        installed: (j['installed'] as Map?)?.cast<String, String>(),
        systemPrompts: (j['systemPrompts'] as Map?)?.cast<String, String>(),
        folderProfiles: (j['folderProfiles'] as Map?)?.cast<String, String>(),
        heartbeat: (j['heartbeat'] as Map?)?.cast<String, dynamic>(),
        pronunciations: (j['pronunciations'] as Map?)?.cast<String, String>(),
        modelSpeeds: {for (final e in ((j['modelSpeeds'] as Map?) ?? {}).entries) '${e.key}': (e.value as num).toDouble()},
        browserRejectCookies: j['browserRejectCookies'] as bool? ?? true,
        browserShowActions: j['browserShowActions'] as bool? ?? true,
        showSteps: j['showSteps'] as bool? ?? false,
        designVersion: (j['designVersion'] as num?)?.toInt() ?? 1,
        tips: j['tips'] as bool? ?? true,
        tipsDismissed: j['tipsDismissed'] as String? ?? '',
        calendarOk: j['calendarOk'] as bool? ?? false,
        autoWeather: j['autoWeather'] as bool? ?? false,
        eventWatch: j['eventWatch'] as bool? ?? true,
        travelMinutes: (j['travelMinutes'] as num?)?.toInt() ?? 30,
        skyPlace: j['skyPlace'] as String? ?? '',
        researchSites: (j['researchSites'] as List?)?.cast<String>(),
        callTemplates: [
          for (final t in (j['callTemplates'] as List?) ?? const []) if (t is Map) Map<String, dynamic>.from(t),
        ],
      )..snoozed = {...?(j['snoozed'] as Map?)?.cast<String, dynamic>()}..firstTask = j['firstTask'] as String? ?? ''..dayClosed = j['dayClosed'] == true..cookieWalls = {for (final e in ((j['cookieWalls'] as Map?) ?? const {}).entries) '${e.key}': e.value == true}.._migrateTools((j['toolsVersion'] as num?)?.toInt() ?? 1);

  static const toolsVersion = 23;
  static const deviceTools = ['weather', 'news', 'contacts_search', 'compose_email', 'compose_whatsapp', 'call_phone', 'calendar_add', 'calendar_list', 'file_search', 'file_rename', 'file_move'];

  /// Neue Tools bei älteren Einstellungen einschalten.
  void _migrateTools(int from) {
    if (from < 2) enabledTools.addAll(['web_search', 'web_fetch']);
    if (from < 3) enabledTools.addAll(['remember', 'search_history', 'knowledge_search']);
    if (from < 4) {
      enabledTools.addAll(['create_document', 'create_presentation', 'create_chart', 'generate_image', 'look_at_image']);
    }
    if (from < 5) enabledTools.add('send_notification');
    if (from < 6) enabledTools.add('save_prompt');
    if (from < 7) enabledTools.addAll(deviceTools);
    if (from < 8) enabledTools.add('site_search');
    // 1.19 hatte den Browser für bestehende Installationen vergessen
    if (from < 10 && !enabledTools.contains('browser')) enabledTools.add('browser');
    if (from < 9) enabledTools.add('browser');
    if (from < 11) enabledTools.add('edit_file');
    if (from < 12) enabledTools.add('find_loose_ends');
    if (from < 13) enabledTools.add('mail_inbox');
    if (from < 14) enabledTools.add('control_app');
    if (from < 15) enabledTools.add('begleiten');
    if (from < 16) enabledTools.add('skill_erstellen');
    if (from < 17) enabledTools.addAll(['create_word', 'create_excel']);
    if (from < 18) enabledTools.add('create_text');
    if (from < 19) enabledTools.addAll(['scan_code', 'product_info', 'ingredient_list']);
    if (from < 20) enabledTools.add('wissensnetz');
    if (from < 21) enabledTools.addAll(['ziele', 'teilaufgaben']);
    if (from < 22) enabledTools.add('gelernt');
    if (from < 23) enabledTools.add('inserate');
  }
}

/// Vorlagen für das Eingabefeld.
const promptPresets = <(String, String)>[
  ('Zusammenfassen', 'Fasse die angehängte Datei in 5 Stichpunkten zusammen.'),
  ('Suchen', 'Suche in den angehängten Dateien nach: '),
  ('Tabelle', 'Erstelle aus den Daten eine Markdown-Tabelle und lege sie als Artefakt ab.'),
  ('Liegengebliebenes', 'Was ist bei mir liegengeblieben? Prüfe Chats, Prozesse, Termine und Mails.'),
  ('Präsentation', 'Erstelle eine Präsentation mit 6 Folien zum Thema: '),
  ('PDF-Bericht', 'Schreibe einen kurzen Bericht als PDF über: '),
  ('Bild', 'Erzeuge ein Bild: '),
  ('Diagramm', 'Zeichne ein Balkendiagramm mit diesen Werten: '),
  ('Rechnen', 'Berechne: '),
  ('JSON prüfen', 'Lies die JSON-Datei und liste alle Schlüssel der obersten Ebene auf.'),
];

// ------------------------------------------------------------ Gespeicherte Prompts

enum ScheduleKind { off, daily, weekdays, weekly }

/// Gespeicherter Prompt, per Klick oder nach Zeitplan ausführbar.
class SavedPrompt {
  SavedPrompt({
    String? id,
    required this.title,
    required this.text,
    this.profileId,
    this.schedule = ScheduleKind.off,
    this.hour = 8,
    this.minute = 30,
    this.weekday = DateTime.monday,
    this.allowInternet = false,
    this.notify = true,
    this.notifyKind = 'auto',
    this.lastRun,
    this.enabled = true,
  }) : id = id ?? newId();

  final String id;
  String title;
  String text;
  String? profileId; // null = aktives Profil
  ScheduleKind schedule;
  int hour;
  int minute;
  int weekday; // 1 = Montag … 7 = Sonntag (nur wöchentlich)
  bool allowInternet; // automatisch ohne Nachfrage (für Läufe ohne Nutzer)
  bool notify;
  String notifyKind; // auto | aktion | warnung | erinnerung | ergebnis | info
  DateTime? lastRun;

  /// Auf welchem Gerät die Aufgabe zuletzt lief (Absprache zwischen Mac und Handy)
  String? lastDevice;
  bool enabled; // geplante Aufgabe an/aus (Zeitplan bleibt erhalten)

  static const weekdayNames = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];

  String get timeLabel => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  String get scheduleLabel => switch (schedule) {
        ScheduleKind.off => tr('Nur per Klick'),
        ScheduleKind.daily => '${tr('Täglich')} $timeLabel',
        ScheduleKind.weekdays => '${tr('Mo–Fr')} $timeLabel',
        ScheduleKind.weekly => '${tr('Jeden')} ${tr(weekdayNames[weekday - 1])} $timeLabel',
      };

  bool _dayMatches(DateTime d) => switch (schedule) {
        ScheduleKind.off => false,
        ScheduleKind.daily => true,
        ScheduleKind.weekdays => d.weekday <= DateTime.friday,
        ScheduleKind.weekly => d.weekday == weekday,
      };

  /// Nächster geplanter Zeitpunkt nach [from] (null = kein Zeitplan).
  DateTime? nextAfter(DateTime from) {
    if (schedule == ScheduleKind.off || !enabled) return null;
    for (var i = 0; i < 8; i++) {
      final d = DateTime(from.year, from.month, from.day + i, hour, minute);
      if (d.isAfter(from) && _dayMatches(d)) return d;
    }
    return null;
  }

  /// Letzter geplanter Zeitpunkt bis einschließlich [now].
  DateTime? lastDueBefore(DateTime now) {
    if (schedule == ScheduleKind.off) return null;
    for (var i = 0; i < 8; i++) {
      final d = DateTime(now.year, now.month, now.day - i, hour, minute);
      if (!d.isAfter(now) && _dayMatches(d)) return d;
    }
    return null;
  }

  /// Fällig? Verpasste Läufe werden nachgeholt, aber nur am selben Tag.
  bool isDue(DateTime now) {
    if (!enabled) return false;
    final due = lastDueBefore(now);
    if (due == null) return false;
    if (lastRun != null && !lastRun!.isBefore(due)) return false;
    return due.year == now.year && due.month == now.month && due.day == now.day;
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        'profileId': profileId,
        'schedule': schedule.name,
        'hour': hour,
        'minute': minute,
        'weekday': weekday,
        'allowInternet': allowInternet,
        'notify': notify,
        if (notifyKind != 'auto') 'notifyKind': notifyKind,
        if (!enabled) 'enabled': false,
        'lastRun': lastRun?.toIso8601String(),
        if (lastDevice != null) 'lastDevice': lastDevice,
      };

  factory SavedPrompt.fromJson(Map<String, dynamic> j) => SavedPrompt(
        id: j['id'] as String?,
        title: j['title'] as String? ?? '',
        text: j['text'] as String? ?? '',
        profileId: j['profileId'] as String?,
        schedule: ScheduleKind.values.asNameMap()[j['schedule']] ?? ScheduleKind.off,
        hour: (j['hour'] as num?)?.toInt() ?? 8,
        minute: (j['minute'] as num?)?.toInt() ?? 30,
        weekday: (j['weekday'] as num?)?.toInt() ?? 1,
        allowInternet: j['allowInternet'] as bool? ?? false,
        notify: j['notify'] as bool? ?? true,
        notifyKind: j['notifyKind'] as String? ?? 'auto',
        enabled: j['enabled'] as bool? ?? true,
        lastRun: DateTime.tryParse(j['lastRun'] as String? ?? ''),
      )..lastDevice = j['lastDevice'] as String?;
}

/// Dauer lesbar: "8 s", "1 min 5 s", "1 h 2 min".
String formatDuration(int ms) {
  final s = (ms / 1000).round();
  if (ms < 10000) return '${(ms / 1000).toStringAsFixed(1).replaceAll('.', isEnglish ? '.' : ',')} s';
  if (s < 60) return '$s s';
  if (s < 3600) return '${s ~/ 60} min ${s % 60} s';
  return '${s ~/ 3600} h ${(s % 3600) ~/ 60} min';
}

/// Startbild, ein Feld für alles: frühere Sachen und Skills, die zum Getippten passen (höchstens drei bzw. zwei).
/// Titel-Treffer am Wortanfang zuerst, dann die zuletzt bewegten.
(List<Conversation>, List<T>) startMatches<T>(String query, List<Conversation> convs, List<T> skills, {String Function(T)? skillName}) {
  final q = query.trim().toLowerCase();
  if (q.length < 2) return (const [], const []);
  int rank(String title) {
    final t = title.toLowerCase();
    if (t.startsWith(q)) return 0;
    if (RegExp('(^|[^\\p{L}\\p{N}])${RegExp.escape(q)}', unicode: true).hasMatch(t)) return 1;
    return t.contains(q) ? 2 : 9;
  }

  final hits = [for (final c in convs) if (rank(c.title) < 9) c]
    ..sort((a, b) {
      final r = rank(a.title).compareTo(rank(b.title));
      return r != 0 ? r : b.updated.compareTo(a.updated);
    });
  final name = skillName ?? (T s) => (s as dynamic).name as String;
  return (hits.take(3).toList(), [for (final s in skills) if (name(s).toLowerCase().contains(q)) s].take(2).toList());
}

/// Lässt sich die Rückfrage mit Ja oder Nein beantworten? („Soll ich buchen?“ ja – „Welche Farbe?“ nein.)
bool yesNoQuestion(String text) {
  final t = text.trimRight();
  if (!t.endsWith('?')) return false;
  // nur der letzte Satz zählt
  final cut = t.substring(0, t.length - 1).lastIndexOf(RegExp(r'[.!?\n]'));
  final q = t.substring(cut + 1).trim().toLowerCase();
  if (RegExp(r'\b(oder|welche[rsnm]?|was|wann|wo|wie|wer|wen|wem|warum|wohin|which|what|when|where|how|who|why|or)\b').hasMatch(q)) return false;
  return RegExp(r'^(soll|sollen|möchtest|willst|darf|kann|passt|ist|sind|hast|magst|brauchst|wäre|stimmt|geht|should|shall|do|does|is|are|can|may|would|want)\b').hasMatch(q);
}

/// Ein Auftrag, den du immer wieder gibst: derselbe /befehl an mindestens drei verschiedenen Tagen in zwei Wochen.
/// Daraus macht Belvin den Vorschlag, ihn künftig von selbst zu erledigen.
String? repeatedCommand(Iterable<Conversation> convs, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final days = <String, Set<int>>{};
  for (final c in convs) {
    for (final e in c.entries) {
      if (e.role != 'user' || n.difference(e.time).inDays > 14) continue;
      final m = RegExp(r'^/([a-z0-9äöüß-]{2,})').firstMatch(e.text.trim().toLowerCase());
      if (m == null) continue;
      (days[m.group(1)!] ??= {}).add(e.time.year * 400 + e.time.month * 32 + e.time.day);
    }
  }
  String? best;
  for (final e in days.entries) {
    if (e.value.length >= 3 && (best == null || e.value.length > days[best]!.length)) best = e.key;
  }
  return best;
}

/// Runden einer Sache: Jede beginnt mit einem Auftrag von dir (oder ganz am Anfang). Liefert die Start-Indizes.
List<int> roundStarts(List<ChatEntry> entries) => [
      for (var i = 0; i < entries.length; i++)
        if (i == 0 || entries[i].role == 'user') i,
    ];

/// Was bei einem Schritt herauskam bzw. worum es ging: Suchbegriff oder besuchte Seite.
String stepDetail(StepLog s) {
  final a = s.args ?? const <String, dynamic>{};
  for (final k in const ['query', 'q', 'suche', 'text']) {
    final v = a[k];
    if (v is String && v.trim().isNotEmpty) return v.trim().length > 60 ? '${v.trim().substring(0, 60)} …' : v.trim();
  }
  final u = a['url'];
  if (u is String) {
    final h = Uri.tryParse(u)?.host ?? '';
    if (h.isNotEmpty) return h.startsWith('www.') ? h.substring(4) : h;
  }
  return s.isError ? 'Fehler' : '';
}

/// Belvin in eigenen Worten: der erste Satz des letzten Gedankens (ohne Formatierung, höchstens 120 Zeichen).
String sayLine(ChatEntry e) {
  final t = (e.steps.lastOrNull?.thought ?? '').replaceAll(RegExp(r'[*_#>`|]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return '';
  final m = RegExp(r'^.{12,}?[.!?…](?=\s|$)').firstMatch(t);
  final first = (m?.group(0) ?? t).trim();
  return first.length > 120 ? '${first.substring(0, 118).trimRight()} …' : first;
}
