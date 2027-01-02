// Vollbild-Gesprächsmodus: sprechen wie mit einem Menschen.

import 'settings_page.dart' show VoicePicker;
import '../state/skills.dart' show Skill;
import 'dart:io' show Platform;
import 'dart:math' as math;

import '../state/native_files.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, HapticFeedback;

import 'nav.dart' show ShellControls;
import 'junels_figure.dart';
import 'floating_junels.dart' show immersiveLeading, immersiveLeadingWidth;
import 'theme.dart';

import '../state/app_controller.dart' show AppController, NetworkChoice;
import '../state/app_scope.dart';
import '../state/conversation_mode.dart';
import '../state/duplex_voice.dart';
import 'internet_menu.dart';
import 'call_page.dart';
import 'system_check.dart';
import '../l10n.dart';
import 'model_assign_page.dart';
import 'standup_page.dart';
import 'ask_delete.dart';

/// [inChat]: im offenen Chat als Gespräch weitermachen (Wechsel Text → Sprache)
Future<void> openConversation(BuildContext context, {bool inChat = false}) async {
  final app = AppScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  if (app.sttModelPath == null) {
    messenger.showSnackBar(SnackBar(
      content: Text(tr('Für den Gesprächsmodus zuerst ein Whisper-Modell laden.')),
      action: SnackBarAction(label: tr('Systemcheck'), onPressed: () => openSystemCheck(context)),
    ));
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => ConversationPage(inChat: inChat),
  ));
}

class ConversationPage extends StatefulWidget {
  const ConversationPage({super.key, this.inChat = false, this.preview = false});
  final bool inChat;

  /// Nur anzeigen, ohne Mikrofon (für Bilder und Tests).
  final bool preview;

  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  late final ConversationMode conv = AppScope.read(context).conversation;
  String? _startError;

  @override
  void initState() {
    super.initState();
    ShellControls.immersive.value++;
    conv.turns.addListener(_onTurns);
    _standup.value = null;
    _standup.addListener(_onStandup);
    if (widget.preview) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await conv.start(inChat: widget.inChat);
      } catch (e) {
        if (mounted) setState(() => _startError = e.toString());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) => ShellControls.immersive.value = (ShellControls.immersive.value - 1).clamp(0, 9));
    conv.turns.removeListener(_onTurns);
    _standup.removeListener(_onStandup);
    _scroll.dispose();
    conv.stop();
    super.dispose();
  }

  late final _standup = AppScope.read(context).standupRequest;

  /// Du hast „Starte das Standup“ gesagt: hier aufhören, dort weiter
  Future<void> _onStandup() async {
    final w = _standup.value;
    if (w == null) return;
    _standup.value = null;
    final nav = Navigator.of(context);
    await conv.stop();
    if (mounted) await nav.pushReplacement(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => StandupPage(teamId: w.$1, topic: w.$2)));
  }

  Future<void> _toText() async {
    final app = AppScope.read(context);
    final nav = Navigator.of(context);
    final c = await conv.toText();
    await conv.stop();
    if (c != null) app.selectConversation(c);
    nav.popUntil((r) => r.isFirst);
    app.showChatRequest.value++;
  }

  // ---- Verlauf: mitscrollen, solange du unten bist; liest du weiter oben, bleibt die Stelle stehen
  final _scroll = ScrollController();
  bool _atEnd = true;
  bool _detailsOpen = false;

  void _onTurns() {
    if (!_atEnd) {
      setState(() {}); // Knopf „Zum Ende“ zeigen
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  bool _onScroll(ScrollNotification n) {
    final end = n.metrics.pixels >= n.metrics.maxScrollExtent - 48;
    if (end != _atEnd) setState(() => _atEnd = end);
    return false;
  }

  void _toEnd() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
  }

  /// Tipp auf die Figur oder „Unterbrechen“ – mit fühlbarer Rückmeldung, auch wenn es nichts zu unterbrechen gab.
  void _interrupt() {
    if (conv.interrupt()) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final soft = AppColors.isSoft(context);
    final voiceName = app.talkVoicePath == null
        ? (app.voiceTooSlow ? tr('Gerät (schneller)') : tr('System'))
        : (app.settings.ttsVoiceId ?? '').startsWith('pocket')
            ? (app.voiceTooSlow ? 'Piper' : 'Pocket')
            : (app.settings.ttsVoiceId ?? '').startsWith('kokoro')
                ? 'Kokoro'
                : 'Piper';
    return Scaffold(
      backgroundColor: soft ? AppColors.of(context).well : scheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leadingWidth: immersiveLeadingWidth(context),
        leading: immersiveLeading(context),
        title: Text(tr('Gespräch')),
        actions: [
          // Wechsel Gespräch → Text: im selben Chat schriftlich weiter
          narrow
              ? IconButton(tooltip: tr('Als Text weiter'), onPressed: _toText, icon: const Icon(Icons.keyboard_outlined))
              : TextButton.icon(onPressed: _toText, icon: const Icon(Icons.keyboard_outlined, size: 18), label: Text(tr('Als Text weiter'))),
          // KI-Modus (Gerät, Cloud, Hybrid …) und Internet auch im Gespräch umschaltbar
          AiModeMenu(compact: narrow, target: app.conversation.target),
          if (soft) const SizedBox(width: 6),
          const InternetMenu(compact: true),
          // Seltenes in ein Menü statt in die Leiste
          PopupMenuButton<String>(
            tooltip: tr('Mehr'),
            icon: const Icon(Icons.more_vert),
            onSelected: (v) async {
              if (v == 'settings') {
                _showVoiceSettings(context);
              } else if (v == 'call') {
                await conv.stop();
                if (context.mounted) await openCallAssistant(context);
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'settings',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.tune),
                  title: Text(tr('Gesprächs-Einstellungen')),
                  subtitle: Text('${tr('Stimme')}: $voiceName'),
                ),
              ),
              PopupMenuItem(
                value: 'call',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.phone_forwarded_outlined),
                  title: Text(tr('Anruf-Assistent')),
                  subtitle: Text(tr('Belvin telefoniert für dich')),
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: _startError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: _Notice(kind: _NoticeKind.warn, icon: Icons.error_outline, title: tr('Gespräch konnte nicht starten'), text: _startError!),
                ),
              )
            : ValueListenableBuilder<ConvState>(
                valueListenable: conv.state,
                builder: (context, st, _) => ValueListenableBuilder<List<VoiceTurn>>(
                  valueListenable: conv.turns,
                  builder: (context, turns, _) {
                    final empty = turns.isEmpty;
                    void tapFigure() {
                      if (st == ConvState.hearing || st == ConvState.listening) {
                        conv.finishSpeaking();
                      } else {
                        _interrupt();
                      }
                    }

                    return Center(child: ConstrainedBox(constraints: Ui.fill, child: Column(children: [
                      // 1 – Status: wer gerade dran ist. Ohne Verlauf groß, danach kompakt oben.
                      // Handy: Das Gesagte steht oben, Belvin und die Knöpfe unten beim Daumen.
                      if (!soft) _StatusHeader(state: st, conv: conv, large: empty, onTapFigure: tapFigure),
                      // 2 – Dialog zum Nachlesen und Scrollen
                      Expanded(
                        child: empty
                            ? _EmptyDialog(conv: conv)
                            : Stack(children: [
                                NotificationListener<ScrollNotification>(
                                  onNotification: _onScroll,
                                  child: _Dialog(conv: conv, turns: turns, state: st, controller: _scroll),
                                ),
                                if (!_atEnd)
                                  Positioned(
                                    right: 16,
                                    bottom: 8,
                                    child: FloatingActionButton.small(
                                      heroTag: 'conv-end',
                                      tooltip: tr('Zum Ende'),
                                      onPressed: _toEnd,
                                      child: const Icon(Icons.arrow_downward),
                                    ),
                                  ),
                              ]),
                      ),
                      // 3 – Information: Technik-Details, zugeklappt
                      _InfoStrip(conv: conv, open: _detailsOpen, onToggle: () => setState(() => _detailsOpen = !_detailsOpen)),
                      // 4 – Was dich zum Handeln einlädt: Rückfragen, Fehler, Vorschläge
                      _ActionArea(conv: conv, state: st),
                      // 5 – Steuerung
                      if (soft)
                        _VoiceStage(
                          conv: conv,
                          state: st,
                          onTapFigure: tapFigure,
                          onSkill: () => _pickSkill(context, conv),
                          onInterrupt: _interrupt,
                        )
                      else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _RoundButton(icon: Icons.auto_awesome, label: tr('Skill'), onTap: () => _pickSkill(context, conv)),
                            ValueListenableBuilder<bool>(
                              valueListenable: conv.muted,
                              builder: (context, m, _) => _RoundButton(
                                icon: m ? Icons.mic_off : Icons.mic,
                                label: m ? tr('Stumm') : tr('Mikrofon'),
                                onTap: conv.toggleMute,
                                active: !m,
                              ),
                            ),
                            // Nur aktiv, wenn es etwas zu unterbrechen gibt (spricht, denkt, erkennt, Ton läuft nach)
                            ValueListenableBuilder<bool>(
                              valueListenable: app.voice.output.speaking,
                              builder: (context, speaking, _) => _RoundButton(
                                icon: Icons.pan_tool_outlined,
                                label: tr('Unterbrechen'),
                                onTap: conv.canInterrupt ? _interrupt : null,
                              ),
                            ),
                            _RoundButton(
                              icon: Icons.call_end,
                              label: tr('Beenden'),
                              color: scheme.error,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                    ])));
                  },
                ),
              ),
      ),
    );
  }
}

/// Oben: Figur (antippen = fertig / unterbrechen), Zustand in einem Wort und der eine passende Hinweis.
class _StatusHeader extends StatelessWidget {
  const _StatusHeader({required this.state, required this.conv, required this.large, required this.onTapFigure});
  final ConvState state;
  final ConversationMode conv;
  final bool large;
  final VoidCallback onTapFigure;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final st = state;
    final figure = GestureDetector(
      onTap: onTapFigure,
      child: ValueListenableBuilder<double>(
        valueListenable: conv.level,
        builder: (context, lvl, _) => app.settings.uiStyle == 'begleiter' ? _FigureOrb(state: st, level: lvl) : _Orb(state: st, level: lvl),
      ),
    );
    final status = _StatusText(conv: conv, state: st, center: large);
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: large
          ? Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(height: 240, child: FittedBox(fit: BoxFit.scaleDown, child: figure)),
                const SizedBox(height: 8),
                status,
              ]),
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(children: [
                SizedBox(width: 76, height: 76, child: FittedBox(fit: BoxFit.contain, child: figure)),
                const SizedBox(width: 12),
                Expanded(child: status),
              ]),
            ),
    );
  }
}

/// Zustand in einem Wort und der eine passende Hinweis dazu.
class _StatusText extends StatelessWidget {
  const _StatusText({required this.conv, required this.state, required this.center});
  final ConversationMode conv;
  final ConvState state;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final st = state;
    final hint = ValueListenableBuilder<bool>(
      valueListenable: conv.needsName,
      builder: (context, need, _) {
        final String? h = switch (st) {
          ConvState.listening when need => 'Sag „${conv.agentName}, …“ oder tipp auf die Figur',
          ConvState.listening => conv.manualEnd.value ? tr('Sprich, dann auf „Fertig – antworten“ tippen') : null,
          ConvState.hearing => tr('Tipp auf die Figur, wenn du fertig bist'),
          ConvState.speaking => app.settings.voiceWakeWord
              ? 'Unterbrechen: „${conv.agentName}“ sagen oder Figur tippen'
              : app.settings.voiceBargeIn
                  ? tr('Unterbrechen: einfach reinreden oder Figur tippen')
                  : tr('Unterbrechen: Figur tippen'),
          ConvState.thinking || ConvState.transcribing => tr('Unterbrechen: Figur tippen'),
          ConvState.off => null,
        };
        return h == null
            ? const SizedBox.shrink()
            : Text(h, textAlign: center ? TextAlign.center : TextAlign.start, style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant));
      },
    );
    // Stimme erkannt? – gehört zum Zustand, nicht zu den Technik-Details
    final voiced = ValueListenableBuilder<bool>(
      valueListenable: conv.voiced,
      builder: (context, v, _) => Tooltip(
        message: v ? tr('Stimme erkannt') : tr('keine Stimme'),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: v ? Colors.green : scheme.outlineVariant),
        ),
      ),
    );
    final label = Row(mainAxisSize: MainAxisSize.min, children: [
      voiced,
      const SizedBox(width: 8),
      // Während „Okay, Moment.“ läuft, denkt Belvin noch – dann nicht „Ich spreche …“ zeigen
      Flexible(
        child: ValueListenableBuilder<bool>(
          valueListenable: conv.waiting,
          builder: (context, w, _) => Text(w && st == ConvState.speaking ? ConvState.thinking.label : st.label, style: t.titleMedium),
        ),
      ),
    ]);
    return Column(
      crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [label, SizedBox(height: center ? 4 : 2), hint],
    );
  }
}

/// Noch nichts gesagt: kurz erklären, was geht.
class _EmptyDialog extends StatelessWidget {
  const _EmptyDialog({required this.conv});
  final ConversationMode conv;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return ValueListenableBuilder<String>(
      valueListenable: conv.userText,
      builder: (context, u, _) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              u.isEmpty ? tr('Sag einfach etwas …') : '„$u“',
              textAlign: TextAlign.center,
              style: t.titleMedium?.copyWith(color: u.isEmpty ? scheme.onSurfaceVariant : scheme.onSurface),
            ),
            const SizedBox(height: 10),
            Text(
              tr('Skills per Stimme: „Skill Preis-Scout, RTX 4070“ – oder unten wählen.'),
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Der Dialog wie im Chat: deine Sätze rechts, Belvin links – nachlesen, scrollen, markieren.
class _Dialog extends StatelessWidget {
  const _Dialog({required this.conv, required this.turns, required this.state, required this.controller});
  final ConversationMode conv;
  final List<VoiceTurn> turns;
  final ConvState state;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final lastAgent = turns.lastIndexWhere((x) => !x.user && !x.earlier);
    final firstNew = turns.indexWhere((x) => !x.earlier);
    final files = conv.lastFiles;
    final links = conv.lastLinks.take(3).toList();
    return ValueListenableBuilder<String>(
      valueListenable: conv.userText,
      builder: (context, live, _) {
        // Was du gerade sagst (Live-Mitschrift), bevor es als Frage im Verlauf steht
        final lastUser = turns.lastWhere((x) => x.user, orElse: () => const VoiceTurn(user: true, text: ''));
        final showLive = (state == ConvState.hearing || state == ConvState.transcribing || state == ConvState.listening) &&
            live.trim().isNotEmpty &&
            live != lastUser.text;
        return ListView(
          controller: controller,
          padding: Ui.page(context, 4, 16),
          children: [
            for (var i = 0; i < turns.length; i++) ...[
              if (i == firstNew && firstNew > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(tr('Gespräch'), style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                    ),
                    const Expanded(child: Divider()),
                  ]),
                ),
              _Bubble(turn: turns[i]),
              if (i == lastAgent) ...[
                if (files.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 4),
                    child: Wrap(spacing: 8, runSpacing: 4, children: [
                      for (final f in files)
                        ActionChip(
                          avatar: const Icon(Icons.insert_drive_file_outlined, size: 18),
                          label: Text(f.split(Platform.pathSeparator).last, overflow: TextOverflow.ellipsis),
                          onPressed: () => NativeFiles.open(f),
                        ),
                    ]),
                  ),
                for (final (label, url) in links) VoiceLinkRow(label: label, url: url),
                const Align(alignment: Alignment.centerLeft, child: AiNotice(compact: true)),
              ],
            ],
            if (showLive) _Bubble(turn: VoiceTurn(user: true, text: live), live: true),
            // Ladeanzeige in JEDER Runde: solange die Antwort fehlt – auch wenn schon „Okay, Moment.“ gesprochen wird
            ValueListenableBuilder<bool>(
              valueListenable: conv.waiting,
              builder: (context, w, _) => (w || state == ConvState.thinking) && (turns.isEmpty || turns.last.user)
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(18),
                            topRight: Radius.circular(18),
                            bottomLeft: Radius.circular(4),
                            bottomRight: Radius.circular(18),
                          ),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          SizedBox(width: 28, height: 6, child: LinearProgressIndicator(borderRadius: BorderRadius.circular(6))),
                          const SizedBox(width: 10),
                          Text(tr('Denke nach …'), style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                        ]),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
  }
}

/// Link aus der Antwort: antippen öffnet, daneben kopieren.
class VoiceLinkRow extends StatelessWidget {
  const VoiceLinkRow({required this.label, required this.url});
  final String label, url;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 2),
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => NativeFiles.openUrl(url),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 6, 8),
            child: Row(children: [
              Icon(Icons.open_in_new, size: 20, color: c.mint),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
                  Text(url, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.muted)),
                ]),
              ),
              IconButton(
                tooltip: tr('Link kopieren'),
                icon: const Icon(Icons.copy, size: 20),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: url));
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Link kopiert'))));
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.turn, this.live = false});
  final VoiceTurn turn;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    final user = turn.user;
    final dim = turn.earlier || live;
    if (AppColors.isSoft(context)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 10),
        child: Opacity(
          opacity: dim ? 0.72 : 1,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(user ? tr('Du') : 'Belvin', style: TextStyle(fontSize: 13, color: user ? c.muted : c.mint)),
            const SizedBox(height: 3),
            SelectableText(
              live ? '${turn.text.replaceAll(RegExp(r'\s*…$'), '')} …' : turn.text,
              style: TextStyle(fontSize: user ? 18 : 21, height: 1.38, fontWeight: user ? FontWeight.w400 : FontWeight.w500, letterSpacing: 0, color: scheme.onSurface),
            ),
            if (turn.interrupted) Text(tr('unterbrochen'), style: TextStyle(fontSize: 13, color: c.muted)),
          ]),
        ),
      );
    }
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * (user ? 0.8 : 0.9)),
        child: Opacity(
          opacity: dim ? 0.65 : 1,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: user ? c.mintSoft : scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(user ? 18 : 4),
                bottomRight: Radius.circular(user ? 4 : 18),
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              SelectableText(
                live ? '${turn.text.replaceAll(RegExp(r'\s*…$'), '')} …' : turn.text,
                style: t.bodyLarge?.copyWith(fontStyle: live ? FontStyle.italic : null),
              ),
              if (turn.interrupted)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.pan_tool_outlined, size: 13, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(tr('unterbrochen'), style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ]),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Information (violett): Zeiten der letzten Runde, Tipps und Hinweise zum Modell – zugeklappt, auf Wunsch offen.
class _InfoStrip extends StatelessWidget {
  const _InfoStrip({required this.conv, required this.open, required this.onToggle});
  final ConversationMode conv;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return ValueListenableBuilder<String>(
      valueListenable: conv.timing,
      builder: (context, tm, _) => ValueListenableBuilder<String?>(
        valueListenable: app.voiceModelNote,
        builder: (context, note, _) {
          final lines = [
            if (tm.trim().isNotEmpty) ...tm.trim().split('\n'),
            if (note != null && note.trim().isNotEmpty) note.trim(),
          ];
          if (lines.isEmpty) return const SizedBox.shrink();
          final tip = lines.any((l) => l.startsWith('Tipp'));
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      Icon(Icons.info_outline, size: 16, color: c.violet),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          tip ? tr('Details & Tipp zur Geschwindigkeit') : tr('Details zur letzten Antwort'),
                          style: t.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      Icon(open ? Icons.expand_less : Icons.expand_more, size: 18, color: scheme.onSurfaceVariant),
                    ]),
                    if (open)
                      Padding(
                        padding: const EdgeInsets.only(left: 22, top: 4),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          for (final l in lines)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(l, style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                            ),
                        ]),
                      ),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Alles, was dich zum Handeln einlädt – klar getrennt vom Gespräch:
/// Rückfragen (gelb), Fehler (rot), Vorschläge (gelb, wegwischbar). Höchstens ein Vorschlag auf einmal.
class _ActionArea extends StatelessWidget {
  const _ActionArea({required this.conv, required this.state});
  final ConversationMode conv;
  final ConvState state;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final st = state;
    final children = <Widget>[
      // Internet / Senden: wartet auf deine Antwort – nicht wegwischbar
      ValueListenableBuilder<String?>(
        valueListenable: conv.consentPrompt,
        builder: (context, purpose, _) => purpose == null
            ? const SizedBox.shrink()
            : ValueListenableBuilder<String>(
                valueListenable: conv.askTitle,
                builder: (context, title, _) => _Notice(
                  kind: _NoticeKind.ask,
                  icon: Icons.help_outline,
                  title: title,
                  text: purpose.isEmpty ? null : purpose,
                  actions: [
                    TextButton(onPressed: () => conv.answerConsent(NetworkChoice.deny), child: Text(tr('Nein'))),
                    OutlinedButton(onPressed: () => conv.answerConsent(NetworkChoice.once), child: Text(tr('Nur jetzt'))),
                    FilledButton(onPressed: () => conv.answerConsent(NetworkChoice.chat), child: Text(tr('Ja'))),
                  ],
                ),
              ),
      ),
      // Absender-Modus: Aufnahme abschicken oder verwerfen
      ValueListenableBuilder<bool>(
        valueListenable: conv.manualEnd,
        builder: (context, manual, _) => manual && (st == ConvState.hearing || st == ConvState.listening || st == ConvState.transcribing)
            ? Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  TextButton.icon(onPressed: conv.discardSpeaking, icon: const Icon(Icons.delete_outline), label: Text(tr('Verwerfen'))),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16)),
                    onPressed: conv.finishSpeaking,
                    icon: const Icon(Icons.send),
                    label: Text(tr('Fertig – antworten')),
                  ),
                ]),
              )
            : const SizedBox.shrink(),
      ),
      ValueListenableBuilder<String?>(
        valueListenable: conv.error,
        builder: (context, e, _) => e == null
            ? const SizedBox.shrink()
            : _Notice(kind: _NoticeKind.warn, icon: Icons.error_outline, text: e, onClose: () => conv.error.value = null),
      ),
      ValueListenableBuilder<Skill?>(
        valueListenable: conv.pendingSkill,
        builder: (context, sk, _) => sk == null
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(top: 4),
                child: InputChip(
                  avatar: const Icon(Icons.auto_awesome, size: 18),
                  label: Text('${tr('Nächste Frage mit')} ${sk.name}'),
                  onDeleted: () => conv.pendingSkill.value = null,
                ),
              ),
      ),
      if (_offer(context, app) case final offer?) offer,
    ];
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  /// Der eine Vorschlag, der gerade passt – zur Seite wischen oder ✕ blendet ihn dauerhaft aus.
  Widget? _offer(BuildContext context, AppController app) {
    String mb(int bytes) => '${bytes ~/ (1024 * 1024)} MB';
    final fv = app.fasterVoice;
    if (fv != null && !(app.voiceTooSlow && app.talkVoicePath != null) && !app.voiceHintHidden('faster-voice:${fv.id}')) {
      final busy = app.downloads.containsKey(fv.id);
      final installed = app.settings.installed[fv.id] != null;
      return _SwipeOffer(
        id: 'faster-voice:${fv.id}',
        onDismiss: () => app.hideVoiceHint('faster-voice:${fv.id}'),
        child: _Notice(
          kind: _NoticeKind.ask,
          icon: Icons.record_voice_over_outlined,
          title: '${tr('Schnellere Stimme')}: ${fv.name}',
          text: app.voiceTooSlow
              ? tr('Deine Stimme rechnet auf diesem Handy zu lange. Damit du nicht wartest, liest gerade die Stimme des Geräts vor. Diese klingt natürlicher und ist auch schnell.')
              : tr('Die Stimme rechnet auf diesem Gerät langsamer, als sie spricht – deshalb die kurze Pause vor der Antwort. Diese klingt ähnlich und ist 3–5× schneller.'),
          onClose: () => app.hideVoiceHint('faster-voice:${fv.id}'),
          actions: [
            FilledButton(
              onPressed: busy ? null : () => app.switchToFasterVoice(),
              child: Text(busy ? tr('Lädt …') : (installed ? tr('Verwenden') : '${tr('Laden & verwenden')} (${mb(fv.sizeBytes)})')),
            ),
          ],
        ),
      );
    }
    final nv = app.newDefaultVoice;
    if (nv != null && app.device.isMobile) {
      final busy = app.downloads.containsKey(nv.id);
      return _SwipeOffer(
        id: 'new-voice:${nv.id}',
        onDismiss: () => app.adoptNewDefaultVoice(dismiss: true),
        child: _Notice(
          kind: _NoticeKind.ask,
          icon: Icons.record_voice_over_outlined,
          title: tr('Neue Standardstimme: Pocket TTS'),
          text: tr('Natürlicher und schneller als bisher.'),
          onClose: () => app.adoptNewDefaultVoice(dismiss: true),
          actions: [
            FilledButton(
              onPressed: busy ? null : () => app.adoptNewDefaultVoice(),
              child: Text(busy ? tr('Lädt …') : '${tr('Laden & verwenden')} (${mb(nv.sizeBytes)})'),
            ),
          ],
        ),
      );
    }
    final vm = app.voiceModelOffer;
    if (vm != null && !app.voiceHintHidden('voice-model:${vm.id}')) {
      final busy = app.downloads.containsKey(vm.id);
      return _SwipeOffer(
        id: 'voice-model:${vm.id}',
        onDismiss: () => app.hideVoiceHint('voice-model:${vm.id}'),
        child: _Notice(
          kind: _NoticeKind.ask,
          icon: Icons.bolt,
          title: tr('Schnelleres Gesprächsmodell'),
          text: tr('Ein kleines Modell antwortet im Gespräch sofort, Schwieriges übernimmt das Hauptmodell.'),
          onClose: () => app.hideVoiceHint('voice-model:${vm.id}'),
          actions: [
            FilledButton(
              onPressed: busy ? null : () => app.downloadVoiceModel(),
              child: Text(busy ? tr('Gesprächsmodell lädt …') : '${tr('Laden')} (${vm.sizeLabel})'),
            ),
          ],
        ),
      );
    }
    return null;
  }
}

class _SwipeOffer extends StatelessWidget {
  const _SwipeOffer({required this.id, required this.onDismiss, required this.child});
  final String id;
  final VoidCallback onDismiss;
  final Widget child;

  @override
  Widget build(BuildContext context) => Dismissible(
        key: ValueKey('offer-$id'),
        onDismissed: (_) => onDismiss(),
        child: child,
      );
}

enum _NoticeKind { ask, warn }

/// Einheitliche Karte: Rückfrage/Vorschlag (gelb) oder Warnung (rot); farbiger Rand links, Knöpfe rechts unten.
class _Notice extends StatelessWidget {
  const _Notice({required this.kind, required this.icon, this.title, this.text, this.actions = const [], this.onClose});
  final _NoticeKind kind;
  final IconData icon;
  final String? title;
  final String? text;
  final List<Widget> actions;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final (accent, bg) = switch (kind) {
      _NoticeKind.ask => (c.amber, c.amberSoft),
      _NoticeKind.warn => (c.red, c.redSoft),
    };
    if (AppColors.isSoft(context)) {
      // eine Frage, die auf dich wartet, ist gelb – Vorschläge und Fehler bleiben ruhig
      final call = kind == _NoticeKind.ask && onClose == null;
      final ink = call ? AppColors.onCall : scheme.onSurface;
      return Theme(
        data: !call
            ? Theme.of(context)
            : Theme.of(context).copyWith(
                filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: Colors.white, minimumSize: const Size(64, 48), shape: const StadiumBorder())),
                outlinedButtonTheme: OutlinedButtonThemeData(
                    style: OutlinedButton.styleFrom(backgroundColor: ink.withValues(alpha: 0.12), foregroundColor: ink, side: BorderSide.none, minimumSize: const Size(64, 48), shape: const StadiumBorder())),
                textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(56, 48), shape: const StadiumBorder())),
              ),
        child: Container(
          margin: const EdgeInsets.only(top: 6),
          padding: EdgeInsets.fromLTRB(18, 14, onClose == null ? 18 : 8, 14),
          decoration: BoxDecoration(color: call ? AppColors.call : scheme.surface, borderRadius: BorderRadius.circular(26)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (!call) Padding(padding: const EdgeInsets.only(top: 1, right: 10), child: Icon(icon, size: 20, color: kind == _NoticeKind.warn ? c.red : c.mint)),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (title != null) Text(title!, style: TextStyle(fontSize: call ? 17 : 15, height: 1.3, fontWeight: FontWeight.w600, color: ink)),
                  if (text != null) Text(text!, style: TextStyle(fontSize: 14, height: 1.4, color: ink)),
                ]),
              ),
              if (onClose != null) IconButton(tooltip: tr('Ausblenden'), iconSize: 20, onPressed: onClose, icon: const Icon(Icons.close)),
            ]),
            if (actions.isNotEmpty) ...[const SizedBox(height: 10), Wrap(spacing: 8, runSpacing: 6, children: actions.reversed.toList())],
          ]),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: accent, width: 4)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 18, color: accent)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) Text(title!, style: t.titleSmall?.copyWith(color: scheme.onSurface)),
              if (text != null)
                Padding(
                  padding: EdgeInsets.only(top: title == null ? 0 : 2),
                  child: Text(text!, style: t.bodySmall?.copyWith(color: scheme.onSurface)),
                ),
            ]),
          ),
          if (onClose != null)
            IconButton(
              tooltip: tr('Ausblenden'),
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: onClose,
              icon: Icon(Icons.close, color: scheme.onSurfaceVariant),
            )
          else
            const SizedBox(width: 8),
        ]),
        if (actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 8),
            child: Align(alignment: Alignment.centerRight, child: Wrap(spacing: 8, runSpacing: 4, children: actions)),
          ),
      ]),
    );
  }
}

void _showVoiceSettings(BuildContext context) {
  showSheet<void>(
    context: context,
    showDragHandle: true,
    // lang: bis fast ganz nach oben und scrollbar (sonst unten abgeschnitten)
    isScrollControlled: true,
    builder: (ctx) => const SafeArea(
      child: SingleChildScrollView(
        child: Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 20), child: ConversationOptions()),
      ),
    ),
  );
}

/// Einstellungen fürs Gespräch – im Gesprächsmodus (Zahnrad) und unter Einstellungen › KI › Voice.
class ConversationOptions extends StatelessWidget {
  const ConversationOptions({super.key});

  @override
  Widget build(BuildContext context) {
    final ctx = context;
    final app = AppScope.of(ctx);
    final st = app.settings;
    final t = Theme.of(ctx).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
              if (app.voiceTooSlow) ...[
                Text(tr('Schnelle Stimme aktiv'), style: t.titleMedium),
                const SizedBox(height: 4),
                Text(
                  tr('Deine Stimme rechnet auf diesem Handy zu lange – der Text wäre da, der Ton käme später. Deshalb liest im Gespräch eine schnelle Stimme vor.'),
                  style: t.bodySmall,
                ),
                TextButton(onPressed: () => app.markVoiceSlow(false), child: Text(tr('Gewählte Stimme trotzdem verwenden'))),
                const SizedBox(height: 12),
              ],
              Row(children: [
                Text(tr('Stimme'), style: t.titleMedium),
                const SizedBox(width: 12),
                Expanded(child: Align(alignment: Alignment.centerRight, child: VoicePicker(app: app))),
              ]),
              const SizedBox(height: 12),
              Text(tr('Name des Agenten'), style: t.titleMedium),
              const SizedBox(height: 8),
              TextFormField(
                initialValue: st.agentName,
                decoration: InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                  hintText: tr('z. B. Belvin'),
                ),
                textCapitalization: TextCapitalization.words,
                onFieldSubmitted: (v) => app.setVoiceOptions(agentName: v),
                onChanged: (v) {
                  if (v.trim().length >= 2) app.setVoiceOptions(agentName: v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Nur auf den Namen hören')),
                subtitle: Text(('„${st.agentName}, wie wird das Wetter?“ – Geräusche und andere Gespräche lösen nichts aus. ' + tr('Kurz nach einer Antwort geht eine Nachfrage auch ohne Namen. Unterbrechen: Name sagen oder Kreis tippen.'))),
                value: st.voiceWakeWord,
                onChanged: (v) => app.setVoiceOptions(wakeWord: v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Reinreden unterbricht')),
                subtitle: Text(tr('Ein: Redest du hinein, wird Belvin sofort leiser und hört auf, wenn du weitersprichst. Ein „mhm“ von dir stört ihn nicht. Aus: Belvin spricht zu Ende – unterbrechen mit „Stopp“, „Warte“, dem Namen oder einem Tipp auf den Kreis.')),
                value: st.voiceBargeIn,
                onChanged: st.voiceWakeWord ? null : (v) => app.setVoiceOptions(bargeIn: v),
              ),
              if (st.voiceBargeIn && !st.voiceWakeWord) ...[
                Text(tr('Wie leicht unterbreche ich Belvin?'), style: t.titleSmall),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'leicht', label: Text(tr('Leicht'))),
                    ButtonSegment(value: 'normal', label: Text(tr('Normal'))),
                    ButtonSegment(value: 'deutlich', label: Text(tr('Nur deutlich'))),
                  ],
                  selected: {st.voiceBargeLevel},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) => app.setVoiceOptions(bargeLevel: v.first),
                ),
                const SizedBox(height: 4),
                Text(
                  switch (st.voiceBargeLevel) {
                    'leicht' => tr('Schon ein kurzes Wort hält Belvin an – für ruhige Umgebungen.'),
                    'deutlich' => tr('Nur klares, längeres Reden unterbricht – gegen Geräusche, Musik und Echo der eigenen Stimme.'),
                    _ => tr('Leiser wird Belvin sofort; nach gut einer halben Sekunde Reden hört er auf.'),
                  },
                  style: t.bodySmall,
                ),
                const SizedBox(height: 12),
              ],
              Row(children: [
                Expanded(child: Text(tr('Sprechtempo'), style: t.titleSmall)),
                Text('${(st.voiceRate * 100).round()} %', style: t.bodySmall),
              ]),
              Slider(
                value: st.voiceRate,
                min: 0.8,
                max: 1.4,
                divisions: 12,
                label: '${(st.voiceRate * 100).round()} %',
                onChanged: (v) => app.setVoiceOptions(rate: double.parse(v.toStringAsFixed(2))),
              ),
              const Divider(height: 24),
              Text(tr('Wann bin ich fertig?'), style: t.titleMedium),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, icon: Icon(Icons.hourglass_bottom), label: Text(tr('Sprechpause'))),
                  ButtonSegment(value: true, icon: Icon(Icons.send), label: Text(tr('Fertig-Taste'))),
                ],
                selected: {st.voiceManualEnd},
                onSelectionChanged: (v) => app.setVoiceOptions(manualEnd: v.first),
              ),
              const SizedBox(height: 6),
              Text(
                st.voiceManualEnd
                    ? tr('Absender-Modus: Alles wird aufgenommen, Pausen beenden nichts. Du tippst auf „Fertig – antworten“ (oder den Kreis).')
                    : tr('Die Antwort startet nach einer Sprechpause.'),
                style: t.bodySmall,
              ),
              if (!st.voiceManualEnd) ...[
                const SizedBox(height: 16),
                Text('Sprechpause: ${(st.voicePauseMs / 1000).toStringAsFixed(1)} s', style: t.titleSmall),
                Slider(
                  value: st.voicePauseMs.toDouble().clamp(600, 3000),
                  min: 600,
                  max: 3000,
                  divisions: 12,
                  label: '${(st.voicePauseMs / 1000).toStringAsFixed(1)} s',
                  onChanged: (v) => app.setVoiceOptions(pauseMs: v.round()),
                ),
                Text(tr('Länger = mehr Zeit zum Überlegen, ohne dass der Agent dazwischenredet.'), style: t.bodySmall),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Schneller Sprecherwechsel')),
                  subtitle: Text(tr('Erkennt am Satz, ob du fertig bist: antwortet nach kurzer Pause, wartet bei „… und“ länger. Zeigt mit, was du sagst.')),
                  value: st.voiceSmartTurn,
                  onChanged: (v) => app.setVoiceOptions(smartTurn: v),
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Eigenes Gesprächsmodell')),
                subtitle: Text(app.voiceResident != null
                    ? app.voiceRole == 'omni'
                        ? '${tr('Aktiv:')} ${app.voiceResident!.displayName}. ${tr('Hört direkt zu und antwortet; Schwieriges übernimmt das Hauptmodell.')}'
                        : '${tr('Aktiv:')} ${app.voiceResident!.displayName}. ${tr('Einfache Fragen beantwortet das kleine Modell sofort, komplexe das Hauptmodell.')}'
                    : tr('Ein kleines, schnelles Modell antwortet im Gespräch; komplexe Fragen übernimmt das Hauptmodell. Nur wenn das Gerät genug Speicher hat.')),
                value: st.voiceModel,
                onChanged: (v) => app.setVoiceOptions(voiceModel: v),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.alt_route),
                title: Text(tr('Modell fürs Gespräch')),
                subtitle: Text(app.modelChoiceLabel(st.voiceRouting)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openModelAssign(context),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Kurze Rückmeldung')),
                subtitle: Text(tr('„Mhm“, während du länger erzählst (mit Echo-Unterdrückung), und „Okay, Moment.“, wenn die Antwort dauert.')),
                value: st.voiceBackchannel,
                onChanged: (v) => app.setVoiceOptions(backchannel: v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Schon beim Sprechen vorarbeiten')),
                subtitle: Text(tr('Wetter, Kurse, Nachrichten und Termine holt Belvin, während du noch redest. Nur Lesen, und nur, wenn das Internet dafür schon freigegeben ist.')),
                value: st.voiceAhead,
                onChanged: (v) => app.setVoiceOptions(ahead: v),
              ),
              if (DuplexVoice.possible) _HaruTile(app: app),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Nur meine Stimme')),
                subtitle: Text(tr('Leisere Stimmen im Hintergrund (andere Personen, Durchsagen) ignorieren')),
                value: st.voiceNearField,
                onChanged: (v) => app.setVoiceOptions(nearField: v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('KI-Spracherkennung (Silero)')),
                subtitle: Text(tr('Unterscheidet Sprache von Lärm. Ausschalten, falls deine Stimme nicht erkannt wird.')),
                value: st.voiceSmartVad,
                onChanged: (v) => app.setVoiceOptions(smartVad: v),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: app.conversation.smartVad,
                builder: (context, smart, _) => Row(
                  children: [
                    Icon(smart ? Icons.check_circle : Icons.info_outline, size: 16,
                        color: smart ? Colors.green : Theme.of(context).colorScheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        smart
                            ? tr('Spracherkennung per KI (Silero) aktiv – Lärm wie in der U-Bahn wird ignoriert.')
                            : tr('Einfache Lautstärke-Erkennung aktiv (Silero nicht verfügbar).'),
                        style: t.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
      ],
    );
  }
}

/// Versuch am Mac: ein Modell, das gleichzeitig hört und spricht.
class _HaruTile extends StatelessWidget {
  const _HaruTile({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final d = app.conversation.duplex;
    final dl = app.downloads[haruEntry.id];
    final busy = dl?.active ?? false;
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(tr('Reden wie am Telefon')),
        subtitle: Text(tr('Haru-4B hört und spricht gleichzeitig und übernimmt die Plauderei. Fragen und Aufträge beantwortet weiterhin Belvin mit seinem Sprachmodell. Haru kann sich irren oder verhaspeln – verlass dich nicht auf das, was in der Plauderei gesagt wird. Solange ihr redet, brauchst du den Namen nicht zu sagen.')),
        value: app.settings.voiceDuplex && d.installed,
        onChanged: d.installed ? (v) => app.setVoiceOptions(duplex: v) : null,
      ),
      if (busy) ...[
        LinearProgressIndicator(value: (dl!.progress?.fraction ?? 0) > 0 ? dl.progress!.fraction : null),
        TextButton(onPressed: dl.cancel.cancel, child: Text(tr('Abbrechen'))),
      ] else if (!d.installed)
        TextButton.icon(
          onPressed: app.downloadHaru,
          icon: const Icon(Icons.download),
          label: Text('${tr('Haru-4B laden')} (${haruEntry.sizeLabel})'),
        )
      else
        TextButton.icon(onPressed: () async {
          if (await askDelete(context, 'Haru-4B', detail: 'Die Modelldatei wird vom Gerät gelöscht. Du kannst sie später neu laden.')) await app.removeHaru();
        }, icon: const Icon(Icons.delete_outline), label: Text(tr('Haru-4B löschen'))),
      if (dl?.error != null) Text('${dl!.error}', style: t.bodySmall),
      Text('Haru-4B © higurashi (Apache 2.0) · speech.cpp © Sakasegawa (MIT)', style: t.bodySmall),
      ValueListenableBuilder<String?>(
        valueListenable: d.note,
        builder: (context, n, _) => n == null || !app.settings.voiceDuplex ? const SizedBox.shrink() : Text(n, style: t.bodySmall),
      ),
    ]);
  }
}

class _Orb extends StatefulWidget {
  const _Orb({required this.state, required this.level});
  final ConvState state;
  final double level;

  @override
  State<_Orb> createState() => _OrbState();
}

class _OrbState extends State<_Orb> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final state = widget.state;
    final level = widget.level;
    final color = switch (state) {
      ConvState.listening => scheme.primary,
      ConvState.hearing => Colors.green,
      ConvState.transcribing || ConvState.thinking => Colors.amber,
      ConvState.speaking => scheme.tertiary,
      ConvState.off => scheme.outline,
    };
    final listening = state == ConvState.hearing || state == ConvState.listening;
    // Spricht oder denkt der Agent, „atmet“ der Kreis und Wellen laufen nach außen
    final animated = state == ConvState.speaking || state == ConvState.thinking || state == ConvState.transcribing;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final v = _pulse.value;
        final breath = animated ? math.sin(v * 2 * math.pi) * (state == ConvState.speaking ? 14 : 6) : 0.0;
        final size = 150.0 + (listening ? level * 70 : 0) + (state == ConvState.speaking ? 20 : 0) + breath;
        return SizedBox(
          width: 300,
          height: 300,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (animated)
                for (final off in const [0.0, 0.5])
                  Builder(builder: (context) {
                    final p = (v + off) % 1.0;
                    return Container(
                      width: size + 20 + p * 110,
                      height: size + 20 + p * 110,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: color.withValues(alpha: (1 - p) * 0.45), width: 3),
                      ),
                    );
                  })
              else
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: size + 60,
                  height: size + 60,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.10)),
                ),
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [color.withValues(alpha: 0.95), color.withValues(alpha: 0.55)]),
                  boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 40, spreadRadius: 4)],
                ),
                child: Center(
                  child: state == ConvState.thinking || state == ConvState.transcribing
                      ? const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3))
                      : Icon(
                          state == ConvState.speaking
                              ? Icons.graphic_eq
                              : state == ConvState.hearing
                                  ? Icons.send
                                  : Icons.mic,
                          size: 48 + math.min(level * 20, 20),
                          color: Colors.white,
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Skill für die nächste Frage im Gespräch wählen
Future<void> _pickSkill(BuildContext context, ConversationMode conv) async {
  final app = AppScope.read(context);
  final list = app.skills.enabled.where((s) => s.id != 'b-mitschrift').toList()..sort((a, b) => a.name.compareTo(b.name));
  final picked = await showModalBottomSheet<Skill>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (ctx, scroll) => ListView(controller: scroll, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(tr('Skill für die nächste Frage'), style: Theme.of(ctx).textTheme.titleMedium),
        ),
        for (final s in list)
          ListTile(
            leading: const Icon(Icons.auto_awesome_outlined),
            title: Text(s.name),
            subtitle: Text('/${s.command}${s.when.isEmpty ? '' : ' · ${s.when}'}', maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => Navigator.pop(ctx, s),
          ),
      ]),
    ),
  );
  if (picked != null) conv.pendingSkill.value = picked;
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.label, this.onTap, this.color, this.active = true});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = color ?? (active ? scheme.secondaryContainer : scheme.surfaceContainerHighest);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: onTap == null ? bg.withValues(alpha: 0.4) : bg,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Icon(icon, color: color != null ? Colors.white : scheme.onSecondaryContainer),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

/// Design „Begleiter“: Im Gespräch steht dir Belvin selbst gegenüber – die Figur statt eines Kreises.
/// Der Ring zeigt deinen echten Pegel, die Farbe den Zustand (grün hört/spricht, gelb versteht und denkt).
class _FigureOrb extends StatelessWidget {
  const _FigureOrb({required this.state, required this.level, this.wave = true});
  final bool wave;
  final ConvState state;
  final double level;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final hearing = state == ConvState.hearing || state == ConvState.listening;
    final mood = switch (state) {
      ConvState.listening || ConvState.hearing => JunelsMood.listening,
      ConvState.transcribing || ConvState.thinking => JunelsMood.working,
      ConvState.speaking => JunelsMood.idle,
      ConvState.off => JunelsMood.idle,
    };
    final ring = 170.0 + (hearing ? level.clamp(0.0, 1.0) * 80 : 0);
    return SizedBox(
      width: 260,
      height: 260,
      child: Stack(alignment: Alignment.center, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          width: ring,
          height: ring,
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.mint.withValues(alpha: hearing ? 0.14 : 0.07)),
        ),
        if (wave && state == ConvState.speaking) LevelWave(level: 0.55 + 0.45 * level.clamp(0.0, 1.0), color: c.mint.withValues(alpha: 0.35)),
        JunelsFigure(mood: mood, size: 150),
      ]),
    );
  }
}

/// Handy: Belvin in der Mitte, links Skill, rechts Mikrofon, darunter seine Stimme als Linie und die zwei großen Knöpfe.
class _VoiceStage extends StatelessWidget {
  const _VoiceStage({required this.conv, required this.state, required this.onTapFigure, required this.onSkill, required this.onInterrupt});
  final ConversationMode conv;
  final ConvState state;
  final VoidCallback onTapFigure, onSkill, onInterrupt;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final tall = MediaQuery.sizeOf(context).height >= 720;
    Widget pill(String label, VoidCallback? onTap, {bool light = false}) => Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: light ? Colors.white : c.raised,
              foregroundColor: light ? AppColors.onCall : Colors.white,
              disabledBackgroundColor: c.raised.withValues(alpha: 0.4),
              disabledForegroundColor: Colors.white.withValues(alpha: 0.55),
              minimumSize: const Size(0, 56),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              shape: const StadiumBorder(),
            ),
            onPressed: onTap,
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          SizedBox(width: 72, child: _RoundButton(icon: Icons.auto_awesome, label: tr('Skill'), onTap: onSkill)),
          Expanded(
            child: GestureDetector(
              onTap: onTapFigure,
              child: SizedBox(
                height: tall ? 150 : 104,
                child: FittedBox(
                  child: ValueListenableBuilder<double>(valueListenable: conv.level, builder: (context, l, _) => _FigureOrb(state: state, level: l, wave: false)),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 72,
            child: ValueListenableBuilder<bool>(
              valueListenable: conv.muted,
              builder: (context, m, _) => _RoundButton(icon: m ? Icons.mic_off : Icons.mic, label: m ? tr('Stumm') : tr('Mikrofon'), onTap: conv.toggleMute, active: !m),
            ),
          ),
        ]),
        _StatusText(conv: conv, state: state, center: true),
        if (tall)
          ValueListenableBuilder<double>(
            valueListenable: conv.level,
            builder: (context, l, _) => VoiceLine(
              color: c.mint,
              level: switch (state) {
                ConvState.speaking => 0.75,
                ConvState.hearing || ConvState.listening => conv.muted.value ? 0.04 : 0.1 + 0.9 * l.clamp(0.0, 1.0),
                ConvState.thinking || ConvState.transcribing => 0.22,
                ConvState.off => 0.04,
              },
            ),
          ),
        const SizedBox(height: 12),
        // Unterbrechen geht nur, wenn es etwas zu unterbrechen gibt (spricht, denkt, erkennt, Ton läuft nach)
        ValueListenableBuilder<bool>(
          valueListenable: app.voice.output.speaking,
          builder: (context, _, __) => Row(children: [
            pill(tr('Unterbrechen'), conv.canInterrupt ? onInterrupt : null),
            const SizedBox(width: 10),
            pill(tr('Beenden'), () => Navigator.of(context).pop(), light: true),
          ]),
        ),
      ]),
    );
  }
}

/// Die Stimme als feine, ruhige Linie. Steht still, wenn das Gerät „Bewegung reduzieren“ verlangt.
class VoiceLine extends StatefulWidget {
  const VoiceLine({super.key, required this.level, required this.color});
  final double level;
  final Color color;

  @override
  State<VoiceLine> createState() => _VoiceLineState();
}

class _VoiceLineState extends State<VoiceLine> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 12));
  double _shown = 0.04;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SizedBox(
          height: 56,
          width: double.infinity,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              _shown += (widget.level - _shown) * 0.12;
              return CustomPaint(painter: _VoiceLinePainter(_c.value * 2 * math.pi, _shown, widget.color));
            },
          ),
        ),
      );
}

class _VoiceLinePainter extends CustomPainter {
  const _VoiceLinePainter(this.t, this.level, this.color);
  final double t, level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (var k = 0; k < 4; k++) {
      final path = Path();
      for (var x = 0.0; x <= size.width; x += 3) {
        final u = x / size.width;
        final env = math.pow(math.sin(math.pi * u), 2.2);
        // ganze Umläufe je Runde, damit die Linie beim Wiederholen nicht springt
        final y = size.height / 2 + env * level * (size.height / 2 - 3) * (1 - k * 0.2) * math.sin(u * (9 + k * 1.3) + t * (6 + k) + k * 0.6);
        x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = k == 0 ? 2.2 : 1.2
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: 0.95 - k * 0.22));
    }
  }

  @override
  bool shouldRepaint(_VoiceLinePainter old) => old.t != t || old.level != level || old.color != color;
}
