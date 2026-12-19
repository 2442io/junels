// Anruf-Assistent: Auftrag prüfen, wählen, Junels spricht, Ergebnis in den Kalender.

import 'dart:io';

import 'package:agent_engine/agent_engine.dart' show CallBrief;
import 'package:flutter/material.dart';

import 'floating_junels.dart' show immersiveLeading, immersiveLeadingWidth;

import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/call_session.dart';
import '../state/device_bridge.dart';
import 'package:flutter/services.dart';

import 'qr_view.dart';
import 'system_check.dart';
import 'nav.dart' show ShellControls;
import 'theme.dart';

Future<void> openCallAssistant(BuildContext context, [CallBrief? brief]) async {
  final app = AppScope.read(context);
  final b = brief ?? CallBrief(myName: app.settings.callName);
  if (b.myName.isEmpty) b.myName = app.settings.callName;
  if (app.sttModelPath == null) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(tr('Für den Anruf-Assistenten zuerst eine Spracherkennung laden.')),
      action: SnackBarAction(label: tr('Systemcheck'), onPressed: () => openSystemCheck(context)),
    ));
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => CallPage(brief: b)));
}

class CallPage extends StatefulWidget {
  const CallPage({super.key, required this.brief});
  final CallBrief brief;

  @override
  State<CallPage> createState() => _CallPageState();
}

class _CallPageState extends State<CallPage> {
  late final CallSession call = CallSession(AppScope.read(context), widget.brief);
  late final _who = TextEditingController(text: widget.brief.who);
  late final _nr = TextEditingController(text: widget.brief.number);
  late final _goal = TextEditingController(text: widget.brief.goal);
  late final _win = TextEditingController(text: widget.brief.windows);
  late final _name = TextEditingController(text: widget.brief.myName);
  late final _details = TextEditingController(text: widget.brief.details);
  String? _lookup;

  @override
  void initState() {
    super.initState();
    ShellControls.immersive.value++;
    // Nummer aus dem Adressbuch, wenn nur ein Name angegeben ist
    if (widget.brief.number.isEmpty && widget.brief.who.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_fromTemplate()) _findNumber();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) => ShellControls.immersive.value = (ShellControls.immersive.value - 1).clamp(0, 9));
    call.dispose();
    for (final c in [_who, _nr, _goal, _win, _name, _details]) {
      c.dispose();
    }
    super.dispose();
  }

  void _sync() {
    final b = call.brief
      ..who = _who.text.trim()
      ..number = _nr.text.trim()
      ..goal = _goal.text.trim()
      ..windows = _win.text.trim()
      ..myName = _name.text.trim()
      ..details = _details.text.trim();
    b.number = b.number.replaceAll(RegExp(r'[^\d+]'), '');
  }

  /// „Ruf beim Friseur an …“ und es gibt eine passende Vorlage → Nummer, Name, Angaben daraus übernehmen.
  bool _fromTemplate() {
    final who = _who.text.trim().toLowerCase();
    if (who.isEmpty) return false;
    for (final t in _templates) {
      final l = '${t['label']}'.toLowerCase(), w = '${t['who'] ?? ''}'.toLowerCase();
      if (l == who || w == who || (w.isNotEmpty && (w.contains(who) || who.contains(w)))) {
        final b = CallBrief.fromJson(t);
        setState(() {
          if (_nr.text.trim().isEmpty) _nr.text = b.number;
          if (_name.text.trim().isEmpty) _name.text = b.myName;
          if (_details.text.trim().isEmpty) _details.text = b.details;
          if (_win.text.trim().isEmpty) _win.text = b.windows;
          _lookup = '${tr('Aus der Vorlage')}: ${t['label']}';
        });
        return true;
      }
    }
    return false;
  }

  Future<void> _findNumber() async {
    if (!DeviceBridge.supported || _who.text.trim().isEmpty) return;
    try {
      final hits = await AppScope.read(context).deviceBridge.contacts(_who.text.trim());
      final h = hits.where((c) => c.phones.isNotEmpty).firstOrNull;
      if (!mounted) return;
      setState(() {
        if (h != null) {
          _nr.text = h.phones.first;
          _lookup = '${tr('Aus dem Adressbuch')}: ${h.name}';
        } else {
          _lookup = tr('Nicht im Adressbuch – bitte Nummer eintragen.');
        }
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CallPhase>(
      valueListenable: call.phase,
      builder: (context, phase, _) => Scaffold(
        appBar: AppBar(
          title: Text(tr('Anruf-Assistent')),
          leadingWidth: immersiveLeadingWidth(context, button: true),
          leading: immersiveLeading(context, button: const CloseButton()),
        ),
        body: SafeArea(
          child: switch (phase) {
            CallPhase.setup => _setup(context),
            CallPhase.waiting => _waiting(context),
            CallPhase.live => _live(context),
            CallPhase.ended => _ended(context),
          },
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {String? hint, int lines = 1, TextInputType? type, Widget? suffix}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          minLines: 1,
          maxLines: lines,
          keyboardType: type,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder(), suffixIcon: suffix),
        ),
      );

  // ------------------------------------------------- Vorlagen

  List<Map<String, dynamic>> get _templates => AppScope.read(context).settings.callTemplates;

  void _apply(Map<String, dynamic> t) {
    final b = CallBrief.fromJson(t);
    setState(() {
      _who.text = b.who;
      _nr.text = b.number;
      _goal.text = b.goal;
      _win.text = b.windows;
      if (b.myName.isNotEmpty) _name.text = b.myName;
      _details.text = b.details;
      call.brief.flexible = b.flexible;
      _lookup = null;
    });
  }

  Future<void> _saveTemplate() async {
    _sync();
    final app = AppScope.read(context);
    final ctrl = TextEditingController(text: call.brief.who.isNotEmpty ? call.brief.who : call.brief.goal);
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Als Vorlage speichern')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(labelText: tr('Name der Vorlage'), hintText: tr('z. B. Friseur')),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(tr('Speichern'))),
        ],
      ),
    );
    final name = label?.trim() ?? '';
    if (name.isEmpty || !mounted) return;
    final list = app.settings.callTemplates;
    list.removeWhere((t) => '${t['label']}'.toLowerCase() == name.toLowerCase());
    list.insert(0, {'label': name, ...call.brief.toJson()});
    await app.saveSettingsNow();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('Vorlage gespeichert')}: $name')));
  }

  Future<void> _deleteTemplate(Map<String, dynamic> t) async {
    final app = AppScope.read(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Vorlage löschen?')),
        content: Text('${t['label']}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Löschen'))),
        ],
      ),
    );
    if (ok != true) return;
    app.settings.callTemplates.remove(t);
    await app.saveSettingsNow();
    if (mounted) setState(() {});
  }

  Widget _templateRow(BuildContext context) {
    final list = _templates;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final t in list)
          InputChip(
            avatar: const Icon(Icons.bookmark_outline, size: 18),
            label: Text('${t['label']}'),
            tooltip: tr('Vorlage einsetzen'),
            onPressed: () => _apply(t),
            onDeleted: () => _deleteTemplate(t),
          ),
        IconButton.outlined(
          tooltip: tr('Als Vorlage speichern'),
          icon: const Icon(Icons.bookmark_add_outlined, size: 20),
          onPressed: _goal.text.trim().isEmpty && _who.text.trim().isEmpty ? null : _saveTemplate,
        ),
      ]),
    );
  }

  /// Nummer groß + QR-Code (tel:) zum Abscannen mit dem Handy – kein iPhone nötig.
  Future<void> _showDialPad(BuildContext context, {bool canWait = false}) async {
    final nr = call.brief.number;
    final wait = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Mit dem Handy wählen')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          QrView('tel:$nr'),
          const SizedBox(height: 12),
          SelectableText(_pretty(nr), style: Theme.of(ctx).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(tr('Mit der Kamera scannen → Anrufen → Lautsprecher an → Handy neben den Mac legen.'),
              textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.bodySmall),
        ]),
        actions: [
          TextButton.icon(
            onPressed: () => Clipboard.setData(ClipboardData(text: nr)),
            icon: const Icon(Icons.copy, size: 18),
            label: Text(tr('Kopieren')),
          ),
          if (canWait) TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Schließen'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, canWait),
              child: Text(canWait ? tr('Gewählt – Junels wartet aufs Abheben') : tr('Fertig'))),
        ],
      ),
    );
    if (wait == true) call.waitForAnswer();
  }

  /// Gewählt, es läutet: Junels hört mit und beginnt von selbst, sobald sich jemand meldet.
  Widget _waiting(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.hearing, size: 44, color: scheme.primary),
        const SizedBox(height: 14),
        Text(tr('Junels wartet aufs Abheben'), style: t.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(tr('Sobald sich jemand meldet, beginnt Junels von selbst. Freizeichen und Ansagen überhört es. Bitte selbst nichts sagen, bis Junels spricht.'),
            style: t.bodyMedium, textAlign: TextAlign.center),
        const SizedBox(height: 18),
        ValueListenableBuilder<double>(
          valueListenable: call.level,
          builder: (_, lv, __) => SizedBox(width: 160, child: LinearProgressIndicator(value: lv.clamp(0, 1))),
        ),
        const SizedBox(height: 10),
        ValueListenableBuilder<String>(
          valueListenable: call.waitNote,
          builder: (_, n, __) => Text(n, style: t.bodyMedium, textAlign: TextAlign.center, maxLines: 5, overflow: TextOverflow.ellipsis),
        ),
        // Läuft ein Band, beginnt Junels nicht von selbst – das steht hier, mit dem Ausweg
        ValueListenableBuilder<bool>(
          valueListenable: call.tape,
          builder: (_, on, __) => !on
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(tr('Meldet sich ein Mensch, beginnt Junels von selbst. Soll Junels trotzdem sprechen (z. B. auf die Mailbox), tippe „Jetzt sprechen“.'),
                      style: t.bodySmall, textAlign: TextAlign.center),
                ),
        ),
        const SizedBox(height: 26),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          RoundAction(icon: Icons.close, label: tr('Abbrechen'), tooltip: tr('Warten abbrechen'), onTap: () => call.cancelWait()),
          const SizedBox(width: 36),
          RoundAction(
            icon: Icons.call,
            label: tr('Jetzt sprechen'),
            tooltip: tr('Abgehoben – Junels spricht'),
            color: AppColors.of(context).mint,
            onTap: () => call.start(),
          ),
        ]),
      ]),
    );
  }

  static String _pretty(String nr) {
    final m = RegExp(r'^\+(\d{2})(\d{3})(\d+)$').firstMatch(nr);
    return m == null ? nr : '+${m.group(1)} ${m.group(2)} ${m.group(3)}';
  }

  Widget _setup(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final ready = _goal.text.trim().isNotEmpty && (_win.text.trim().isNotEmpty || call.brief.flexible);
    final mac = Platform.isMacOS;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _templateRow(context),
        _field(_who, tr('Wen anrufen?'), hint: tr('z. B. Friseur Haarmonie'),
            suffix: DeviceBridge.supported
                ? IconButton(tooltip: tr('Im Adressbuch suchen'), icon: const Icon(Icons.contacts_outlined), onPressed: _findNumber)
                : null),
        _field(_nr, tr('Telefonnummer'), type: TextInputType.phone),
        if (_lookup != null)
          Padding(padding: const EdgeInsets.only(bottom: 12, left: 4), child: Text(_lookup!, style: t.bodySmall)),
        _field(_goal, tr('Worum geht es?'), hint: tr('z. B. Termin zum Haareschneiden, ca. 45 Minuten'), lines: 3),
        _field(_win, call.brief.flexible ? tr('Wunschzeit (optional)') : tr('Wann passt es dir?'),
            hint: tr('z. B. Di oder Do ab 16 Uhr, nicht vor dem 5.12.'), lines: 2),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          value: call.brief.flexible,
          onChanged: (v) => setState(() => call.brief.flexible = v),
          title: Text(tr('Flexibel: andere freie Zeiten annehmen')),
          subtitle: Text(DeviceBridge.supported
              ? tr('Junels schaut in deinen Kalender und nimmt auch Angebote außerhalb der Wunschzeit, wenn du dann frei bist.')
              : tr('Junels nimmt auch Angebote außerhalb der Wunschzeit an.')),
        ),
        _field(_name, tr('In wessen Auftrag? (dein Name)'), hint: tr('z. B. Christoph Huber')),
        _field(_details, tr('Was darf Junels angeben? (optional)'), hint: tr('z. B. Rückrufnummer, Versicherung, Stammkunde'), lines: 2),
        Card(
          color: scheme.secondaryContainer.withValues(alpha: 0.5),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('So geht’s'), style: t.titleSmall),
              const SizedBox(height: 6),
              for (final step in [
                mac
                    ? tr('1. „Mit dem Handy wählen“: QR-Code mit der Handy-Kamera scannen, anrufen, auf Lautsprecher schalten und das Handy neben den Mac legen. Wer ein iPhone hat, kann auch über FaceTime wählen.')
                    : tr('1. Ruf mit einem anderen Telefon an (QR-Code scannen), schalte auf Lautsprecher und leg es neben dieses Gerät.'),
                tr('2. Nach dem Wählen „Automatisch“ antippen: Junels hört mit und beginnt von selbst, sobald sich jemand meldet. Oder selbst „Junels spricht“ drücken, wenn abgehoben wurde.'),
                tr('3. Junels stellt sich als KI-Assistent vor, sagt nur Termine in deinen Zeitfenstern zu und meldet das Ergebnis.'),
                if (!mac) tr('In ein Telefonat auf demselben Handy kann keine App hineinsprechen.'),
              ])
                Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(step, style: t.bodySmall)),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          RoundAction(
            icon: Icons.qr_code_2,
            label: tr('Wählen'),
            tooltip: tr('Mit dem Handy wählen'),
            onTap: _nr.text.trim().isEmpty
                ? null
                : () {
                    _sync();
                    _showDialPad(context, canWait: ready);
                  },
          ),
          // Am Android-Handy selbst zu wählen bringt nichts: in dieses Telefonat kann Junels nicht hineinsprechen
          if (DeviceBridge.supported && mac) ...[
            const SizedBox(width: 28),
            RoundAction(
              icon: Icons.dialpad,
              label: 'FaceTime',
              tooltip: tr('Über iPhone (FaceTime)'),
              onTap: _nr.text.trim().isEmpty
                  ? null
                  : () {
                      _sync();
                      call.dial();
                    },
            ),
          ],
          const SizedBox(width: 28),
          RoundAction(
            icon: Icons.hearing,
            label: tr('Automatisch'),
            tooltip: tr('Gewählt – Junels wartet aufs Abheben und beginnt von selbst'),
            onTap: ready
                ? () {
                    _sync();
                    call.waitForAnswer();
                  }
                : null,
          ),
          const SizedBox(width: 28),
          RoundAction(
            icon: Icons.call,
            label: tr('Junels spricht'),
            tooltip: tr('Abgehoben – Junels spricht'),
            color: AppColors.of(context).mint,
            onTap: ready
                ? () {
                    _sync();
                    call.start();
                  }
                : null,
          ),
        ]),
        const SizedBox(height: 8),
        if (!ready)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tr('Anliegen und Zeitfenster ausfüllen.'), style: t.bodySmall?.copyWith(color: scheme.error))),
      ],
    );
  }

  Widget _live(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(children: [
      ValueListenableBuilder<CallTurn>(
        valueListenable: call.turn,
        builder: (_, turn, __) => Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          color: turn == CallTurn.speaking ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          child: Row(children: [
            Icon(turn == CallTurn.speaking ? Icons.record_voice_over : Icons.hearing, color: scheme.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(turn.label, style: t.titleMedium)),
            if (turn == CallTurn.listening || turn == CallTurn.hearing)
              ValueListenableBuilder<double>(
                valueListenable: call.level,
                builder: (_, lv, __) => SizedBox(width: 60, child: LinearProgressIndicator(value: lv.clamp(0, 1))),
              ),
          ]),
        ),
      ),
      ValueListenableBuilder<String?>(
        valueListenable: call.error,
        builder: (_, e, __) => e == null
            ? const SizedBox.shrink()
            : Padding(padding: const EdgeInsets.all(8), child: Text(e, style: t.bodySmall?.copyWith(color: scheme.error))),
      ),
      // Band oder Ansage ohne Pause: sagen, warum Junels gerade nicht antwortet
      ValueListenableBuilder<bool>(
        valueListenable: call.tape,
        builder: (_, on, __) => !on
            ? const SizedBox.shrink()
            : Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Icon(Icons.voicemail, color: scheme.onTertiaryContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ValueListenableBuilder<String>(
                      valueListenable: call.waitNote,
                      builder: (_, n, __) => Text(n, style: t.bodyMedium?.copyWith(color: scheme.onTertiaryContainer)),
                    ),
                  ),
                ]),
              ),
      ),
      Expanded(
        child: ValueListenableBuilder<List<CallLine>>(
          valueListenable: call.lines,
          builder: (_, lines, __) => ListView(
            reverse: true,
            padding: const EdgeInsets.all(12),
            children: [
              for (final l in lines.reversed)
                Align(
                  alignment: l.agent ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 520),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: l.agent ? scheme.primaryContainer : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(l.text),
                  ),
                ),
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          RoundAction(icon: Icons.pan_tool_outlined, label: tr('Übernehmen'), tooltip: tr('Ich übernehme'), onTap: call.takeOver),
          const SizedBox(width: 36),
          RoundAction(
            icon: Icons.call_end,
            label: tr('Beenden'),
            color: AppColors.of(context).red,
            onTap: () => call.end(reason: tr('Von dir beendet')),
          ),
        ]),
      ),
    ]);
  }

  Widget _ended(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final o = call.outcome;
    final app = AppScope.read(context);
    return ListView(padding: const EdgeInsets.all(16), children: [
      Icon(o?.booked == true ? Icons.event_available : Icons.call_end, size: 48),
      const SizedBox(height: 12),
      Text(
        o?.booked == true ? tr('Termin vereinbart') : (o != null ? tr('Kein Termin') : call.endReason),
        style: t.headlineSmall,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 8),
      if (o != null) Text(o.toString(), textAlign: TextAlign.center),
      const SizedBox(height: 20),
      if (o?.booked == true && DeviceBridge.supported)
        FilledButton.icon(
          onPressed: call.addToCalendar,
          icon: const Icon(Icons.event_available),
          label: Text(tr('In den Kalender')),
        ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () {
          final c = call.savedTo;
          final nav = Navigator.of(context);
          if (c != null) app.selectConversation(c);
          nav.popUntil((r) => r.isFirst);
          app.showChatRequest.value++;
        },
        icon: const Icon(Icons.chat_outlined),
        label: Text(tr('Mitschrift ansehen')),
      ),
    ]);
  }
}

/// Runder Telefon-Knopf mit kurzer Beschriftung darunter (wie in der Telefon-App).
class RoundAction extends StatelessWidget {
  const RoundAction({super.key, required this.icon, required this.label, this.onTap, this.color, this.tooltip});
  final IconData icon;
  final String label;
  final String? tooltip;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final filled = color != null;
    final on = onTap != null;
    final bg = filled ? (on ? color! : color!.withValues(alpha: 0.35)) : c.raised;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Tooltip(
        message: tooltip ?? label,
        child: Material(
          color: bg,
          shape: CircleBorder(side: filled ? BorderSide.none : BorderSide(color: c.borderStrong)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 60,
              height: 60,
              child: Icon(icon, size: 26, color: filled ? Colors.white : (on ? null : c.faint), semanticLabel: tooltip ?? label),
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: on ? null : c.faint)),
    ]);
  }
}
