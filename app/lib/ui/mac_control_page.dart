// „Mac steuern“: Belvin klickt und tippt in erlaubten Programmen. Hier richtet man es einmal ein, probiert es aus
// und legt fest, welche Programme erlaubt sind. Feineres je Programm steht in apps_page.dart.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_control.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/native_files.dart';
import 'apps_page.dart';
import 'device_control_page.dart' show FloatCard;
import 'nav.dart';
import 'quick_nav.dart';
import 'theme.dart';

Future<void> openMacControl(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MacControlPage()));

/// Stand des Belvin Helfers und der zwei Mac-Freigaben
typedef MacReady = ({bool helper, bool click, bool screen});

class MacControlPage extends StatefulWidget {
  const MacControlPage({super.key});

  /// Bilder für die Prüfung (kein Mac): Seite zeigen, mit diesem Stand
  static bool preview = false;
  static MacReady previewState = (helper: true, click: true, screen: true);

  @override
  State<MacControlPage> createState() => _MacControlPageState();
}

class _MacControlPageState extends State<MacControlPage> with WidgetsBindingObserver {
  MacReady? _ready;
  bool _busy = false;
  String? _note;

  /// In den Systemeinstellungen gewesen: danach den Helfer neu starten, sonst sieht er die neue Freigabe nicht.
  bool _sent = false;

  /// Neu gestartet, und macOS meldet trotzdem noch keine Bildschirmaufnahme
  bool _stillNot = false;

  // Lesen, klicken und tippen gehen ohne Bildschirmaufnahme – sie hilft nur, wenn ein Programm seine Knöpfe nicht nennt
  bool get _ok => _ready != null && _ready!.helper && _ready!.click;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // zurück aus den Systemeinstellungen: Stand gleich neu lesen
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _busy || _ready == null || (_ok && _ready!.screen)) return;
    if (_sent) {
      _recheck();
    } else {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    if (MacControlPage.preview) return setState(() => _ready = MacControlPage.previewState);
    final h = AppScope.read(context).computerHelper;
    MacReady r = (helper: false, click: false, screen: false);
    try {
      // Der Helfer beendet sich nach einer Pause selbst – hier gleich wieder starten, sonst sieht alles uneingerichtet aus
      final p = await h.permissions();
      r = (helper: true, click: p.accessibility, screen: p.screen);
    } catch (_) {}
    if (mounted) setState(() => _ready = r);
  }

  /// Helfer neu starten und den Stand frisch lesen.
  Future<void> _recheck() async {
    if (_busy) return;
    _sent = false;
    setState(() {
      _busy = true;
      _note = null;
    });
    if (!MacControlPage.preview) {
      try {
        await AppScope.read(context).computerHelper.restart();
      } catch (e) {
        _note = '$e';
      }
      if (!mounted) return;
    }
    await _refresh();
    if (mounted) {
      setState(() {
        _busy = false;
        _stillNot = _ready!.helper && !_ready!.screen;
      });
    }
  }

  void _openSettings(String where) {
    _sent = true;
    NativeFiles.openUrl('x-apple.systempreferences:com.apple.preference.security?$where');
  }

  /// Beim ersten Mal trägt macOS den Helfer dabei in die Liste ein, danach fragt es nicht mehr – darum gleich die Liste öffnen.
  Future<void> _allowScreen() async {
    try {
      await AppScope.read(context).computerHelper.permissions(ask: true, screen: true);
    } catch (_) {}
    _openSettings('Privacy_ScreenCapture');
  }

  /// Helfer starten und macOS nach den Freigaben fragen lassen.
  Future<void> _setup() async {
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      final h = AppScope.read(context).computerHelper;
      await h.start();
      _sent = true;
      await h.permissions(ask: true);
    } catch (e) {
      _note = '$e';
    }
    await _refresh();
    if (mounted) setState(() => _busy = false);
  }

  /// Programm erlauben, falls es das noch nicht ist – nur nach Rückfrage.
  Future<AllowedApp?> _allow(AppController app, String id, String name) async {
    final have = app.allowedApps.where((a) => a.id == id).firstOrNull;
    if (have != null && have.computer) return have;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$name ${tr('erlauben?')}'),
        content: Text(tr('Belvin darf dann in diesem Programm lesen, klicken und tippen. Du kannst es jederzeit wieder ausschalten.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Erlauben'))),
        ],
      ),
    );
    if (ok != true) return null;
    final a = have ?? AllowedApp(name: name, id: id);
    a.computer = true;
    await app.saveAllowedApps([for (final x in app.allowedApps) if (x.id != id) x, a]);
    return a;
  }

  Future<void> _try(AppController app, String id, String name, String task) async {
    if (await _allow(app, id, name) == null || !mounted) return;
    if (!app.canChat) {
      setState(() => _note = tr('Dafür braucht Belvin ein geladenes Sprachmodell. „Mit Nummern steuern“ geht auch ohne.'));
      return;
    }
    openSection(context, AppSection.chat);
    app.newConversation();
    // ein Fach-Assistent als Standard hat das Werkzeug vielleicht gar nicht
    app.setChatProfile(app.current, app.profiles.where((p) => p.id == 'assistant').firstOrNull?.id);
    app.send(task);
  }

  /// Nummern an die Knöpfe heften – ohne Sprachmodell, prüft Helfer und Freigaben.
  Future<void> _numbers(AppController app) async {
    if (await _allow(app, 'com.apple.Notes', tr('Notizen')) == null || !mounted) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      await app.computerHelper.call('open', {'app': 'com.apple.Notes'});
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      _note = '${await app.computerTool.showNumbers()} ${tr('Schreib oder sag es Belvin innerhalb von 30 Sekunden.')}';
    } catch (e) {
      _note = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: JAppBar(title: Text(tr('Mac steuern'))),
      body: LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 900;
        final tests = _tests(context, app), programs = _programs(context, app);
        return ListView(padding: EdgeInsets.fromLTRB(wide ? 40 : 16, 8, wide ? 40 : 16, 110), children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('Belvin klickt und tippt in den Programmen, die du erlaubst.'), style: const TextStyle(fontSize: 17, height: 1.4)),
                const SizedBox(height: 20),
                if (_ready != null && !_ok) ...[_setupCard(context), const SizedBox(height: 20)],
                if (_ok && !_ready!.screen) ...[_screenCard(context), const SizedBox(height: 20)],
                if (_ok) ...[const FloatCard(), const SizedBox(height: 20)],
                if (_note != null)
                  Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(_note!, style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w500))),
                if (wide)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 3, child: tests), const SizedBox(width: 28), Expanded(flex: 2, child: programs)])
                else ...[tests, const SizedBox(height: 24), programs],
                const SizedBox(height: 24),
                if (_ok && _ready!.screen) ...[_readyCard(context), const SizedBox(height: 18)],
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${tr('Esc stoppt sofort.')} ', style: const TextStyle(fontWeight: FontWeight.w600)),
                    TextSpan(text: tr('Vor Senden, Kaufen und Löschen fragt Belvin. Passwörter tippt er nie, Bank- und Bezahl-Programme bleiben gesperrt.')),
                  ]),
                  style: const TextStyle(fontSize: 15, height: 1.5),
                ),
              ]),
            ),
          ),
        ]);
      }),
    );
  }

  Widget _head(String s) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(s, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)));

  Widget _check(bool ok, String text, {Color? color}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked, size: 24, color: color ?? AppColors.of(context).mint),
        const SizedBox(width: 10),
        Flexible(child: Text(text, style: TextStyle(fontSize: 15.5, color: color))),
      ]);

  /// Einmal einrichten: was fehlt und wo man es erlaubt.
  Widget _setupCard(BuildContext context) {
    const ink = AppColors.onCall;
    final r = _ready!;
    Widget step(bool ok, String text, String? where) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(children: [
              Expanded(child: _check(ok, text, color: ink)),
              if (!ok && where != null && r.helper)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(0, 44)),
                  onPressed: () => _openSettings(where),
                  child: Text(tr('Dort öffnen')),
                ),
            ]),
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 20, 20),
      decoration: BoxDecoration(color: AppColors.call, borderRadius: BorderRadius.circular(28)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Einmal einrichten'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: ink)),
        const SizedBox(height: 4),
        Text(tr('macOS fragt nach einer Freigabe für den „Belvin Helfer“. Schalte ihn in der Liste ein und komm hierher zurück.'), style: const TextStyle(fontSize: 15, height: 1.4, color: ink)),
        step(r.helper, tr('Belvin Helfer läuft'), null),
        step(r.click, tr('Bedienungshilfen: klicken und tippen'), 'Privacy_Accessibility'),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: Colors.white, minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 24), shape: const StadiumBorder()),
            onPressed: _busy ? null : _setup,
            child: Text(tr(r.helper ? 'Nochmals fragen' : 'Einrichten')),
          ),
          TextButton(style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(0, 48)), onPressed: _busy ? null : _recheck, child: Text(tr('Stand prüfen'))),
        ]),
      ]),
    );
  }

  /// Zusatz: Bildschirmaufnahme. Alles andere geht schon, darum ruhig und nicht in Gelb.
  Widget _screenCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final side = TextButton.styleFrom(foregroundColor: scheme.onSurface, minimumSize: const Size(0, 48));
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 20, 16),
      decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(28)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Du kannst loslegen'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(tr('Lesen, klicken und tippen sind erlaubt. Die Bildschirmaufnahme ist ein Zusatz für Programme, die ihre Knöpfe nicht nennen: Dort sucht Belvin die Stelle am Bild.'),
            style: const TextStyle(fontSize: 15, height: 1.45)),
        if (_stillNot) ...[
          const SizedBox(height: 14),
          Text(tr('macOS meldet noch keine Bildschirmaufnahme'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(tr('Ist der „Belvin Helfer“ dort schon eingeschaltet, entferne ihn mit „–“ aus der Liste. Fehlt er, zeig ihn im Finder und zieh ihn in die Liste. Danach nochmals prüfen.'),
              style: const TextStyle(fontSize: 15, height: 1.45)),
        ],
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.of(context).well, foregroundColor: scheme.onSurface, minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 24), shape: const StadiumBorder()),
            onPressed: _busy ? null : _allowScreen,
            child: Text(tr('Bildschirmaufnahme erlauben')),
          ),
          TextButton(style: side, onPressed: _busy ? null : _recheck, child: Text(tr(_busy ? 'Belvin prüft …' : 'Stand prüfen'))),
          if (_stillNot) TextButton(style: side, onPressed: () => AppScope.read(context).computerHelper.reveal(), child: Text(tr('Helfer im Finder zeigen'))),
        ]),
      ]),
    );
  }

  Widget _readyCard(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
        decoration: BoxDecoration(color: AppColors.of(context).well.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _head(tr('Alles bereit')),
          Wrap(spacing: 32, runSpacing: 10, children: [_check(true, tr('Belvin Helfer läuft')), _check(true, tr('Klicken und tippen erlaubt')), _check(true, tr('Bildschirm sehen erlaubt'))]),
        ]),
      );

  Widget _tests(BuildContext context, AppController app) {
    final scheme = Theme.of(context).colorScheme;
    Widget test(String title, String sub, VoidCallback run, {bool main = false}) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
          decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(24)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(sub, style: const TextStyle(fontSize: 14.5, height: 1.4)),
              ]),
            ),
            const SizedBox(width: 14),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: main ? AppColors.call : AppColors.of(context).well,
                  foregroundColor: main ? AppColors.onCall : scheme.onSurface,
                  minimumSize: const Size(0, 46),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: const StadiumBorder()),
              onPressed: _ok && !_busy ? run : null,
              child: Text(tr('Starten')),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head(tr('Probier es aus')),
      test(tr('Mit Nummern steuern'), tr('Öffnet Notizen und heftet Nummern an die Knöpfe. Dann sagst du „Klick 2“. Geht ohne Sprachmodell.'), () => _numbers(app), main: true),
      test(tr('Eine Notiz schreiben'), tr('Belvin öffnet Notizen, legt eine neue Notiz an und schreibt hinein.'),
          () => _try(app, 'com.apple.Notes', tr('Notizen'), tr('Öffne Notizen, leg eine neue Notiz an und schreib hinein: Hallo von Belvin'))),
      test(tr('Meine Woche zeigen'), tr('Belvin öffnet den Kalender und blättert zur nächsten Woche.'),
          () => _try(app, 'com.apple.iCal', tr('Kalender'), tr('Öffne das Programm Kalender und zeig dort die nächste Woche'))),
    ]);
  }

  Widget _programs(BuildContext context, AppController app) {
    final list = app.allowedApps;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head(tr('Erlaubte Programme')),
      Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (list.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: Text(tr('Noch keines. Die Probeläufe fragen dich danach.'), style: const TextStyle(fontSize: 15, height: 1.4))),
            for (final a in list)
              SwitchListTile(
                title: Text(a.name, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500)),
                subtitle: a.sensitive ? Text(tr('Bei Bank/Shop/Zahlung gesperrt')) : null,
                value: a.computer && !a.sensitive,
                onChanged: a.sensitive
                    ? null
                    : (v) {
                        a.computer = v;
                        app.saveAllowedApps(list);
                      },
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 16)),
                onPressed: () => openAppsPage(context),
                child: Text(tr('Programme hinzufügen und mehr')),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}
