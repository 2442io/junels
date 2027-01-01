// Agent oder Skill? Überall dasselbe Zeichen: Agent = gelber Kreis mit Figur (arbeitet selbst),
// Skill = violettes Quadrat mit Puzzleteil (Anleitung, die jemand benutzt). Form, Farbe und Symbol unterscheiden sich.

import 'package:flutter/material.dart';

import '../l10n.dart';
import 'theme.dart';

const _agentColor = Color(0xFFF3D491), _skillColor = Color(0xFFDCCFFB), _ink = Color(0xFF1B2230);

class KindMark extends StatelessWidget {
  const KindMark.agent({super.key, this.size = 28}) : agent = true;
  const KindMark.skill({super.key, this.size = 28}) : agent = false;
  const KindMark({super.key, required this.agent, this.size = 28});
  final bool agent;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: agent ? tr('Agent') : tr('Skill'),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: agent ? _agentColor : _skillColor, borderRadius: BorderRadius.circular(agent ? size / 2 : size * 0.28)),
          child: Icon(agent ? Icons.smart_toy_outlined : Icons.extension_outlined, size: size * 0.62, color: _ink),
        ),
      );
}

/// Zeichen mit Wort, für Listenzeilen: „(○) Agent“ bzw. „[▢] Skill der Leitung“
class KindTag extends StatelessWidget {
  const KindTag({super.key, required this.agent, this.text});
  final bool agent;
  final String? text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(3, 3, 10, 3),
        decoration: BoxDecoration(color: (agent ? _agentColor : _skillColor).withValues(alpha: 0.18), borderRadius: BorderRadius.circular(agent ? 14 : 8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          KindMark(agent: agent, size: 20),
          const SizedBox(width: 7),
          Flexible(child: Text(text ?? (agent ? tr('Agent') : tr('Skill')), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w600))),
        ]),
      );
}

/// Überschrift in einer Auswahl: sagt, was hier zu wählen ist
PopupMenuItem<String> kindHeader(BuildContext context, {required bool agent, required String title, required String sub}) => PopupMenuItem<String>(
      enabled: false,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(children: [
        KindMark(agent: agent, size: 32),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface)),
            Text(sub, style: TextStyle(fontSize: 13.5, height: 1.35, fontWeight: FontWeight.w400, color: AppColors.of(context).muted)),
          ]),
        ),
      ]),
    );

/// Ein Agent oder Skill zur Auswahl
PopupMenuItem<String> kindItem({required String value, required String name, required bool agent, bool checked = false}) => PopupMenuItem<String>(
      value: value,
      child: Row(children: [
        KindMark(agent: agent, size: 26),
        const SizedBox(width: 12),
        Expanded(child: Text(name, style: TextStyle(fontWeight: checked ? FontWeight.w700 : FontWeight.w500))),
        if (checked) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.check, size: 20)),
      ]),
    );
