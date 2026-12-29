// Glocke oben in der Kopfzeile (Design „Begleiter“): in der Farbe der Figur – rot = etwas ging schief,
// gelb = wartet auf dich, violett = Neues/Ergebnisse – mit der Zahl. Führt zu den Benachrichtigungen,
// wo auch die Ergebnisse stehen.

import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../l10n.dart';
import 'junels_figure.dart';
import 'nav.dart';
import 'theme.dart';

class JunelsBell extends StatelessWidget {
  const JunelsBell({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app.notifier,
      builder: (context, _) {
        final c = AppColors.of(context);
        final mood = moodOf(app);
        final n = app.bellCount;
        final active = n > 0 || mood == JunelsMood.warn || mood == JunelsMood.ask || mood == JunelsMood.info;
        final color = active ? JunelsFigure.colorOf(mood == JunelsMood.idle || mood == JunelsMood.done ? JunelsMood.info : mood, c) : Theme.of(context).colorScheme.onSurface;
        final tip = [
          if (app.todoCount > 0) '${app.todoCount} ${tr('warten auf dich')}',
          if (app.feedUnread > 0) '${app.feedUnread} ${tr('neue Ergebnisse')}',
          if (app.updateId != null) tr('Update verfügbar'),
        ].join(' · ');
        return IconButton(
          tooltip: tip.isEmpty ? tr('Benachrichtigungen') : tip,
          onPressed: () => openBell(context, app),
          icon: Badge(
            isLabelVisible: n > 0,
            backgroundColor: color,
            textColor: const Color(0xFF16261F),
            label: Text(n > 99 ? '99+' : '$n'),
            child: Icon(active ? Icons.notifications_active : Icons.notifications_none, color: color),
          ),
        );
      },
    );
  }
}

void openBell(BuildContext context, AppController app) => openSection(context, AppSection.inbox);
