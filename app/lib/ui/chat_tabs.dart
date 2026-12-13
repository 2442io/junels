// Mac (breit): Reiter über dem Chat – „Übersicht“ und die letzten Sachen nebeneinander, wie im Browser.
// Ein Klick wechselt, ✕ blendet den Reiter aus (der Chat bleibt erhalten), + beginnt eine neue Sache.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'h_scroll.dart';
import 'mac_sidebar.dart';
import 'theme.dart';

class ChatTabs extends StatefulWidget {
  const ChatTabs({super.key});

  /// Ausgeblendete Reiter (bis zum nächsten Öffnen der Sache)
  static final hidden = <String>{};

  @override
  State<ChatTabs> createState() => _ChatTabsState();
}

class _ChatTabsState extends State<ChatTabs> {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final cur = app.current;
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final home = cur == null || (cur.entries.isEmpty && !cur.private);
    if (cur != null && !home) ChatTabs.hidden.remove(cur.id);
    final list = [
      for (final x in app.conversations)
        if (x.id != AppController.feedId && !AppController.isRoutineChat(x) && x.entries.isNotEmpty && !ChatTabs.hidden.contains(x.id)) x
    ]..sort((a, b) => a.pinned == b.pinned ? b.updated.compareTo(a.updated) : (a.pinned ? -1 : 1));
    var tabs = list.take(10).toList();
    if (cur != null && !home && !tabs.contains(cur)) tabs = [...tabs.take(9), cur];

    Color? dot(Conversation x) => switch (app.hintFor(x)) {
          ChatHint.error => c.red,
          ChatHint.action || ChatHint.question => c.amber,
          ChatHint.answer => c.violet,
          ChatHint.running || ChatHint.queued => c.mint,
          _ => null,
        };

    Widget tab({required bool on, required Widget icon, required String label, required VoidCallback onTap, VoidCallback? onClose, Color? mark}) => Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Material(
            color: on ? scheme.surface : Colors.transparent,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            child: InkWell(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
              onTap: onTap,
              child: Container(
                constraints: BoxConstraints(maxWidth: narrow ? 160 : 220, minWidth: narrow ? 70 : 90),
                height: 40,
                padding: const EdgeInsets.only(left: 12, right: 4),
                decoration: BoxDecoration(border: on ? Border(top: BorderSide(color: c.mint, width: 2)) : null),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  icon,
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: on ? scheme.onSurface : c.muted)),
                  ),
                  if (mark != null) ...[
                    const SizedBox(width: 6),
                    Container(width: 7, height: 7, decoration: BoxDecoration(color: mark, shape: BoxShape.circle)),
                  ],
                  if (onClose != null)
                    IconButton(
                      tooltip: tr('Reiter schließen'),
                      visualDensity: VisualDensity.compact,
                      iconSize: 15,
                      icon: Icon(Icons.close, color: c.faint),
                      onPressed: onClose,
                    )
                  else
                    const SizedBox(width: 8),
                ]),
              ),
            ),
          ),
        );

    return Container(
      height: 49,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Row(children: [
        tab(
          on: home,
          icon: Icon(Icons.dashboard_outlined, size: 17, color: home ? c.mint : c.muted),
          label: tr('Übersicht'),
          onTap: () {
            MacSidebar.active.value = null;
            app.goHome();
          },
        ),
        Expanded(
          child: HScroll(children: [
              for (final x in tabs)
                tab(
                  on: !home && cur?.id == x.id,
                  icon: Icon(x.pinned ? Icons.push_pin_outlined : Icons.chat_bubble_outline, size: 16, color: c.muted),
                  label: app.isLocked(x) ? tr('Privater Chat') : tr(x.title),
                  mark: dot(x),
                  onTap: () => app.selectConversation(x),
                  onClose: () => setState(() {
                    ChatTabs.hidden.add(x.id);
                    if (cur?.id == x.id) app.goHome();
                  }),
                ),
            ]),
        ),
        IconButton(
          tooltip: tr('Neue Sache'),
          icon: Icon(Icons.add, color: c.mint),
          onPressed: () {
            app.newConversation();
          },
        ),
      ]),
    );
  }
}
