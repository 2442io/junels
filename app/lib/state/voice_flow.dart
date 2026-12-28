// Gesprächsfluss: kleine Regeln, damit sich das Gespräch natürlich anfühlt. Reine Logik, ohne Ton – in Tests geprüft.

/// Kurzer Einwurf, mit dem man nur zeigt, dass man zuhört („mhm“, „ja genau“) – kein Grund aufzuhören.
bool isBackchannel(String text) {
  const quiet = {
    'mhm', 'hm', 'hmm', 'mh', 'mmh', 'aha', 'ah', 'ach', 'so', 'achso', 'oh', 'ja', 'jaja', 'jo', 'jup', 'ok', 'okay', 'gut', 'genau', 'klar', 'verstehe',
    'stimmt', 'super', 'cool', 'schön', 'interessant', 'richtig', 'passt', 'echt', 'wow',
    'yeah', 'yes', 'yep', 'right', 'sure', 'i', 'see', 'great', 'nice', 'uh', 'huh', 'uhhuh', 'really', 'got', 'it',
  };
  final w = text.toLowerCase().replaceAll(RegExp(r'[^\p{L}\s]', unicode: true), ' ').split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  // „Echt?“ und „Ja?“ sind Nachfragen, „so“ allein sagt nichts – im Zweifel weiterreden
  return w.isNotEmpty && w.length <= 3 && w.every(quiet.contains);
}

/// So lange muss Stimme (ohne Pausen gerechnet) zu hören sein, bis die Antwort ganz aufhört. Leiser wird Belvin sofort –
/// darum darf das Aufhören einen Moment dauern, und ein „mhm“ von dir bringt ihn nicht aus dem Satz.
int bargeVoicedMs(String level, {required bool echoCancelling}) =>
    switch (level) { 'leicht' => 240, 'deutlich' => 1000, _ => 540 } + (echoCancelling ? 0 : 300);

/// Wann Belvin während deines Redens „mhm“ sagt: erst nach ein paar Sekunden, in einer kurzen Atempause und nicht zu oft.
class MurmurClock {
  DateTime _next = DateTime(2000);
  int _n = 0;

  static const minSpeechMs = 4000, pauseFromMs = 210, pauseToMs = 300;

  static List<String> words(bool english) => english ? const ['Mhm.', 'Okay.', 'Right.', 'I see.'] : const ['Mhm.', 'Ja.', 'Okay.', 'Verstehe.'];

  /// Index des Lauts oder null = jetzt nicht.
  int? take({required DateTime now, required int speechMs, required int silenceMs}) {
    if (speechMs < minSpeechMs || silenceMs < pauseFromMs || silenceMs > pauseToMs || now.isBefore(_next)) return null;
    final i = _n++ % 4;
    // unregelmäßig, sonst klingt es mechanisch
    _next = now.add(Duration(milliseconds: 7000 + (_n * 1733) % 4000));
    return i;
  }

  void reset(DateTime now) => _next = now;
}

/// Gehört das jetzt Gesprochene noch zum vorigen Satz? Dann war die Pause nur Luftholen: Belvin nimmt seine Antwort
/// zurück und hört das Ganze.
bool stillSameThought({required DateTime now, required DateTime? speechEnd, required DateTime? firstSound}) {
  if (speechEnd == null || now.difference(speechEnd).inMilliseconds > 4000) return false;
  return firstSound == null || now.difference(firstSound).inMilliseconds < 1300;
}
