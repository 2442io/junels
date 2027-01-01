// Die gelbe Karte „das wartet auf dich“: dieselbe im Schnellmenü und als Hinweis auf eine neue Version.

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import 'nav.dart';
import 'quick_sheet.dart' show NextThing, snoozeChoices;
import 'theme.dart';
import 'top_notice.dart';
import 'update_page.dart' show openUpdates;

const _ink = AppColors.onCall;

/// Eine Sache mit einem Knopf und „Später“. „Später“ fragt, wann sie wiederkommen soll.
class NextCard extends StatelessWidget {
  const NextCard({
    super.key,
    required this.thing,
    required this.asking,
    required this.onAction,
    required this.onLater,
    required this.onBack,
    required this.onSnooze,
    this.count = 1,
    this.onSkip,
    this.onDrop,
  });
  final NextThing thing;

  /// Wie viele Sachen insgesamt warten („noch 5“)
  final int count;

  /// Gerade wird gefragt, wann es wiederkommen soll
  final bool asking;
  final VoidCallback onAction, onLater, onBack;
  final void Function(Duration d) onSnooze;
  final VoidCallback? onSkip, onDrop;

  static final _soft = FilledButton.styleFrom(
      backgroundColor: _ink.withValues(alpha: 0.12), foregroundColor: _ink, elevation: 0, padding: EdgeInsets.zero, minimumSize: const Size(0, 48), shape: const StadiumBorder());
  static final _text = TextButton.styleFrom(foregroundColor: _ink, minimumSize: const Size(0, 44));

  @override
  Widget build(BuildContext context) {
    final t = thing;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 18, 16),
      decoration: BoxDecoration(color: AppColors.call, borderRadius: BorderRadius.circular(28)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(child: Text(t.kind, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _ink))),
          if (count > 1)
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text('${tr('noch')} $count', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _ink)),
            ),
        ]),
        const SizedBox(height: 4),
        Text(t.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, height: 1.3, fontWeight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 14),
        if (asking) ...[
          Text(tr('Wann soll ich dich erinnern?'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _ink)),
          const SizedBox(height: 10),
          for (var row = 0; row < 2; row++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                for (var k = 0; k < 3; k++) ...[
                  if (k > 0) const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: _soft,
                      onPressed: () => onSnooze(snoozeChoices[row * 3 + k].$2),
                      child: Text(tr(snoozeChoices[row * 3 + k].$1), maxLines: 1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ]),
            ),
          Row(children: [
            TextButton(style: _text, onPressed: onBack, child: Text(tr('Zurück'))),
            const Spacer(),
            if (count > 1 && onSkip != null) TextButton(style: _text, onPressed: onSkip, child: Text(tr('Nur überspringen'))),
          ]),
        ] else
          Row(children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48), shape: const StadiumBorder()),
                onPressed: onAction,
                child: Text(t.action, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: _ink.withValues(alpha: 0.12), foregroundColor: _ink, elevation: 0, minimumSize: const Size(92, 48), shape: const StadiumBorder()),
              onPressed: onLater,
              child: Text(tr('Später'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ]),
        if (!asking && t.drop != null && onDrop != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(foregroundColor: _ink, minimumSize: const Size(0, 44), padding: const EdgeInsets.only(right: 12)),
              onPressed: onDrop,
              child: Text(t.drop!.$1, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            ),
          ),
      ]),
    );
  }
}

/// Die Sache „neue Version“ – überall gleich benannt. null = nichts da.
NextThing? updateThing(AppController app) {
  final info = app.updates.available.value;
  return info == null ? null : NextThing(app.updateId!, tr('Update verfügbar'), 'Belvin ${info.version}', tr('Zum Update'), open: openUpdates);
}

/// Neue Version oben melden, als dieselbe gelbe Karte wie im Schnellmenü. Auf „Später“ gestellt: keine Meldung.
void showUpdateNotice(AppController app) {
  final t = updateThing(app);
  if (t == null || app.thingSnoozed(t.id)) return;
  TopNotice.card(_UpdateNotice(app: app, thing: t));
}

class _UpdateNotice extends StatefulWidget {
  const _UpdateNotice({required this.app, required this.thing});
  final AppController app;
  final NextThing thing;
  @override
  State<_UpdateNotice> createState() => _UpdateNoticeState();
}

class _UpdateNoticeState extends State<_UpdateNotice> {
  bool _asking = false;

  @override
  Widget build(BuildContext context) => NextCard(
        thing: widget.thing,
        asking: _asking,
        onAction: () {
          TopNotice.hide();
          final ctx = ShellControls.navigatorKey.currentState?.overlay?.context;
          if (ctx != null) openUpdates(ctx);
        },
        onLater: () {
          TopNotice.hold(); // nicht mitten in der Auswahl verschwinden
          setState(() => _asking = true);
        },
        onBack: () => setState(() => _asking = false),
        onSnooze: (d) {
          TopNotice.hide();
          widget.app.snoozeThing(widget.thing.id, widget.thing.kind, widget.thing.title, d);
        },
      );
}
