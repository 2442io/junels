// Vollbild-Gesprächsmodus: sprechen wie mit einem Menschen.

import 'settings_page.dart' show VoicePicker;
import '../state/skills.dart' show Skill;
import 'dart:io' show Platform;
import 'dart:math' as math;

import '../state/native_files.dart';

import 'package:flutter/material.dart';

import 'nav.dart' show ShellControls;
import 'junels_figure.dart';
import 'theme.dart';

import '../state/app_controller.dart' show NetworkChoice;
import '../state/app_scope.dart';
import '../state/conversation_mode.dart';
import 'internet_menu.dart';
import 'call_page.dart';
import 'system_check.dart';
import '../l10n.dart';
import 'model_assign_page.dart';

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
  const ConversationPage({super.key, this.inChat = false});
  final bool inChat;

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
    conv.stop();
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(tr('Gespräch')),
        actions: [
          // Wechsel Gespräch → Text: im selben Chat schriftlich weiter
          TextButton.icon(
            onPressed: _toText,
            icon: const Icon(Icons.keyboard_outlined, size: 18),
            label: Text(tr('Als Text weiter')),
          ),
          // KI-Modus (Gerät, Cloud, Hybrid …) auch im Gespräch umschaltbar
          AiModeMenu(compact: MediaQuery.sizeOf(context).width < 600, target: app.conversation.target),
          const SizedBox(width: 6),
          const InternetMenu(),
          IconButton(
            tooltip: tr('Anruf-Assistent: Junels telefoniert für dich'),
            icon: const Icon(Icons.phone_forwarded_outlined),
            onPressed: () async {
              await conv.stop();
              if (context.mounted) await openCallAssistant(context);
            },
          ),
          IconButton(
            tooltip: tr('Einstellungen'),
            icon: const Icon(Icons.tune),
            onPressed: () => _showVoiceSettings(context),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Text(
                app.ttsVoicePath == null ? (app.voiceTooSlow ? tr('Stimme: Gerät (schneller)') : tr('Stimme: System')) : (app.settings.ttsVoiceId ?? '').startsWith('pocket')
                        ? tr('Stimme: Pocket')
                        : (app.settings.ttsVoiceId ?? '').startsWith('kokoro')
                            ? tr('Stimme: Kokoro')
                            : tr('Stimme: Piper'),
                style: t.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: _startError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_startError!, textAlign: TextAlign.center, style: TextStyle(color: scheme.error)),
                ),
              )
            : ValueListenableBuilder<ConvState>(
                valueListenable: conv.state,
                builder: (context, st, _) => Column(
                  children: [
                    const SizedBox(height: 12),
                    // was der Nutzer zuletzt gesagt hat
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: ValueListenableBuilder<String>(
                        valueListenable: conv.userText,
                        // nur das Ende zeigen: ein langer Satz darf Figur und Antwort nicht aus dem Bild schieben
                        builder: (context, u, _) => Text(
                          u.isEmpty ? tr('Sag einfach etwas …') : (u.length > 150 ? '„… ${u.substring(u.length - 150).trimLeft()}“' : '„$u“'),
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: t.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: GestureDetector(
                          // Kreis = „Fertig – antworten“ beim Zuhören, „Unterbrechen“ beim Sprechen
                          onTap: () => st == ConvState.hearing || st == ConvState.listening
                              ? conv.finishSpeaking()
                              : conv.interrupt(),
                          child: ValueListenableBuilder<double>(
                            valueListenable: conv.level,
                            builder: (context, lvl, _) => FittedBox(
                              fit: BoxFit.scaleDown,
                              child: app.settings.uiStyle == 'begleiter' ? _FigureOrb(state: st, level: lvl) : _Orb(state: st, level: lvl),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Text(st.label, style: t.titleMedium),
                    ValueListenableBuilder<bool>(
                      valueListenable: conv.needsName,
                      builder: (context, need, _) => need && st == ConvState.listening
                          ? Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text('Sag „${conv.agentName}, …“ oder tipp auf den Kreis',
                                  style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                            )
                          : st == ConvState.speaking
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                      app.settings.voiceWakeWord
                                          ? 'Unterbrechen: „${conv.agentName}“ sagen oder Kreis tippen'
                                          : app.settings.voiceBargeIn
                                              ? tr('Unterbrechen: einfach reinreden oder Kreis tippen')
                                              : tr('Unterbrechen: Kreis tippen'),
                                      style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                                )
                              : const SizedBox.shrink(),
                    ),
                    if (st == ConvState.hearing)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(tr('Tipp auf den Kreis, wenn du fertig bist'),
                            style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                      ),
                    ValueListenableBuilder<bool>(
                      valueListenable: conv.manualEnd,
                      builder: (context, manual, _) {
                        if (!manual) return const SizedBox(height: 8);
                        if (st == ConvState.hearing || st == ConvState.listening || st == ConvState.transcribing) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                TextButton.icon(
                                  onPressed: conv.discardSpeaking,
                                  icon: const Icon(Icons.delete_outline),
                                  label: Text(tr('Verwerfen')),
                                ),
                                const SizedBox(width: 12),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18)),
                                  onPressed: conv.finishSpeaking,
                                  icon: const Icon(Icons.send),
                                  label: Text(tr('Fertig – antworten')),
                                ),
                              ],
                            ),
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 8),
                          child: Text(
                            st == ConvState.listening ? tr('Absender-Modus: sprich, dann auf „Fertig“ tippen') : '',
                            style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        );
                      },
                    ),
                    // Antwort des Agenten (live)
                    SizedBox(
                      height: 140,
                      child: SingleChildScrollView(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: ValueListenableBuilder<String>(
                          valueListenable: conv.agentText,
                          builder: (context, a, _) => Column(mainAxisSize: MainAxisSize.min, children: [
                            Text(
                              a,
                              textAlign: TextAlign.center,
                              style: t.bodyLarge,
                            ),
                            if (a.trim().isNotEmpty) const Center(child: AiNotice(compact: true)),
                          ]),
                        ),
                      ),
                    ),
                    // Im Gespräch erstellte Dateien: antippen öffnet sie
                    if (conv.lastFiles.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                        child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 4, children: [
                          for (final f in conv.lastFiles)
                            ActionChip(
                              avatar: const Icon(Icons.insert_drive_file_outlined, size: 18),
                              label: Text(f.split(Platform.pathSeparator).last, overflow: TextOverflow.ellipsis),
                              onPressed: () => NativeFiles.open(f),
                            ),
                        ]),
                      ),
                    ValueListenableBuilder<bool>(
                      valueListenable: conv.voiced,
                      builder: (context, v, _) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.circle, size: 10, color: v ? Colors.green : scheme.outlineVariant),
                        const SizedBox(width: 6),
                        Text(v ? tr('Stimme erkannt') : tr('keine Stimme'), style: t.labelSmall),
                      ]),
                    ),
                    ValueListenableBuilder<String>(
                      valueListenable: conv.timing,
                      builder: (context, tm, _) => tm.isEmpty
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(tm, style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                            ),
                    ),
                    if (app.newDefaultVoice != null && app.device.isMobile)
                      Card(
                        margin: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(
                              tr('Neue Standardstimme: Pocket TTS – natürlicher und schneller als bisher.'),
                              style: t.bodySmall,
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Wrap(spacing: 4, children: [
                                TextButton(
                                  onPressed: () => app.adoptNewDefaultVoice(dismiss: true),
                                  child: Text(tr('Später')),
                                ),
                                TextButton(
                                  onPressed: app.downloads.containsKey(app.newDefaultVoice!.id) ? null : () => app.adoptNewDefaultVoice(),
                                  child: Text(app.downloads.containsKey(app.newDefaultVoice!.id)
                                      ? tr('Lädt …')
                                      : '${tr('Laden & verwenden')} (${app.newDefaultVoice!.sizeBytes ~/ (1024 * 1024)} MB)'),
                                ),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                    if (app.voiceModelOffer != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.bolt, size: 18),
                          onPressed: app.downloads.containsKey(app.voiceModelOffer!.id) ? null : () => app.downloadVoiceModel(),
                          label: Text(app.downloads.containsKey(app.voiceModelOffer!.id)
                              ? tr('Gesprächsmodell lädt …')
                              : '${tr('Schnelleres Gesprächsmodell laden')} (${app.voiceModelOffer!.sizeLabel})'),
                        ),
                      ),
                    ValueListenableBuilder<String?>(
                      valueListenable: app.voiceModelNote,
                      builder: (context, note, _) => note == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                              child: Text(note, textAlign: TextAlign.center, style: t.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                            ),
                    ),
                    if (app.fasterVoice != null)
                      Card(
                        margin: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(
                              (tr('Die Stimme rechnet auf diesem Gerät langsamer, als sie spricht – deshalb die kurze Pause vor der Antwort. ') + '„${app.fasterVoice!.name}“ klingt ähnlich und ist 3–5× schneller.'),
                              style: t.bodySmall,
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: app.downloads.containsKey(app.fasterVoice!.id) ? null : () => app.switchToFasterVoice(),
                                child: Text(app.downloads.containsKey(app.fasterVoice!.id)
                                    ? tr('Lädt …')
                                    : (app.settings.installed[app.fasterVoice!.id] != null ? tr('Verwenden') : '${tr('Laden & verwenden')} (${app.fasterVoice!.sizeBytes ~/ (1024 * 1024)} MB)')),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ValueListenableBuilder<String?>(
                      valueListenable: conv.consentPrompt,
                      builder: (context, purpose, _) => purpose == null
                          ? const SizedBox.shrink()
                          : Card(
                              margin: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                              color: scheme.tertiaryContainer,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(children: [
                                  ValueListenableBuilder<String>(
                                    valueListenable: conv.askTitle,
                                    builder: (context, title, _) =>
                                        Text(title, style: t.titleSmall?.copyWith(color: scheme.onTertiaryContainer)),
                                  ),
                                  if (purpose.isNotEmpty) const SizedBox(height: 2),
                                  if (purpose.isNotEmpty) Text(purpose,
                                      style: t.bodySmall?.copyWith(color: scheme.onTertiaryContainer),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center),
                                  const SizedBox(height: 8),
                                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                    TextButton(onPressed: () => conv.answerConsent(NetworkChoice.deny), child: Text(tr('Nein'))),
                                    const SizedBox(width: 8),
                                    OutlinedButton(onPressed: () => conv.answerConsent(NetworkChoice.once), child: Text(tr('Nur jetzt'))),
                                    const SizedBox(width: 8),
                                    FilledButton(onPressed: () => conv.answerConsent(NetworkChoice.chat), child: const Text('Ja')),
                                  ]),
                                ]),
                              ),
                            ),
                    ),
                    ValueListenableBuilder<String?>(
                      valueListenable: conv.error,
                      builder: (context, e, _) => e == null
                          ? const SizedBox(height: 8)
                          : Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(e, style: t.bodySmall?.copyWith(color: scheme.error), textAlign: TextAlign.center),
                            ),
                    ),
                    ValueListenableBuilder<Skill?>(
                      valueListenable: conv.pendingSkill,
                      builder: (context, sk, _) => sk == null
                          ? Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              child: Text(tr('Skills per Stimme: „Skill Preis-Scout, RTX 4070“ – oder unten wählen.'),
                                  textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                            )
                          : InputChip(
                              avatar: const Icon(Icons.auto_awesome, size: 18),
                              label: Text('${tr('Nächste Frage mit')} ${sk.name}'),
                              onDeleted: () => conv.pendingSkill.value = null,
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _RoundButton(
                            icon: Icons.auto_awesome,
                            label: tr('Skill'),
                            onTap: () => _pickSkill(context, conv),
                          ),
                          ValueListenableBuilder<bool>(
                            valueListenable: conv.muted,
                            builder: (context, m, _) => _RoundButton(
                              icon: m ? Icons.mic_off : Icons.mic,
                              label: m ? tr('Stumm') : tr('Mikrofon'),
                              onTap: conv.toggleMute,
                              active: !m,
                            ),
                          ),
                          _RoundButton(
                            icon: Icons.pan_tool_outlined,
                            label: tr('Unterbrechen'),
                            onTap: conv.interrupt, // wirkt immer, wenn es etwas zu unterbrechen gibt (auch Ton, der noch nachläuft)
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
                  ],
                ),
              ),
      ),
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
                Text(tr('Gerätestimme aktiv'), style: t.titleMedium),
                const SizedBox(height: 4),
                Text(
                  (tr('Die gewählte Stimme war auf diesem Gerät langsamer als Echtzeit (lange Pausen zwischen den Sätzen). ') + tr('Junels spricht deshalb mit der Stimme des Geräts.')),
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
                  hintText: tr('z. B. Junels'),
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
                subtitle: Text(tr('Ein: Sprichst du länger als einen Moment, hört Junels sofort auf. Aus: Junels spricht zu Ende – unterbrechen mit „Stopp“, „Warte“, dem Namen oder einem Tipp auf den Kreis.')),
                value: st.voiceBargeIn,
                onChanged: st.voiceWakeWord ? null : (v) => app.setVoiceOptions(bargeIn: v),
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
                subtitle: Text(tr('„Okay, Moment.“, wenn die Antwort etwas dauert – statt stiller Pause.')),
                value: st.voiceBackchannel,
                onChanged: (v) => app.setVoiceOptions(backchannel: v),
              ),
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

/// Design „Begleiter“: Im Gespräch steht dir Junels selbst gegenüber – die Figur statt eines Kreises.
/// Der Ring zeigt deinen echten Pegel, die Farbe den Zustand (grün hört/spricht, gelb versteht und denkt).
class _FigureOrb extends StatelessWidget {
  const _FigureOrb({required this.state, required this.level});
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
        if (state == ConvState.speaking) LevelWave(level: 0.55 + 0.45 * level.clamp(0.0, 1.0), color: c.mint.withValues(alpha: 0.35)),
        JunelsFigure(mood: mood, size: 150),
      ]),
    );
  }
}
