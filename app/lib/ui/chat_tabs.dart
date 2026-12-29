// Reiter über dem Chat (Begleiter, Mac und Handy): „Dashboard“ und die letzten Sachen als ruhige Pillen,
// darunter die Ordner-Leiste – beides immer erreichbar.

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'h_scroll.dart';
import 'mac_sidebar.dart';
import 'theme.dart';
import 'today_view.dart' show FolderBar;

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
    final cur = app.current;
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final home = app.atDashboard;
    if (cur != null && !home) ChatTabs.hidden.remove(cur.id);
    final list = [
      for (final x in app.conversations)
        if (x.id != AppController.feedId && !AppController.isRoutineChat(x) && x.entries.isNotEmpty && !ChatTabs.hidden.contains(x.id)) x
    ]..sort((a, b) => a.pinned == b.pinned ? b.updated.compareTo(a.updated) : (a.pinned ? -1 : 1));
    var tabs = list.take(10).toList();
    // ein neuer, leerer Chat steht vorne; sonst kommt der offene dazu, falls er fehlt
    if (cur != null && !home && !tabs.contains(cur)) tabs = cur.entries.isEmpty ? [cur, ...tabs.take(9)] : [...tabs.take(9), cur];

    Color? dot(Conversation x) => switch (app.hintFor(x)) {
          ChatHint.error => c.red,
          ChatHint.action || ChatHint.question => c.amber,
          ChatHint.answer => c.violet,
          ChatHint.running || ChatHint.queued => c.mint,
          _ => null,
        };

    return Container(
      decoration: BoxDecoration(border: AppColors.isSoft(context) ? null : Border(bottom: BorderSide(color: c.border.withValues(alpha: 0.6)))),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 0),
          child: Row(children: [
            _TabPill(
              on: home,
              icon: Icons.space_dashboard_outlined,
              label: narrow && !home ? null : tr('Dashboard'),
              tooltip: tr('Dashboard'),
              onTap: () {
                MacSidebar.active.value = null;
                app.goHome();
              },
            ),
            if (AppColors.isSoft(context)) const SizedBox(width: 4) else Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 6), color: c.border),
            Expanded(
              child: HScroll(children: [
                for (final x in tabs)
                  _TabPill(
                    on: !home && cur?.id == x.id,
                    icon: x.pinned ? Icons.push_pin_outlined : null,
                    label: app.isLocked(x) ? tr('Privater Chat') : tr(x.title),
                    maxWidth: narrow ? 150 : 210,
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
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(backgroundColor: c.mint.withValues(alpha: 0.14)),
              icon: Icon(Icons.add, size: 20, color: c.mint),
              onPressed: app.newConversation,
            ),
          ]),
        ),
        // Ordner direkt darunter – von jedem Reiter aus erreichbar
        FolderBar(home: home),
      ]),
    );
  }
}

/// Ein Reiter als ruhige Pille: aktiv erhaben (Fläche + leichter Schatten), sonst nur Text; ✕ beim Darüberfahren.
class _TabPill extends StatefulWidget {
  const _TabPill({required this.on, required this.onTap, this.label, this.icon, this.tooltip, this.mark, this.onClose, this.maxWidth = 210});
  final bool on;
  final String? label;
  final IconData? icon;
  final String? tooltip;
  final Color? mark;
  final VoidCallback onTap;
  final VoidCallback? onClose;
  final double maxWidth;

  @override
  State<_TabPill> createState() => _TabPillState();
}

class _TabPillState extends State<_TabPill> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final on = widget.on;
    final fg = on ? scheme.onSurface : c.muted;
    // am Handy (ohne Maus) steht das ✕ nur beim aktiven Reiter
    final showClose = widget.onClose != null && (on || _hover);
    final pill = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onTertiaryTapUp: widget.onClose == null ? null : (_) => widget.onClose!(), // mittlere Maustaste schließt
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          height: 34,
          constraints: BoxConstraints(maxWidth: widget.maxWidth),
          padding: EdgeInsets.only(left: 12, right: widget.onClose == null ? 12 : 4),
          decoration: BoxDecoration(
            color: on ? scheme.surface : (_hover ? scheme.surface.withValues(alpha: 0.45) : Colors.transparent),
            borderRadius: BorderRadius.circular(AppColors.isSoft(context) ? 17 : 11),
            border: Border.all(color: on ? c.border : Colors.transparent),
            boxShadow: on && !AppColors.isSoft(context) ? [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 10, offset: const Offset(0, 3))] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (widget.icon != null) Icon(widget.icon, size: 16, color: on ? c.mint : c.muted),
            if (widget.icon != null && widget.label != null) const SizedBox(width: 7),
            if (widget.label != null)
              Flexible(
                child: Text(widget.label!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: fg, letterSpacing: -0.1)),
              ),
            if (widget.mark != null) ...[
              const SizedBox(width: 7),
              Container(width: 7, height: 7, decoration: BoxDecoration(color: widget.mark, shape: BoxShape.circle)),
            ],
            if (widget.onClose != null)
              SizedBox(
                width: 26,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 120),
                  opacity: showClose ? 1 : 0,
                  child: IconButton(
                    tooltip: tr('Reiter schließen'),
                    padding: EdgeInsets.zero,
                    iconSize: 14,
                    onPressed: showClose ? widget.onClose : null,
                    icon: Icon(Icons.close, color: c.muted),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: widget.tooltip == null ? pill : Tooltip(message: widget.tooltip!, waitDuration: const Duration(milliseconds: 500), child: pill),
    );
  }
}
