// Selbsttest für den Interactive-Bauer: die Seite unsichtbar in einer WebView öffnen, JavaScript-Fehler und leere Seiten
// einsammeln. Die WebView hängt kurz außerhalb des Bildschirms im Overlay (so läuft sie auf Android und macOS sicher).

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../state/mini_apps.dart' show miniAppDocumentFor, miniAppCspForHosts;

/// Fängt Fehler der Seite ab und meldet sie an Flutter
const _testHook = r'''
(function(){
  const send = m => { try { JunelsTest.postMessage(String(m).slice(0, 400)); } catch (e) {} };
  window.addEventListener('error', e => send((e.message || 'Fehler') + (e.lineno ? ' (Zeile ' + e.lineno + ')' : '')));
  window.addEventListener('unhandledrejection', e => send('Promise: ' + ((e.reason && (e.reason.message || e.reason)) || 'abgelehnt')));
  const ce = console.error; console.error = function(){ send('console.error: ' + Array.from(arguments).join(' ')); ce.apply(console, arguments); };
  document.addEventListener('securitypolicyviolation', e => send('Blockiert (Sicherheitsregel): ' + e.blockedURI + ' – ' + e.violatedDirective));
})();
''';

/// Seite testen: Fehlerliste (leer = bestanden)
Future<List<String>> testGadgetPage(OverlayState overlay, String html, List<String> hosts, {Duration wait = const Duration(milliseconds: 2800)}) async {
  final errors = <String>[];
  final c = WebViewController();
  await c.setJavaScriptMode(JavaScriptMode.unrestricted);
  await c.addJavaScriptChannel('JunelsTest', onMessageReceived: (m) {
    final t = m.message.trim();
    if (t.isNotEmpty && !errors.contains(t) && errors.length < 8) errors.add(t);
  });
  await c.addJavaScriptChannel('JunelsApp', onMessageReceived: (m) async {
    try {
      final j = (jsonDecode(m.message) as Map).cast<String, dynamic>();
      final id = (j['id'] as num?)?.toInt() ?? 0;
      // Im Test: noch nichts gespeichert, kein Netz, keine Datei
      if (j['op'] == 'load' || j['op'] == 'pick') await c.runJavaScript('Junels._reply($id, null)');
      if (j['op'] == 'fetch') await c.runJavaScript('Junels._reply($id, {error: "Im Selbsttest kein Netz"})');
      if (j['op'] == 'confirm') await c.runJavaScript('Junels._reply($id, true)');
    } catch (_) {}
  });
  await c.setNavigationDelegate(NavigationDelegate(onNavigationRequest: (r) {
    final s = Uri.tryParse(r.url)?.scheme ?? '';
    return s == 'about' || s == 'data' ? NavigationDecision.navigate : NavigationDecision.prevent;
  }));
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -3000,
      top: 0,
      width: 390,
      height: 760,
      child: IgnorePointer(child: WebViewWidget(controller: c)),
    ),
  );
  overlay.insert(entry);
  try {
    await c.loadHtmlString(miniAppDocumentFor(html, miniAppCspForHosts(hosts), testHook: _testHook));
    await Future<void>.delayed(wait);
    final r = await c.runJavaScriptReturningResult(
        '(function(){ const b = document.body; if (!b) return 0; return (b.innerText || "").trim().length + b.querySelectorAll("*").length; })()');
    final n = num.tryParse('$r'.replaceAll('"', '')) ?? 0;
    if (n < 5) errors.add('Die Seite bleibt leer – beim Öffnen wird nichts angezeigt.');
    // Klicktest: jeden Knopf einmal antippen – Fehler in den Klick-Funktionen fallen sonst erst beim Benutzen auf
    if (n >= 5) {
      await c.runJavaScript('(function(){ const bs = Array.from(document.querySelectorAll("button, [onclick], .chip, [role=button]")).slice(0, 16);'
          ' bs.forEach((b, i) => setTimeout(() => { try { b.click(); } catch (e) { JunelsTest.postMessage("Klick auf „" + (b.innerText || b.className).slice(0, 30) + "“: " + e.message); } }, 60 * i)); })()');
      await Future<void>.delayed(const Duration(milliseconds: 1400));
    }
  } catch (e) {
    errors.add('Seite ließ sich nicht laden: $e');
  } finally {
    entry.remove();
  }
  // Bildladefehler der Karte (kein Netz im Test) sind keine Fehler der Seite
  errors.removeWhere((e) => e.contains('tile.openstreetmap.org') || e.contains('Im Selbsttest kein Netz'));
  return errors;
}
