// Bedienungshilfe auf Android freischalten: ein Schritt nach dem anderen, mit Bild, was am Gerät zu sehen ist.
// Android verlangt das bei Apps, die nicht aus dem Play Store kommen. Den Menüpunkt zum Freischalten gibt es erst,
// nachdem Belvin einmal angetippt und abgelehnt wurde – daher die feste Reihenfolge.

import 'package:flutter/material.dart';

import '../l10n.dart';
import 'theme.dart';

class UnlockGuide extends StatelessWidget {
  const UnlockGuide({super.key, required this.step, required this.still, required this.onStep, required this.onGo});

  /// 0 = einmal antippen, 1 = freischalten, 2 = einschalten
  final int step;

  /// Zurück aus den Einstellungen, aber noch nicht geschafft
  final bool still;
  final ValueChanged<int> onStep;

  /// Öffnet die Android-Seite zu diesem Schritt
  final void Function(String cmd, String hint) onGo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = AppColors.of(context);
    final (title, text, label, cmd, hint) = switch (step) {
      0 => (
          tr('Tippe einmal auf das graue Belvin'),
          tr('Unter „Installierte Apps“. Android meldet „Zugriff verweigert“. Das ist richtig so: Tippe auf „Schließen“ und komm hierher zurück.'),
          tr('Liste öffnen'),
          'request',
          tr('Installierte Apps → graues „Belvin“ antippen → Schließen → zurück zu Belvin'),
        ),
      1 => (
          tr('Gib Belvin frei'),
          tr('Oben rechts auf die drei Punkte (oder „Mehr“), dann „Eingeschränkte Einstellungen zulassen“ und bestätigen. Danach zurück zu Belvin.'),
          tr('App-Info öffnen'),
          'appinfo',
          tr('⋮ oben rechts → „Eingeschränkte Einstellungen zulassen“ → zurück zu Belvin'),
        ),
      _ => (
          tr('Schalte Belvin ein'),
          tr('Belvin ist jetzt nicht mehr grau. Antippen, Schalter ein, „Zulassen“.'),
          tr('Liste öffnen'),
          'request',
          tr('Installierte Apps → „Belvin“ → Schalter ein → Zulassen'),
        ),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Material(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    button: true,
                    label: '${tr('Schritt')} ${i + 1}',
                    child: InkWell(
                      onTap: () => onStep(i),
                      child: Container(
                        height: 32,
                        alignment: Alignment.center,
                        child: Container(height: 5, decoration: BoxDecoration(color: i <= step ? AppColors.call : scheme.onSurface.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(3))),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 4),
            Text('${tr('Schritt')} ${step + 1} ${tr('von')} 3', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            Text(title, style: const TextStyle(fontSize: 21, height: 1.25, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            ExcludeSemantics(child: _Picture(step)),
            const SizedBox(height: 14),
            Text(text, style: const TextStyle(fontSize: 15.5, height: 1.45)),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.call, foregroundColor: AppColors.onCall, minimumSize: const Size(0, 54), shape: const StadiumBorder()),
              onPressed: () => onGo(cmd, hint),
              child: Text(label, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
      if (still) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          decoration: BoxDecoration(color: c.well, borderRadius: BorderRadius.circular(26)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(step == 1 ? tr('Noch gesperrt') : tr('Noch nicht eingeschaltet'), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
                step == 1
                    ? tr('Fehlt der Menüpunkt? Tippe in der App-Info auf „Stopp erzwingen“, öffne Belvin neu und mach Schritt 1 noch einmal.')
                    : tr('Ist Belvin noch grau, fehlt die Freigabe aus Schritt 2.'),
                style: const TextStyle(fontSize: 15, height: 1.45)),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: scheme.onSurface, minimumSize: const Size(0, 48), padding: EdgeInsets.zero),
              onPressed: () => onStep(step == 1 ? 0 : 1),
              child: Text(step == 1 ? tr('Zurück zu Schritt 1') : tr('Zu Schritt 2'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ],
    ]);
  }
}

/// So sieht es in den Android-Einstellungen aus; die Stelle zum Tippen ist umrandet.
class _Picture extends StatelessWidget {
  const _Picture(this.step);
  final int step;

  static const _bg = Color(0xFF14161B), _card = Color(0xFF25282F), _ink = Color(0xFFF2F4F8);

  @override
  Widget build(BuildContext context) {
    Widget mark(Widget child, {double radius = 14}) => Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius), border: Border.all(color: AppColors.call, width: 2.5)),
          child: child,
        );
    Widget row(String t, {bool grey = false, Widget? end}) => Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Expanded(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, color: grey ? const Color(0xFF8B909B) : _ink))),
            if (end != null) end,
          ]),
        );
    // die anderen Apps nur als Striche: um sie geht es nicht
    Widget other(double w) => Container(
        height: 30,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Container(width: w, height: 8, decoration: BoxDecoration(color: const Color(0xFF454A55), borderRadius: BorderRadius.circular(4))));
    Widget head(String t, {Widget? end}) => SizedBox(
          height: 40,
          child: Row(children: [
            const Icon(Icons.chevron_left, size: 20, color: _ink),
            const SizedBox(width: 6),
            Expanded(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: _ink))),
            if (end != null) end,
          ]),
        );
    Widget card(List<Widget> c) => Container(
        padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(18)), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: c));
    final toggle = Container(
      width: 40,
      height: 23,
      padding: const EdgeInsets.all(3),
      alignment: Alignment.centerRight,
      decoration: BoxDecoration(color: AppColors.call, borderRadius: BorderRadius.circular(12)),
      child: Container(width: 17, height: 17, decoration: const BoxDecoration(color: AppColors.onCall, shape: BoxShape.circle)),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
      decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (step == 1) ...[
          head(tr('App-Info'), end: mark(const Padding(padding: EdgeInsets.all(5), child: Icon(Icons.more_vert, size: 20, color: _ink)), radius: 18)),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: mark(Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(12)),
              child: Text(tr('Eingeschränkte Einstellungen zulassen'), style: const TextStyle(fontSize: 14.5, color: _ink)),
            )),
          ),
          const SizedBox(height: 10),
          card([row('Belvin'), other(120)]),
        ] else ...[
          head(tr('Installierte Apps')),
          card([other(90), mark(row('Belvin', grey: step == 0, end: step == 2 ? toggle : null)), other(130)]),
        ],
      ]),
    );
  }
}
