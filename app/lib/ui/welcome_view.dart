// Startseite eines leeren Chats: Begrüßung, Schnellstart, Ideen nach Themen, Skills und Tipps.
// Alle Texte über tr() zur Laufzeit – damit sie beim Sprachwechsel sofort mitwechseln.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../state/skills.dart';
import 'call_page.dart';
import 'conversation_page.dart';
import 'dashboard_side.dart';
import 'help_page.dart';
import 'nav.dart';
import 'skills_page.dart' show skillIcon, SkillsPage;
import 'system_check.dart';
import 'junels_figure.dart';
import 'theme.dart';
import 'today_view.dart';

class WelcomeView extends StatefulWidget {
  const WelcomeView({super.key, required this.app, this.ideas = false, this.onlyIdeas = false});
  final AppController app;

  /// Als eigene Seite „Ideen zum Ausprobieren“ (Design „Begleiter“): immer Ideen, Skills und Tipps zeigen.
  final bool ideas;

  /// Nur die Ideen (als Reiter der Skills-Seite) – mit Belvin oben statt Kacheln drumherum.
  final bool onlyIdeas;

  @override
  State<WelcomeView> createState() => _WelcomeViewState();
}

class _Idea {
  const _Idea(this.icon, this.title, this.prompt);
  final IconData icon;
  final String title;
  final String prompt;
}

class _Topic {
  const _Topic(this.label, this.icon, this.ideas);
  final String label;
  final IconData icon;
  final List<_Idea> ideas;
}

/// Kurzbeschreibung der eingebauten Skills (Name kommt aus dem Skill, übersetzt per tr).
const _skillPitch = {
  'b-recherche': 'Aktuelles im Web suchen und vergleichen',
  'b-praesentation': 'Folien zu jedem Thema – mit Recherche und Design',
  'b-tagesueberblick': 'Termine, Wetter und Offenes auf einen Blick',
  'b-preis-scout': 'Bester Preis für ein Produkt',
  'b-termin-suche': 'Freien Termin bei Arzt, Amt oder Werkstatt finden',
  'b-dokument': 'Bericht, Handout oder PDF aus deinen Stichpunkten',
  'b-reise': 'Zug, Flug und Hotel vergleichen',
  'b-erinnerung': 'Erinnert dich zur richtigen Zeit',
  'b-mitschrift': 'Gespräche und Meetings mitschreiben',
  'b-firmen-dossier': 'Alles Wichtige über eine Firma',
  'b-begleiten': 'Schritt für Schritt durch Amtswege und Webseiten',
  'b-inserate': 'Neue Inserate auf willhaben melden',
  'b-belege': 'Rechnungen sammeln – für die Steuer',
  'b-kuendigung': 'Verträge kündigen, Fristen im Blick',
  'b-formular': 'Online-Formulare mit deinen Daten ausfüllen',
  'b-liegengeblieben': 'Was ist noch offen?',
  'b-musik': 'Musik abspielen, Apps öffnen',
};

class _WelcomeViewState extends State<WelcomeView> {
  int _topic = 0;
  int _tip = DateTime.now().day;

  AppController get app => widget.app;

  List<_Topic> get _topics => [
        _Topic(tr('Alltag'), Icons.wb_sunny_outlined, [
          _Idea(Icons.wb_sunny_outlined, tr('Wetter'), tr('Wie wird das Wetter morgen in Wien?')),
          _Idea(Icons.today_outlined, tr('Mein Tag'), tr('Was steht heute an?')),
          _Idea(Icons.calculate_outlined, tr('Rechnen'), tr('Was sind 15 % von 2.340 €?')),
          _Idea(Icons.alarm, tr('Erinnern'), tr('Erinnere mich morgen um 9 Uhr an den Anruf beim Steuerberater.')),
          _Idea(Icons.restaurant_outlined, tr('Kochen'), tr('Was kann ich mit Nudeln, Spinat und Feta kochen?')),
          _Idea(Icons.translate, tr('Übersetzen'), tr('Übersetze ins Englische: Vielen Dank für das nette Gespräch.')),
        ]),
        _Topic(tr('Recherche'), Icons.travel_explore, [
          _Idea(Icons.newspaper, tr('Nachrichten'), tr('Was sind die wichtigsten Tech-News heute?')),
          _Idea(Icons.travel_explore, tr('Im Web suchen'), tr('Such auf geizhals.at nach einem leisen Staubsauger-Roboter.')),
          _Idea(Icons.show_chart, tr('Börse'), tr('Wie steht die Apple-Aktie?')),
          _Idea(Icons.compare_arrows, tr('Vergleichen'), tr('Vergleiche Wärmepumpe und Gasheizung für ein Einfamilienhaus.')),
          _Idea(Icons.business, tr('Firmen-Dossier'), tr('Erstelle ein kurzes Dossier über die Firma Fronius.')),
          _Idea(Icons.flight, tr('Reise'), tr('Plane ein Wochenende in Triest mit Zuganreise ab Wien.')),
        ]),
        _Topic(tr('Erstellen'), Icons.auto_awesome_outlined, [
          _Idea(Icons.slideshow_outlined, tr('Präsentation'), tr('Erstelle eine Präsentation mit 5 Folien über die Vorteile lokaler KI.')),
          _Idea(Icons.description_outlined, tr('Dokument'), tr('Schreib ein einseitiges Handout zum Thema Datenschutz im Verein.')),
          _Idea(Icons.mail_outline, tr('E-Mail'), tr('Schreib eine höfliche Absage für ein Meeting am Freitag.')),
          _Idea(Icons.bar_chart, tr('Diagramm'), tr('Zeichne ein Balkendiagramm: Jänner 120, Februar 95, März 140.')),
          _Idea(Icons.code, tr('Code'), tr('Schreib ein Python-Skript, das alle PDFs in einem Ordner zusammenführt.')),
          _Idea(Icons.summarize_outlined, tr('Zusammenfassen'), tr('Fasse die angehängte Datei in fünf Punkten zusammen.')),
        ]),
        _Topic(tr('Automatisieren'), Icons.schedule, [
          _Idea(Icons.schedule, tr('Wochenvorschau'), tr('Schick mir jeden Montag um 8 Uhr eine Wochenvorschau meiner Termine.')),
          _Idea(Icons.radar, tr('Beobachten'), tr('Sag mir Bescheid, wenn auf willhaben ein neues E-Bike unter 1.500 € auftaucht.')),
          _Idea(Icons.sell_outlined, tr('Preisalarm'), tr('Melde dich, wenn die Sony WH-1000XM5 unter 250 € fallen.')),
          _Idea(Icons.phone_forwarded_outlined, tr('Anrufen lassen'), tr('Ruf beim Friseur an und mach mir einen Termin für nächste Woche.')),
          _Idea(Icons.receipt_long_outlined, tr('Belege'), tr('Sammle meine Rechnungen vom letzten Monat für die Steuer.')),
          _Idea(Icons.event_available_outlined, tr('Termin finden'), tr('Such einen freien Termin beim Hautarzt in Wien.')),
        ]),
      ];

  List<(String, IconData, String?)> get _tips => [
        (tr('Sag im Gespräch einfach „Belvin, …“ – du kannst jederzeit unterbrechen.'), Icons.graphic_eq, null),
        (tr('Tipp „/“ ins Eingabefeld, um einen Skill direkt aufzurufen.'), Icons.bolt_outlined, null),
        (tr('Der Anruf-Assistent telefoniert für dich und trägt den Termin in deinen Kalender ein.'), Icons.phone_forwarded_outlined, 'call-assistant'),
        (tr('Häng PDFs, Bilder oder Tabellen an – Belvin liest sie direkt am Gerät.'), Icons.attach_file, null),
        (tr('Was Belvin sich merken soll, sag einfach: „Merk dir, dass …“.'), Icons.psychology_outlined, null),
        (tr('Geplante Aufgaben laufen automatisch – z. B. jeden Morgen ein Tagesüberblick.'), Icons.schedule, null),
        (tr('Alles läuft lokal. Internet nutzt Belvin nur, wenn du es erlaubst.'), Icons.lock_outline, null),
      ];

  void _insert(String text) {
    app.pendingInput.value = text;
    if (widget.ideas) Navigator.of(context).maybePop();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(tr('Im Eingabefeld – anpassen und senden')), duration: const Duration(seconds: 2)));
  }

  Widget _newChat(BuildContext context, bool noModel) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const JunelsFigure(mood: JunelsMood.idle, size: 76, greet: true, playful: true),
            const SizedBox(height: 18),
            Text(tr('Was kann ich für dich tun?'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.25)),
            const SizedBox(height: 22),
            if (noModel || !app.canChat)
              FilledButton.icon(
                onPressed: () => openSystemCheck(context),
                icon: const Icon(Icons.speed_outlined, size: 18),
                label: Text(tr('Systemcheck & Modell laden')),
              )
            else
              Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                for (final t in _topics)
                  Material(
                    color: scheme.surface,
                    shape: const StadiumBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _insert(t.ideas.first.prompt),
                      child: Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(t.ideas.first.icon, size: 18, color: c.mint),
                          const SizedBox(width: 8),
                          Text(t.ideas.first.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    ),
                  ),
              ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final noModel = app.models.isEmpty && !app.canChat;
    final hour = DateTime.now().hour;
    final greet = hour < 11 ? tr('Guten Morgen') : (hour < 18 ? tr('Hallo') : tr('Guten Abend'));
    // Design „Begleiter“: das Startbild zeigt deine Sachen statt Kacheln; Ideen liegen im Schnellmenü.
    // Am Mac genauso: der Faden steht in der Mitte, links bleibt nur die Symbolleiste.
    if (app.settings.uiStyle == 'begleiter' && !widget.ideas) {
      // Neuer Chat: leer. Was wartet, läuft und neu ist, steht nur auf dem Dashboard
      if (!app.atDashboard) return _newChat(context, noModel);
      final desk = MediaQuery.sizeOf(context).width >= 1100;
      return LayoutBuilder(builder: (context, box) {
        final panel = TodayPanel(app: app, greet: greet, onAll: () => SachenBrowser.focusRequest.value++);
        // Breit (Mac): Übersicht als Dashboard – links deine Sachen, rechts Ziele, Wissensnetz, gelernte Wege
        if (box.maxWidth >= 960) {
          return Align(
            alignment: Alignment.topCenter,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: panel),
                  const SizedBox(width: 24),
                  SizedBox(width: 300, child: DashboardSide(app: app)),
                ]),
              ),
            ),
          );
        }
        return Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, desk ? 28 : 14, 16, 16),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: panel),
          ),
        );
      });
    }
    if (widget.onlyIdeas) {
      return LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 640;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(wide ? 24 : 16, 16, wide ? 24 : 16, 90),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const JunelsFigure(mood: JunelsMood.done, size: 64, greet: true, playful: true),
                  const SizedBox(width: 14),
                  Expanded(child: Text(tr('Probier mich aus – tipp eine Idee an, dann steht sie im Eingabefeld.'), style: t.titleMedium)),
                ]),
                const SizedBox(height: 16),
                _ideas(context, wide, cols: wide ? 2 : null),
              ]),
            ),
          ),
        );
      });
    }
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 640;
      // Breit (Mac, Tablet quer): Ideen und Skills nebeneinander – alles auf einen Blick, ohne Scrollen
      final split = box.maxWidth >= 980;
      final ready = !noModel && app.canChat;
      return Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(wide ? 28 : 16, split ? 20 : (wide ? 32 : 20), wide ? 28 : 16, 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: split ? 1120 : 860),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              split ? _heroRow(context, greet, noModel) : _hero(context, greet, noModel, wide),
              SizedBox(height: split ? 16 : 22),
              if (!ready)
                Center(
                  child: FilledButton.icon(
                    onPressed: () => openSystemCheck(context),
                    icon: const Icon(Icons.speed_outlined, size: 18),
                    label: Text(tr('Systemcheck & Modell laden')),
                  ),
                )
              else if (split) ...[
                _quickActions(context, wide),
                const SizedBox(height: 20),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 11, child: _ideas(context, wide, cols: 2)),
                  const SizedBox(width: 24),
                  Expanded(
                    flex: 9,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _skills(context, wide, cols: 1, max: 6),
                      const SizedBox(height: 12),
                      _tipCard(context),
                    ]),
                  ),
                ]),
              ] else ...[
                _quickActions(context, wide),
                const SizedBox(height: 24),
                _ideas(context, wide),
                const SizedBox(height: 24),
                _skills(context, wide),
                const SizedBox(height: 16),
                _tipCard(context),
              ],
              const SizedBox(height: 14),
              Center(child: Text(tr('Läuft auf deinem Gerät · deine Daten bleiben bei dir'), style: t.bodySmall?.copyWith(color: c.faint))),
            ]),
          ),
        ),
      );
    });
  }

  /// Im Design „Begleiter“ ist das Logo Belvin selbst (nicht das „J“).
  Widget _mark(BuildContext context, double size) => AppScope.of(context).settings.uiStyle == 'begleiter'
      ? JunelsFigure(mood: JunelsMood.done, size: size * 1.25, greet: true)
      : BrandMark(size: size);

  /// Begrüßung als eine Zeile: Logo, Gruß und Untertitel links, Status rechts.
  Widget _heroRow(BuildContext context, String greet, bool noModel) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    return Row(children: [
      _mark(context, 48),
      const SizedBox(width: 16),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(noModel ? tr('Willkommen bei Belvin') : '$greet! ${tr('Woran arbeiten wir?')}',
              style: t.headlineSmall?.copyWith(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
          const SizedBox(height: 4),
          Text(tr('Frag etwas, häng eine Datei an, sprich mit mir – oder gib mir eine Aufgabe.'),
              style: t.bodyMedium?.copyWith(color: c.muted)),
        ]),
      ),
      const SizedBox(width: 16),
      Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: _pills(context)),
    ]);
  }

  List<Widget> _pills(BuildContext context) {
    final c = AppColors.of(context);
    final model = app.loadedModel?.displayName;
    return [
      if (model != null) _Pill(icon: Icons.memory, color: c.mint, text: model),
      _Pill(
        icon: app.routingLabel == null ? Icons.lock_outline : Icons.cloud_queue,
        color: app.routingLabel == null ? c.mint : c.blue,
        text: app.routingLabel == null ? tr('Alles lokal') : app.routingLabel!,
      ),
      _Pill(
        icon: Icons.translate,
        color: c.violet,
        text: isEnglish ? 'Auf Deutsch umstellen' : 'Switch to English',
        onTap: () => app.setLanguage(isEnglish ? 'de' : 'en'),
      ),
    ];
  }

  // ------------------------------------------------- Begrüßung

  Widget _hero(BuildContext context, String greet, bool noModel, bool wide) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    return Column(children: [
      _mark(context, 56),
      const SizedBox(height: 16),
      Text(
        noModel ? tr('Willkommen bei Belvin') : '$greet! ${tr('Woran arbeiten wir?')}',
        style: t.headlineSmall?.copyWith(fontSize: wide ? 30 : 24, fontWeight: FontWeight.w700, letterSpacing: -0.3),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 8),
      Text(
        noModel
            ? '${tr('Dein KI-Agent läuft auf diesem Gerät. Der Systemcheck prüft dein Gerät und lädt das passende Modell – ')}${tr('oder du bindest einen eigenen Server bzw. Cloud-Anbieter an.')}'
            : app.canChat
                ? tr('Frag etwas, häng eine Datei an, sprich mit mir – oder gib mir eine Aufgabe.')
                : tr('Wähle ein Modell, um zu starten.'),
        textAlign: TextAlign.center,
        style: t.bodyLarge?.copyWith(color: c.muted),
      ),
      const SizedBox(height: 14),
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: _pills(context)),
    ]);
  }

  // ------------------------------------------------- Schnellstart

  Widget _quickActions(BuildContext context, bool wide) {
    final c = AppColors.of(context);
    final items = [
      (Icons.graphic_eq, tr('Gespräch'), tr('Einfach losreden'), c.mint, c.mintSoft, () => openConversation(context)),
      (Icons.phone_forwarded_outlined, tr('Anrufen lassen'), tr('Belvin telefoniert für dich'), c.blue, c.blueSoft, () => openCallAssistant(context)),
      (Icons.travel_explore, tr('Recherche'), tr('Gründlich im Web suchen'), c.amber, c.amberSoft, () => _insert('/recherche ')),
      (Icons.extension_outlined, tr('Extensions'), tr('Skills, Automatisierung, Gadgets'), c.violet, c.violetSoft, () => openSection(context, AppSection.extensions)),
    ];
    return LayoutBuilder(builder: (context, box) {
      final cols = box.maxWidth >= 640 ? 4 : 2;
      final w = (box.maxWidth - (cols - 1) * 10) / cols;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (icon, title, sub, fg, bg, onTap) in items)
          SizedBox(
            width: w,
            child: _HoverCard(
              onTap: onTap,
              color: bg.withValues(alpha: 0.55),
              border: fg.withValues(alpha: 0.25),
              child: Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: fg.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(11)),
                  child: Icon(icon, size: 20, color: fg),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: Theme.of(context).textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(sub, style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ]),
            ),
          ),
      ]);
    });
  }

  // ------------------------------------------------- Ideen nach Themen

  Widget _ideas(BuildContext context, bool wide, {int? cols}) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final topics = _topics;
    final topic = topics[_topic.clamp(0, topics.length - 1)];
    final accents = [c.mint, c.blue, c.violet, c.amber];
    final accent = accents[_topic % accents.length];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _SectionTitle(tr('Ideen zum Ausprobieren'), trailing: tr('Tippen setzt den Text ins Eingabefeld')),
      const SizedBox(height: 10),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (var i = 0; i < topics.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: Icon(topics[i].icon, size: 16, color: i == _topic ? accent : c.muted),
                label: Text(topics[i].label),
                selected: i == _topic,
                showCheckmark: false,
                onSelected: (_) => setState(() => _topic = i),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: LayoutBuilder(
          key: ValueKey(_topic),
          builder: (context, box) {
            final n = cols ?? (box.maxWidth >= 640 ? 3 : 1);
            // schmal (Handy): Karten nebeneinander zum Wischen statt untereinander → weniger Scrollen
            final swipe = cols == null && box.maxWidth < 640;
            final w = swipe ? math.min(260.0, box.maxWidth * 0.78) : (box.maxWidth - (n - 1) * 10) / n;
            return _flow(swipe, 10, [
              for (final idea in topic.ideas)
                SizedBox(
                  width: w,
                  child: _HoverCard(
                    onTap: () => _insert(idea.prompt),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(color: accent.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(9)),
                          child: Icon(idea.icon, size: 17, color: accent),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(idea.title, style: t.titleSmall)),
                        IconButton(
                          tooltip: tr('Gleich senden'),
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          icon: Icon(Icons.arrow_upward_rounded, color: c.muted),
                          onPressed: () => app.send(idea.prompt),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      Text(idea.prompt, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: c.muted)),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      ),
    ]);
  }

  // ------------------------------------------------- Skills

  Widget _skills(BuildContext context, bool wide, {int? cols, int? max}) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final all = app.skills.enabled;
    if (all.isEmpty) return const SizedBox.shrink();
    // eigene zuerst, dann die Basis-Skills in der Reihenfolge der Kurzbeschreibungen (beliebteste vorne)
    final order = _skillPitch.keys.toList();
    int rank(Skill s) => order.contains(s.id) ? order.indexOf(s.id) : 999;
    final list = [...all.where((s) => !s.builtin), ...all.where((s) => s.builtin).toList()..sort((a, b) => rank(a).compareTo(rank(b)))]
        .take(max ?? (wide ? 9 : 6))
        .toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _SectionTitle(tr('Skills – fertige Abläufe für dich'),
          action: TextButton(onPressed: () => openSection(context, AppSection.skills), child: Text('${tr('Alle')} (${all.length})'))),
      const SizedBox(height: 10),
      LayoutBuilder(builder: (context, box) {
        final n = cols ?? (box.maxWidth >= 640 ? 3 : 1);
        final swipe = cols == null && box.maxWidth < 640;
        final w = swipe ? math.min(240.0, box.maxWidth * 0.72) : (box.maxWidth - (n - 1) * 8) / n;
        return _flow(swipe, 8, [
          for (final s in list)
            SizedBox(
              width: w,
              child: _HoverCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                onTap: () => _insert('/${s.command} '),
                child: Row(children: [
                  Icon(skillIcon(s.icon), size: 20, color: c.violet),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.builtin ? tr(s.name) : s.name, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(
                        _pitch(s),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(color: c.muted),
                      ),
                    ]),
                  ),
                  Text('/${s.command}', style: t.labelSmall?.copyWith(color: c.faint, fontFamily: 'monospace')),
                ]),
              ),
            ),
        ]);
      }),
    ]);
  }

  /// Raster (umbrechend) oder Wischleiste (eine Zeile, seitlich scrollbar).
  Widget _flow(bool swipe, double gap, List<Widget> items) {
    if (!swipe) return Wrap(spacing: gap, runSpacing: gap, children: items);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < items.length; i++) ...[if (i > 0) SizedBox(width: gap), items[i]],
      ]),
    );
  }

  String _pitch(Skill s) {
    final p = _skillPitch[s.id];
    if (p != null) return tr(p);
    final w = s.when.replaceFirst(RegExp(r'^Wenn ich\s+', caseSensitive: false), '').trim();
    return w.isEmpty ? '/${s.command}' : w[0].toUpperCase() + w.substring(1);
  }

  // ------------------------------------------------- Tipp

  Widget _tipCard(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    final tips = _tips;
    final (text, icon, article) = tips[_tip % tips.length];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: c.amberSoft.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(Ui.r),
        border: Border.all(color: c.amber.withValues(alpha: 0.25)),
      ),
      child: Row(children: [
        Icon(Icons.lightbulb_outline, size: 20, color: c.amber),
        const SizedBox(width: 10),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Row(key: ValueKey(_tip), children: [
              Icon(icon, size: 16, color: c.muted),
              const SizedBox(width: 8),
              Expanded(child: Text(text, style: t.bodyMedium)),
            ]),
          ),
        ),
        if (article != null)
          TextButton(onPressed: () => openHelp(context, article: article), child: Text(tr('Mehr'))),
        IconButton(
          tooltip: tr('Nächster Tipp'),
          icon: const Icon(Icons.chevron_right),
          onPressed: () => setState(() => _tip = (_tip + 1) % math.max(1, tips.length)),
        ),
      ]),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.trailing, this.action});
  final String text;
  final String? trailing;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Text(text.toUpperCase(), style: t.labelMedium?.copyWith(color: c.muted, letterSpacing: 0.8, fontWeight: FontWeight.w600)),
      const SizedBox(width: 10),
      if (trailing != null) Expanded(child: Text(trailing!, style: t.bodySmall?.copyWith(color: c.faint), overflow: TextOverflow.ellipsis)),
      if (trailing == null) const Spacer(),
      if (action != null) action!,
    ]);
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.color, required this.text, this.onTap});
  final IconData icon;
  final Color color;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Text(text, style: t.labelMedium?.copyWith(color: onTap == null ? null : color, fontWeight: onTap == null ? null : FontWeight.w600)),
      ]),
    );
    return onTap == null ? pill : InkWell(borderRadius: BorderRadius.circular(99), onTap: onTap, child: pill);
  }
}

/// Karte mit leichtem Anheben beim Darüberfahren (Desktop) und Ripple beim Tippen.
class _HoverCard extends StatefulWidget {
  const _HoverCard({required this.child, required this.onTap, this.color, this.border, this.padding = const EdgeInsets.all(12)});
  final Widget child;
  final VoidCallback onTap;
  final Color? color;
  final Color? border;
  final EdgeInsets padding;

  @override
  State<_HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<_HoverCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        transform: Matrix4.translationValues(0, _hover ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: widget.color ?? c.raised,
          borderRadius: BorderRadius.circular(Ui.r),
          border: Border.all(color: _hover ? c.borderStrong : (widget.border ?? c.border)),
          boxShadow: _hover ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 14, offset: const Offset(0, 4))] : const [],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(Ui.r),
            onTap: widget.onTap,
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// Ideen, Skills und Tipps als eigene Seite – im Design „Begleiter“ über das Schnellmenü erreichbar.
void openIdeas(BuildContext context) {
  // Ideen sind jetzt ein Reiter der Skills-Seite
  Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const SkillsPage(filter: 'ideas')));
}
