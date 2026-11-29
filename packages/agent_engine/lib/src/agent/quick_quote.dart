// Schnellantwort für Börsenkurse: Frage erkennen, Kurs direkt bei Yahoo Finance holen,
// fertigen Satz bauen – ohne Sprachmodell und ohne Websuche.

import 'dart:convert';

final _quoteWord = RegExp(
    r'\b(aktie\w*|aktienkurs\w*|börsenkurs\w*|kurs|börsenwert|stock|stocks|share price|shares|ticker|'
    r'bitcoin|ethereum|btc|eth)\b',
    caseSensitive: false);
final _notQuote = RegExp(r'\b(kaufen|verkaufen|soll ich|lohnt|prognose|analyse|warum|vergleich\w*|mail|schreib|chart|'
    r'should i|buy|sell|forecast|why|compare|kurs nach|wechselkurs|euro in|dollar in)\b',
    caseSensitive: false);
const _filler = {
  'was', 'wie', 'viel', 'kostet', 'kosten', 'ist', 'der', 'die', 'das', 'den', 'dem', 'von', 'vom', 'aktuell', 'aktuelle',
  'aktuellen', 'derzeit', 'gerade', 'heute', 'jetzt', 'momentan', 'aktie', 'aktien', 'aktienkurs', 'börsenkurs', 'kurs',
  'steht', 'stehen', 'preis', 'wert', 'börsenwert', 'an', 'börse', 'bitte', 'mir', 'sag', 'zeig', 'gib', 'mal',
  'stock', 'stocks', 'price', 'share', 'shares', 'of', 'the', 'how', 'much', 'is', 'what', 's', 'current', 'currently',
  'today', 'now', 'ticker', 'quote', 'für', 'fuer', 'for', 'in', 'euro', 'dollar', 'usd', 'eur',
};

/// Name des Wertpapiers aus „Was kostet die Apple Aktie aktuell?“ → „Apple“. null = keine Kursfrage.
String? parseQuoteAsk(String text) {
  final t = text.trim();
  if (t.isEmpty || t.length > 100 || !_quoteWord.hasMatch(t) || _notQuote.hasMatch(t)) return null;
  final crypto = RegExp(r'\b(bitcoin|btc|ethereum|eth)\b', caseSensitive: false).firstMatch(t);
  if (crypto != null) {
    final c = crypto.group(1)!.toLowerCase();
    return c.startsWith('b') ? 'BTC-USD' : 'ETH-USD';
  }
  final words = t
      .replaceAll(RegExp(r'[?!.,:;„“"]'), ' ')
      .replaceAll(RegExp(r"['’]s\b"), '')
      .split(RegExp(r'\s+'))
      .map((w) => w.replaceAll(RegExp(r'-(aktie\w*|kurs)$', caseSensitive: false), ''))
      .where((w) => w.isNotEmpty && !_filler.contains(w.toLowerCase()))
      .toList();
  if (words.isEmpty || words.length > 4) return null;
  return words.join(' ');
}

class Quote {
  Quote({required this.symbol, required this.name, required this.price, required this.currency,
      this.previousClose, this.exchange = '', this.time});
  final String symbol, name, currency, exchange;
  final double price;
  final double? previousClose;
  final DateTime? time;

  double? get changePercent =>
      previousClose == null || previousClose == 0 ? null : (price - previousClose!) / previousClose! * 100;
}

/// Sucht das Wertpapier und holt den letzten Kurs. null = kein börsennotierter Treffer.
Future<Quote?> fetchQuote(Future<String> Function(Uri) fetch, String name) async {
  var symbol = name;
  var display = name;
  var exchange = '';
  if (!RegExp(r'^[A-Z]{2,5}-USD$').hasMatch(name)) {
    final s = jsonDecode(await fetch(Uri.https('query2.finance.yahoo.com', '/v1/finance/search',
        {'q': name, 'quotesCount': '6', 'newsCount': '0', 'lang': 'de-DE'}))) as Map<String, dynamic>;
    final quotes = ((s['quotes'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final hit = quotes.where((q) => const {'EQUITY', 'ETF', 'INDEX', 'CRYPTOCURRENCY', 'MUTUALFUND'}.contains(q['quoteType'])).firstOrNull;
    if (hit == null) return null;
    symbol = '${hit['symbol']}';
    display = '${hit['longname'] ?? hit['shortname'] ?? symbol}';
    exchange = '${hit['exchDisp'] ?? ''}';
  }
  final c = jsonDecode(await fetch(Uri.https('query2.finance.yahoo.com', '/v8/finance/chart/$symbol', {'range': '1d', 'interval': '1d'})))
      as Map<String, dynamic>;
  final res = ((c['chart'] as Map?)?['result'] as List?)?.cast<Map<String, dynamic>>();
  if (res == null || res.isEmpty) return null;
  final meta = res.first['meta'] as Map<String, dynamic>;
  final price = (meta['regularMarketPrice'] as num?)?.toDouble();
  if (price == null) return null;
  final t = (meta['regularMarketTime'] as num?)?.toInt();
  return Quote(
    symbol: symbol,
    name: display == symbol ? '${meta['longName'] ?? meta['shortName'] ?? symbol}' : display,
    price: price,
    currency: '${meta['currency'] ?? ''}',
    previousClose: (meta['chartPreviousClose'] as num?)?.toDouble() ?? (meta['previousClose'] as num?)?.toDouble(),
    exchange: exchange.isNotEmpty ? exchange : '${meta['exchangeName'] ?? ''}',
    time: t == null ? null : DateTime.fromMillisecondsSinceEpoch(t * 1000),
  );
}

String _num(double v, bool en, {int digits = 2}) {
  final s = v.toStringAsFixed(digits);
  if (en) return s;
  final parts = s.split('.');
  final int0 = parts[0].replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
  return parts.length > 1 ? '$int0,${parts[1]}' : int0;
}

/// Fertiger Satz: „Apple Inc. (AAPL, NASDAQ): 231,40 USD, +1,2 % zum Vortag (Stand 29.11., 22:00).“
String speakQuote(Quote q, {bool english = false}) {
  final ch = q.changePercent;
  final sign = ch == null ? '' : (ch >= 0 ? '+' : '−');
  final change = ch == null
      ? ''
      : english
          ? ', $sign${_num(ch.abs(), true, digits: 1)} % vs. previous close'
          : ', $sign${_num(ch.abs(), false, digits: 1)} % zum Vortag';
  final t = q.time?.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp = t == null
      ? ''
      : english
          ? ' (as of ${t.month}/${t.day}, ${two(t.hour)}:${two(t.minute)})'
          : ' (Stand ${t.day}.${t.month}., ${two(t.hour)}:${two(t.minute)} Uhr)';
  final where = [q.symbol, if (q.exchange.isNotEmpty) q.exchange].join(', ');
  final digits = q.price >= 1000 ? 0 : 2;
  return '${q.name} ($where): ${_num(q.price, english, digits: digits)} ${q.currency}$change$stamp. '
      '${english ? 'Source: Yahoo Finance.' : 'Quelle: Yahoo Finance.'}';
}
