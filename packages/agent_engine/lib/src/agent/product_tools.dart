// Kamera und Produkte: Barcode/QR-Code scannen, Produkt nachschlagen (Open Food Facts) und
// die Zutaten mit der eigenen Meide-Liste abgleichen („Warn mich vor Magermilchpulver“).
// Die Warnung entscheidet hier fester Code, nicht das Modell – sie darf nie überlesen werden.

import 'dart:convert';

import 'network_tools.dart' show httpGetText;
import 'tool.dart';

/// Ein gelesener Code (Barcode oder QR-Code).
class ScannedCode {
  const ScannedCode(this.value, this.format, {this.photo});
  final String value;

  /// Foto, auf dem der Code ist (Foto-Weg; ohne [value]: Code nicht erkannt – das Modell soll ihn vom Bild lesen)
  final String? photo;

  /// z. B. EAN_13, EAN_8, UPC_A, UPC_E, QR, CODE_128 (wie vom Gerät gemeldet)
  final String format;

  bool get isProduct => productCode != null;

  /// GTIN aus EAN/UPC oder aus einem GS1-Digital-Link (…/01/<GTIN>), sonst null.
  String? get productCode {
    final v = value.trim();
    if (RegExp(r'^\d{8}$|^\d{12,14}$').hasMatch(v) && !format.startsWith('QR')) return v;
    final m = RegExp(r'/01/(\d{8,14})(?:[/?#]|$)').firstMatch(v);
    return m?.group(1);
  }
}

/// Kamera am Gerät (Android: Google Code Scanner, Mac: Kamera-Fenster mit Vision).
abstract class CodeScanner {
  /// Öffnet die Kamera; null = abgebrochen.
  Future<ScannedCode?> scanCode();

  /// Codes in einem Bild (Foto, Screenshot).
  Future<List<ScannedCode>> decodeImage(String path);
}

// ─────────────────────────────────────────────── Abgleich mit der Meide-Liste

const _fold = {'ä': 'ae', 'ö': 'oe', 'ü': 'ue', 'ß': 'ss', 'é': 'e', 'è': 'e', 'ê': 'e', 'à': 'a', 'â': 'a', 'ô': 'o', 'î': 'i', 'ç': 'c', 'ñ': 'n'};

/// Klein, ohne Umlaute/Akzente, nur Buchstaben/Ziffern und einzelne Leerzeichen.
String foldText(String s) {
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    b.write(_fold[ch] ?? ch);
  }
  return b.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

/// Deutsche Begriffe → Schlagwörter von Open Food Facts (Zutaten-, Allergen-, Zusatzstoff-Listen, englisch).
/// Die Zutaten-Schlagwörter enthalten auch die Oberbegriffe – „Milch“ trifft so auch Magermilchpulver.
const ingredientSynonyms = <String, List<String>>{
  'milch': ['milk'],
  'magermilchpulver': ['skimmed-milk-powder'],
  'magermilch': ['skimmed-milk'],
  'milchpulver': ['milk-powder'],
  'vollmilchpulver': ['whole-milk-powder'],
  'laktose': ['lactose'],
  'lactose': ['lactose'],
  'molke': ['whey'],
  'molkenpulver': ['whey-powder'],
  'sahne': ['cream'],
  'rahm': ['cream'],
  'butter': ['butter'],
  'kaese': ['cheese'],
  'gluten': ['gluten'],
  'weizen': ['wheat'],
  'dinkel': ['spelt'],
  'roggen': ['rye'],
  'gerste': ['barley'],
  'hafer': ['oat', 'oats'],
  'ei': ['egg', 'eggs'],
  'eier': ['egg', 'eggs'],
  'soja': ['soya', 'soybeans', 'soy'],
  'erdnuss': ['peanut', 'peanuts'],
  'erdnuesse': ['peanut', 'peanuts'],
  'nuesse': ['nuts'],
  'schalenfruechte': ['nuts'],
  'haselnuss': ['hazelnut'],
  'mandel': ['almond'],
  'mandeln': ['almond'],
  'walnuss': ['walnut'],
  'cashew': ['cashew-nuts'],
  'sellerie': ['celery'],
  'senf': ['mustard'],
  'sesam': ['sesame-seeds', 'sesame'],
  'fisch': ['fish'],
  'krebstiere': ['crustaceans'],
  'lupine': ['lupin'],
  'weichtiere': ['molluscs'],
  'sulfite': ['sulphur-dioxide-and-sulphites'],
  'schwefeldioxid': ['sulphur-dioxide-and-sulphites'],
  'palmoel': ['palm-oil'],
  'palmfett': ['palm-fat'],
  'zucker': ['sugar'],
  'glukosesirup': ['glucose-syrup'],
  'glucosesirup': ['glucose-syrup'],
  'fruktose': ['fructose'],
  'fructose': ['fructose'],
  'suessstoff': ['sweetener'],
  'aspartam': ['e951'],
  'gelatine': ['gelatin', 'gelatine'],
  'schwein': ['pork'],
  'alkohol': ['alcohol'],
  'hefe': ['yeast'],
  'hefeextrakt': ['yeast-extract'],
  'aroma': ['flavouring'],
  'geschmacksverstaerker': ['flavour-enhancer'],
  'glutamat': ['e621'],
};

/// Treffer eines Begriffs der Meide-Liste.
class AvoidHit {
  const AvoidHit(this.term, {this.traces = false});
  final String term;

  /// nur „kann Spuren enthalten“
  final bool traces;
}

/// Prüft Zutaten-Text und Schlagwörter gegen die Meide-Liste.
List<AvoidHit> checkIngredients(List<String> avoid, {String text = '', List<String> tags = const [], List<String> traceTags = const [], String tracesText = ''}) {
  final t = ' ${foldText(text)} ';
  final tGlued = t.replaceAll(' ', '');
  final tr = ' ${foldText(tracesText)} ';
  final tagSet = {for (final x in tags) x.toLowerCase().replaceFirst(RegExp(r'^[a-z]{2}:'), '')};
  final traceSet = {for (final x in traceTags) x.toLowerCase().replaceFirst(RegExp(r'^[a-z]{2}:'), '')};
  final out = <AvoidHit>[];
  for (final raw in avoid) {
    final term = raw.trim();
    if (term.isEmpty) continue;
    final f = foldText(term);
    if (f.isEmpty) continue;
    final glued = f.replaceAll(' ', '');
    final slug = f.replaceAll(' ', '-');
    final syn = [slug, glued, ...?ingredientSynonyms[glued]];
    // E-Nummern: „E 322“ = „e322“
    final eNum = RegExp(r'^e ?(\d{3,4}[a-z]?)$').firstMatch(f)?.group(1);
    if (eNum != null) syn.add('e$eNum');
    // kurze Wörter (Ei, Soja) nur als ganzes Wort, längere auch in Zusammensetzungen (Magermilchpulver ⊃ milch)
    final inText = f.length <= 3 ? t.contains(' $f ') : (t.contains(f) || (glued.length >= 6 && tGlued.contains(glued)));
    final inTags = syn.any(tagSet.contains);
    if (inText || inTags) {
      out.add(AvoidHit(term));
      continue;
    }
    final inTraces = syn.any(traceSet.contains) || (f.length > 3 ? tr.contains(f) : tr.contains(' $f '));
    if (inTraces) out.add(AvoidHit(term, traces: true));
  }
  return out;
}

// ─────────────────────────────────────────────── Open Food Facts

class ProductInfo {
  ProductInfo({
    required this.code,
    required this.name,
    this.brand = '',
    this.quantity = '',
    this.image = '',
    this.ingredients = '',
    this.allergens = const [],
    this.traces = const [],
    this.tags = const [],
    this.traceTags = const [],
    this.nutriScore = '',
    this.vegan = '',
    this.vegetarian = '',
    this.source = 'Open Food Facts',
  });
  final String code, name, brand, quantity, image, ingredients, nutriScore, vegan, vegetarian, source;
  final List<String> allergens, traces, tags, traceTags;

  String get link => 'https://world.openfoodfacts.org/product/$code';
}

String _tagName(String t) => t.replaceFirst(RegExp(r'^[a-z]{2}:'), '').replaceAll('-', ' ');

/// Schlägt einen Barcode bei Open Food Facts nach (frei, ohne Schlüssel). null = unbekannt.
Future<ProductInfo?> lookupProduct(String code, {Future<String> Function(Uri) fetcher = httpGetText}) async {
  final uri = Uri.https('world.openfoodfacts.org', '/api/v2/product/$code.json', {
    'fields': 'code,product_name,product_name_de,generic_name_de,brands,quantity,image_front_small_url,image_front_url,'
        'ingredients_text_de,ingredients_text,ingredients_text_en,allergens_tags,traces_tags,ingredients_tags,additives_tags,'
        'nutriscore_grade,ingredients_analysis_tags',
    'lc': 'de',
  });
  final String raw;
  try {
    raw = await fetcher(uri);
  } catch (e) {
    if ('$e'.contains('404')) return null; // Produkt nicht in der Datenbank – kein Fehler
    rethrow;
  }
  final j = jsonDecode(raw);
  if (j is! Map || (j['status'] != 1 && j['status'] != 'success') || j['product'] is! Map) return null;
  final p = (j['product'] as Map).cast<String, dynamic>();
  String s(String k) => (p[k] ?? '').toString().trim();
  List<String> l(String k) => [for (final x in (p[k] as List?) ?? const []) x.toString()];
  final analysis = l('ingredients_analysis_tags');
  String flag(String yes, String no, String maybe) => analysis.contains(yes)
      ? 'ja'
      : analysis.contains(no)
          ? 'nein'
          : analysis.contains(maybe)
              ? 'vielleicht'
              : '';
  final name = [s('product_name_de'), s('product_name'), s('generic_name_de')].firstWhere((x) => x.isNotEmpty, orElse: () => '');
  return ProductInfo(
    code: code,
    name: name.isEmpty ? 'Produkt $code' : name,
    brand: s('brands').split(',').first.trim(),
    quantity: s('quantity'),
    image: s('image_front_small_url').isNotEmpty ? s('image_front_small_url') : s('image_front_url'),
    ingredients: [s('ingredients_text_de'), s('ingredients_text'), s('ingredients_text_en')].firstWhere((x) => x.isNotEmpty, orElse: () => ''),
    allergens: [for (final a in l('allergens_tags')) _tagName(a)],
    traces: [for (final a in l('traces_tags')) _tagName(a)],
    tags: [...l('ingredients_tags'), ...l('allergens_tags'), ...l('additives_tags')],
    traceTags: l('traces_tags'),
    nutriScore: s('nutriscore_grade').toUpperCase().replaceAll(RegExp(r'[^A-E]'), ''),
    vegan: flag('en:vegan', 'en:non-vegan', 'en:maybe-vegan'),
    vegetarian: flag('en:vegetarian', 'en:non-vegetarian', 'en:maybe-vegetarian'),
  );
}

/// Bericht fürs Modell + Karte fürs Karussell („- Titel / Bild / Link / Hinweis“).
String productReport(ProductInfo p, List<String> avoid, {String? format}) {
  final hits = checkIngredients(avoid, text: p.ingredients, tags: p.tags, traceTags: p.traceTags, tracesText: p.traces.join(', '));
  final hard = [for (final h in hits) if (!h.traces) h.term];
  final soft = [for (final h in hits) if (h.traces) h.term];
  final title = [p.name, if (p.brand.isNotEmpty) p.brand].join(' – ');
  final b = StringBuffer()
    ..writeln('Produkt: $title${p.quantity.isEmpty ? '' : ', ${p.quantity}'} (Barcode ${p.code}${format == null ? '' : ', $format'})');
  if (hard.isNotEmpty) {
    b.writeln('⚠ WARNUNG: enthält ${hard.join(', ')} – steht auf der Meide-Liste des Nutzers. Nenne das zuerst und deutlich.');
  }
  if (soft.isNotEmpty) b.writeln('⚠ Hinweis: kann Spuren von ${soft.join(', ')} enthalten (Meide-Liste).');
  if (hits.isEmpty && avoid.isNotEmpty) {
    b.writeln(p.ingredients.isEmpty && p.tags.isEmpty
        ? 'Keine Zutaten hinterlegt – Abgleich mit der Meide-Liste nicht möglich. Rate nicht; schlag ein Foto der Zutatenliste vor.'
        : 'Nichts von der Meide-Liste (${avoid.join(', ')}) gefunden.');
  }
  if (avoid.isEmpty) b.writeln('Meide-Liste ist leer (der Nutzer kann Zutaten hinzufügen: ingredient_list).');
  b.writeln('Zutaten: ${p.ingredients.isEmpty ? '(nicht hinterlegt)' : p.ingredients}');
  if (p.allergens.isNotEmpty) b.writeln('Allergene: ${p.allergens.join(', ')}');
  if (p.traces.isNotEmpty) b.writeln('Spuren: ${p.traces.join(', ')}');
  final more = [
    if (p.nutriScore.isNotEmpty) 'Nutri-Score ${p.nutriScore}',
    if (p.vegan.isNotEmpty) 'vegan: ${p.vegan}',
    if (p.vegetarian.isNotEmpty) 'vegetarisch: ${p.vegetarian}',
  ];
  if (more.isNotEmpty) b.writeln(more.join(' · '));
  b.writeln('Quelle: ${p.source} (${p.link}) – Angaben der Community, im Zweifel die Packung prüfen.');
  b.writeln();
  b.writeln('- $title');
  if (p.image.isNotEmpty) b.writeln('  Bild: ${p.image}');
  b.writeln('  Link: ${p.link}');
  b.writeln(hard.isNotEmpty
      ? '  ⚠ Enthält ${hard.join(', ')}'
      : soft.isNotEmpty
          ? '  ⚠ Spuren: ${soft.join(', ')}'
          : avoid.isEmpty
              ? '  ${p.quantity.isEmpty ? 'Barcode ${p.code}' : p.quantity}'
              : '  ✓ Nichts von deiner Liste');
  return b.toString().trimRight();
}

String _notFound(String code) => 'Produkt $code ist nicht in Open Food Facts. Sag das kurz und bitte den Nutzer, die Zutatenliste zu '
    'fotografieren (Kamera im Eingabefeld). Dann mit look_at_image lesen und mit product_info(text=…) gegen die Meide-Liste prüfen.';

/// Was ein QR-Code enthält, in Worten fürs Modell.
String describeCode(ScannedCode c) {
  final v = c.value.trim();
  final kind = switch (v) {
    _ when RegExp(r'^https?://', caseSensitive: false).hasMatch(v) => 'Link',
    _ when v.toUpperCase().startsWith('WIFI:') => 'WLAN-Zugang',
    _ when v.toUpperCase().startsWith('BEGIN:VCARD') || v.toUpperCase().startsWith('MECARD:') => 'Kontakt',
    _ when v.toUpperCase().startsWith('BEGIN:VEVENT') || v.toUpperCase().startsWith('BEGIN:VCALENDAR') => 'Termin',
    _ when v.toLowerCase().startsWith('tel:') => 'Telefonnummer',
    _ when v.toLowerCase().startsWith('mailto:') => 'E-Mail-Adresse',
    _ when v.toUpperCase().startsWith('BCD\n') => 'Überweisung (EPC-QR) – nie selbst ausführen, nur zeigen',
    _ => 'Text',
  };
  final shown = v.length > 1500 ? '${v.substring(0, 1500)}…' : v;
  return 'Gescannt (${c.format}): $kind\n$shown\n'
      '${kind == 'Link' ? 'Öffne den Link nur, wenn der Nutzer es möchte; sag, wohin er führt.' : ''}'.trimRight();
}

// ─────────────────────────────────────────────── Werkzeuge

/// Kamera öffnen und einen Barcode oder QR-Code lesen; Produkt-Barcodes gleich nachschlagen.
class ScanCodeTool extends AgentTool {
  ScanCodeTool(this.scanner, {required this.avoidList, this.fetcher = httpGetText});
  final CodeScanner? Function() scanner;
  final List<String> Function() avoidList;
  final Future<String> Function(Uri) fetcher;

  @override
  String get name => 'scan_code';
  @override
  String get title => 'Code scannen';
  @override
  String get keywords => 'kamera scannen scan barcode strichcode ean qr qr-code produkt zutaten inhaltsstoffe einkaufen allergen lebensmittel';
  @override
  String get description => 'Öffnet die Kamera und liest einen Barcode oder QR-Code (oder aus einem angehängten Foto). '
      'Produkt-Barcodes werden gleich nachgeschlagen: Zutaten, Allergene und Warnung vor Zutaten der Meide-Liste.';
  @override
  List<ToolParam> get params => const [
        ToolParam('source', ParamType.enumeration, 'camera = Kamera öffnen (Standard), image = aus dem angehängten Foto', values: ['camera', 'image']),
      ];
  @override
  Duration? get timeout => const Duration(minutes: 3);

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final s = scanner();
    if (s == null) throw ToolException('Auf diesem Gerät gibt es keine Kamera zum Scannen. Bitte ein Foto des Codes anhängen.');
    final fromImage = '${args['source'] ?? ''}' == 'image';
    ScannedCode? code;
    if (fromImage) {
      final img = ctx.attachments.lastWhere((a) => a.path != null && RegExp(r'\.(jpe?g|png|heic|webp|gif|bmp|tiff?)$', caseSensitive: false).hasMatch(a.path!),
          orElse: () => const Attachment(name: '', content: ''));
      if (img.path == null) throw ToolException('Kein Foto angehängt. Nimm source=camera oder bitte um ein Foto.');
      final found = await s.decodeImage(img.path!);
      if (found.isEmpty) return 'Im Foto „${img.name}“ ist kein lesbarer Code. Bitte näher und schärfer fotografieren oder die Kamera nehmen.';
      code = found.firstWhere((c) => c.isProduct, orElse: () => found.first);
    } else {
      code = await s.scanCode();
      if (code == null) {
        ctx.answerNow = true;
        return 'Der Nutzer hat das Scannen abgebrochen. Kurz bestätigen, nichts weiter tun.';
      }
    }
    final gtin = code.productCode;
    if (gtin == null) {
      ctx.answerNow = true;
      return describeCode(code);
    }
    await ctx.ensureNetwork('Produkt $gtin bei Open Food Facts nachschlagen');
    final p = await lookupProduct(gtin, fetcher: fetcher);
    ctx.answerNow = true;
    if (p == null) return _notFound(gtin);
    return productReport(p, avoidList(), format: code.format);
  }
}

/// Barcode nachschlagen oder einen Zutaten-Text (z. B. vom Foto der Packung) gegen die Meide-Liste prüfen.
class ProductInfoTool extends AgentTool {
  ProductInfoTool({required this.avoidList, this.fetcher = httpGetText});
  final List<String> Function() avoidList;
  final Future<String> Function(Uri) fetcher;

  @override
  String get name => 'product_info';
  @override
  String get title => 'Produkt nachschlagen';
  @override
  String get keywords => 'barcode ean produkt zutaten inhaltsstoffe allergene lebensmittel nährwerte nutri-score vegan meide-liste';
  @override
  String get description => 'Schlägt einen Produkt-Barcode (EAN) nach (Open Food Facts) oder prüft einen Zutaten-Text gegen die Meide-Liste des Nutzers.';
  @override
  List<ToolParam> get params => const [
        ToolParam('barcode', ParamType.string, 'EAN/GTIN-Nummer, z. B. "9001234567890"'),
        ToolParam('text', ParamType.string, 'stattdessen: Zutaten-Text zum Prüfen'),
      ];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final code = '${args['barcode'] ?? ''}'.replaceAll(RegExp(r'\D'), '');
    final text = '${args['text'] ?? ''}'.trim();
    final avoid = avoidList();
    if (code.isEmpty && text.isNotEmpty) {
      final hits = checkIngredients(avoid, text: text);
      if (avoid.isEmpty) return 'Meide-Liste ist leer – nichts zu prüfen (der Nutzer kann Zutaten hinzufügen: ingredient_list).';
      final hard = [for (final h in hits) if (!h.traces) h.term];
      return hard.isEmpty
          ? 'Nichts von der Meide-Liste (${avoid.join(', ')}) im Text gefunden. Hinweis: Texterkennung kann Fehler machen.'
          : '⚠ WARNUNG: enthält ${hard.join(', ')} – steht auf der Meide-Liste. Nenne das zuerst und deutlich.';
    }
    if (code.length < 8 || code.length > 14) throw ToolException('Kein gültiger Barcode (8–14 Ziffern).');
    await ctx.ensureNetwork('Produkt $code bei Open Food Facts nachschlagen');
    final p = await lookupProduct(code, fetcher: fetcher);
    ctx.answerNow = true;
    if (p == null) return _notFound(code);
    return productReport(p, avoid);
  }
}

/// Meide-Liste pflegen: Zutaten, vor denen Junels beim Scannen warnt.
class IngredientListTool extends AgentTool {
  IngredientListTool({required this.read, required this.write});
  final List<String> Function() read;
  final Future<void> Function(List<String>) write;

  @override
  String get name => 'ingredient_list';
  @override
  String get title => 'Meide-Liste';
  @override
  String get keywords => 'warn warnen meiden vertrage allergie unverträglichkeit zutat inhaltsstoff liste vermeiden';
  @override
  String get description => 'Liste der Zutaten, vor denen beim Scannen gewarnt wird: anzeigen, hinzufügen oder entfernen '
      '(„Warn mich vor Magermilchpulver“).';
  @override
  List<ToolParam> get params => const [
        ToolParam('action', ParamType.enumeration, 'list, add oder remove', values: ['list', 'add', 'remove']),
        ToolParam('items', ParamType.string, 'Zutaten, mit Komma getrennt, z. B. "Magermilchpulver, Palmöl"'),
      ];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final action = '${args['action'] ?? 'list'}';
    final items = [for (final x in '${args['items'] ?? ''}'.split(RegExp(r'[,;\n]| und '))) if (x.trim().isNotEmpty) x.trim()];
    final cur = [...read()];
    bool same(String a, String b) => foldText(a) == foldText(b);
    if (action == 'add') {
      if (items.isEmpty) throw ToolException('items ist leer');
      final added = [for (final i in items) if (!cur.any((c) => same(c, i))) i];
      await write([...cur, ...added]);
      ctx.answerNow = true;
      return added.isEmpty
          ? 'Steht schon auf der Meide-Liste: ${items.join(', ')}.'
          : 'Auf die Meide-Liste gesetzt: ${added.join(', ')}. Beim Scannen warnt Junels davor. Liste jetzt: ${[...cur, ...added].join(', ')}.';
    }
    if (action == 'remove') {
      if (items.isEmpty) throw ToolException('items ist leer');
      final left = [for (final c in cur) if (!items.any((i) => same(c, i))) c];
      await write(left);
      ctx.answerNow = true;
      return left.length == cur.length ? 'Nicht auf der Liste: ${items.join(', ')}.' : 'Entfernt. Liste jetzt: ${left.isEmpty ? '(leer)' : left.join(', ')}.';
    }
    return cur.isEmpty ? 'Die Meide-Liste ist leer.' : 'Meide-Liste: ${cur.join(', ')}.';
  }
}
