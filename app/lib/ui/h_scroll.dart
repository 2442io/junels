// Waagrecht scrollbare Zeile, die auch am Mac funktioniert: Mausrad/Trackpad (auch senkrecht) und Ziehen mit der Maus
// scrollen seitlich; dünner Balken zeigt, dass es weitergeht.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

class HScroll extends StatefulWidget {
  const HScroll({super.key, required this.children, this.height, this.padding = EdgeInsets.zero});
  final List<Widget> children;
  final double? height;
  final EdgeInsets padding;

  @override
  State<HScroll> createState() => _HScrollState();
}

class _HScrollState extends State<HScroll> {
  final _c = ScrollController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _wheel(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || !_c.hasClients) return;
    final d = e.scrollDelta.dx.abs() > e.scrollDelta.dy.abs() ? e.scrollDelta.dx : e.scrollDelta.dy;
    if (d == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (_) {
      _c.jumpTo((_c.offset + d).clamp(0.0, _c.position.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) {
    final row = Listener(
      onPointerSignal: _wheel,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus},
          scrollbars: false,
        ),
        child: Scrollbar(
          controller: _c,
          thickness: 3,
          radius: const Radius.circular(2),
          child: SingleChildScrollView(
            controller: _c,
            scrollDirection: Axis.horizontal,
            padding: widget.padding.add(const EdgeInsets.only(bottom: 5)),
            child: Row(children: widget.children),
          ),
        ),
      ),
    );
    return widget.height == null ? row : SizedBox(height: widget.height! + 5, child: row);
  }
}
