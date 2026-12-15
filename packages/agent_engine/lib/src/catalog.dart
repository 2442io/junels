// Modell-Katalog und Empfehlung je Gerät (Systemcheck).
//
// Alle Downloads kommen direkt von Hugging Face bzw. GitHub-Releases.
// Größen sind Richtwerte aus den Modellseiten (Stand 11/2026).

import 'device_profile.dart';

enum ModelKind { llm, stt, tts, image }

class CatalogEntry {
  const CatalogEntry({
    required this.id,
    required this.kind,
    required this.name,
    required this.description,
    required this.url,
    required this.fileName,
    required this.sizeBytes,
    required this.minClass,
    this.idealClass,
    this.language,
    this.isArchive = false,
    this.desktopOnly = false,
    this.vision = false,
  });

  final String id;
  final ModelKind kind;
  final String name;
  final String description;
  final String url;
  final String fileName;
  final int sizeBytes;

  /// Kleinste Geräteklasse, auf der das Modell sinnvoll läuft.
  final DeviceClass minClass;

  /// Klasse, für die das Modell die erste Empfehlung ist.
  final DeviceClass? idealClass;
  final String? language;

  /// tar.bz2-Archiv (Piper-Stimmen inkl. espeak-ng-Daten)
  final bool isArchive;

  /// Nur auf dem Mac empfehlen (z. B. Whisper in voller Präzision)
  final bool desktopOnly;

  /// Sprachmodell kann Bilder verstehen (Projektor-Datei mmproj-*.gguf im selben Repo).
  final bool vision;

  /// Hugging-Face-Repo (owner/name) aus der URL, sonst null.
  String? get hfRepo {
    final m = RegExp(r'huggingface\.co/([^/]+/[^/]+)/resolve/').firstMatch(url);
    return m?.group(1);
  }

  String get sizeLabel => sizeBytes >= 1 << 30
      ? '${(sizeBytes / (1 << 30)).toStringAsFixed(1)} GB'
      : '${(sizeBytes / (1 << 20)).round()} MB';

  /// Archive entpacken in diesen Ordner (Name ohne .tar.bz2).
  String get folderName => fileName.replaceAll(RegExp(r'\.tar(\.bz2)?$'), '');
}

const _mb = 1 << 20;

const modelCatalog = <CatalogEntry>[
  // ---------------------------------------------------------------- Sprachmodelle
  CatalogEntry(
    id: 'qwen3.5-2b',
    kind: ModelKind.llm,
    name: 'Qwen 3.5 2B',
    description: 'Neueste kleine Qwen-Generation, deutlich klüger als 2.5 bei gleicher Größe.',
    url: 'https://huggingface.co/unsloth/Qwen3.5-2B-GGUF/resolve/main/Qwen3.5-2B-Q4_K_M.gguf',
    fileName: 'Qwen3.5-2B-Q4_K_M.gguf',
    sizeBytes: 1300 * _mb,
    minClass: DeviceClass.s,
    idealClass: DeviceClass.s,
    vision: true,
  ),
  CatalogEntry(
    id: 'qwen3.5-4b',
    kind: ModelKind.llm,
    name: 'Qwen 3.5 4B',
    description: 'Stark bei Tools und Logik, beste Wahl für Handys und Tablets mit 6–8 GB.',
    url: 'https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/main/Qwen3.5-4B-Q4_K_M.gguf',
    fileName: 'Qwen3.5-4B-Q4_K_M.gguf',
    sizeBytes: 2780 * _mb,
    minClass: DeviceClass.m,
    idealClass: DeviceClass.m,
    vision: true,
  ),
  CatalogEntry(
    id: 'gemma-4-e2b',
    kind: ModelKind.llm,
    name: 'Gemma 4 E2B',
    description: 'Googles Modell fürs Handy: schnell auf dem Prozessor, gutes Deutsch, nutzt Werkzeuge zuverlässig. Standard am Handy.',
    url: 'https://huggingface.co/lmstudio-community/gemma-4-E2B-it-GGUF/resolve/main/gemma-4-E2B-it-Q4_K_M.gguf',
    fileName: 'gemma-4-E2B-it-Q4_K_M.gguf',
    sizeBytes: 3430 * _mb,
    minClass: DeviceClass.m,
    vision: true,
  ),
  CatalogEntry(
    id: 'gemma-4-e4b',
    kind: ModelKind.llm,
    name: 'Gemma 4 E4B',
    description: 'Größeres Handy-Modell von Google, sehr natürliche Sprache – Standard auf Handys mit viel Arbeitsspeicher.',
    url: 'https://huggingface.co/lmstudio-community/gemma-4-E4B-it-GGUF/resolve/main/gemma-4-E4B-it-Q4_K_M.gguf',
    fileName: 'gemma-4-E4B-it-Q4_K_M.gguf',
    sizeBytes: 5340 * _mb,
    minClass: DeviceClass.l,
    vision: true,
  ),

  CatalogEntry(
    id: 'qwen3.5-9b',
    kind: ModelKind.llm,
    name: 'Qwen 3.5 9B',
    description: 'Sehr guter Allrounder für Mac und starke Tablets.',
    url: 'https://huggingface.co/unsloth/Qwen3.5-9B-GGUF/resolve/main/Qwen3.5-9B-Q4_K_M.gguf',
    fileName: 'Qwen3.5-9B-Q4_K_M.gguf',
    sizeBytes: 6170 * _mb,
    minClass: DeviceClass.l,
    idealClass: DeviceClass.l,
    vision: true,
  ),
  CatalogEntry(
    id: 'gemma-4-26b-a4b',
    kind: ModelKind.llm,
    name: 'Gemma 4 26B A4B (MoE)',
    description: 'Großes Mixture-of-Experts-Modell: Qualität eines 26B, Tempo eines 4B. Für Macs ab 32 GB.',
    url: 'https://huggingface.co/lmstudio-community/gemma-4-26B-A4B-it-GGUF/resolve/main/gemma-4-26B-A4B-it-Q4_K_M.gguf',
    fileName: 'gemma-4-26B-A4B-it-Q4_K_M.gguf',
    sizeBytes: 16800 * _mb,
    minClass: DeviceClass.xl,
    idealClass: DeviceClass.xl,
    desktopOnly: true,
    vision: true,
  ),

  CatalogEntry(
    id: 'qwen3-omni-30b',
    kind: ModelKind.llm,
    name: 'Qwen3-Omni 30B (hört direkt)',
    description: 'Alibabas Omni-Modell (Apache 2.0): versteht Sprache direkt – im Test genauer als Parakeet – und Bilder. '
        'MoE mit 3 B aktiven Parametern, am Mac ähnlich schnell wie Gemma 26B. Für „Zuhören: Qwen3-Omni“ im Gespräch. Macs ab 32 GB.',
    url: 'https://huggingface.co/ggml-org/Qwen3-Omni-30B-A3B-Instruct-GGUF/resolve/main/Qwen3-Omni-30B-A3B-Instruct-Q4_K_M.gguf',
    fileName: 'Qwen3-Omni-30B-A3B-Instruct-Q4_K_M.gguf',
    sizeBytes: 17698 * _mb,
    minClass: DeviceClass.xl,
    desktopOnly: true,
    vision: true,
  ),
  CatalogEntry(
    id: 'qwen4-35b-a3b',
    kind: ModelKind.llm,
    name: 'Qwen 4 35B A3B (MoE)',
    description: 'Alibabas neue Generation (Apache 2.0, Dezember 2026): MoE mit rund 3,8 B aktiven Parametern, stark bei mehrstufigen '
        'Aufgaben und Werkzeugen. Große Datei (37 GB) – für Macs mit viel Arbeitsspeicher (ab 64 GB). Hört nicht direkt zu: '
        'fürs Gespräch bleibt Qwen3-Omni. Neu in Junels, Bildverständnis folgt.',
    url: 'https://huggingface.co/bartowski/Qwen4-35B-A3B-GGUF/resolve/main/Qwen4-35B-A3B-Q4_K_M.gguf',
    fileName: 'Qwen4-35B-A3B-Q4_K_M.gguf',
    sizeBytes: 35580 * _mb,
    minClass: DeviceClass.xl,
    desktopOnly: true,
  ),
  CatalogEntry(
    id: 'hermes-4.3-36b',
    kind: ModelKind.llm,
    name: 'Hermes 4.3 36B (Nous Research)',
    description: 'Das Modell hinter Hermes Agent (Apache 2.0, auf Basis von ByteDance Seed 36B): denkt auf Wunsch Schritt für Schritt, '
        'ist auf Werkzeuge trainiert und weicht selten aus. Dicht gerechnet (22 GB), daher langsamer als die MoE-Modelle – '
        'für knifflige Aufgaben am Mac ab 48 GB, nicht für Sprache.',
    url: 'https://huggingface.co/bartowski/NousResearch_Hermes-4.3-36B-GGUF/resolve/main/NousResearch_Hermes-4.3-36B-Q4_K_M.gguf',
    fileName: 'NousResearch_Hermes-4.3-36B-Q4_K_M.gguf',
    sizeBytes: 20752 * _mb,
    minClass: DeviceClass.xl,
    desktopOnly: true,
  ),
  CatalogEntry(
    id: 'muse-glimmer-30b',
    kind: ModelKind.llm,
    name: 'Muse Glimmer 30B (Meta)',
    description: 'Metas Agenten-Modell (Apache 2.0): stark bei Werkzeugen und mehrstufigen Aufgaben, versteht Bilder. '
        'Dicht gerechnet, daher deutlich langsamer als Gemma 26B – für schwierige Aufgaben, nicht für Sprache. Für Macs ab 32 GB.',
    url: 'https://huggingface.co/meta-models/Muse-Glimmer-30B-GGUF/resolve/main/Muse-Glimmer-30B-KQuant-17GB-Q4_K_M.gguf',
    fileName: 'Muse-Glimmer-30B-KQuant-17GB-Q4_K_M.gguf',
    sizeBytes: 15981 * _mb,
    minClass: DeviceClass.xl,
    desktopOnly: true,
    vision: true,
  ),

  // ---------------------------------------------------------- Bildgenerierung
  CatalogEntry(
    id: 'sd-turbo',
    kind: ModelKind.image,
    name: 'SD-Turbo (Stable Diffusion 2.1, q8_0)',
    description: 'Fotos und Illustrationen in 1–4 Schritten, 512 × 512. Am Mac Sekunden, am Handy 1–3 Minuten.',
    url: 'https://huggingface.co/Green-Sky/SD-Turbo-GGUF/resolve/main/sd_turbo-f16-q8_0.gguf',
    fileName: 'sd_turbo-f16-q8_0.gguf',
    sizeBytes: 2020 * _mb,
    minClass: DeviceClass.m,
    idealClass: DeviceClass.m,
  ),

  // ------------------------------------------------------- Spracherkennung (Whisper)
  CatalogEntry(
    id: 'canary-de',
    kind: ModelKind.stt,
    name: 'Canary 180M (Deutsch, sehr schnell)',
    description: 'NVIDIA Canary über sherpa-onnx: im Test etwa 4× schneller als Whisper small und mindestens so genau. '
        'Ideal für flüssige Gespräche am Handy.',
    url: 'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-canary-180m-flash-en-es-de-fr-int8.tar.bz2',
    fileName: 'sherpa-onnx-nemo-canary-180m-flash-en-es-de-fr-int8.tar.bz2',
    sizeBytes: 146 * _mb,
    minClass: DeviceClass.s,
    isArchive: true,
  ),
  CatalogEntry(
    id: 'parakeet-v3',
    kind: ModelKind.stt,
    name: 'Parakeet TDT 0.6B v3 (sehr schnell, genau)',
    description: 'NVIDIA Parakeet über sherpa-onnx (25 europäische Sprachen): schnell und sehr genau, aber größer. '
        'Gut für Mac und starke Handys.',
    url: 'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8.tar.bz2',
    fileName: 'sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8.tar.bz2',
    sizeBytes: 464 * _mb,
    minClass: DeviceClass.m,
    isArchive: true,
  ),
  CatalogEntry(
    id: 'whisper-turbo-q5',
    kind: ModelKind.stt,
    name: 'Whisper large-v3-turbo (q5_0)',
    description: 'Fast so genau wie large-v3, ein Drittel der Größe. Am Handy für Gespräche zu langsam.',
    url: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin',
    fileName: 'ggml-large-v3-turbo-q5_0.bin',
    sizeBytes: 547 * _mb,
    minClass: DeviceClass.m,
    idealClass: DeviceClass.m,
  ),

  // ------------------------------------------------- Stimmen (Pocket TTS, Kyutai)
  CatalogEntry(
    id: 'pocket-de',
    kind: ModelKind.tts,
    name: 'Pocket TTS Deutsch – 27 Sprecher (Frauen & Männer)',
    description: 'Neue, sehr natürliche Stimme von Kyutai (100 M Parameter, CC-BY-4.0). Schneller als Echtzeit '
        'auf dem Prozessor – Standard am Mac. Enthält 27 eingebaute Sprecher.',
    url: 'https://github.com/2442io/junels/releases/download/stimmen/pocket-de.tar',
    fileName: 'pocket-de.tar',
    sizeBytes: 118 * _mb,
    minClass: DeviceClass.m,
    idealClass: DeviceClass.m,
    language: 'de',
    isArchive: true,
  ),
  CatalogEntry(
    id: 'pocket-en',
    kind: ModelKind.tts,
    name: 'Pocket TTS English – Alba (female)',
    description: 'Natural English voice by Kyutai (100 M parameters, CC-BY-4.0), faster than real time on the CPU.',
    url: 'https://github.com/2442io/junels/releases/download/stimmen/pocket-en.tar',
    fileName: 'pocket-en.tar',
    sizeBytes: 118 * _mb,
    minClass: DeviceClass.m,
    language: 'en',
    isArchive: true,
  ),
  // ---------------------------------------------------------- Stimmen (Piper)
  CatalogEntry(
    id: 'piper-de-thorsten',
    kind: ModelKind.tts,
    name: 'Piper Deutsch – Thorsten (männlich)',
    description: 'Natürliche deutsche Männerstimme, mittlere Qualität.',
    url: 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-de_DE-thorsten-medium.tar.bz2',
    fileName: 'vits-piper-de_DE-thorsten-medium.tar.bz2',
    sizeBytes: 64 * _mb,
    minClass: DeviceClass.s,
    idealClass: DeviceClass.s,
    language: 'de',
    isArchive: true,
  ),
  CatalogEntry(
    id: 'piper-en-amy',
    kind: ModelKind.tts,
    name: 'Piper English – Amy',
    description: 'Englische Frauenstimme für englische Antworten.',
    url: 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-en_US-amy-medium.tar.bz2',
    fileName: 'vits-piper-en_US-amy-medium.tar.bz2',
    sizeBytes: 64 * _mb,
    minClass: DeviceClass.s,
    language: 'en',
    isArchive: true,
  ),
];

enum Suitability { recommended, suitable, tooBig, noSpace }

class Recommendation {
  Recommendation(this.entry, this.suitability, this.reason);
  final CatalogEntry entry;
  final Suitability suitability;
  final String reason;
}

/// Bewertet alle Katalogeinträge einer Art für das Gerät.
/// Reihenfolge: Empfehlung zuerst, dann passende, dann zu große.
List<Recommendation> recommendFor(ModelKind kind, DeviceProfile device,
    {required int freeDiskBytes, int? availableMemory}) {
  final entries = modelCatalog.where((e) => e.kind == kind).toList();
  final result = <Recommendation>[];
  CatalogEntry? best;

  // Arbeitsspeicher: gleiche Rechnung wie beim Laden, damit nichts empfohlen wird,
  // das danach abgelehnt wird. Stimmen (Piper) sind klein und laufen immer.
  final budget = kind == ModelKind.tts ? 1 << 62 : device.memoryBudget(availableMemory);
  // Bildmodelle: Rechenpuffer kommen dazu (ca. 1 GB bei 512 × 512)
  bool memOk(CatalogEntry e) =>
      DeviceProfile.estimateRuntimeBytes(e.sizeBytes) + (e.kind == ModelKind.image ? 700 * _mb : 0) <= budget;
  bool runs(CatalogEntry e) =>
      e.minClass.index <= device.deviceClass.index && !(e.desktopOnly && device.isMobile) && memOk(e);

  // Empfehlung: Eintrag mit idealClass == Geräteklasse; passt der nicht in den
  // Arbeitsspeicher, die Empfehlung der nächstkleineren Klasse; sonst der größte passende
  // Handy: für flüssige Gespräche Whisper small statt turbo (CPU-Encoder ist sonst zu langsam)
  // Spracherkennung: Canary (Handy) bzw. Parakeet (Desktop) über sherpa-onnx sind ein Vielfaches
  // schneller als Whisper bei gleicher Genauigkeit
  if (kind == ModelKind.stt) {
    final pref = device.isMobile ? 'canary-de' : 'parakeet-v3';
    best = entries.where((e) => e.id == pref && runs(e)).firstOrNull ??
        entries.where((e) => e.id == 'canary-de' && runs(e)).firstOrNull;
  }
  // Sprachmodell am Handy: Gemma 4 E-Modelle sind für Handy-Prozessoren gebaut und dort deutlich
  // schneller und zuverlässiger mit Werkzeugen als gleich große Qwen-Modelle
  if (kind == ModelKind.llm && device.isMobile) {
    for (final id in [if (device.deviceClass.index >= DeviceClass.l.index) 'gemma-4-e4b', 'gemma-4-e2b']) {
      best = entries.where((e) => e.id == id && runs(e)).firstOrNull;
      if (best != null) break;
    }
  }
  // Stimme: Desktop Pocket TTS (natürlich, schneller als Echtzeit); Handy Piper – rechnet neben dem
  // Sprachmodell flüssig (Pocket bremst dort die Antwort, weil beide denselben Prozessor teilen)
  if (kind == ModelKind.tts) {
    final pref = device.isMobile || device.deviceClass == DeviceClass.s ? 'piper-de-thorsten' : 'pocket-de';
    best = entries.where((e) => e.id == pref && runs(e)).firstOrNull;
  }
  for (var c = device.deviceClass.index; c >= 0 && best == null; c--) {
    for (final e in entries) {
      if (e.idealClass?.index == c && runs(e)) {
        best = e;
        break;
      }
    }
  }
  best ??= entries.where(runs).fold<CatalogEntry?>(null, (a, b) => a == null || b.sizeBytes > a.sizeBytes ? b : a);
  String gb(int b) => (b / (1 << 30)).toStringAsFixed(1);

  for (final e in entries) {
    final needsSpace = e.sizeBytes * (e.isArchive ? 2 : 1) + 200 * _mb;
    Suitability s;
    String reason;
    if (freeDiskBytes >= 0 && freeDiskBytes < needsSpace) {
      s = Suitability.noSpace;
      reason = 'Zu wenig freier Speicher (${e.sizeLabel} nötig)';
    } else if (e.minClass.index > device.deviceClass.index || (e.desktopOnly && device.isMobile)) {
      s = Suitability.tooBig;
      reason = e.desktopOnly && device.isMobile
          ? 'Für den Mac gedacht'
          : 'Braucht Geräteklasse ${e.minClass.label} oder mehr';
    } else if (!memOk(e)) {
      s = Suitability.tooBig;
      reason = 'Braucht ca. ${gb(DeviceProfile.estimateRuntimeBytes(e.sizeBytes))} GB Arbeitsspeicher, '
          'nutzbar sind ca. ${gb(budget)} GB';
    } else if (identical(e, best)) {
      s = Suitability.recommended;
      reason = 'Empfohlen für dieses Gerät';
    } else {
      s = Suitability.suitable;
      reason = 'Läuft auf diesem Gerät';
    }
    result.add(Recommendation(e, s, reason));
  }
  result.sort((a, b) => a.suitability.index.compareTo(b.suitability.index));
  return result;
}
