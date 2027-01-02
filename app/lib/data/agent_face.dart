// Wer ein Agent ist: Name, Stimme und Aussehen gehören zusammen. Die Namen sind die eingebauten Stimmen von Pocket TTS,
// zu jeder gehört eine Figur mit Belvins Form und eigenen Haaren.

/// Haare und Kopfform der Figur
enum AgentHair {
  bob('Pagenkopf'),
  quiff('Tolle'),
  long('Lange Haare'),
  curls('Locken'),
  bun('Dutt'),
  tail('Zopf'),
  short('Kurze Haare'),
  beard('Bart'),
  sage('Schnauzbart');

  const AgentHair(this.label);
  final String label;
  static AgentHair of(Object? id) => values.where((h) => h.name == id).firstOrNull ?? bob;
}

class AgentFace {
  const AgentFace({required this.voice, required this.name, required this.hair, required this.color, required this.hairColor, this.glasses = false});

  /// Eingebaute Stimme von Pocket TTS („anna“)
  final String voice;

  /// So rufst du ihn
  final String name;
  final AgentHair hair;

  /// Farben als 0xFFRRGGBB
  final int color, hairColor;
  final bool glasses;

  AgentFace copyWith({String? voice, String? name, AgentHair? hair, int? color, int? hairColor, bool? glasses}) => AgentFace(
      voice: voice ?? this.voice, name: name ?? this.name, hair: hair ?? this.hair, color: color ?? this.color, hairColor: hairColor ?? this.hairColor, glasses: glasses ?? this.glasses);

  Map<String, Object> toJson() => {'voice': voice, 'name': name, 'hair': hair.name, 'color': color, 'hairColor': hairColor, if (glasses) 'glasses': true};

  static AgentFace? fromJson(Object? j) {
    if (j is! Map || '${j['name'] ?? ''}'.trim().isEmpty) return null;
    return AgentFace(
      voice: '${j['voice'] ?? 'anna'}',
      name: '${j['name']}'.trim(),
      hair: AgentHair.of(j['hair']),
      color: (j['color'] as num?)?.toInt() ?? 0xFFA8CDF2,
      hairColor: (j['hairColor'] as num?)?.toInt() ?? 0xFF2F5D92,
      glasses: j['glasses'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AgentFace && other.voice == voice && other.name == name && other.hair == hair && other.color == color && other.hairColor == hairColor && other.glasses == glasses;
  @override
  int get hashCode => Object.hash(voice, name, hair, color, hairColor, glasses);
}

/// Farben zum Auswählen (Name, Farbe). Gelb und Belvins Grün fehlen mit Absicht: Gelb heißt „braucht dich“, Grün ist Belvin.
const agentColors = <(String, int)>[
  ('Blau', 0xFFA8CDF2),
  ('Apricot', 0xFFF5B698),
  ('Flieder', 0xFFCFBCF7),
  ('Türkis', 0xFF9BD9DC),
  ('Rosa', 0xFFF2B8D0),
  ('Oliv', 0xFFC2D79A),
  ('Schiefer', 0xFFB3C1DA),
  ('Sand', 0xFFE2CDB6),
];

const _blue = 0xFFA8CDF2, _apricot = 0xFFF5B698, _lilac = 0xFFCFBCF7, _teal = 0xFF9BD9DC, _pink = 0xFFF2B8D0, _olive = 0xFFC2D79A, _slate = 0xFFB3C1DA, _sand = 0xFFE2CDB6;
const _navy = 0xFF2F5D92, _rust = 0xFF8F4526, _plum = 0xFF56409A, _petrol = 0xFF1D5F68, _berry = 0xFF93406A, _white = 0xFFF6F7FA, _brown = 0xFF6B4630, _black = 0xFF2B2F3A, _moss = 0xFF4E6B2A, _red = 0xFFB4472E;

/// Zu jeder Stimme eine Figur, in der Reihenfolge der Vorschläge.
const agentPeople = <AgentFace>[
  AgentFace(voice: 'anna', name: 'Anna', hair: AgentHair.bob, color: _blue, hairColor: _navy),
  AgentFace(voice: 'paul', name: 'Paul', hair: AgentHair.quiff, color: _apricot, hairColor: _rust),
  AgentFace(voice: 'vera', name: 'Vera', hair: AgentHair.long, color: _lilac, hairColor: _plum),
  AgentFace(voice: 'michael', name: 'Michael', hair: AgentHair.beard, color: _teal, hairColor: _petrol),
  AgentFace(voice: 'eve', name: 'Eve', hair: AgentHair.curls, color: _pink, hairColor: _berry),
  AgentFace(voice: 'george', name: 'George', hair: AgentHair.sage, color: _olive, hairColor: _white, glasses: true),
  AgentFace(voice: 'jane', name: 'Jane', hair: AgentHair.bun, color: _slate, hairColor: _white),
  AgentFace(voice: 'charles', name: 'Charles', hair: AgentHair.short, color: _sand, hairColor: _brown, glasses: true),
  AgentFace(voice: 'mary', name: 'Mary', hair: AgentHair.tail, color: _apricot, hairColor: _red),
  AgentFace(voice: 'daan', name: 'Daan', hair: AgentHair.quiff, color: _blue, hairColor: _navy),
  AgentFace(voice: 'alba', name: 'Alba', hair: AgentHair.long, color: _sand, hairColor: _brown),
  AgentFace(voice: 'giovanni', name: 'Giovanni', hair: AgentHair.beard, color: _olive, hairColor: _black),
  AgentFace(voice: 'lola', name: 'Lola', hair: AgentHair.curls, color: _teal, hairColor: _petrol),
  AgentFace(voice: 'jean', name: 'Jean', hair: AgentHair.sage, color: _slate, hairColor: _black),
  AgentFace(voice: 'estelle', name: 'Estelle', hair: AgentHair.bun, color: _lilac, hairColor: _plum, glasses: true),
  AgentFace(voice: 'marius', name: 'Marius', hair: AgentHair.short, color: _pink, hairColor: _berry),
  AgentFace(voice: 'cosette', name: 'Cosette', hair: AgentHair.bob, color: _olive, hairColor: _moss),
  AgentFace(voice: 'rafael', name: 'Rafael', hair: AgentHair.quiff, color: _teal, hairColor: _black),
  AgentFace(voice: 'fantine', name: 'Fantine', hair: AgentHair.tail, color: _slate, hairColor: _navy),
  AgentFace(voice: 'peter_yearsley', name: 'Peter', hair: AgentHair.beard, color: _sand, hairColor: _white),
  AgentFace(voice: 'eponine', name: 'Eponine', hair: AgentHair.long, color: _pink, hairColor: _berry),
  AgentFace(voice: 'bill_boerst', name: 'Bill', hair: AgentHair.sage, color: _apricot, hairColor: _rust),
  AgentFace(voice: 'azelma', name: 'Azelma', hair: AgentHair.curls, color: _blue, hairColor: _black),
  AgentFace(voice: 'stuart_bell', name: 'Stuart', hair: AgentHair.short, color: _lilac, hairColor: _plum),
  AgentFace(voice: 'caro_davy', name: 'Caro', hair: AgentHair.bob, color: _apricot, hairColor: _black, glasses: true),
  AgentFace(voice: 'javert', name: 'Javert', hair: AgentHair.beard, color: _slate, hairColor: _black),
];

/// Vorschlag für alle Agents, die noch niemand sind: Steckt ein Name schon im Agent („Anna Recherche“), gilt der. Sonst
/// bekommt jeder den nächsten freien – in einem Team nie zweimal denselben, damit du sie beim Namen rufen kannst.
/// [agents] in der Reihenfolge, in der Namen vergeben werden; [teams] die Mitglieder je Team; [taken]: Stimme von Belvin.
Map<String, AgentFace> suggestFaces(List<(String id, String name)> agents, Map<String, AgentFace> known, {List<List<String>> teams = const [], String taken = ''}) {
  final out = {...known};
  final free = [for (final p in agentPeople) if (p.voice != taken) p];
  for (final (id, name) in agents) {
    if (out.containsKey(id)) continue;
    final words = name.toLowerCase().split(RegExp(r'[^\p{L}]+', unicode: true)).toSet();
    final used = {for (final f in out.values) f.name.toLowerCase()};
    final mates = <String>{for (final t in teams) if (t.contains(id)) ...t};
    final near = {for (final m in mates) if (out[m] != null) out[m]!.name.toLowerCase()};
    bool open(AgentFace p, Set<String> no) => !no.contains(p.name.toLowerCase());
    out[id] = free.where((p) => words.contains(p.name.toLowerCase()) && open(p, near)).firstOrNull ??
        free.where((p) => open(p, used)).firstOrNull ??
        free.where((p) => open(p, near)).firstOrNull ??
        free[out.length % free.length];
  }
  return out;
}
