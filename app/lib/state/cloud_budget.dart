// Kostenlimit für Cloud-Modelle: zählt Tokens je Anbieter und Monat, schätzt die Kosten (Preise je 1 Mio. Tokens,
// anpassbar) und hält an, bevor das Monatslimit überschritten wird. On-Prem, eigener Junels-Rechner und die eigene
// 2442-API kosten nichts und werden nur mitgezählt.

import 'dart:convert';
import 'dart:io';

import 'package:agent_engine/agent_engine.dart' show ProviderConfig, ProviderKind;
import 'package:flutter/foundation.dart';

/// Preis in Euro je 1 Mio. Tokens (Eingabe, Ausgabe).
typedef TokenPrice = (double, double);

/// Grobe Listenpreise (Stand Ende 2026, in € gerundet) – nur Schätzung; je Anbieter in den Einstellungen änderbar.
TokenPrice defaultPrice(ProviderConfig p) {
  if (isFree(p)) return (0, 0);
  final m = p.model.toLowerCase();
  if (m.contains('opus')) return (5, 25);
  if (m.contains('sonnet')) return (3, 15);
  if (m.contains('haiku')) return (1, 5);
  if (m.contains('gpt-5-nano') || m.contains('nano')) return (0.05, 0.4);
  if (m.contains('mini')) return (0.25, 2);
  if (m.contains('gpt-5') || m.contains('gpt-4.1')) return (1.25, 10);
  if (m.contains('flash-lite')) return (0.1, 0.4);
  if (m.contains('flash')) return (0.3, 2.5);
  if (m.contains('pro')) return (1.25, 10);
  if (m.contains('small') || m.contains('ministral')) return (0.1, 0.3);
  if (m.contains('mistral') || m.contains('medium')) return (0.4, 2);
  if (p.kind == ProviderKind.nous) return (0.5, 2);
  return (1, 4); // unbekannt: vorsichtig schätzen
}

/// Kostet nichts: eigene Rechner und die eigene API.
bool isFree(ProviderConfig p) => p.onPrem || p.kind == ProviderKind.junels || p.kind == ProviderKind.api2442;

class ProviderUsage {
  ProviderUsage({this.inTok = 0, this.outTok = 0, this.eur = 0, this.calls = 0, this.name = ''});
  int inTok;
  int outTok;
  double eur;
  int calls;
  String name;

  Map<String, dynamic> toJson() => {'in': inTok, 'out': outTok, 'eur': eur, 'calls': calls, 'name': name};
  factory ProviderUsage.fromJson(Map<String, dynamic> j) => ProviderUsage(
        inTok: (j['in'] as num?)?.toInt() ?? 0,
        outTok: (j['out'] as num?)?.toInt() ?? 0,
        eur: (j['eur'] as num?)?.toDouble() ?? 0,
        calls: (j['calls'] as num?)?.toInt() ?? 0,
        name: j['name'] as String? ?? '',
      );
}

class CloudBudget extends ChangeNotifier {
  CloudBudget([this.file]);
  File? file;

  /// Monatslimit in € für alle Cloud-Anbieter zusammen (0 = kein Limit).
  double limitEur = 0;

  /// Eigene Preise je Anbieter-Id (überschreiben die Schätzung).
  final Map<String, TokenPrice> prices = {};

  /// Monat (JJJJ-MM) → Anbieter-Id → Verbrauch
  final Map<String, Map<String, ProviderUsage>> months = {};

  /// Monate, für die schon gewarnt wurde (80 %)
  final Set<String> warned = {};

  static String monthKey(DateTime t) => '${t.year}-${t.month.toString().padLeft(2, '0')}';

  Map<String, ProviderUsage> get thisMonth => months.putIfAbsent(monthKey(DateTime.now()), () => {});

  double get spentEur => thisMonth.values.fold(0.0, (a, u) => a + u.eur);

  TokenPrice priceOf(ProviderConfig p) => isFree(p) ? (0, 0) : (prices[p.id] ?? defaultPrice(p));

  /// Anteil am Limit (0…1+), null = kein Limit
  double? get share => limitEur <= 0 ? null : spentEur / limitEur;

  /// Vor der Anfrage: null = erlaubt, sonst der Grund.
  String? guard(ProviderConfig p, {bool english = false}) {
    if (isFree(p) || limitEur <= 0) return null;
    final spent = spentEur;
    if (spent < limitEur) return null;
    return english
        ? 'Monthly limit for cloud models reached (${_eur(spent)} of ${_eur(limitEur)}). Raise it under Settings → AI providers → Cost limit, or use a model on this device.'
        : 'Monatslimit für Cloud-Modelle erreicht (${_eur(spent)} von ${_eur(limitEur)}). Erhöhen unter Einstellungen → KI-Anbieter → Kostenlimit – oder ein Modell auf dem Gerät nutzen.';
  }

  /// Nach der Anfrage. Liefert true, wenn jetzt erstmals 80 % des Limits erreicht sind (→ einmal warnen).
  bool record(ProviderConfig p, int inTok, int outTok) {
    final u = thisMonth.putIfAbsent(p.id, () => ProviderUsage());
    final (pi, po) = priceOf(p);
    u
      ..name = p.label
      ..inTok += inTok
      ..outTok += outTok
      ..calls += 1
      ..eur += inTok / 1e6 * pi + outTok / 1e6 * po;
    final key = monthKey(DateTime.now());
    final warn = limitEur > 0 && spentEur >= limitEur * 0.8 && !warned.contains(key);
    if (warn) warned.add(key);
    _saveSoon();
    notifyListeners();
    return warn;
  }

  static String _eur(double v) => '${v.toStringAsFixed(v < 10 ? 2 : 0).replaceAll('.', ',')} €';
  static String eur(double v) => _eur(v);

  Future<void> load() async {
    final f = file;
    if (f == null || !await f.exists()) return;
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      limitEur = (j['limitEur'] as num?)?.toDouble() ?? 0;
      prices
        ..clear()
        ..addAll({
          for (final e in ((j['prices'] as Map?) ?? const {}).entries)
            '${e.key}': ((((e.value as List)[0]) as num).toDouble(), (((e.value as List)[1]) as num).toDouble())
        });
      months
        ..clear()
        ..addAll({
          for (final m in ((j['months'] as Map?) ?? const {}).entries)
            '${m.key}': {
              for (final u in (m.value as Map).entries) '${u.key}': ProviderUsage.fromJson((u.value as Map).cast())
            }
        });
      warned
        ..clear()
        ..addAll(((j['warned'] as List?) ?? const []).cast<String>());
    } catch (_) {}
  }

  bool _pending = false;
  void _saveSoon() {
    if (_pending) return;
    _pending = true;
    Future.delayed(const Duration(seconds: 2), () async {
      _pending = false;
      await save();
    });
  }

  Future<void> save() async {
    // nur die letzten 12 Monate behalten
    final keys = months.keys.toList()..sort();
    while (keys.length > 12) {
      months.remove(keys.removeAt(0));
    }
    await file?.writeAsString(jsonEncode({
      'limitEur': limitEur,
      'prices': {for (final e in prices.entries) e.key: [e.value.$1, e.value.$2]},
      'months': {for (final m in months.entries) m.key: {for (final u in m.value.entries) u.key: u.value.toJson()}},
      'warned': warned.toList(),
    }));
  }

  Future<void> setLimit(double v) async {
    limitEur = v < 0 ? 0 : v;
    await save();
    notifyListeners();
  }

  Future<void> setPrice(String providerId, TokenPrice? p) async {
    if (p == null) {
      prices.remove(providerId);
    } else {
      prices[providerId] = p;
    }
    await save();
    notifyListeners();
  }
}
