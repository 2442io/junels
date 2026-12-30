// Sprachmodelle über eine API statt lokal: eigene Server (On-Prem, OpenAI-kompatibel
// wie Ollama, LM Studio, vLLM) oder Cloud-Anbieter (OpenAI, Anthropic, Gemini,
// Mistral, OpenRouter). Erfüllt dieselbe Schnittstelle wie die lokale Engine,
// damit die Agenten-Schleife unverändert bleibt.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';

import 'compute_link.dart';
import 'llama_engine.dart';

/// API-Dialekt eines Anbieters.
enum ProviderKind {
  openai('OpenAI', 'https://api.openai.com/v1', 'gpt-5-mini', false),
  anthropic('Anthropic (Claude)', 'https://api.anthropic.com/v1', 'claude-sonnet-5-5', false),
  gemini('Google Gemini', 'https://generativelanguage.googleapis.com/v1beta', 'gemini-2.5-flash', false),
  mistral('Mistral', 'https://api.mistral.ai/v1', 'mistral-medium-latest', false),
  openrouter('OpenRouter', 'https://openrouter.ai/api/v1', 'openrouter/auto', false),
  /// api.2442.io: wählt selbst einen freien Anbieter; „Modell“ = Favoriten in Reihenfolge (z. B. groq,gemini).
  api2442('2442 API', 'https://api.2442.io', '', false),
  /// Nous Portal: die Hermes-Modelle von Nous Research (u. a. Hermes-4.3-36B, Hermes-4-70B, Hermes-4-405B), OpenAI-kompatibel.
  nous('Nous Portal (Hermes)', 'https://inference-api.nousresearch.com/v1', 'Hermes-4.3-36B', false),
  ollama('Ollama (On-Prem)', 'http://192.168.1.10:11434/v1', 'qwen3:8b', true),
  compatible('OpenAI-kompatibler Server (On-Prem)', 'http://192.168.1.10:8000/v1', '', true),
  /// Magnitude (magnitude.dev): schnelle lokale Engine auf diesem Rechner. Nur über 127.0.0.1 – andere Geräte
  /// kommen verschlüsselt über den Belvin-Rechner dran, Magnitude selbst bleibt vom Netz getrennt.
  magnitude('Magnitude (dieser Rechner)', 'http://127.0.0.1:10100/v1', '', true),
  /// Eigener Rechner mit Belvin (z. B. Mac mini): verschlüsselt im eigenen Netz, „Schlüssel“ = Kopplungscode.
  junels('Belvin-Rechner (eigener Mac)', '192.168.1.20', '', true);

  const ProviderKind(this.label, this.defaultUrl, this.defaultModel, this.onPrem);
  final String label;
  final String defaultUrl;
  final String defaultModel;

  /// Läuft typischerweise im eigenen Netz.
  final bool onPrem;

  bool get openAiStyle => this != anthropic && this != gemini && this != api2442 && this != junels;
  bool get needsKey => !onPrem || this == junels;
}

/// Verbindung zu einem Anbieter (ohne Schlüssel – der liegt im Tresor).
class ProviderConfig {
  ProviderConfig({
    required this.id,
    required this.kind,
    required this.name,
    required this.baseUrl,
    required this.model,
    bool? onPrem,
    this.contextSize = 0,
    this.enabled = true,
  }) : onPrem = onPrem ?? kind.onPrem;

  final String id;
  ProviderKind kind;
  String name;
  String baseUrl;
  String model;

  /// Läuft im eigenen Netz (zählt nicht als Cloud).
  bool onPrem;

  /// 0 = Standard des Anbieters.
  int contextSize;
  bool enabled;

  int get effectiveContext => contextSize > 0 ? contextSize : (onPrem ? 32768 : 128000);

  String get label => kind == ProviderKind.api2442 && model.trim().isEmpty ? '$name · automatisch' : '$name · $model';

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'name': name,
        'baseUrl': baseUrl,
        'model': model,
        'onPrem': onPrem,
        'contextSize': contextSize,
        'enabled': enabled,
      };

  factory ProviderConfig.fromJson(Map<String, dynamic> j) {
    final kind = ProviderKind.values.where((k) => k.name == j['kind']).firstOrNull ?? ProviderKind.compatible;
    return ProviderConfig(
      id: j['id'] as String,
      kind: kind,
      name: j['name'] as String? ?? kind.label,
      baseUrl: j['baseUrl'] as String? ?? kind.defaultUrl,
      model: j['model'] as String? ?? kind.defaultModel,
      onPrem: j['onPrem'] as bool? ?? kind.onPrem,
      contextSize: (j['contextSize'] as num?)?.toInt() ?? 0,
      enabled: j['enabled'] as bool? ?? true,
    );
  }
}

const _marker = '\u0000JUNELS-REMOTE\u0000';

class RemoteException implements Exception {
  RemoteException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sprachmodell über HTTP mit Streaming.
class RemoteBackend implements AgentBackend {
  RemoteBackend(this.config, {this.apiKey, HttpClient? client}) : _client = client ?? HttpClient() {
    _client.connectionTimeout = const Duration(seconds: 15);
  }

  final ProviderConfig config;
  final String? apiKey;
  final HttpClient _client;

  /// Guardrails: filtert alles, was das Gerät verlässt (z. B. IBAN, Passwörter schwärzen). null = unverändert.
  static String Function(String text)? outboundFilter;
  static String _out(String t) => outboundFilter == null ? t : outboundFilter!(t);

  /// Kostenlimit: vor jeder Anfrage gefragt – null = erlaubt, sonst der Grund (wird als Fehler gemeldet).
  static String? Function(ProviderConfig cfg)? budgetGuard;

  /// Nach jeder Anfrage: verbrauchte Tokens (vom Anbieter gemeldet, sonst geschätzt).
  static void Function(ProviderConfig cfg, int inTok, int outTok)? onUsage;
  StreamSubscription<String>? _sub;
  HttpClientRequest? _req;
  bool _stop = false;

  @override
  int get contextSize => config.effectiveContext;

  @override
  Future<String> formatChat(List<ChatMessage> messages, {bool addAssistant = true}) async =>
      '$_marker${jsonEncode([for (final m in messages) [m.role, m.content]])}';

  /// Grobe Schätzung (für das Kürzen des Verlaufs) – ca. 3,6 Zeichen je Token.
  @override
  Future<int> countTokens(String text) async {
    final t = text.startsWith(_marker) ? text.substring(_marker.length) : text;
    return (t.length / 3.6).ceil();
  }

  @override
  void stop() {
    _stop = true;
    _sub?.cancel();
    try {
      _req?.abort();
    } catch (_) {}
  }

  void close() => _client.close(force: true);

  static List<ChatMessage> decode(String prompt) {
    if (!prompt.startsWith(_marker)) return [ChatMessage('user', prompt)];
    final raw = jsonDecode(prompt.substring(_marker.length)) as List;
    return [for (final m in raw) ChatMessage((m as List)[0] as String, m[1] as String)];
  }

  Uri _uri(String path) {
    final base = config.baseUrl.endsWith('/') ? config.baseUrl.substring(0, config.baseUrl.length - 1) : config.baseUrl;
    final u = Uri.parse('$base$path');
    final block = transportProblem(u, kind: config.kind);
    if (block != null) throw RemoteException(block);
    return u;
  }

  Map<String, String> _headers() => switch (config.kind) {
        ProviderKind.anthropic => {
            'x-api-key': apiKey ?? '',
            'anthropic-version': '2023-06-01',
          },
        ProviderKind.gemini => {'x-goog-api-key': apiKey ?? ''},
        ProviderKind.openrouter => {
            if (apiKey?.isNotEmpty ?? false) 'authorization': 'Bearer $apiKey',
            'http-referer': 'https://www.belvin.ai',
            'x-title': 'Belvin',
          },
        ProviderKind.api2442 => {if (apiKey?.isNotEmpty ?? false) 'x-api-key': apiKey!},
        _ => {if (apiKey?.isNotEmpty ?? false) 'authorization': 'Bearer $apiKey'},
      };

  /// Anfrage-Body je Dialekt.
  (Uri, Map<String, dynamic>) _request(List<ChatMessage> msgs0, {required bool json, required SamplingParams s, required int maxTokens}) {
    final msgs = [for (final m in msgs0) ChatMessage(m.role, _out(m.content))];
    final system = msgs.where((m) => m.role == 'system').map((m) => m.content).join('\n\n');
    final rest = [for (final m in msgs) if (m.role != 'system') m];
    final jsonHint = json
        ? '\n\nANTWORTFORMAT: Antworte ausschließlich mit genau einem JSON-Objekt im oben beschriebenen Format – '
            'ohne Text davor oder danach und ohne Codeblock.'
        : '';
    // Rollen müssen sich abwechseln und mit „user“ beginnen (Anthropic, Gemini)
    final merged = <ChatMessage>[];
    for (final m in rest) {
      final role = m.role == 'assistant' ? 'assistant' : 'user';
      if (merged.isNotEmpty && merged.last.role == role) {
        merged[merged.length - 1] = ChatMessage(role, '${merged.last.content}\n\n${m.content}');
      } else {
        merged.add(ChatMessage(role, m.content));
      }
    }
    if (merged.isEmpty || merged.first.role != 'user') merged.insert(0, const ChatMessage('user', '…'));
    final temp = s.temperature.clamp(0.0, 1.0);
    switch (config.kind) {
      case ProviderKind.anthropic:
        return (
          _uri('/messages'),
          {
            'model': config.model,
            'max_tokens': maxTokens,
            'stream': true,
            'temperature': temp,
            if (system.isNotEmpty || json) 'system': '$system$jsonHint',
            'messages': [for (final m in merged) {'role': m.role, 'content': m.content}],
          }
        );
      case ProviderKind.gemini:
        return (
          _uri('/models/${config.model}:streamGenerateContent').replace(queryParameters: {'alt': 'sse'}),
          {
            if (system.isNotEmpty || json)
              'systemInstruction': {
                'parts': [
                  {'text': '$system$jsonHint'}
                ]
              },
            'contents': [
              for (final m in merged)
                {
                  'role': m.role == 'assistant' ? 'model' : 'user',
                  'parts': [
                    {'text': m.content}
                  ]
                }
            ],
            'generationConfig': {
              'temperature': temp,
              'maxOutputTokens': maxTokens,
              if (json) 'responseMimeType': 'application/json',
            },
          }
        );
      default:
        final strictJson = json && (config.kind == ProviderKind.openai || config.kind == ProviderKind.mistral);
        return (
          _uri('/chat/completions'),
          {
            'model': config.model,
            'stream': true,
            if (config.kind == ProviderKind.openai) 'stream_options': {'include_usage': true},
            // Neuere OpenAI-Modelle kennen nur max_completion_tokens
            if (config.kind == ProviderKind.openai) 'max_completion_tokens': maxTokens else 'max_tokens': maxTokens,
            if (config.kind != ProviderKind.openai) 'temperature': temp,
            if (strictJson) 'response_format': {'type': 'json_object'},
            'messages': [
              if (system.isNotEmpty || json) {'role': 'system', 'content': '$system$jsonHint'},
              for (final m in merged) {'role': m.role, 'content': m.content},
            ],
          }
        );
    }
  }

  /// Textstücke aus einem SSE-Ereignis.
  String? _delta(Map<String, dynamic> j, void Function(int inTok, int outTok) usage) {
    switch (config.kind) {
      case ProviderKind.anthropic:
        final type = j['type'];
        if (type == 'message_start') {
          final u = (j['message'] as Map?)?['usage'] as Map?;
          if (u != null) usage((u['input_tokens'] as num?)?.toInt() ?? 0, -1);
        } else if (type == 'message_delta') {
          final u = j['usage'] as Map?;
          if (u != null) usage(-1, (u['output_tokens'] as num?)?.toInt() ?? 0);
        } else if (type == 'content_block_delta') {
          final d = j['delta'] as Map?;
          if (d?['type'] == 'text_delta') return d!['text'] as String?;
        } else if (type == 'error') {
          throw RemoteException('${(j['error'] as Map?)?['message'] ?? j['error']}');
        }
        return null;
      case ProviderKind.gemini:
        final u = j['usageMetadata'] as Map?;
        if (u != null) {
          usage((u['promptTokenCount'] as num?)?.toInt() ?? -1, (u['candidatesTokenCount'] as num?)?.toInt() ?? -1);
        }
        final parts = (((j['candidates'] as List?)?.firstOrNull as Map?)?['content'] as Map?)?['parts'] as List?;
        if (parts == null) return null;
        return parts.map((p) => (p as Map)['thought'] == true ? '' : (p['text'] as String? ?? '')).join();
      default:
        final u = j['usage'] as Map?;
        if (u != null) {
          usage((u['prompt_tokens'] as num?)?.toInt() ?? -1, (u['completion_tokens'] as num?)?.toInt() ?? -1);
        }
        if (j['error'] != null) throw RemoteException('${(j['error'] as Map?)?['message'] ?? j['error']}');
        final ch = (j['choices'] as List?)?.firstOrNull as Map?;
        final d = ch?['delta'] as Map?;
        return d?['content'] as String?;
    }
  }

  @override
  Stream<GenerationEvent> generate(String prompt,
      {String? grammar, SamplingParams sampling = const SamplingParams(), int maxTokens = 1024}) {
    _stop = false;
    // eigener Belvin-Rechner: Grammatik und Format übernimmt sein lokales Modell
    if (config.kind == ProviderKind.junels) {
      return computeGenerate(config.baseUrl, apiKey ?? '', decode(prompt),
          grammar: grammar, sampling: sampling, maxTokens: maxTokens, from: Platform.localHostname, onRequest: (r) => _req = r);
    }
    final out = StreamController<GenerationEvent>();
    final json = grammar != null && grammar.contains('final_answer');
    final msgs = decode(prompt);
    final sw = Stopwatch()..start();
    var inTok = -1, outTok = -1;
    double ttft = 0;
    final text = StringBuffer();
    final filter = json ? _JsonFilter() : null;

    GenerationStats stats() {
      final p = inTok >= 0 ? inTok : (prompt.length / 3.6).ceil();
      final g = outTok >= 0 ? outTok : (text.length / 3.6).ceil();
      final gen = sw.elapsedMilliseconds - ttft;
      return GenerationStats.fromList(
          [p.toDouble(), ttft, g.toDouble(), gen < 1 ? 1 : gen, (p + g).toDouble(), contextSize.toDouble(), 0, ttft]);
    }

    void emit(String piece) {
      if (piece.isEmpty) return;
      if (ttft == 0) ttft = sw.elapsedMilliseconds.toDouble();
      final shown = filter == null ? piece : filter.feed(piece);
      if (shown.isEmpty) return;
      text.write(shown);
      out.add(TokenEvent(shown));
    }

    Future<void> run() async {
      var asked = false;
      try {
        final blocked = budgetGuard?.call(config);
        if (blocked != null) {
          out.add(DoneEvent(FinishReason.error, stats(), blocked));
          return;
        }
        asked = true;
        if (config.kind == ProviderKind.api2442) {
          final r = await _ask2442(msgs, json: json);
          if (_stop) {
            out.add(DoneEvent(FinishReason.stopped, stats()));
            return;
          }
          emit(r.$1);
          if (filter != null && text.isEmpty) {
            final wrapped = jsonEncode({'thought': '', 'final_answer': filter.raw.toString().trim()});
            text.write(wrapped);
            out.add(TokenEvent(wrapped));
          } else if (!json && r.$2 != null) {
            emit('\n\n_${r.$2}_');
          }
          out.add(DoneEvent(FinishReason.done, stats()));
          return;
        }
        final (uri, body) = _request(msgs, json: json, s: sampling, maxTokens: maxTokens);
        final req = await _client.postUrl(uri);
        _req = req;
        req.headers.contentType = ContentType.json;
        req.headers.set('accept', 'text/event-stream');
        _headers().forEach(req.headers.set);
        req.add(utf8.encode(jsonEncode(body)));
        final res = await req.close().timeout(const Duration(seconds: 90));
        if (res.statusCode != 200) {
          final err = await res.transform(utf8.decoder).join();
          throw RemoteException('${config.name}: HTTP ${res.statusCode} – ${_errorText(err)}');
        }
        final lines = res.transform(utf8.decoder).transform(const LineSplitter());
        final done = Completer<void>();
        _sub = lines.listen((line) {
          if (!line.startsWith('data:')) return;
          final data = line.substring(5).trim();
          if (data.isEmpty || data == '[DONE]') return;
          try {
            final j = jsonDecode(data);
            if (j is Map<String, dynamic>) {
              final d = _delta(j, (i, o) {
                if (i >= 0) inTok = i;
                if (o >= 0) outTok = o;
              });
              if (d != null) emit(d);
            }
          } on RemoteException catch (e) {
            if (!done.isCompleted) done.completeError(e);
          } catch (_) {}
        }, onDone: () {
          if (!done.isCompleted) done.complete();
        }, onError: (Object e) {
          if (!done.isCompleted) done.completeError(e);
        }, cancelOnError: true);
        await done.future.timeout(const Duration(minutes: 5));
        if (_stop) {
          out.add(DoneEvent(FinishReason.stopped, stats()));
        } else {
          if (filter != null && text.isEmpty) {
            // Kein JSON erkannt: Text als Antwort verpacken, damit der Agent nicht scheitert
            final plain = filter.raw.toString().trim();
            final wrapped = jsonEncode({'thought': '', 'final_answer': plain});
            text.write(wrapped);
            out.add(TokenEvent(wrapped));
          }
          out.add(DoneEvent(FinishReason.done, stats()));
        }
      } catch (e) {
        if (_stop) {
          out.add(DoneEvent(FinishReason.stopped, stats()));
        } else {
          out.add(DoneEvent(FinishReason.error, stats(), _friendly(e)));
        }
      } finally {
        _sub = null;
        _req = null;
        if (asked && (text.isNotEmpty || inTok >= 0)) {
          try {
            final st = stats();
            onUsage?.call(config, st.promptTokens, st.generatedTokens);
          } catch (_) {}
        }
        await out.close();
      }
    }

    unawaited(run());
    return out.stream;
  }

  /// 2442-API: eine Frage, eine Antwort (ohne Streaming). Der Verlauf wird zu einem Text.
  /// Ergebnis: (Antwort, Hinweis bei erschöpften Favoriten).
  /// Höchstlänge der Frage je Server (die 2442 API meldet sie bei Überschreitung, z. B. „max. 4000 Zeichen“)
  static final Map<String, int> _limit2442 = {};

  Future<(String, String?)> _ask2442(List<ChatMessage> msgs0, {required bool json}) async {
    final msgs = [for (final m in msgs0) ChatMessage(m.role, _out(m.content))];
    final parts = [
      for (final m in msgs) (switch (m.role) { 'system' => 'Anweisungen', 'assistant' => 'Assistent', _ => 'Nutzer' }, m.content.trim()),
    ];
    final tail = json
        ? 'ANTWORTFORMAT: Antworte ausschließlich mit genau einem JSON-Objekt im oben beschriebenen Format – '
            'ohne Text davor oder danach und ohne Codeblock.\n### Assistent\n'
        : '### Assistent\n';
    try {
      return await _post2442(fitQuestion(parts, tail, _limit2442[config.baseUrl] ?? 3900));
    } on RemoteException catch (e) {
      // Server nennt seine Grenze → einmal gekürzt neu fragen
      final m = RegExp(r'max\.?\s*([\d.]+)\s*Zeichen', caseSensitive: false).firstMatch(e.message);
      if (m == null) rethrow;
      final limit = int.parse(m.group(1)!.replaceAll('.', ''));
      _limit2442[config.baseUrl] = (limit * 0.95).floor();
      return _post2442(fitQuestion(parts, tail, _limit2442[config.baseUrl]!));
    }
  }

  static const _toolHead = 'Verfügbare Tools:';

  /// Anweisungen mit Werkzeugen auf [max] Zeichen: Antwortformat und jedes Werkzeug bleiben (Name, Angaben, Zweck in wenigen
  /// Worten), der allgemeine Teil davor füllt, was übrig ist.
  static String compactInstructions(String sys, int max) {
    final t = sys.indexOf(_toolHead);
    if (t < 0 || sys.length <= max) return sys;
    var f = sys.lastIndexOf('Du arbeitest in Schritten', t);
    if (f < 0) f = t;
    final after = sys.indexOf('\nRegeln:', t);
    final tools = [
      for (final l in sys.substring(t + _toolHead.length, after < 0 ? sys.length : after).split('\n'))
        if (RegExp(r'^- (\w+): (.*)$').firstMatch(l.trim()) case final m?)
          (
            m.group(1)!,
            [for (final a in RegExp(r'"(\w+)": ').allMatches(m.group(2)!.contains('Argumente:') ? m.group(2)!.split('Argumente:').last : '')) a.group(1)!].join(', '),
            m.group(2)!.split(RegExp(r'Argumente:|(?<=[a-zäöü)])[.;] ')).first.trim(),
          ),
    ];
    String list(int words) => [for (final (n, a, d) in tools) '- $n($a)${words == 0 ? '' : ': ${d.split(' ').take(words).join(' ')}'}'].join('\n');
    const have = 'Diese Werkzeuge HAST du, die App führt sie für dich aus. Sag nie, dir fehle eines. Zum Suchen: web_search.';
    final format = sys.substring(f, t).split('\n').where((l) => l.startsWith('Du arbeitest') || l.startsWith('Tool aufrufen') || l.startsWith('Fertig')).join('\n');
    for (final words in const [10, 5, 0]) {
      final core = '$format\n$_toolHead\n${list(words)}\n$have';
      if (core.length <= max || words == 0) {
        final room = max - core.length - 20;
        final head = sys.substring(0, f).trim();
        return '${room < 80 ? '' : '${head.length > room ? '${head.substring(0, room - 2)} …' : head}\n\n'}$core';
      }
    }
    return sys;
  }

  /// Verlauf als eine Frage, höchstens [limit] Zeichen: Anweisungen gekürzt, letzte Nachricht vollständig(er),
  /// ältere Nachrichten von hinten her, so viel Platz bleibt.
  static String fitQuestion(List<(String, String)> parts, String tail, int limit) {
    String block((String, String) p, [int? max]) {
      var t = p.$2;
      if (max != null && t.length > max) t = '${t.substring(0, math.max(0, max - 12)).trimRight()} […gekürzt]';
      return '### ${p.$1}\n$t\n\n';
    }

    final full = parts.map(block).join() + tail;
    if (full.length <= limit || parts.isEmpty) return full;
    final budget = limit - tail.length;
    final sys = parts.first.$1 == 'Anweisungen' ? parts.first : null;
    final rest = sys == null ? parts : parts.sublist(1);
    if (rest.isEmpty) return block(sys!, budget - 30) + tail;
    final last = rest.last;
    // Mit Werkzeugen: Die Liste steht am Ende der Anweisungen und fiele beim Kürzen weg – dann glaubt das Modell, es hätte keine
    final withTools = sys != null && sys.$2.contains(_toolHead);
    final sysMax = (budget * (withTools ? 0.55 : 0.35)).floor();
    final sysText = sys == null ? '' : block((sys.$1, withTools ? compactInstructions(sys.$2, sysMax - 30) : sys.$2), math.min(sys.$2.length, sysMax));
    // nur eine Nachricht: Sie bekommt allen Platz, den die Anweisungen übrig lassen
    final lastText = block(last, rest.length == 1 && !withTools ? budget - sysText.length - 20 : (budget * (withTools ? 0.4 : 0.45)).floor());
    var room = budget - lastText.length - sysText.length;
    final middle = <String>[];
    for (final p in rest.reversed.skip(1)) {
      if (room < 120) break;
      final b = block(p, math.min(900, room - 20));
      if (b.length > room) break;
      middle.insert(0, b);
      room -= b.length;
    }
    return sysText + middle.join() + lastText + tail;
  }

  Future<(String, String?)> _post2442(String question) async {
    final favs = config.model.split(RegExp(r'[,;\s]+')).where((f) => f.isNotEmpty).toList();
    var base = config.baseUrl.trim();
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    final uri = Uri.parse(base.endsWith('.php') ? base : '$base/api.php');
    final req = await _client.postUrl(uri);
    _req = req;
    req.headers.contentType = ContentType.json;
    req.headers.set('accept', 'application/json');
    if (apiKey?.isNotEmpty ?? false) req.headers.set('x-api-key', apiKey!);
    req.add(utf8.encode(jsonEncode({'question': question, if (favs.isNotEmpty) 'favorites': favs})));
    final res = await req.close().timeout(const Duration(seconds: 120));
    final body = await res.transform(utf8.decoder).join();
    Map? j;
    try {
      final d = jsonDecode(body);
      if (d is Map) j = d;
    } catch (_) {}
    if (j == null || j['success'] != true || j['answer'] == null) {
      final why = ((j?['error_detail'] as Map?)?['message'] ?? j?['message'] ?? j?['error'] ??
              (res.statusCode != 200 ? 'HTTP ${res.statusCode}' : 'Keine gültige Antwort erhalten.'))
          .toString();
      throw RemoteException('${config.name}: $why');
    }
    final note = (j['notification'] as String?)?.trim();
    return ('${j['answer']}', note == null || note.isEmpty ? null : note);
  }

  String _friendly(Object e) {
    final s = e.toString();
    if (e is SocketException || s.contains('SocketException')) {
      return '${config.name} ist nicht erreichbar (${config.baseUrl}). ${config.onPrem ? 'Läuft der Server und ist das Gerät im selben Netz?' : 'Besteht eine Internetverbindung?'}';
    }
    if (e is TimeoutException) return '${config.name} antwortet nicht (Zeitüberschreitung).';
    if (e is HandshakeException) return '${config.name}: TLS-Fehler – Zertifikat ungültig?';
    return s;
  }

  static String _errorText(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map) {
        final e = j['error'];
        if (e is Map && e['message'] != null) return '${e['message']}';
        if (e is String) return e;
        if (j['message'] != null) return '${j['message']}';
      }
      if (j is List && j.isNotEmpty && j.first is Map) {
        final e = (j.first as Map)['error'];
        if (e is Map && e['message'] != null) return '${e['message']}';
      }
    } catch (_) {}
    return body.length > 300 ? '${body.substring(0, 300)}…' : body;
  }

  /// Verfügbare Modelle abfragen (für die Auswahl in den Einstellungen).
  Future<List<String>> listModels() async {
    if (config.kind == ProviderKind.api2442) {
      // Keine Modellliste: Favoriten in Reihenfolge, leer = zufälliger freier Anbieter
      return const ['groq', 'gemini', 'openrouter', 'mistral', 'cerebras', 'groq,gemini', 'gemini,groq,openrouter'];
    }
    final uri = switch (config.kind) {
      ProviderKind.gemini => _uri('/models').replace(queryParameters: {'pageSize': '200'}),
      _ => _uri('/models'),
    };
    final req = await _client.getUrl(uri);
    _headers().forEach(req.headers.set);
    final res = await req.close().timeout(const Duration(seconds: 20));
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode != 200) throw RemoteException('HTTP ${res.statusCode} – ${_errorText(body)}');
    final j = jsonDecode(body);
    final list = <String>[];
    if (j is Map) {
      for (final m in (j['data'] ?? j['models'] ?? const []) as List) {
        if (m is! Map) continue;
        var id = (m['id'] ?? m['name'] ?? '') as String;
        if (config.kind == ProviderKind.gemini) {
          final methods = (m['supportedGenerationMethods'] as List?) ?? const [];
          if (!methods.contains('generateContent')) continue;
          id = id.replaceFirst('models/', '');
        }
        if (id.isNotEmpty) list.add(id);
      }
    }
    list.sort();
    return list;
  }

  /// Kurzer Verbindungstest: eine Mini-Anfrage, liefert die Antwort.
  Future<String> ping() async {
    final buf = StringBuffer();
    String? err;
    await for (final ev in generate(
        await formatChat(const [ChatMessage('user', 'Antworte nur mit: OK')]),
        maxTokens: 256)) {
      if (ev is TokenEvent) buf.write(ev.text);
      if (ev is DoneEvent && ev.reason == FinishReason.error) err = ev.error;
    }
    if (err != null) throw RemoteException(err);
    return buf.toString().trim();
  }
}

/// Lässt bei JSON-Antworten nur das erste vollständige Objekt durch
/// (ohne Codeblock-Zäune oder Text davor/danach).
class _JsonFilter {
  final raw = StringBuffer();
  int _depth = 0;
  bool _started = false;
  bool _finished = false;
  bool _inString = false;
  bool _escape = false;

  String feed(String piece) {
    raw.write(piece);
    if (_finished) return '';
    final out = StringBuffer();
    for (final ch in piece.split('')) {
      if (!_started) {
        if (ch != '{') continue;
        _started = true;
      }
      out.write(ch);
      if (_inString) {
        if (_escape) {
          _escape = false;
        } else if (ch == r'\') {
          _escape = true;
        } else if (ch == '"') {
          _inString = false;
        }
        continue;
      }
      if (ch == '"') {
        _inString = true;
      } else if (ch == '{') {
        _depth++;
      } else if (ch == '}') {
        _depth--;
        if (_depth == 0) {
          _finished = true;
          break;
        }
      }
    }
    return out.toString();
  }
}


// ---------------------------------------------------------------- Transport-Sicherheit

/// Läuft [host] nur auf diesem Gerät?
bool isLoopbackHost(String host) {
  final h = host.toLowerCase().replaceAll(RegExp(r'^\[|\]$'), '');
  return h == 'localhost' || h == '::1' || h.startsWith('127.') || h.endsWith('.localhost');
}

/// Eigenes Netz: private Adressen (10/8, 172.16/12, 192.168/16), VPN wie Tailscale (100.64/10), IPv6 ULA/Link-Local,
/// Namen ohne Punkt („server“) und .local/.lan/.home/.internal.
bool isOwnNetworkHost(String host) {
  final h = host.toLowerCase().replaceAll(RegExp(r'^\[|\]$'), '');
  if (isLoopbackHost(h)) return true;
  final ip = InternetAddress.tryParse(h);
  if (ip != null) {
    if (ip.type == InternetAddressType.IPv6) return h.startsWith('fc') || h.startsWith('fd') || h.startsWith('fe80');
    final b = ip.rawAddress;
    return b[0] == 10 ||
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
        (b[0] == 192 && b[1] == 168) ||
        (b[0] == 100 && b[1] >= 64 && b[1] <= 127) ||
        (b[0] == 169 && b[1] == 254);
  }
  return !h.contains('.') || RegExp(r'\.(local|lan|home|internal|intranet|ts\.net)$').hasMatch(h);
}

/// Warum diese Verbindung nicht erlaubt ist (null = in Ordnung):
/// unverschlüsseltes http nur auf diesem Gerät oder im eigenen Netz, Magnitude nur auf diesem Rechner.
String? transportProblem(Uri u, {ProviderKind? kind}) {
  if (kind == ProviderKind.junels) return null; // eigener Schlüssel: Ende-zu-Ende verschlüsselt (compute_link)
  if (kind == ProviderKind.magnitude && !isLoopbackHost(u.host)) {
    return 'Magnitude nur auf diesem Rechner (127.0.0.1) – andere Geräte verbinden sich verschlüsselt über „Belvin-Rechner“.';
  }
  if (u.scheme == 'https') return null;
  if (u.scheme != 'http') return 'Adresse muss mit https:// beginnen.';
  if (isOwnNetworkHost(u.host)) return null;
  return 'Unverschlüsselte Verbindung (http) ins Internet blockiert – Schlüssel und Chats wären mitlesbar. Bitte https:// verwenden '
      'oder den Server über VPN bzw. den Belvin-Rechner anbinden.';
}

/// Unverschlüsselt im eigenen Netz? (für einen Hinweis in den Einstellungen)
bool isPlainLan(String url) {
  final u = Uri.tryParse(url);
  return u != null && u.scheme == 'http' && !isLoopbackHost(u.host) && isOwnNetworkHost(u.host);
}

/// Läuft Magnitude auf diesem Rechner? Liefert die Modelle (leer = nicht erreichbar).
Future<List<String>> probeMagnitude({String baseUrl = 'http://127.0.0.1:10100/v1', String? apiKey}) async {
  final c = HttpClient()..connectionTimeout = const Duration(milliseconds: 1200);
  try {
    final req = await c.getUrl(Uri.parse('$baseUrl/models'));
    if (apiKey != null && apiKey.isNotEmpty) req.headers.set('authorization', 'Bearer $apiKey');
    final res = await req.close().timeout(const Duration(seconds: 3));
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode == 401 || res.statusCode == 403) return const ['?'];
    if (res.statusCode != 200) return const [];
    final j = jsonDecode(body);
    return [
      if (j is Map)
        for (final m in (j['data'] ?? j['models'] ?? const []) as List)
          if (m is Map && '${m['id'] ?? m['name'] ?? ''}'.isNotEmpty) '${m['id'] ?? m['name']}'
    ];
  } catch (_) {
    return const [];
  } finally {
    c.close(force: true);
  }
}
