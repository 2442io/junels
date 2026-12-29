// Schnellantwort fürs Wetter: Frage erkennen, Open-Meteo direkt abfragen und einen fertigen
// Satz bauen – ohne Sprachmodell. Eine einfache Wetterfrage braucht so ~1 s statt einer
// Werkzeug-Runde mit dem Modell.

import 'dart:convert';

import 'info_tools.dart';

class WeatherAsk {
  const WeatherAsk({this.location, this.day, this.onPeak = false});

  /// „am Hochkönig“, „auf dem Schneeberg“: ein Berg, keine Ortschaft.
  final bool onPeak;

  /// Ort aus der Frage (null = Heimatort).
  final String? location;

  /// Tage ab heute (0 = heute, 1 = morgen …); null = jetzt/allgemein.
  final int? day;

  WeatherAsk withLocation(String l) => WeatherAsk(location: l, day: day, onPeak: onPeak);
}

final _weatherWord = RegExp(
    r'\b(wetter\w*|regne[nt]\w*|regen\w*|schnei\w*|schnee|gewitter|temperatur\w*|wie (warm|kalt|heiß)|sonnig|'
    r'schirm|weather|rain\w*|snow\w*|forecast|temperature|how (warm|cold|hot))\b',
    caseSensitive: false);

// Mehr als nur das Wetter gewünscht → normaler Weg über das Modell
final _moreThanWeather = RegExp(
    r'\b(mail|e-mail|schreib|schick|send|whatsapp|kalender|termin|erinner|vergleich\w*|tabelle|liste|plan|'
    r'warum|wieso|erklär|klima|statistik|durchschnitt|letzte[nr]? (woche|monat|jahr)|gestern|'
    r'compare|explain|why|email|write)\b',
    caseSensitive: false);

const _deWeekdays = ['montag', 'dienstag', 'mittwoch', 'donnerstag', 'freitag', 'samstag', 'sonntag'];
const _enWeekdays = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];

const _notPlaces = {
  'morgen', 'heute', 'übermorgen', 'uebermorgen', 'der', 'die', 'das', 'den', 'dem', 'diesem', 'dieser', 'nächster',
  'nächste', 'naechste', 'woche', 'wochenende', 'tomorrow', 'today', 'the', 'this', 'next', 'week', 'weekend',
  'ordnung', 'zukunft', 'mich', 'uns', 'dich', 'mein', 'meine', 'meinem', 'meiner', 'my', 'me', 'us',
  ..._deWeekdays, ..._enWeekdays,
};

/// Erkennt eine einfache Wetterfrage („Wie wird das Wetter morgen?“, „Regnet es in Graz?“).
/// null = keine (reine) Wetterfrage.
WeatherAsk? parseWeatherAsk(String text, {DateTime? now}) {
  final t = text.trim();
  if (t.isEmpty || t.length > 140 || !_weatherWord.hasMatch(t) || _moreThanWeather.hasMatch(t)) return null;
  if (t.startsWith('/')) return null;
  final peak = weatherPeakIn(t);
  return WeatherAsk(location: peak ?? weatherPlaceIn(t), day: weatherDayIn(t, now: now), onPeak: peak != null);
}

/// Berg oder Gegend mit „am“/„auf dem“ („am Hochkönig“, „auf der Rax“). Zeitangaben („am Abend“) zählen nicht.
String? weatherPeakIn(String text) {
  const no = {
    'abend', 'nachmittag', 'vormittag', 'mittag', 'morgen', 'tag', 'nacht', 'wochenende', 'feiertag', 'heiligabend', 'silvester', 'neujahr', 'christtag',
    'stefanitag', 'nikolaus', 'ersten', 'zweiten', 'dritten', 'letzten', 'ende', 'anfang', 'berg', 'see', 'meer', 'land', 'strand', 'himmel', 'balkon',
    'weg', 'flughafen', 'bahnhof', 'handy', 'schirm', 'terrasse', 'straße', 'autobahn', 'piste', 'arbeitsweg', 'besten',
  };
  // Bekannte Berge auch klein geschrieben (Diktat) und mit „auf der“, „beim“, „vom“
  for (final m in RegExp(r'\b(?:am|beim|vom|auf (?:dem|der|den)|at)\s+([a-zäöüßA-ZÄÖÜ]+)').allMatches(text)) {
    if (_peaks.containsKey(m.group(1)!.toLowerCase())) return m.group(1)![0].toUpperCase() + m.group(1)!.substring(1);
  }
  // Sonst nur „am …“: „beim Grillen“ oder „auf der Party“ sind keine Orte, die man nachschlagen kann
  for (final m in RegExp(r"\bam\s+([A-ZÄÖÜ][\wäöüßÄÖÜ-]+(?:\s+[A-ZÄÖÜ][\wäöüßÄÖÜ-]+)?)").allMatches(text)) {
    final words = m.group(1)!.split(RegExp(r'\s+'));
    if (no.contains(words.first.toLowerCase()) || _notPlaces.contains(words.first.toLowerCase())) continue;
    if (words.length > 1 && (no.contains(words.last.toLowerCase()) || _notPlaces.contains(words.last.toLowerCase()))) words.removeLast();
    return words.join(' ');
  }
  return null;
}

/// Bekannte Berge: Die Ortssuche kennt vor allem Ortschaften – „Schneeberg“ wäre dort eine Stadt in Sachsen.
const _peaks = <String, (double, double)>{
  'hochkönig': (47.420, 13.063), 'großglockner': (47.074, 12.694), 'grossglockner': (47.074, 12.694), 'großvenediger': (47.109, 12.346),
  'dachstein': (47.475, 13.606), 'schneeberg': (47.767, 15.807), 'rax': (47.690, 15.750), 'ötscher': (47.861, 15.203), 'schöckl': (47.199, 15.466),
  'untersberg': (47.722, 13.010), 'kitzsteinhorn': (47.188, 12.687), 'zugspitze': (47.421, 10.985), 'hochkar': (47.718, 14.917),
  'patscherkofel': (47.209, 11.460), 'schafberg': (47.776, 13.434), 'traunstein': (47.872, 13.840),
};

Map<String, dynamic>? knownPeak(String name) {
  final k = name.trim().toLowerCase();
  final p = _peaks[k];
  return p == null ? null : {'name': '${name.trim()[0].toUpperCase()}${name.trim().substring(1)}', 'latitude': p.$1, 'longitude': p.$2, 'feature_code': 'MT'};
}

/// „Wie wird es dort morgen?“, „Und morgen?“ nach einer Wetter-Antwort: gleicher Ort, neuer Tag. null = etwas anderes.
WeatherAsk? weatherFollowUp(String text, String lastPlace, {bool lastOnPeak = false, DateTime? now}) {
  final t = text.trim();
  if (lastPlace.trim().isEmpty || t.length > 80 || _moreThanWeather.hasMatch(t)) return null;
  final day = weatherDayIn(t, now: now);
  final there = RegExp(r'\b(dort|da oben|dort oben|there|up there)\b', caseSensitive: false).hasMatch(t);
  final short = day != null && RegExp(r'^(und|and|wie (ist|wird) es|was ist mit|how about)\b', caseSensitive: false).hasMatch(t) && t.split(RegExp(r'\s+')).length <= 6;
  if (weatherPeakIn(t) != null || weatherPlaceIn(t) != null) return null;
  if (!(there && (_weatherWord.hasMatch(t) || day != null)) && !short) return null;
  return WeatherAsk(location: lastPlace, day: day, onPeak: lastOnPeak);
}

/// Tag aus der Frage: heute 0, morgen 1, übermorgen 2, Wochentag → nächster solcher Tag.
int? weatherDayIn(String text, {DateTime? now}) {
  final t = text.toLowerCase();
  final today = (now ?? DateTime.now()).weekday; // 1 = Montag
  if (RegExp(r'übermorgen|uebermorgen|day after tomorrow').hasMatch(t)) return 2;
  if (RegExp(r'\b(morgen|tomorrow)\b').hasMatch(t) && !RegExp(r'\b(heute|today)\b').hasMatch(t)) return 1;
  if (RegExp(r'\b(heute|today|tonight|heute abend)\b').hasMatch(t)) return 0;
  if (RegExp(r'wochenende|weekend').hasMatch(t)) return today >= 6 ? 0 : 6 - today;
  for (var i = 0; i < 7; i++) {
    if (RegExp('\\b(${_deWeekdays[i]}|${_enWeekdays[i]})\\b').hasMatch(t)) return (i + 1 - today) % 7;
  }
  return null;
}

/// Ort aus der Frage („in Graz“, „für Wien Österreich“, „bei Salzburg“), null = keiner genannt.
String? weatherPlaceIn(String text) {
  final m = RegExp(
          r"\b(?:in|im|für|fuer|bei|nach|um|at|for|near)\s+((?:[A-ZÄÖÜ][\wäöüßÄÖÜ'’.-]*)(?:[\s-]+(?:am|an der|im|bei|ob der|[A-ZÄÖÜ][\wäöüßÄÖÜ'’.-]*)){0,3})")
      .allMatches(text);
  for (final x in m) {
    var p = x.group(1)!.trim().replaceAll(RegExp(r'[.,!?]+$'), '');
    final words = p.split(RegExp(r'\s+'));
    // Zeitwörter am Ende abschneiden („in Graz morgen“)
    while (words.isNotEmpty &&
        (_notPlaces.contains(words.last.toLowerCase()) || const {'am', 'an', 'im', 'bei', 'ob'}.contains(words.last.toLowerCase()))) {
      words.removeLast();
    }
    if (words.isEmpty || _notPlaces.contains(words.first.toLowerCase())) continue;
    p = words.join(' ');
    if (p.length >= 2) return p;
  }
  return null;
}

/// Zweiter Versuch, wenn [weatherPlaceIn] nichts findet: klein geschriebene Orte („in tokio japan“,
/// per Sprache diktiert). Unsicherer – der Aufrufer fällt auf den Heimatort zurück, wenn es den Ort nicht gibt.
String? weatherPlaceGuess(String text) {
  const stop = {
    'der', 'die', 'das', 'den', 'dem', 'des', 'ein', 'eine', 'einer', 'einem', 'einen', 'diesem', 'dieser', 'diesen', 'nächsten', 'naechsten',
    'kommenden', 'nächster', 'nächste', 'letzten', 'paar', 'kürze', 'kuerze', 'etwa', 'zukunft', 'ordnung', 'moment', 'nacht', 'früh', 'frueh',
    'mich', 'uns', 'dich', 'euch', 'mir', 'dir', 'ihn', 'sie', 'mein', 'meine', 'meinem', 'meiner', 'unserem', 'unserer', 'echt', 'wirklich',
    'ca', 'zirka', 'circa', 'wie', 'vielen', 'allen', 'welchem', 'welcher', 'wann', 'grad', 'graden', 'celsius', 'summe', 'folge',
    'the', 'this', 'that', 'next', 'a', 'an', 'my', 'me', 'us', 'our', 'your', 'about', 'general', 'case', 'degrees',
    'stunden', 'minuten', 'tagen', 'tage', 'wochen', 'hours', 'days', 'minutes',
  };
  const tail = {
    'aus', 'sein', 'werden', 'wird', 'ist', 'gerade', 'jetzt', 'aktuell', 'bitte', 'so', 'wohl', 'denn', 'eigentlich', 'momentan', 'derzeit',
    'like', 'now', 'right', 'please', 'currently', 'going', 'to', 'be', 'und', 'and', 'oder', 'or',
  };
  final m = RegExp(r"\b(?:in|im|für|fuer|bei|nach|at|for|near)\s+([a-zäöüßA-ZÄÖÜ][\wäöüßÄÖÜ'’.-]+(?:[\s,-]+[a-zäöüßA-ZÄÖÜ][\wäöüßÄÖÜ'’.-]*){0,2})")
      .allMatches(text);
  for (final x in m) {
    final words = x.group(1)!.trim().replaceAll(RegExp(r'[.,!?]+$'), '').split(RegExp(r'[\s,]+'));
    while (words.isNotEmpty && (_notPlaces.contains(words.last.toLowerCase()) || tail.contains(words.last.toLowerCase()))) {
      words.removeLast();
    }
    // nach dem ersten Füllwort abschneiden („in tokio heute abend“)
    final cut = words.indexWhere((w) => _notPlaces.contains(w.toLowerCase()) || tail.contains(w.toLowerCase()) || stop.contains(w.toLowerCase()));
    final kept = cut < 0 ? words : words.sublist(0, cut);
    if (kept.isEmpty || RegExp(r'^\d').hasMatch(kept.first)) continue;
    final p = kept.join(' ');
    if (p.length >= 3) return p;
  }
  // Ohne Verhältniswort: „Wetter Tokio morgen“, „Wettervorhersage für …“, „Berlin Wetter“
  const filler = {
    'wird', 'ist', 'war', 'bleibt', 'schön', 'schoen', 'gut', 'schlecht', 'an', 'am', 'zum', 'zu', 'vom', 'von', 'of', 'is', 'will', 'was',
    'aktuelles', 'aktuelle', 'aktuell', 'heutiges', 'heutige', 'morgiges', 'gutes', 'schönes', 'schlechtes', 'kein', 'welches', 'wann',
    'vorhersage', 'bericht', 'prognose', 'lage', 'app', 'karte', 'radar', 'report', 'forecast', 'update', 'hallo', 'hey', 'belvin', 'junels', 'sag',
    'zeig', 'zeige', 'gib', 'mir', 'bitte', 'und', 'oder', 'auch', 'noch', 'nur', 'mal', 'doch', 'kurz', 'schnell', 'draußen', 'draussen',
    'hier', 'dort', 'da', 'daheim', 'zuhause', 'unterwegs', 'outside', 'here', 'there', 'tell', 'show', 'give', 'please', 'local', 'lokal',
  };
  bool bad(String w) {
    final l = w.toLowerCase();
    return _notPlaces.contains(l) || tail.contains(l) || stop.contains(l) || filler.contains(l) || l.length < 2 || RegExp(r'^\d').hasMatch(l) ||
        const {'in', 'im', 'für', 'fuer', 'bei', 'nach', 'at', 'for', 'near', 'es', 'ich', 'du', 'wir', 'i', 'it', 'we', 'you'}.contains(l);
  }

  const word = r"[a-zäöüßA-ZÄÖÜ][\wäöüßÄÖÜ'’.-]*";
  final after = RegExp('\\b(?:wetter\\w*|weather|forecast)\\s+((?:$word)(?:[\\s,]+$word){0,2})', caseSensitive: false).firstMatch(text);
  if (after != null) {
    final words = after.group(1)!.replaceAll(RegExp(r'[.,!?]+$'), '').split(RegExp(r'[\s,]+'));
    final cut = words.indexWhere(bad);
    final kept = cut < 0 ? words : words.sublist(0, cut);
    if (kept.isNotEmpty && kept.join(' ').length >= 3) return kept.join(' ');
  }
  final before = RegExp('^\\s*((?:$word)(?:\\s+$word)?)\\s+(?:wetter\\w*|weather|forecast)\\b', caseSensitive: false).firstMatch(text);
  if (before != null) {
    final words = before.group(1)!.split(RegExp(r'\s+'));
    if (!words.any(bad) && words.join(' ').length >= 3) return words.join(' ');
  }
  return null;
}

/// Antwort auf eine reine Ortsangabe („Wien“, „Wien, Österreich“) – kurz und ohne Fragewort.
String? placeReply(String text) {
  final t = text.trim().replaceAll(RegExp(r'[.!?]+$'), '');
  if (t.isEmpty || t.length > 50) return null;
  final words = t.split(RegExp(r'[\s,]+')).where((w) => w.isNotEmpty).toList();
  if (words.length > 4) return null;
  if (RegExp(r'\b(wie|was|wann|warum|wer|nein|ja|danke|stopp|how|what|why|no|yes)\b', caseSensitive: false).hasMatch(t)) {
    return null;
  }
  // „in Wien“ / „ich bin in Wien“
  final inPlace = weatherPlaceIn(t);
  if (inPlace != null) return inPlace;
  if (words.length > 3) return null;
  return words.map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
}

String _n(Object? v) => v == null ? '–' : (v as num).round().toString();

/// Fertiger Satz zum Vorlesen (und Anzeigen) aus den Open-Meteo-Daten.
String speakWeather(Map<String, dynamic> place, Map<String, dynamic> w, int? day, {bool english = false, DateTime? now}) {
  final name = place['name'] ?? '';
  // „am Hochkönig“, aber „in Wien“
  final where = place['feature_code'] == 'MT' ? (english ? 'at $name' : (const {'Rax', 'Zugspitze'}.contains(name) ? 'auf der $name' : 'am $name')) : 'in $name';
  final d = w['daily'] as Map<String, dynamic>?;
  final c = w['current'] as Map<String, dynamic>?;
  String text(int? code) {
    final de = weatherText(code);
    return english ? _toEnglish(de) : de;
  }

  String dayPart(int i) {
    if (d == null || i >= (d['time'] as List).length) return '';
    final min = _n(d['temperature_2m_min'][i]), max = _n(d['temperature_2m_max'][i]);
    final rain = _n(d['precipitation_probability_max'][i]);
    final code = (d['weather_code'][i] as num?)?.toInt();
    return english
        ? '${text(code)}, $min to $max degrees, $rain percent chance of rain'
        : '${text(code)}, $min bis $max Grad, Regenrisiko $rain Prozent';
  }

  String label(int i) {
    if (i == 0) return english ? 'Today' : 'Heute';
    if (i == 1) return english ? 'Tomorrow' : 'Morgen';
    if (i == 2) return english ? 'The day after tomorrow' : 'Übermorgen';
    final dt = DateTime.tryParse((d!['time'] as List)[i] as String);
    if (dt == null) return '';
    return english ? 'On ${_enWeekdays[dt.weekday - 1][0].toUpperCase()}${_enWeekdays[dt.weekday - 1].substring(1)}'
        : 'Am ${_deWeekdays[dt.weekday - 1][0].toUpperCase()}${_deWeekdays[dt.weekday - 1].substring(1)}';
  }

  final now0 = c == null
      ? ''
      : english
          ? 'Right now $where: ${_n(c['temperature_2m'])} degrees, ${text((c['weather_code'] as num?)?.toInt())}.'
          : 'Gerade $where: ${_n(c['temperature_2m'])} Grad, ${text((c['weather_code'] as num?)?.toInt())}.';
  if (day != null && day >= 0) {
    final part = dayPart(day);
    // Heute: erst wie es jetzt ist, dann der Ausblick für den Tag
    if (part.isNotEmpty && day == 0 && now0.isNotEmpty) return '$now0 ${english ? 'Today' : 'Über den Tag'}: $part.';
    if (part.isNotEmpty) return '${label(day)} $where: $part.';
  }
  final today = dayPart(0);
  final tomorrow = dayPart(1);
  return [
    if (now0.isNotEmpty) now0,
    if (today.isNotEmpty) english ? 'Today: $today.' : 'Heute: $today.',
    if (tomorrow.isNotEmpty) english ? 'Tomorrow: $tomorrow.' : 'Morgen: $tomorrow.',
  ].join(' ');
}

String _toEnglish(String de) {
  const m = {
    'klar': 'clear', 'überwiegend klar': 'mostly clear', 'teils bewölkt': 'partly cloudy', 'bedeckt': 'overcast',
    'Nebel': 'fog', 'Raureif-Nebel': 'freezing fog', 'leichter Niesel': 'light drizzle', 'Nieselregen': 'drizzle',
    'starker Niesel': 'heavy drizzle', 'gefrierender Niesel': 'freezing drizzle', 'leichter Regen': 'light rain',
    'Regen': 'rain', 'starker Regen': 'heavy rain', 'gefrierender Regen': 'freezing rain',
    'leichter Schneefall': 'light snow', 'Schneefall': 'snow', 'starker Schneefall': 'heavy snow',
    'Schneegriesel': 'snow grains', 'leichte Regenschauer': 'light showers', 'Regenschauer': 'showers',
    'heftige Regenschauer': 'heavy showers', 'Schneeschauer': 'snow showers', 'starke Schneeschauer': 'heavy snow showers',
    'Gewitter': 'thunderstorms', 'Gewitter mit Hagel': 'thunderstorms with hail',
    'schweres Gewitter mit Hagel': 'severe thunderstorms with hail',
  };
  return m[de] ?? de;
}

/// Ort bei Open-Meteo suchen. Die Suche kennt nur Ortsnamen – „Wien Österreich“ oder
/// „Graz, Steiermark“ findet sie nicht, darum nacheinander kürzere Varianten probieren.
Future<Map<String, dynamic>?> geocodePlace(Future<String> Function(Uri) fetch, String loc, {String lang = 'de'}) async {
  final clean = loc.trim().replaceAll(RegExp(r'[.!?]+$'), '');
  final variants = <String>{
    clean,
    clean.split(',').first.trim(),
    clean.replaceAll(RegExp(r'\b(österreich|oesterreich|deutschland|schweiz|austria|germany|switzerland|italien|italy)\b',
            caseSensitive: false), '').replaceAll(RegExp(r'[\s,]+$'), '').trim(),
    clean.split(RegExp(r'[\s,]+')).first,
  }..removeWhere((v) => v.length < 2);
  for (final q in variants) {
    final geo = jsonDecode(await fetch(Uri.https('geocoding-api.open-meteo.com', '/v1/search',
        {'name': q, 'count': '1', 'language': lang, 'format': 'json'}))) as Map<String, dynamic>;
    final r = (geo['results'] as List?)?.cast<Map<String, dynamic>>();
    if (r != null && r.isNotEmpty) return r.first;
  }
  return null;
}

/// Art des Wetters für die Grafik: sun | partly | cloud | fog | rain | snow | storm
String weatherKind(int? code) => switch (code) {
      0 || 1 => 'sun',
      2 => 'partly',
      3 => 'cloud',
      45 || 48 => 'fog',
      71 || 73 || 75 || 77 || 85 || 86 => 'snow',
      95 || 96 || 99 => 'storm',
      null => 'cloud',
      _ => code >= 51 && code <= 82 ? 'rain' : 'cloud',
    };

/// Daten für die animierte Wetterkarte (Ort, gefragter Tag, aktueller Wert, Vorschau der nächsten Tage).
Map<String, Object?> weatherCardData(Map<String, dynamic> place, Map<String, dynamic> w, int? day, {bool english = false}) {
  final d = w['daily'] as Map<String, dynamic>?;
  final c = w['current'] as Map<String, dynamic>?;
  final days = <Map<String, Object?>>[];
  if (d != null) {
    final n = (d['time'] as List).length;
    for (var i = 0; i < n && i < 7; i++) {
      final code = (d['weather_code'][i] as num?)?.toInt();
      days.add({
        'date': '${d['time'][i]}',
        'code': code,
        'kind': weatherKind(code),
        'text': english ? _toEnglish(weatherText(code)) : weatherText(code),
        'min': (d['temperature_2m_min'][i] as num?)?.round(),
        'max': (d['temperature_2m_max'][i] as num?)?.round(),
        'rain': (d['precipitation_probability_max'][i] as num?)?.round(),
      });
    }
  }
  final nowCode = (c?['weather_code'] as num?)?.toInt();
  // Jetzt: Tag oder Nacht (bei Nacht zeigt die Karte den Mond statt der Sonne)
  final isDay = c?['is_day'] == null ? null : (c!['is_day'] as num).toInt() == 1;
  final at = '${c?['time'] ?? ''}';
  // Tagesverlauf: ab der nächsten Stunde alle drei Stunden bis zum Abend (nachts bis in den Vormittag), höchstens fünf
  final hours = <Map<String, Object?>>[];
  final h = w['hourly'] as Map<String, dynamic>?;
  if (h != null && h['time'] is List) {
    final times = (h['time'] as List).cast<String>();
    final from = DateTime.tryParse(at) ?? DateTime.tryParse(times.first);
    if (from != null) {
      final end = DateTime(from.year, from.month, from.day, 23).isAfter(from.add(const Duration(hours: 6)))
          ? DateTime(from.year, from.month, from.day, 23)
          : from.add(const Duration(hours: 12));
      for (var i = 0; i < times.length && hours.length < 5; i++) {
        final t = DateTime.tryParse(times[i]);
        if (t == null || !t.isAfter(from) || t.isAfter(end)) continue;
        final first = hours.isEmpty;
        if (!first && (t.difference(DateTime.parse('${hours.last['time']}')).inHours < 3)) continue;
        if (first && t.difference(from).inMinutes < 30) continue;
        final code = ((h['weather_code'] as List?)?[i] as num?)?.toInt();
        hours.add({
          'time': times[i],
          'temp': ((h['temperature_2m'] as List?)?[i] as num?)?.round(),
          'kind': weatherKind(code),
          'rain': ((h['precipitation_probability'] as List?)?[i] as num?)?.round(),
          if ((h['is_day'] as List?)?[i] != null) 'isDay': ((h['is_day'] as List)[i] as num).toInt() == 1,
        });
      }
    }
  }
  return {
    'place': '${place['name'] ?? ''}',
    if (place['feature_code'] == 'MT') 'peak': true,
    if (place['latitude'] != null) 'lat': place['latitude'],
    if (place['longitude'] != null) 'lon': place['longitude'],
    'day': (day ?? 0).clamp(0, days.isEmpty ? 0 : days.length - 1),
    if (c != null && c['temperature_2m'] != null) 'now': (c['temperature_2m'] as num).round(),
    if (nowCode != null) 'nowKind': weatherKind(nowCode),
    if (nowCode != null) 'nowText': english ? _toEnglish(weatherText(nowCode)) : weatherText(nowCode),
    if (isDay != null) 'isDay': isDay,
    if (at.isNotEmpty) 'at': at,
    // wann abgerufen (Uhr des Geräts) – danach wird die Karte von selbst aufgefrischt
    'fetched': DateTime.now().toIso8601String(),
    if (c != null && c['wind_speed_10m'] != null) 'wind': (c['wind_speed_10m'] as num).round(),
    'days': days,
    if (hours.isNotEmpty) 'hours': hours,
  };
}

/// Abfrage-Parameter für Open-Meteo, passend zu [weatherCardData] (jetzt, Tagesverlauf, sieben Tage).
Map<String, String> weatherQuery(Object lat, Object lon) => {
      'latitude': '$lat',
      'longitude': '$lon',
      'current': 'temperature_2m,weather_code,wind_speed_10m,is_day',
      'hourly': 'temperature_2m,weather_code,precipitation_probability,is_day',
      'daily': 'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max',
      'timezone': 'auto',
      'forecast_days': '7',
    };
