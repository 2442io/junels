// Versionsverlauf und App-Protokoll.

import 'dart:io';

import 'package:flutter/material.dart';

import 'theme.dart';
import 'update_page.dart';
import 'package:flutter/services.dart';

import '../state/native_files.dart';
import '../state/voice_service.dart';
import '../version.dart';
import 'quick_nav.dart';
import 'ask_delete.dart';

const changelog = <(String, List<String>)>[
  ('1.279.0', [
    'Standup mit deinem Team: Jeder berichtet mit eigener Stimme, du redest dazwischen, entscheidest und vergibst Aufträge. Danach steht alles im Teambereich, mit dem Zeichen Voice',
    'Ziel des Teams: einmal unter Regeln festlegen, dann berichtet jeder, was dafür zählt. Vor jedem Standup wählst du das Thema für heute',
    'Auf Wunsch läuft das Standup zu fester Zeit still als Bericht. Jeden Team-Bericht kannst du auch mit Stimme durchgehen',
  ]),
  ('1.278.1', [
    'Abläufe und Routinen arbeiten nicht mehr mit einem fremden Agent: Ohne eigenen Agent übernahmen sie den Standard oder den des offenen Chats. So fragte ein Behörden-Agent bei den Tech-News nach dem Bescheid',
    'Ein Schritt ohne Auftrag nimmt seinen Titel als Auftrag. Kommen nur Rückfragen statt eines Ergebnisses, versucht es Belvin einmal neu',
  ]),
  ('1.278.0', [
    'Leitung und Mitglieder sind gleich: Jeder lässt sich austauschen, bearbeiten und klonen, über „⋮“ in der Zeile oder oben auf seiner Seite. Klonen geht auch, wenn das Team voll ist',
    'Auch Belvin als Leitung lässt sich einstellen: Schreib dazu, wie er dieses Team leiten soll. Ein Klon von ihm wird ein eigener Agent',
    'Agent austauschen mit neuer Auswahl: alle Agents mit Figur und Aufgabe, mit Suche, und mit „Rückgängig“',
    'Abgleich zwischen Mac und Android läuft wieder: Ein einzelner Eintrag zu erledigten Freigaben konnte ihn ganz anhalten',
    'Team-Ergebnisse gehen beim Abgleich nicht mehr verloren. Fehlende holt Belvin aus dem Chat in den Verlauf zurück',
  ]),
  ('1.277.0', [
    'Jeder Agent hat jetzt ein Gesicht: eine eigene Figur mit Belvins Form, dazu Name und Stimme, die zusammenpassen. Belvin schlägt sie vor, unter Agent › Mitglieder übernimmst oder änderst du sie',
    'Teambereich neu: oben deine Agents, darunter Berichte, Mitglieder und Regeln. Am Mac stehen Teams, Liste und Bericht nebeneinander',
    'Ergebnis eines Teams neu: das Team-Rad mit den Figuren, eine Karte für das gewählte Mitglied, daneben Ergebnis, Berichte, Prüfung und Ablauf. Auch während das Team arbeitet',
    'Bessere Aufteilung: Lässt die Leitung jemanden aus, fordert Belvin den Teilauftrag nach. Bisher bekam dann jeder den ganzen Auftrag, das dauerte lange',
    'Widersprüche im Ergebnis werden erkannt, etwa wenn ein Favorit zugleich als Enttäuschung genannt wird. „Klären lassen“ macht daraus eine neue Version, ohne dass das ganze Team noch einmal arbeitet',
    'Tabellen sind jetzt echte Tabellen: Text bricht um, keine Sternchen mehr, Zahlen stehen rechts',
  ]),
  ('1.276.1', [
    'Neue Version: Der Hinweis oben ist jetzt dieselbe gelbe Karte wie im Schnellmenü, mit „Zum Update“ und „Später“ (5 Minuten bis 1 Woche)',
    'Gelber Punkt bei Wartung und bei „Updates & Neuigkeiten“, wenn eine neue Version bereitsteht',
  ]),
  ('1.276.0', [
    'Tablet und Mac: Alle Seiten nutzen die volle Breite, mit demselben Rand links und rechts – Startseite, Chat, Voice, Agent, Zeitlauf, Dokumente, Skills und Einstellungen',
    'Beim Wechsel zwischen Start, Chat, Voice und Agent bleibt das Menü links stehen, die Seite wechselt sofort',
    'Belvin bleibt beim Wechsel im Eingabefeld sitzen und springt nicht mehr in die Ecke',
  ]),
  ('1.275.0', [
    'Agent oder Skill auf einen Blick: Agents haben überall einen gelben Kreis mit Figur, Skills ein violettes Quadrat mit Puzzleteil. Die Auswahl im Team sagt dazu, was du gerade wählst',
    'Agents duplizieren: im Team mit einem Tipp, mit Anleitung, Aufgabe und Rechten. Auch bei „Agent für diesen Chat“',
    'Vor dem Löschen fragt Belvin jetzt überall nach: bei Agents, Chats, Notizen, Quellen, Zugängen, Modellen, Beobachtungen und mehr',
    'Im Team wählst du dabei, ob der Agent nur das Team verlässt oder ganz gelöscht wird',
  ]),
  ('1.274.0', [
    'Dashboard auf Android umgedreht: oben „Kommt noch“ mit Anzahl, darunter groß „Jetzt“ mit allem, was offen oder neu ist, unten „Vergangen“. Antippen klappt auf',
    'Agents anlegen lassen: Beschreib, was er können soll, Belvin schreibt Anleitung und wählt Werkzeuge. Unter Agent, im Team beim Hinzufügen und bei „Agent für diesen Chat“. Im Chat geht es auch: „Erstell mir einen Agent, der …“',
    'Kein ständiges „Modell lädt“ mehr: Belvin merkt sich mehrere Vorbereitungen im Arbeitsspeicher. Wechselt er zwischen Chat, Plan und Kontrolle, rechnet er nicht jedes Mal von vorn',
    'Nach dem Start kannst du sofort fragen. Die Vorbereitung im Hintergrund macht Platz für deine Frage',
    'Am Mac bleibt das geladene Modell geladen, Belvin wechselt nach einer Pause nicht mehr von selbst zurück',
    'Am Mac wird Belvin während einer Antwort oder Routine nicht mehr vom System gebremst',
    'Die Mitteilung nach einem Update sagt jetzt, was los ist, und meldet ihr Symbol bei macOS neu an',
  ]),
  ('1.273.1', [
    'Die Internet-Frage kommt jetzt auch bei „Welches Handy empfiehlst du?“ und bei Antworten mit „Stand: März 2025“',
  ]),
  ('1.273.0', [
    'Belvin fragt von sich aus nach dem Internet, wenn sein Wissen zu alt ist: bei Geräten, Preisen, Tarifen, Amtsinhabern und allem mit „aktuell“',
    'Nennt eine Antwort selbst einen alten Stand, fragt Belvin, ob er nachsehen und sie neu schreiben soll',
    'Sagst du Nein, antwortet er mit seinem Wissen, weist auf den Stand hin und fragt in diesem Chat 15 Minuten nicht wieder',
  ]),
  ('1.272.0', [
    'Belvin versteht Nachsätze: „Wir haben 2027, nutze das Internet“ gilt jetzt für deine vorige Frage. Vorher hat er nach genau diesen Wörtern gesucht',
    'Kein Daumen mehr als Antwort, wenn du eine Suche willst',
    '„/begleiten finde die besten …“ ohne Webseite sucht jetzt im Web und antwortet mit Quellen, statt aus dem Gedächtnis',
    'Bedienungshilfe auf Android: Schritt für Schritt mit Bildern. Den nächsten Handgriff blendet Belvin auch in den Einstellungen ein und merkt, wenn du zurück bist',
  ]),
  ('1.271.1', [
    'Android verweigert die Bedienungshilfe? „Gerät steuern“ führt jetzt in drei Schritten durch das Freischalten',
    'Dashboard auf Android: Alle Texte am Tagesfaden beginnen auf derselben Linie',
  ]),
  ('1.271.0', [
    'Neues Dashboard auf Android: ein Faden durch den Tag. Oben, was war, in der Mitte „Jetzt“, darunter, was kommt',
    'Jede Sache steht nur noch einmal da. Die Morgen-Übersicht zum Beispiel war vorher dreimal zu sehen',
    'Farbe und Symbol zeigen, woher etwas stammt: Chat blau, Voice grün, Agent gelb, Routine violett. Tipp oben auf eine Kategorie, dann siehst du nur sie',
    'Gelesene Routines rücken in eine Zeile zusammen, Gestern auch. Antippen klappt sie auf',
    'Der Knopf „Neu“ an einer Sache öffnet Antworten, Gelesen und Später',
  ]),
  ('1.270.0', [
    'Skills aufgeräumt: ein Menüpunkt, drei Reiter. „Skills“ rufst du auf, „Routines“ laufen von selbst, „Interactives“ haben eine eigene Oberfläche',
    'Routines sammeln alles mit Uhrzeit oder Auslöser: geplante Aufgaben, Beobachtungen und Abläufe, die von selbst starten',
    'Interactives hießen bisher Gadgets. Deine eigenen sind alle noch da, samt Einträgen',
    'Gibst du einem Skill eine Uhrzeit, steht er danach bei den Routines',
    'Die Suche auf der Seite geht über alle drei Reiter',
  ]),
  ('1.269.0', [
    'Neu: Belvin am ganzen Gerät. Auf Android schwebt er als Symbol am Bildschirmrand, egal was offen ist, am Mac über allen Fenstern und in der Menüleiste',
    'Antippen und fragen, was du gerade siehst: zusammenfassen, einen Termin daraus machen, etwas in einer anderen App erledigen. Schreiben oder sprechen',
    'Android: Belvin liest, tippt und blättert jetzt überall, wo du es erlaubst. Einrichten unter Agent → Gerät steuern',
    'Du siehst jeden Schritt über der App und kannst jederzeit stoppen. Vor Senden, Kaufen und Löschen fragt Belvin, mit „Ändern“ sagst du, was anders sein soll',
    'Ist eine App noch nicht erlaubt, fragt Belvin einmal nach, statt still aufzuhören. Das gilt auch am Mac',
    'Bank, Bezahlen, Shops, Einstellungen und Passwortfelder bleiben gesperrt',
  ]),
  ('1.268.0', [
    '„Öffne Chrome und gehe auf orf.at“ öffnet jetzt wirklich Chrome mit der Seite. Öffnen geht mit jeder installierten App',
    '„Öffne Spotify und spiel …“: Belvin prüft, ob wirklich etwas läuft, und drückt sonst selbst auf Play (Android)',
    'Webseiten: Nennst du eine Rubrik, geht Belvin über das Menü dorthin, zum Beispiel ORF → Sport → Fußball. Vorher antwortete er aus der Startseite',
    'Ein Fach-Assistent als Standard mischt sich nicht mehr in andere Aufträge ein (Fragen nach Fristen bei „Schau auf orf.at“)',
    'Cookie-Fenster ohne „Ablehnen“: Belvin fragt dich einmal je Website und merkt sich die Antwort',
    'Mac steuern: Die Rückfrage vor einem Klick heißt jetzt „Darf Belvin das tun?“ statt „Darf Belvin ins Internet?“',
    'Belvin verdeckt am Tablet nicht mehr die Symbole im Eingabefeld',
  ]),
  ('1.267.0', [
    'Neue Startseite: oben, was auf dich wartet, darunter je eine Karte für Chat, Voice und Agent mit dem letzten Stand, dann deine Sachen mit Ordnern und Suche',
    '„Dein Tag“ rechts am Mac, am Handy als Karte: was war, was läuft, was kommt. Lässt sich einklappen, Belvin merkt sich das',
    'Eine Eingabe für alles: Startseite, Chat, Voice und Agent haben dasselbe Feld mit denselben Möglichkeiten',
    'Das Feld ist flacher: Datei, Skill, Vorlage, Mitschrift, Team, KI, Internet, Antwort und Assistent sind Symbole. Fahr darüber, dann steht da, was sie tun (am Handy lange drücken)',
    'Ein runder Knopf: leer startet er das Gespräch, mit Text sendet er',
  ]),
  ('1.266.1', [
    'Mac steuern: Die Probeläufe gehen, sobald die Bedienungshilfen erlaubt sind. Die Bildschirmaufnahme ist nur noch ein Zusatz.',
    'Mac steuern: Belvin startet seinen Helfer nach einer neuen Freigabe selbst neu. Vorher blieb der Punkt „Bildschirmaufnahme“ offen.',
  ]),
  ('1.266.0', [
    'Neues Menü mit drei Bereichen: Chat, Voice und Agent. Jedes Ziel steht genau einmal da, mit einem Satz, was dahinter steckt',
    'Handy: Im Schnellmenü schaltest du oben zwischen den Bereichen um. Es öffnet sich dort, wo du zuletzt warst',
    'Mac: schmale Leiste links, jeder Bereich hat eine eigene Seite mit den wichtigsten Wegen und deinen letzten Sachen',
    'Neu am Mac: „Mac steuern“ mit Einrichten in einem Schritt, drei Probeläufen und den erlaubten Programmen',
    '„Mehr“ (drei Punkte) sammelt Einstellungen, Updates, Aktivität, Auswertung, Hilfe und die Tour',
  ]),
  ('1.265.0', [
    'Mitschrift: Oben steht die Zusammenfassung, darunter das ganze Original zum Nachlesen, mit Sprechern und Zeitmarken',
    'Neu: Todos aus der Mitschrift. Belvin schlägt sie mit Zuständigen und Frist vor, du übernimmst einzelne oder alle',
    'Übernommene Todos stehen im Zeitlauf, mit Frist als Erinnerung. Abhaken geht dort und in der Mitschrift',
    'Aus jeder Stelle im Original machst du mit einem Tipp ein eigenes Todo. Umgekehrt zeigt ein Todo, wo es im Gespräch vorkam',
    'Lange Gespräche liest Belvin Teil für Teil, damit nichts abgeschnitten wird',
    'Ältere Mitschriften: „Zusammenfassung und Todos erstellen“ holt das nach',
  ]),
  ('1.264.1', [
    'Skills, die eine WhatsApp schreiben, legen sie jetzt als Karte vor: ansehen, bearbeiten, in WhatsApp öffnen. Wetterbericht und Ankündigungen stehen nicht mehr dazwischen',
    'Findet Belvin den Kontakt nicht, liegt die Nachricht trotzdem bereit. Den Empfänger wählst du in WhatsApp',
    'Lange Aufträge, etwa eingefügte Texte, zeigen vier Zeilen. „Ganz anzeigen“ klappt den Rest auf, die Antwort steht gleich darunter',
    'Dein Auftrag nutzt die ganze Breite: Bearbeiten, Wiederholen und Kopieren sitzen jetzt in der Zeile darüber',
    'Ein Chat öffnet sich beim letzten Auftrag statt an einer zufälligen Stelle',
  ]),
  ('1.264.0', [
    'Neu: Zeitlauf. Benachrichtigungen, Ergebnisse und Verlauf sind jetzt ein Ort, am Handy und am Mac. Jede Sache steht nur einmal da',
    'Ein Faden zeigt die Zeit: blau kommt noch, weiß ist jetzt, grau war früher. Offen ist nur, was heute war',
    'Früheres ist eingeklappt: nach Tagen, dann nach Wochen, Monaten und Jahren. Aufklappen mit einem Tipp',
    'Was sich wiederholt, etwa die täglichen Nachrichten, steht je Woche oder Monat nur einmal da. Die anderen Ausgaben findest du darunter',
    '„Kommt noch“ zeigt Termine, Erinnerungen, geplante Aufgaben und Verschobenes, das Nächste direkt über „Jetzt“',
    'Ganz oben steht gelb, was auf dich wartet. „neu“ gilt je Ergebnis, bis du es öffnest, und auf allen Geräten',
    'Mac: Ergebnisse liest du rechts neben der Liste',
  ]),
  ('1.263.0', [
    'Behoben: Abläufe und geplante Aufgaben übernehmen nicht mehr die Anweisung eines Chat-Profils. Fragt das Modell trotzdem nach einem Dokument, statt den Auftrag zu erledigen, versucht es Belvin noch einmal und meldet sonst einen Fehler',
    'Ergebnisse aus Abläufen zeigen ihre Quellen. Gibt es zu einer Meldung keine, steht das als Hinweis dabei',
    'Gelesen, freigegeben und verschoben gilt auf Mac und Handy: Belvin gleicht das nach wenigen Sekunden ab und sieht jede Minute nach, solange die App offen ist',
    'Öffnest du einen Chat oder die Ergebnisse, gelten auch die Benachrichtigungen dazu als gelesen. Sie verschwinden auch aus der Mitteilungsleiste',
    'Beim Abgleich überschreibt ein älterer Stand keinen neueren Chat mehr',
  ]),
  ('1.262.0', [
    'Nichts geht doppelt hinaus: Bricht die Verbindung beim Senden einer E-Mail ab, steht dort „Unklar, ob gesendet“ statt „Nicht gesendet“. Belvin sendet nicht von selbst nochmals, du entscheidest',
    'Web-Aufträge: Wurde schon auf „Buchen“ oder „Absenden“ gedrückt und dann unterbrochen, sieht Belvin zuerst nach, ob es geklappt hat. Findet es keine Bestätigung, fragt es dich',
    'Dein Ja gilt nur für das, was du gesehen hast: Vor jedem verbindlichen Klick liest Belvin die Seite noch einmal. Haben sich Preis, Datum oder Uhrzeit geändert, zeigt es den Unterschied und fragt neu',
    'Begleiten: Ein Schritt ist erst erledigt, wenn die Seite es zeigt. Der Beleg, etwa die Buchungsnummer, steht darunter. Ohne Beleg steht dort „nicht bestätigt“',
    'Begleiten: Vor einem verbindlichen Knopf fragt Belvin nur noch einmal statt zweimal',
  ]),
  ('1.261.0', [
    'Belvin zeigt ab und zu, dass sein Menü in ihm steckt: Sein Punkt teilt sich in sechs Punkte, im leeren Eingabefeld steht kurz „Tipp mich an: dein Menü“. Höchstens einmal pro Woche, nie während du schreibst, sprichst oder Belvin arbeitet. Abschaltbar unter Einstellungen › Darstellung',
    'Schnellmenü: Verlauf steht jetzt neben den Benachrichtigungen statt unter „Teams“, Dashboard oben bei Schreiben und Sprechen',
    'Mac: Auch der Belvin links oben in der Leiste öffnet das Schnellmenü',
  ]),
  ('1.260.0', [
    'Haru-4B steht jetzt am Mac auch bei den Modellen: im Systemcheck und unter Einstellungen › Modelle, mit Laden, Ein/Aus und Löschen. Bisher war es nur in den Gesprächs-Einstellungen zu finden',
    'Bilder ansehen und Klicken am Bild gehen am Mac auch, wenn dein Sprachmodell keine Bilder sieht, etwa Qwen 4. Dann schaut Qwen3-Omni, sofern es fürs Gespräch eingerichtet ist',
  ]),
  ('1.259.0', [
    'Mac bedienen: Belvin prüft jeden Knopf direkt vor dem Klick noch einmal. Ist inzwischen ein anderes Fenster offen oder heißt der Knopf anders, klickt es nicht',
    'Mac bedienen: Nach jedem Klick schaut Belvin, ob sich etwas getan hat. Wenn nicht, sagt es das und klickt nicht blind ein zweites Mal',
    'Mac bedienen: Knöpfe drückt Belvin möglichst ohne deine Maus, ein eigener grüner Zeiger zeigt die Stelle. Braucht es die Maus doch, stellt es sie danach zurück. Tippst du selbst, wartet es',
    'Neu am Mac: „Zeig Nummern“ heftet Nummern an die Knöpfe des Fensters, „Klick 2“ drückt den passenden – per Stimme oder Text, ohne Sprachmodell',
    'Mac bedienen: Zeigt eine App keine lesbaren Knöpfe, sucht das Bildmodell die Stelle am Bildschirmfoto. Vor so einem Klick fragt Belvin immer',
    'Mac bedienen im Gespräch: Freigaben sagst du mit der Zahl am Bildschirm, etwa „Erlauben 47“',
  ]),
  ('1.258.0', [
    'Agent-Team am Mac rechnet mit dem Modell am Gerät statt über die 2442 API: Die nimmt nur kurze Fragen, dadurch gingen die meisten Beiträge verloren',
    'Das Team liest auch die eigenen Produkte, auf die eine Seite verweist, und prüft einen Vorschlag gegen deren Funktionsseite',
    'Team-Ergebnisse beginnen mit dem Ergebnis, nicht mit einer Erklärung, was am Entwurf falsch war',
    'Nachfragen wie „die vom Team beschriebenen Inhalte“ kennen die Antwort davor',
  ]),
  ('1.257.0', [
    'Begleiten neu geordnet: oben Ziel und Stand, darunter groß die Schritte, die Seite oder der Chat. Bist du dran, steht das gelb ganz oben',
    'Begleiten am Mac: links Plan und Gespräch, rechts die Webseite',
    'Was du am Dashboard schreibst, beginnt immer eine neue Sache. Fortgesetzt wird nur, wenn du „Weiter in …“ antippst',
    'Unter Antworten stehen keine fremden Shop-Angebote mehr, etwa Ohrstecker bei der Suche nach einem Fernseher',
    'Kündigt eine Antwort eine Suche nur an, führt Belvin sie jetzt auch durch',
    'Agent-Team hat am Mac einen eigenen Punkt in der linken Leiste, im Schnellmenü steht es unter „Teams“',
    'Das Team sieht zuerst nach, was es schon gibt: Es liest die genannte Seite samt Funktions- und Preisseiten und sucht nach Anbietern am Markt',
    'Der Prüfer sucht jetzt selbst im Web. Er sagt, was es schon gibt, was sich von anderen lernen lässt und was fehlt. Danach bessert das Team nach',
    'Punkte von 0 bis 100 nach fünf festen Kriterien: Auftrag erfüllt, Belegt, Neu statt schon da, Umsetzbar, Verständlich',
    'Alle Team-Ergebnisse auf einer Seite: suchen, ansehen, nochmal prüfen, als neue Version beauftragen und Versionen nebeneinander vergleichen',
  ]),
  ('1.256.0', [
    'Aus der Übersicht wird das Dashboard: „Wartet auf dich“, „Läuft gerade“ und „Neu für dich“',
    'Jede Karte sagt, woher sie kommt: Skill, Automatisch, Ablauf, Beobachtung, Team, Agent, Begleitung, Erinnerung oder Gedächtnis',
    'Direkt auf der Karte antworten, freigeben, verschieben, beenden oder als gelesen markieren. Bei Freigaben siehst du vorher den ganzen Entwurf',
    'Ein neuer Chat ist jetzt wirklich leer. Offene Sachen stehen nur noch auf dem Dashboard',
    'Von dir gestoppte Antworten melden sich nicht mehr als offen',
  ]),
  ('1.255.0', [
    'Gelbe Karte im Schnellmenü: Begleitungen lassen sich dort beenden, Freigaben verwerfen und Merk-Vorschläge ablehnen. Beenden und Verwerfen mit „Rückgängig“',
    'Begleitungen, bei denen seit einem Tag nichts passiert ist, ruhen: Sie zählen nicht mehr mit und tauchen nicht mehr auf. Im Chat geht es jederzeit weiter',
    'Recherche: Belvin öffnet nur noch Treffer, die zu deiner Suche passen. Werbung, Doppeltes und Fremdes lässt er weg',
    '/research ist jetzt dasselbe wie /recherche. Vorher sprang ein anderer Skill ein, der sich durch Google geklickt hat',
  ]),
  ('1.254.0', [
    'Behoben: „Mir steht kein Browser-Werkzeug zur Verfügung“. Lange Aufträge über die 2442 API kamen ohne Werkzeugliste an. Aufträge, die suchen oder etwas bedienen, macht jetzt das Modell am Gerät',
    'Listen nachschlagen: „Suche Testberichte für diese neun Fernseher“ sucht jeden Eintrag einzeln und sagt dazu, wo nichts zu finden war',
    'Gespräch am Mac: Scheitert der Start der Echo-Unterdrückung, versucht Belvin es noch einmal. Bisher blieb Haru dann bis zum Neustart aus',
  ]),
  ('1.253.0', [
    'Haru-4B ist am Mac jetzt fester Teil des Gesprächs, kein Versuch mehr. Solange ihr redet, brauchst du Belvins Namen nicht zu sagen; erst nach zwei Minuten Stille wieder',
    'Links im Gespräch: „Gib mir den Link“ zeigt die gefundene Seite zum Antippen und Kopieren. Belvin nimmt nur Adressen, die er wirklich gefunden hat, und versteht auch „Ul“ oder „Uhrlein“ als URL',
    'Fragen, ob etwas giftig oder verträglich ist, schlägt Belvin immer nach. Entwarnung gibt er nur, wenn eine Quelle sie ausdrücklich gibt',
    'Behoben: Plaudereien standen im Verlauf als einzelne Karten neben dem Gespräch und in falscher Reihenfolge. Jetzt bleibt alles beisammen, mit der Uhrzeit, zu der du gesprochen hast',
    'Behoben: „Bauhaus“ löste die Suche nach Häusern aus, und kam vom Modell keine Antwort, blieb es dabei',
  ]),
  ('1.252.0', [
    'Behoben: Fragen zu Pension, Steuer und Behörden beantwortet Belvin für dein Land. Er schlägt bei amtlichen Stellen nach, und eine Antwort mit Regeln aus einem anderen Land bekommst du nicht mehr zu sehen',
    'Anhalten und Umlenken: Neben „Abbrechen“ steht jetzt „Anhalten“. Danach geht es weiter wie bisher – oder du schreibst, was sich ändert, und Belvin arbeitet damit weiter. Gilt im Chat, beim Begleiten und für Teams',
    'Vorher und Nachher: Bevor Belvin einen Termin oder eine Datei ändert, siehst du beides. Überarbeitete Entwürfe zeigen unter „Was ist anders?“ jede Änderung',
    'Entwürfe sagen vor dem Tippen, was der Knopf auslöst: gleich verschicken oder nur öffnen',
    'Überschneiden sich Termine, lässt sich der Verschiebe-Vorschlag direkt in den Benachrichtigungen ansehen und annehmen',
    'Geführter erster Auftrag für den Einstieg, jederzeit unter Einstellungen › Geführter Auftrag',
  ]),
  ('1.251.0', [
    'Mac und Tablet im neuen Design: weiche Flächen statt Kästchen, dasselbe Schnellmenü wie am Handy. Team-Rad, Wissensnetz und Ablauf-Karte bleiben, wie sie waren',
    'Benachrichtigungen: Liegt eine neue Version bereit, steht sie ganz oben – mit einem Tipp zum Update',
    'Schnellmenü: eigener Knopf für die Benachrichtigungen, mit Zahl',
    'Vorschläge unter der Antwort nur noch, wenn sie passen – nach dem Wetter zum Beispiel „Und morgen?“ statt „Gib mir ein Beispiel“',
  ]),
  ('1.250.0', [
    'Schnellmenü: „Später“ fragt jetzt, wann – 5 oder 10 Minuten, 1 oder 5 Stunden, 1 Tag oder 1 Woche. Bis dahin ist die Sache weg von Karte, Startbild und Zahl, dann meldet sie sich mit einer Mitteilung. „Nur überspringen“ blättert wie bisher weiter',
    'Hilfe beim Umsetzen: Unter einer Anleitung (z. B. von deinem Team) steht „Hilf mir beim Umsetzen“. Schritt wählen oder „Hilf mir bei Schritt 3“ schreiben – Belvin sucht die passende Seite und geht sie mit dir durch. Geht ein Schritt nicht online, bekommst du einen Entwurf oder eine Checkliste',
    'Gespräch am Handy schneller: Rechnet deine Stimme dort zu lange, liest ab dem nächsten Gespräch eine Stimme vor, die sofort spricht. In den Gesprächs-Einstellungen kannst du deine gewählte Stimme trotzdem behalten',
    'Wetter versteht jetzt Berge („am Hochkönig“, „auf der Rax“) und Nachfragen wie „Und morgen?“ – statt das Wetter für deinen Heimatort zu nennen',
    'Benachrichtigungen: „Erledigt“ ist ein Knopf mit „Rückgängig“ statt eines Schiebers, daneben „Später“ mit Zeitauswahl',
    'Behoben: In langen Anleitungen rutschte ab Punkt 10 der Punkt hinter der Zahl in die nächste Zeile',
  ]),
  ('1.249.0', [
    'Gespräch am Handy neu: Was gesagt wurde, steht groß und frei lesbar oben. Belvin, Skill und Mikrofon sind unten beim Daumen, darunter „Unterbrechen“ und „Beenden“',
    'Begleiten am Handy neu: Ziel und Stand auf einen Blick, der Weg als Linie mit Häkchen. Bist du dran, wird es gelb',
    'Alle übrigen Seiten am Handy haben jetzt dieselben weichen Flächen ohne Umrandungen. Team-Rad, Wissensnetz und Ablauf-Karte bleiben, wie sie waren',
    'Freigaben: Auf dem Startbild und bei „Team & Freigaben“ steht „Ansehen“. Du siehst immer den ganzen Entwurf, bevor etwas hinausgeht',
    'Behoben: Beim Drehen des Handys bleibt der getippte Text erhalten. Die Tour „nur letzte Version“ zeigt wieder die neueste Version',
  ]),
  ('1.248.0', [
    'Startbild und Chat am Handy sind ruhiger: weiche Flächen statt umrandeter Kästchen. Nur die eine Sache, die dich als Erstes braucht, ist gelb – wie im Schnellmenü',
    'Was eine Antwort von dir braucht, steht vor dem, was nur schiefging',
    'Freigaben im Chat heben sich klar ab, und unter dem Titel steht, ob Belvin arbeitet oder auf dich wartet',
  ]),
  ('1.247.0', [
    'Neues Schnellmenü am Handy: Oben steht die eine Sache, die als Nächstes auf dich wartet. „Später“ zeigt die nächste, Erinnerungen und Merkvorschläge erledigst du gleich dort',
    'Darunter Schreiben, Sprechen, Agent und Scannen, dann sechs Bereiche. Ein Tipp öffnet den Bereich im Menü, der Pfeil führt zurück',
    'Ein Feld für alles: Tippen durchsucht Menü, Hilfe, Chats und Wissen, Senden fragt Belvin',
  ]),
  ('1.246.0', [
    'Endkontrolle für jede Antwort, auch von Teams und Skills: Datumsangaben, Fristen, Wochentage, Rechnungen, Tabellensummen, doppelte Einträge, verlangte Anzahl, Preisgrenze und verlangte Quellen werden nach festen Regeln geprüft – ohne Modell',
    'Eindeutige Fehler werden gleich berichtigt, z. B. „6 Monate im Voraus (Juni 2026)“ bei einem Termin im Mai 2027. Was sich nicht klären lässt, steht sichtbar unter der Antwort',
    'Nachgeschlagene Antworten: Zahlen und Namen, die in keiner Fundstelle stehen, werden als nicht bestätigt genannt – jetzt auch bei Teams',
    'Die Überarbeitung durch die Kontrolle wird verworfen, wenn sie neue, unbelegte Angaben enthält',
  ]),
  ('1.245.0', [
    'Team-Ansicht im Chat: An jeder Team-Antwort zwischen „Antwort“ und „Team“ umschalten – auch während das Team arbeitet. Du siehst, wen die Leitung warum gerufen hat, wer als Agent oder Skill lief, welche Anleitung und Werkzeuge genutzt wurden und wie lange es dauerte',
    'Von dort in den Zwischenbericht jeder Rolle, in den Verlauf des Teams und zur Team-Seite',
    'Behoben: Ein gleichnamiger Skill (z. B. eine gespeicherte Rolle) hat den Befehl des Teams übernommen – dann lief statt des Teams nur der Skill. Teams haben jetzt Vorrang, der Skill bekommt einen eigenen Befehl',
  ]),
  ('1.244.0', [
    'Links unter Antworten: nur noch Treffer, die zur Frage oder Antwort passen. Eigenwerbung, Anzeigen und Suchvorschläge von Google und anderen Suchmaschinen fallen weg – auch bei früheren Antworten',
    'Quellen nennen die Seiten, die Belvin im Browser wirklich gelesen hat, statt der ersten Links darauf',
    'Werbe-Umleitungen führen direkt zur echten Adresse (z. B. zum Shop)',
  ]),
  ('1.243.0', [
    'Teams: Arbeitsweise wählbar – „Mehrere Agenten“ (wie bisher), „Ein Agent mit Skills“ (die Leitung arbeitet allein und holt je nach Bedarf die passende Rolle als Skill) oder „Agenten mit Skills“ (je Rolle Agent oder Skill)',
    'Jede Rolle kann eine Checkliste und einen festen Skill mit Anleitung und Vorlage bekommen',
    'Rolle als eigenen Skill speichern – dann nutzt du sie auch ohne Team im Chat',
  ]),
  ('1.242.0', [
    'Links werden aufgerufen, bevor du die fertige Antwort siehst: Gibt es die Seite nicht (404, „Dieser Artikel existiert nicht“), kommt der Link nicht in Antwort, Karten oder Quellen. Seiten, die sich nicht prüfen lassen, nennt Belvin',
    'Keine erfundenen Personen: Steht jemand in keiner Quelle, schlägt Belvin nach und sagt sonst ehrlich, dass er nichts gefunden hat. Gilt im Chat, im Gespräch und bei Teams',
    'Vertippt oder von der Autokorrektur verdreht („US Case“, „Uwe Case“)? Belvin erkennt gängige Fachbegriffe und schreibt dazu, wie er dich verstanden hat',
    'Termine vorbereiten und Routinen: Namen und Firmen, die nirgends in deinen Angaben stehen, werden weggelassen',
    'Dieselbe Frage nach „Falsch“ noch einmal gestellt: Belvin schlägt nach, statt die Antwort zu wiederholen',
  ]),
  ('1.241.0', [
    'Versuch am Mac (Apple-Chip, macOS 14): „Reden wie am Telefon“ – das Modell Haru-4B hört und spricht gleichzeitig und übernimmt die Plauderei in Belvins Stimme. Fragen und Aufträge beantwortet weiterhin Belvin. Einschalten in den Gesprächs-Einstellungen (Download 6,2 GB)',
  ]),
  ('1.240.0', [
    'Gespräch: Belvin sagt „mhm“ oder „ja“, während du länger erzählst – in deinen Atempausen, nur mit Echo-Unterdrückung (abschaltbar unter „Kurze Rückmeldung“)',
    'Hineinreden: Belvin wird sofort leiser und hört auf, wenn du weitersprichst. Ein „mhm“ oder „ja genau“ von dir bringt ihn nicht mehr aus dem Satz',
    'Belvin antwortet früher. Hast du nur Luft geholt und sprichst weiter, nimmt er die angefangene Antwort zurück und hört den ganzen Satz',
  ]),
  ('1.239.0', [
    'Ziele: Belvin sucht jetzt selbst, statt dir das Suchen aufzutragen. Bei Grundstück, Haus oder Wohnung öffnet er ImmoScout24.at und willhaben, filtert nach Preis, Fläche und Gegend und zeigt dir die passenden Anzeigen mit Link',
    'Kommt bei einem Ziel, im Chat oder im Team nur der Rat „such selbst auf der Webseite“ heraus, macht Belvin im Browser weiter, bis ein Ergebnis da ist oder er sagen kann, woran es hängt',
    'Belvin wählt passende Skills selbst – auch die mitgelieferten wie Preis-Scout oder Reise-Vergleich, im Chat und bei Zielen',
    'Agent-Teams: Mitglieder arbeiten mit passenden Skills und dürfen Webseiten öffnen und durchsuchen, wenn sie nacheinander arbeiten. Absenden, Anmelden und Kaufen bleiben gesperrt',
  ]),
  ('1.238.1', [
    'Android: Im Hintergrund rechnet Belvin nur noch, wenn ein Auftrag läuft und als Dienst angemeldet ist. Zeitplan, Abgleich und Aufräumen ruhen sonst und werden beim Zurückkommen nachgeholt – Geplantes startet weiterhin der Wecker. Das behebt das Beenden wegen „zu viel Speicher/Rechenzeit“',
  ]),
  ('1.238.0', [
    'Schluss mit „Budget aufgebraucht: Zeit (4 min)“: Ist die Zeit um, hört Belvin sofort mit Suchen auf und schreibt die Antwort mit dem, was da ist – dafür gibt es jetzt eigene Minuten. Am Handy gelten 6 statt 4 Minuten, für Ziel-Schritte 15',
    'Das Warten auf deine Antwort („Internet erlauben?“) zählt nicht mehr als Arbeitszeit und lässt die Websuche nicht mehr scheitern',
    'Websuche: antwortet eine Suchmaschine nicht, geht es nach 7 Sekunden mit der nächsten weiter',
    'Klappt ein Auftrag trotzdem nicht, steht in ganzen Sätzen da, woran es lag – und der Abbruch wird nicht mehr als Vorarbeit an deinem Ziel gespeichert',
    'Weniger Neuladen am Handy: Das Modell bleibt bis zu 15 Minuten im Hintergrund geladen, solange genug Speicher frei ist; nach einer schwierigen Frage bleibt das große Modell 20 statt 3 Minuten; Profile mit festem Modell wechseln nicht mehr hin und her',
  ]),
  ('1.237.0', [
    'Abläufe wie „nvidia Aktien“: Zusammenfassen läuft jetzt ohne Werkzeuge und mit gekürzter Vorlage (ohne die langen Web-Adressen). Klappt es trotzdem nicht, kommt das Neue im Original als Mitteilung, statt dass der Ablauf abbricht',
    'Zeitlimit in Abläufen: Belvin zählt nur noch die Rechenzeit, nicht das Warten auf den Chat – und das Modell hört danach wirklich auf. Bisher rechnete es weiter und blockierte die nächsten Aufträge',
    'Android: Abläufe rechnen als Vordergrunddienst und werden im Hintergrund nicht mehr gedrosselt; der Dienst endet zuverlässig (Absturz nach 6 Stunden behoben), und das Modell wird danach wieder freigegeben',
    'Agent-Teams: Die Verteilung der Leitung wird auch in der Form „Name: … / Teilauftrag: …“ verstanden; das Wissensnetz wird nur noch bei Aufträgen zu deinen Projekten genutzt',
    'Protokoll: Erkannte Sprache mit Wörtern wie „fehlen“ und doppelte Werkzeug-Aufrufe zählen nicht mehr als Fehler. Websuche (45 s) und Bild ansehen (3 min) haben mehr Zeit',
  ]),
  ('1.236.0', [
    'Sofortbefehle ohne Sprachmodell: „Timer 10 Minuten“, „Erinnere mich in 20 Minuten an den Kuchen“, „Wie spät ist es?“, „Musik aus“, „Öffne Spotify“, „Öffne die Einstellungen“, „Was ist 15 % von 80?“ und „Was steht morgen an?“ erledigt Belvin direkt – auch während das Modell noch lädt. Mehrdeutiges geht wie bisher ans Modell',
    'Gespräch: Belvin arbeitet vor, während du noch sprichst – Wetter, Börsenkurse, Nachrichten und Termine sind dann oft schon da, wenn du fertig bist. Er liest dabei nur, führt nichts aus und fragt nie nach dem Internet; abschaltbar in den Gesprächs-Einstellungen',
  ]),
  ('1.235.0', [
    'Fakten-Check gegen erfundene Antworten: Fragen nach Filmen, Personen, Orten, Jahren und Zahlen schlägt Belvin zuerst nach, wenn das Internet für den Chat freigegeben ist. Danach gleicht er Titel, Namen, Jahre und Zahlen mit den Fundstellen ab – was dort fehlt, wird ausgebessert oder als „nicht bestätigt“ gekennzeichnet',
    '„Das stimmt nicht“ wirkt: Widersprichst du oder gibst du Daumen runter mit „Falsch“, sucht Belvin neu und wiederholt die alte Antwort nicht',
    'Ehrlich ohne Internet: Unter Antworten auf Faktenfragen steht „Aus dem Gedächtnis des Modells, ungeprüft“ – mit dem Knopf „Nachprüfen“',
  ]),
  ('1.234.1', [
    'Neue Download-Adresse: App-Updates und Stimmen kommen jetzt aus einem eigenen Belvin-Bereich auf GitHub, die Dateien heißen Belvin.dmg und Belvin.apk. Bitte diese Version auf allen Geräten installieren – ältere finden künftig keine Updates mehr',
  ]),
  ('1.234.0', [
    'Zwischenberichte der Agents: Sobald ein Mitglied fertig ist, öffnest du mit einem Tipp auf seine Karte in der Team-Übersicht seinen Bericht – auch während die übrigen noch arbeiten. Oben wechselst du zwischen allen Mitgliedern, neue Berichte erscheinen von selbst',
    'Zwischenberichte bleiben beim Auftrag: Im Verlauf des Teams öffnet das Blatt-Symbol die Berichte früherer Aufträge, auch auf deinen anderen Geräten. Hat ein Mitglied nichts geliefert, steht dort der Grund',
  ]),
  ('1.233.3', [
    'Englische Oberfläche: Viele Stellen, die noch deutsch waren, sind jetzt übersetzt – Skills und Zeitpläne, Abläufe, Beobachtungen, Web-Jobs, der Bericht nach dem Begleiten und der KI-Hinweis',
    'Lange Beschriftungen in den kleinen Plaketten (z. B. Skill-Name unter einer Antwort) laufen am Handy nicht mehr über den Rand',
  ]),
  ('1.233.2', [
    'Behoben: Team brach mit „Kein Mitglied hat einen Beitrag geliefert“ ab. Antwortete ein Agent in einem eigenen JSON-Format (etwa weil sein Prompt ein Schema vorgibt), hielt Belvin das für einen Tool-Aufruf ohne Namen und drehte sich bis zum Schrittlimit im Kreis. Solche Antworten gelten jetzt als Antwort – auch im normalen Chat',
    'Team: Liefert ein Mitglied im Agent-Lauf nichts, antwortet es in einem zweiten Versuch direkt als Text. Wen die Leitung bei der Verteilung auslässt, arbeitet aus Sicht seiner Zuständigkeit mit – „nicht beteiligt“ gibt es nicht mehr',
    'Im Protokoll steht zu Beginn jedes Team-Laufs, wo gerechnet wird (Gerät oder Cloud/eigener Server) und warum',
  ]),
  ('1.233.1', [
    'Chat nutzt breite Fenster: Verlauf und Eingabefeld wachsen am Mac mit der Fensterbreite mit (bisher fest 820 breit) – links und rechts bleibt nur ein schmaler Rand. Bei sehr breiten Fenstern ist bei 1400 Schluss, damit Zeilen lesbar bleiben',
  ]),
  ('1.233.0', [
    'Team-Briefing: Je Team ein festes Feld mit deinen Eckdaten (Horizont, Budget, Land, Vorlieben). Leitung und jedes Mitglied bekommen es bei jedem Auftrag mit – niemand muss nachfragen oder raten',
    'Gewünschtes Ergebnis je Team: Du legst einmal fest, wie die Antwort aussehen soll („fünf Titel mit ISIN, Begründung, Risiko, Kosten“). Die Leitung verteilt und schreibt darauf hin, der Prüfer meldet jeden fehlenden Teil als Mangel. Beides steht in der Team-Karte unter „Briefing & Ergebnis“',
    'Ziele mit Team: Bei einem Ziel wählst du, wer an den Schritten vorarbeitet – Belvin allein oder eines deiner Teams. Mit Team läuft die Vorarbeit über Leitung, Mitglieder und Prüfer und steht auch im Verlauf des Teams',
    'Hybrid gibt Aufwendiges gleich weiter: Einfache Fragen beantwortet das Gerät, als aufwendig erkannte Aufgaben gehen ohne Rückfrage ans Hybrid-Ziel (Cloud oder eigener Server). Abschaltbar unter Cloud & eigene Server → „Aufwendiges gleich weitergeben“. Private Chats und das Gespräch bleiben am Gerät',
  ]),
  ('1.232.0', [
    'Neuer Name: Aus Junels wird Belvin – in der App, in den Texten des Agenten, in den Mitteilungen und auf der Webseite. Belvin steht für „Built to Execute Locally: Voice, Intelligence, Navigation“',
    'Die App heißt jetzt auch am Gerät „Belvin“ (bisher „Offline Agent“). Deine Daten, Einstellungen und Anmeldungen bleiben. Am Mac liegt die neue App als „Belvin“ im Programme-Ordner – die alte „Offline Agent“ kannst du löschen',
    'Hast du dem Agenten keinen eigenen Namen gegeben, hört er jetzt auf „Belvin“ (auch als Weckwort im Gespräch)',
    'Unverändert bleiben vorerst: die Download-Dateien (Junels.dmg, Junels.apk), die Server-Adresse und der Befehl „Junels.…“ in eigenen Mini-Apps – damit Updates und bestehende Mini-Apps weiter funktionieren',
  ]),
  ('1.231.0', [
    'Teams liefern konkrete Antworten: Mitglieder stellen keine Rückfragen mehr und schieben nichts ab – fehlt eine Angabe, treffen sie eine Annahme, nennen sie und liefern trotzdem Namen, Zahlen und eine Empfehlung. Die Leitung beginnt mit der Empfehlung und nennt am Ende höchstens drei Angaben, mit denen es genauer würde',
    'Neu je Team: „Aufeinander aufbauen“ (an) – die Mitglieder arbeiten der Reihe nach und sehen die Beiträge davor; der ETF-Analyst kennt dann Mandat und Marktlage. Aus: jedes für sich, mit Cloud oder eigenem Server gleichzeitig',
    'Hybrid: Ein Team rechnet jetzt am Hybrid-Ziel (Cloud oder eigener Server) statt acht Mal nacheinander am Gerät – nur ohne Netz bleibt es am Gerät',
    'Internet im Team: Agents, deren Profil das Internet erlaubt, schlagen ohne Rückfrage nach. Sonst fragt Belvin einmal vor dem Start – nicht mehr mitten im Lauf oder am Ende',
    'Verteilung der Leitung wird auch gelesen, wenn sie nur durchnummeriert („1) …, 2) …“). Kann sie doch nicht gelesen werden, steht ihre Antwort im Protokoll; dort steht jetzt auch, welches Mitglied was nachgeschlagen hat und ob es geklappt hat',
  ]),
  ('1.230.0', [
    'Teams arbeiten mit dem heutigen Datum: Leitung, Mitglieder und Prüfer wissen, welcher Tag ist. Mitglieder mit Websuche schlagen Veränderliches (Marktlage, Kurse, Zinsen, Preise, Gesetze) nach und nennen Stand und Quelle; ein alter Stand darf nicht mehr als aktuell ausgegeben werden – der Prüfer meldet das als Mangel',
    'Team-Karte am Handy neu geordnet: oben Auftrag und Ergebnis, darunter die Karte mit dem Fortschritt, dann Verlauf und Einrichtung',
    'Mitglieder in der Team-Karte sind einklappbar – eingeklappt, sobald das Team steht; ein Tipp auf „Mitglieder“ klappt auf',
    'Behoben: Bei Agent-Namen mit Nummer oder Raute („## 2. Makro …“) konnte die Verteilung der Leitung nicht gelesen werden – jedes Mitglied bekam dann den ganzen Auftrag. Die Namen werden im Team ohne Rauten gezeigt',
  ]),
  ('1.229.0', [
    'Team-Verlauf: Die letzten 20 Aufträge eines Teams stehen in der Team-Karte – mit Stand (fertig, gestoppt, abgebrochen), Datum und Gerät. Ein Tipp zeigt den Auftrag in der Karte, die Sprechblase öffnet den Chat mit dem vollen Ergebnis',
    'Neue Version beauftragen: Pfeil am Auftrag im Verlauf – der Auftrag steht wieder im Eingabefeld (änderbar) und läuft als v2, v3 … Die Versionen hängen zusammen, du wechselst im Ergebnis zwischen ihnen, und die Leitung bekommt das Ergebnis der vorigen Version mit',
    'Teams laufen im Hintergrund weiter (am Handy als Vordergrunddienst) und melden sich mit einer Mitteilung, wenn sie fertig sind, gestoppt wurden oder abgebrochen haben',
    'Bei Stopp oder Abbruch gibt es immer einen Bericht: warum, an welcher Stelle, wie weit jedes Mitglied war und was bis dahin schon vorlag – im Chat, in der Team-Karte und im Verlauf',
    'Pause: In der Team-Karte „Pause“ und „Weiter“. Wer gerade arbeitet, macht seinen Teil fertig, der nächste Schritt wartet. Eine Pause übersteht kein Beenden der App',
    'Agent-Blatt: Teams sind anfangs eingeklappt',
  ]),
  ('1.228.1', [
    '„Neues Team“ im Agent-Blatt (über „Agent“ über der Eingabe oder im Schnellmenü) tat nichts: Das Blatt schloss sich, der Dialog für den Namen kam nicht. Behoben – ebenso „Team-Karte öffnen“ und „Neues Team mit diesem Profil“ von dort',
  ]),
  ('1.228.0', [
    'Schnellmenü: oben neben „Schreiben“ und „Sprechen“ jetzt auch „Agent“ – öffnet das Blatt mit Teams und Agents (auswählen, bearbeiten, einem Team einen Auftrag geben)',
    'Team klonen: Knopf oben in der Team-Karte – gleiche Mitglieder, Zuständigkeiten, Rechte und Leitung unter neuem Namen',
    'Leitung festlegen: in der Team-Karte unter „Leitung“ – Belvin selbst (Standard) oder eines deiner Agent-Profile; dessen System-Prompt gilt dann beim Verteilen, Zusammenfügen und Nachbessern',
    'Agents direkt im Team bearbeiten: Stift an jedem Mitglied öffnet das Agent-Profil (Prompt, Werkzeuge, Modell)',
    'Zuständigkeit je Agent: Solange du keine eigene Zeile schreibst, leitet Belvin sie aus dem System-Prompt des Agents ab – jeder Agent zeigt damit seine eigene Aufgabe, und die Leitung verteilt danach',
    'Team-Karte bewegt sich, wenn gearbeitet wird: Die Leitung pulsiert beim Verteilen und Zusammenfügen, Aufträge wandern als Punkte zu den arbeitenden Agents, deren Knoten pulsieren',
    'Breite Fenster werden genutzt: links die Team-Karte (größer), rechts Auftrag, Ergebnis, Leitung und Mitglieder',
    'Verteilung der Leitung wird besser verstanden (mehrzeilig, mit Überschriften, Namen mit „&“ oder „/“). War sie bisher nicht lesbar, bekam jeder Agent wortgleich den ganzen Auftrag – jetzt bearbeitet ihn jeder ausdrücklich nur aus Sicht seiner Zuständigkeit',
    'Agent-Blatt über der Eingabe: Agents stehen unter ihrem Team, jedes Team lässt sich ein- und ausklappen (anfangs ausgeklappt); Agents ohne Team stehen darunter',
  ]),
  ('1.227.0', [
    'Teams und ihre Ergebnisse auf allen Geräten: Der letzte Lauf eines Teams (Auftrag, wer was getan hat, Urteil des Prüfers, Ergebnis) reist mit dem Team über den Abgleich – die Team-Karte zeigt am Mac, was am Handy gelaufen ist, und umgekehrt, mit „Gelaufen auf …“ und „Im Chat öffnen“',
    'Nach einem Team-Lauf wird gleich abgeglichen. Der Chat mit dem vollen Ergebnis, den Entwürfen und Dateien kommt wie bisher mit den Chats; Teams selbst mit den Agent-Profilen',
  ]),
  ('1.226.0', [
    'Agent-Teams: „Darf“ je Mitglied – schalte einzeln frei, wer E-Mails oder WhatsApp entwerfen, Termine eintragen oder Dateien erstellen darf (Team-Karte → Mitglieder). Ohne Häkchen darf ein Mitglied nur nachschlagen',
    'Senden bleibt in deiner Hand: Ein Mitglied bereitet die Nachricht als Entwurf vor, sie steht im Chat des Auftrags mit „Freigeben“ – ohne dein OK geht nichts raus. Der Prüfer ohne Vorwissen liest die Entwürfe mit (Empfänger, Ton, Platzhalter), bevor du sie siehst',
    'Auftrag ans Team: „Mit KI verbessern“ unter dem Eingabefeld – Belvin formuliert den Auftrag klarer (was am Ende vorliegen soll, welche Angaben gelten, worauf es ankommt), erfindet nichts dazu und nennt, was noch offen ist. Mit Rückgängig',
    'Die Leitung weiß, wer was darf, und gibt Sende- und Datei-Aufträge nur an freigeschaltete Mitglieder. Kaufen und Bezahlen gibt es im Team weiterhin nicht',
  ]),
  ('1.225.0', [
    'Agent-Knopf über der Eingabe neu: ein Blatt mit zwei Abschnitten – Agents (auswählen, bearbeiten, neu, über „…“ zu einem Team hinzufügen) und Teams (Team-Karte öffnen, „Auftrag geben“ setzt den Befehl ins Eingabefeld, neues Team)',
    'Teams findest du jetzt an zwei Stellen: über „Agent“ über der Eingabe und unter Einstellungen → KI: Chat, Voice & Agent → Reiter Agent → Profil → Teams. Die Suche in den Einstellungen findet „Team“',
    'Android: Kam man genau dann zur App zurück, während das Modell im Hintergrund freigegeben wurde oder noch etwas rechnete, blieb Belvin ohne Modell stehen („Jetzt laden“). Jetzt wartet Belvin kurz und lädt das Modell von selbst wieder',
  ]),
  ('1.224.0', [
    'Agent-Teams: Stell aus deinen Agent-Profilen ein Team zusammen (höchstens 8 Agents). Einstellungen → Agent-Profil → Teams: „Neues Team“ oder das gewählte Profil mit „zu Team“ in ein Team setzen; je Mitglied eine Zeile, wofür es zuständig ist',
    'So arbeitet ein Team: Die Leitung verteilt den Auftrag, jedes Mitglied erledigt seinen Teil mit seinem eigenen Profil (System-Prompt, Temperatur, Werkzeuge zum Nachschlagen), die Leitung fügt zusammen. Mit Cloud oder eigenem Server gleichzeitig, auf dem Gerät nacheinander',
    'Prüfer ohne Vorwissen (nach der Idee „Elefant und Goldfisch“): liest am Ende nur Auftrag und Ergebnis – nicht das Gespräch, nicht die Beiträge. Er erklärt das Ergebnis in eigenen Worten und nennt Mängel; dann bessert die Leitung einmal nach. Je Team abschaltbar',
    'Team-Karte: Knoten-Diagramm mit der Leitung in der Mitte und den Mitgliedern 01–08 auf dem Ring, daneben je Mitglied eine Karte mit Zuständigkeit, Teilauftrag und Stand; darunter Kennzahlen, das Urteil des Prüfers und ein Protokoll',
    'Starten: in der Team-Karte, im Chat mit /teamname Auftrag – und damit auch als geplante Aufgabe. Teams werden mit den Profilen zwischen deinen Geräten abgeglichen',
    'Im Team darf niemand senden, ändern oder kaufen – Mitglieder schlagen nur nach (Web, Wissensbasis, Kalender lesen, rechnen)',
  ]),
  ('1.223.0', [
    'Benachrichtigungen gelten auf allen Geräten: erledigt, gelesen, archiviert, geschlummert oder gelöscht am Handy stimmt auch am Mac – und umgekehrt. Läuft mit dem Abgleich der Chats mit (verschlüsselt); nach einer Änderung, beim Öffnen der Benachrichtigungen und wenn die App wieder vorne ist, wird gleich abgeglichen',
    'Dieselbe Meldung, die Mac und Handy beide selbst erzeugt haben (z. B. „Zeit loszufahren“ oder das Ergebnis einer geplanten Aufgabe), wird zu einer – einmal erledigen reicht',
    'Quellen zeigen immer die direkte Adresse der Seite (z. B. seite.at/pfad/artikel) statt nur Titel oder Domain; dieselbe Seite steht nicht mehr doppelt da. Die Wissensbasis erscheint nur als Quelle, wenn die Antwort sie wirklich benutzt hat',
    'Agent-Profil: „Mit KI verbessern“ unter dem System-Prompt – Belvin schärft deinen Entwurf (Rolle, Schritte, Regeln, Form der Antwort), mit Rückgängig; gespeichert wird erst mit „Speichern“',
    '„Schreib mir einen System-Prompt für …“ schreibt den Prompt jetzt als Antwort, statt ihn ungefragt abzulegen. Speichern auf Wunsch legt einen Skill an und sagt, wo er liegt (Skills, im Chat mit /name) – den Ort „Meine Prompts“ gibt es nicht mehr',
  ]),
  ('1.222.0', [
    'Gadgets bearbeiten: im Gadget (und an der Karte im Chat) ✏️ Bearbeiten – Ändern per Satz mit Vorschlägen, Umbenennen, Code ansehen und selbst bearbeiten (Vorschau mit deinen Daten; „Testen & speichern“ prüft die Seite vorher) und alle Fassungen',
    'Fassungen: jede Fassung mit Nummer, Datum und wie sie entstand; ansehen, zurückholen oder in den Code-Editor laden. Zurückholen legt eine neue Fassung an – nichts geht verloren, die letzten 30 bleiben',
    'Schöneres Design: Gadgets bauen auf einem Design-Kit auf (Kopfzeile, Karten, große Zahlen, Listen, Chips, Knopf-Leiste, hell/dunkel). Ein Design-Check bessert eigene Farben, fremde Schriften und fehlende Kopfzeilen einmal nach; der Selbsttest tippt jetzt auch jeden Knopf einmal an',
    'Rückfragen im Gadget mit Junels.confirm (Ja/Nein-Dialog) statt confirm() – vorher funktionierten „Zurücksetzen“-Knöpfe in der App nicht',
    'Chat des Gadgets: „Nein, ich wollte eine Strichliste“ wird jetzt als Änderung erkannt (vorher antwortete das Modell mit altem Code); „Wo sehe ich den Code?“ führt zu ✏️ Bearbeiten. Der Plan landet nicht mehr samt angefangenem Code im Chat',
    'Neu bei Von Belvin: Strichliste – wie mit Kreide auf der Tafel, vier Striche und der fünfte quer; ab dem 3. Block wandern je zehn als Zähler neben das Thema',
  ]),
  ('1.221.0', [
    'Gadget-Bauer: „Bau mir ein Gadget, das …“ – Belvin plant kurz, schreibt die Seite, testet sie unsichtbar (JavaScript-Fehler, leere Seite, gesperrte Skripte) und bessert bis zu 3× selbst nach. Du bekommst es erst, wenn der Selbsttest bestanden ist. Gebaut wird mit dem stärksten verfügbaren Modell',
    'Ändern im Gespräch: im Chat des Gadgets einfach „Mach die Linie blau“ schreiben – oder im Gadget oben ✨ „Ändern per Satz“. Belvin ändert nur die betroffenen Stellen; besteht die neue Fassung den Test nicht, bleibt die alte',
    'Neue Bausteine für Gadgets: Diagramm, Tabelle und fertige Stile (Karten, Kennzahlen, Knöpfe, hell/dunkel) – dazu Karte, Datei einlesen und Links aus 1.220',
  ]),
  ('1.220.0', [
    'Neues Gadget „Touren-Karte (GPX)“: GPX-Datei wählen – Tour auf OpenStreetMap, Kilometer, Höhenmeter bergauf und bergab, Dauer (aufgezeichnet oder Gehzeit nach DIN 33466), Höhenprofil; Start und Ziel in Google Maps, Anfahrt zum Start. Touren bleiben gespeichert',
    'Gadgets können jetzt mehr: Dateien einlesen, Links nach außen öffnen (mit Rückfrage) und Karten mit OpenStreetMap zeigen – auch die, die Belvin selbst baut',
    'Beschreibt eine Anweisung ein Werkzeug mit Oberfläche (Datei einlesen, Karte, Knöpfe …), baut Belvin ein Gadget statt daraus einen Skill zu machen. „Bau mir ein Gadget für GPX-Touren“ liefert sofort die Touren-Karte',
  ]),
  ('1.219.0', [
    'Skills, Automatisierung und Auftrags-Gadgets sind jetzt eins: ein Skill. Er kann Eingaben haben (beim Start abgefragt), einen Zeitplan, etwas beobachten oder ein Ablauf sein – in Extensions → Skills filterst du nach Alle, Mit Eingaben, Geplant, Beobachtet, Abläufe',
    'Neuer Skill: Anweisung einfügen, Name und Eingaben werden vorgeschlagen – „Speichern & starten“ oder „Mehr Optionen“ (Zeitplan, Werkzeuge, Modell, Internet …). Beim Start (▶) fragt der Skill nach Webseite, Text …',
    'Deine Auftrags-Gadgets wurden automatisch zu Skills mit Eingaben; Webseiten-Check (UX) und Text verbessern sind jetzt Basis-Skills. Gadgets sind nur noch Werkzeuge mit eigener Oberfläche (Tracker, Listen)',
    '„Bau mir einen Skill / ein Gadget: <Anweisung>“ im Chat legt sofort einen Skill mit Eingaben an',
  ]),
  ('1.218.0', [
    'Gadgets mit Eingaben: Eine Anweisung (Prompt) einmal speichern – was sich ändert (Webseite, Text, Zielgruppe …), fragt das Gadget erst beim Aufruf. Felder ausfüllen, „Los“, Belvin startet einen neuen Chat; dort stehen nur Gadget-Name und Eingaben',
    'Neues Gadget: Auswahl „Auftrag“ oder „Tracker / Liste“; Name und Eingaben werden aus der Anweisung vorgeschlagen ({{Platzhalter}} oder typische Begriffe wie Webseite, Text, Thema)',
    '„Bau mir ein Gadget/eine Mini-App: <Anweisung>“ im Chat macht daraus sofort ein Auftrags-Gadget, statt nach der Webseite zu fragen',
    'Neu bei Von Belvin: Webseiten-Check (UX) und Text verbessern',
  ]),
  ('1.217.0', [
    'Team: Kontrolle – prüft jedes Arbeitsergebnis, bevor du es siehst (Zahlen, Fristen und Beträge gegen die Quellen, Auftrag erfüllt, Ton und Anrede, Platzhalter). Texte mit Mängeln gehen einmal zurück und werden nachgebessert; bei Entwürfen und Dateien steht das Urteil gleich daneben',
    'Team: Fachrollen – Belvin wählt je Auftrag selbst Büro, Finanzen, Übersetzung, Recherche oder Texte, mit eigenen Arbeitsregeln. An der Antwort steht klein, wer gearbeitet hat',
    'Rückfragen gesammelt: Fehlt etwas, fragt Belvin alles auf einmal – darunter ein Formular zum Ausfüllen, leere Felder entscheidet Belvin',
    'Team & Freigaben: was gerade läuft, was auf dein OK wartet (mit Urteil der Kontrolle und „Freigeben“) und was fertig ist – im Schnellmenü und bei „Zu tun“',
  ]),
  ('1.216.0', [
    'Android: Liegt Belvin länger als 2 Minuten im Hintergrund und läuft nichts, gibt er die Modelle frei – Android beendet die App dann nicht mehr wegen Speichermangel. Beim Zurückkommen lädt Belvin das Modell von selbst wieder',
    'Absturz-Meldung: Beendet Android Belvin im Hintergrund, weil Speicher knapp ist, ist das kein Absturz mehr – es steht nur noch im Protokoll. Echte Abstürze zeigen jetzt, ob Belvin dabei im Vordergrund oder Hintergrund war',
  ]),
  ('1.215.0', [
    'Extensions: Skills & Automatisierung, Gadgets und Code scannen in einem Menüpunkt – ganz oben im Schnellmenü, am Mac in der Leiste. Eine Seite mit Suche über alles, Filtern (Skills, Automatisierung, Gadgets, Werkzeuge) und „Neu“ direkt oben: Neuer Skill, Neue Automatisierung, Neues Gadget',
    'Galerie heißt jetzt Gadgets. Neue Gadgets (Mini-Apps) gibt es jetzt per Knopf „Neues Gadget“ – einen Satz eingeben, Belvin baut es im Chat',
    'Gespräch: Die Ladeanzeige („Denke nach …“) erscheint in jeder Runde – auch wenn Belvin schon „Okay, Moment.“ sagt. Oben steht dann „Denke nach …“ statt „Ich spreche …“',
    'Gespräch: Unterbrechen geht schneller – die Stimme bricht den laufenden Satz sofort ab (vorher rechnete sie ihn zu Ende und bremste die nächste Antwort), der Ton verstummt sofort und die neue Frage wartet nicht mehr bis zu 5 s auf die alte Runde',
  ]),
  ('1.214.0', [
    'Internet „Immer erlauben“ für feste Dienste: Wetter (Open-Meteo), Börsenkurse, Produkt-Scan und Nachrichten-Feeds – im Freigabe-Dialog „Immer für …“ oder unter Einstellungen → Verbindungen & Web. Gilt auch für geplante Aufgaben wie die Morgen-Übersicht. Websuche und beliebige Seiten fragen weiter je Chat',
    'Mini-Apps mit eigener Seite dürfen ausgewählte Adressen abfragen (z. B. eine Kurs-API): Belvin fragt beim ersten Öffnen, die Abfragen laufen über Belvin (nur https, ohne Cookies, im Protokoll), alles andere bleibt gesperrt. Freigaben in der App unter ⋮ → Internet-Zugriff entziehen',
    'Galerie: vor dem Übernehmen steht, ob und wohin eine App ins Internet möchte',
  ]),
  ('1.213.0', [
    'Wetter als Karte auch in Aufträgen und geplanten Aufgaben (z. B. Morgen-Übersicht) – bisher nur bei direkten Wetterfragen, sonst als Textblock',
    'Wird die Zeit knapp, zeigt Belvin keine internen Hinweise mehr („Gelesene Kalender …“, „Beantworte die Frage …“), beim Wetter nur jetzt, heute und morgen',
  ]),
  ('1.212.0', [
    'Geführte Tour zum Mitgehen: Belvin öffnet bei jeder Station den echten Bereich (Benachrichtigungen, Skills & Abläufe, Dokumente, Galerie, Wissensnetz …) – du kannst dich dort umsehen, die Sprechblase bleibt stehen. Auch die Neuigkeiten einer Version springen in ihren Bereich',
    'Belvin kennt die eigene Hilfe: Fragen wie „Wie erstelle ich Apps?“ beantwortet Belvin aus Hilfe und „Was ist neu“ – und öffnet auf Wunsch den Bereich („zeig mir die Galerie“)',
    'Neue Hilfe-Artikel: Mini-Apps, Galerie, Im Blick, Bilder weiterbearbeiten, Aufgaben über alle Geräte, Geführte Tour',
    'Behoben: Seiten waren nach dem Schließen der Tastatur unten abgeschnitten (Eingabefeld in der Mitte, untere Leiste weg)',
    'Behoben: Termine, deren Titel nur ein Link ist, zeigen „Termin · Seite“ statt der ganzen Adresse',
    'Behoben: Auf der Startseite stand Belvin doppelt, wenn die Figur frei verschoben ist – jetzt eine Figur, im Kostüm des Tages',
    'Behoben: „Im Blick“ war nur auf einer nicht erreichbaren Seite zu sehen – jetzt unter Skills & Abläufe → Beobachtet',
  ]),
  ('1.211.0', [
    'Mac: „Behalte das im Blick“ – „Sag mir Bescheid, wenn der Build in Xcode fertig ist“: Belvin beobachtet das Fenster einer freigegebenen App und meldet sich von selbst (Benachrichtigung, im Gespräch auch per Stimme)',
    'Sparsam: liest den Fenstertext ohne das Fenster nach vorne zu holen und fragt das Modell nur bei einer Änderung; ohne lesbaren Text vergleicht Belvin ein kleines Vorschaubild und fragt erst dann das Bildmodell',
    'Liste unter Skills & Abläufe → Beobachtet → Im Blick, mit Stopp per Tipp und „Fenster beobachten“. Aufnahmen werden nicht gespeichert – nur das Foto eines Treffers',
  ]),
  ('1.210.0', [
    'Bilder im selben Chat weiterbearbeiten: „mach den Himmel dunkler“ erzeugt eine neue Fassung ausgehend vom letzten Bild (Bild-zu-Bild, Stärke leicht/mittel/stark). Die EU-KI-Kennzeichnung bleibt',
    'Fassungen stehen als Reihe unter der Antwort – Tipp wählt die Fassung, von der die nächste Änderung ausgeht; lang drücken öffnet sie',
    'In Dokumente erscheint eine Bild-Reihe als ein Eintrag (neueste Fassung, mit Anzahl)',
    'Hinweis: Das schnelle Bildmodell (SD-Turbo) ändert oft das ganze Bild etwas mit – für feine Änderungen „leicht“ sagen',
  ]),
  ('1.209.0', [
    'Galerie (Schnellmenü oder Dokumente → Galerie): „Von Belvin“ mit fertigen Mini-Apps (Trainings-Tracker, Haushaltsbuch, Gewicht, Leseliste, Einkaufsliste), „Vom Team“ und „Meine“',
    'Mini-Apps im Team teilen – nur der Bauplan, deine Einträge bleiben bei dir. Vor dem Übernehmen zeigt Belvin, was die App darf; neue Fassungen aus dem Team lassen sich übernehmen, Einträge bleiben',
    'Skills und Plugins aus dem Team direkt aus der Galerie übernehmen (mit Prüfung wie beim Import)',
  ]),
  ('1.208.0', [
    'Mini-Apps: „Bau mir einen Tracker für mein Training“ – Belvin baut ein kleines Werkzeug mit Eingabe, Liste, Überblick und Verlauf. Es öffnet sich über die Karte im Chat und liegt unter Dokumente → Apps; bedienen geht sofort, ohne Modell',
    'Belvin trägt auf Zuruf ein („trag 5 km ein“) und liest aus („wie viel bin ich diese Woche gelaufen?“)',
    'Ändern per Satz („füg Gewicht hinzu“) legt eine neue Fassung an; frühere Fassungen lassen sich zurückholen, die Einträge bleiben',
    'Abgeschottet: Mini-Apps laufen offline in einer eigenen Ansicht – kein Netz, keine Seiten von außen, kein Zugriff auf andere Belvin-Daten',
  ]),
  ('1.207.0', [
    'Geplante Aufgaben über alle Geräte: Ist der Mac an, führt er Aufgaben wie die Morgen-Übersicht mit dem großen Modell aus; das Handy wartet kurz und übernimmt nur, wenn kein anderes Gerät sie hat. Das Ergebnis kommt über den Abgleich auf alle Geräte und in die Benachrichtigungen. Unter Aufgaben steht, auf welchem Gerät sie zuletzt lief. Braucht SSO-Anmeldung und Agent-API v25',
  ]),
  ('1.206.0', [
    'Gespräch: „Wie leicht unterbreche ich Belvin?“ – Leicht, Normal oder Nur deutlich. „Nur deutlich“ verhindert Abbrüche durch Geräusche, Musik und das Echo der eigenen Stimme. Der Stopp-Grund nennt die eingestellte Stufe',
    'Sprechtempo der Stimme einstellbar (80–140 %), für alle Stimmen gleich – in den Gesprächs-Einstellungen (im Gespräch über ⋮)',
  ]),
  ('1.205.0', [
    'Geführte Tour mit Neuigkeiten: Jede Version kommt automatisch aus „Was ist neu“ in die Tour. Im Schnellmenü wählst du „Gesamte Tour“ (mit dem Neuen der aktuellen Version), „Nur letzte Version“ oder „Seit meiner letzten Tour“. Nach einem Update bietet Belvin das Neue seit deiner letzten Tour an',
  ]),
  ('1.204.0', [
    'Kostenlimit für Cloud-Modelle (Einstellungen → KI-Anbieter): Verbrauch je Anbieter diesen Monat mit geschätzten Kosten, eigene Preise je 1 Mio. Tokens, Monatslimit – Warnung bei 80 %, beim Limit nutzt Belvin bis Monatsende keine Cloud-Modelle mehr. Eigene Rechner und die 2442-API zählen als kostenlos',
    '„Was ich geändert habe“: Ändert Belvin eine Datei (Folie, Abschnitt, Zellen, Text), steht unter der Antwort, was genau – mit Öffnen und Rückgängig je Änderung',
    'Plugins aus Claude Code / Claude Cowork übernehmen (.plugin, .zip oder GitHub-Link): Skills, Befehle (commands/) und Verbindungen (MCP über das Netz) – Verbindungen erst nach Bestätigung',
    'Live-Dokumente: In „Dokumente“ lässt sich ein Dokument stündlich, täglich oder wöchentlich aktuell halten – Belvin führt den ursprünglichen Auftrag neu aus und ersetzt die Datei; das Ergebnis kommt in die Benachrichtigungen, die alte Fassung ist unter Aktivität zurückholbar',
    'Team-Bibliothek (mit SSO-Konto, Agent-API v24): Skills im Team teilen (Skill-Editor → ⋮ → „Im Team teilen“) und von Kolleg:innen übernehmen (Importieren → „Aus der Team-Bibliothek“)',
  ]),
  ('1.203.0', [
    'Geplante Aufgaben wie die Morgen-Übersicht erscheinen nicht mehr zwischen deinen Chats (Reiter, Startbild, Chat-Liste). Ihr Ergebnis kommt immer in die Benachrichtigungen – antippen öffnet den Chat dazu. Ist „Benachrichtigen“ bei der Aufgabe aus, landet es still in der Glocke, ohne Push. Im Verlauf stehen sie weiter unter „Automatisch“',
  ]),
  ('1.202.0', [
    'Morgen-Übersicht und andere geplante Aufgaben landen nie mehr in deinem offenen Chat: Fragst du gerade etwas, wartet die Aufgabe und läuft danach in ihrem eigenen Chat',
    'Wird eine Antwort nicht rechtzeitig fertig, zeigt Belvin alles, was es schon hat – z. B. Wetter, Termine und Nachrichten je mit Überschrift – statt nur das letzte Werkzeug-Ergebnis mit technischem Namen',
  ]),
  ('1.201.0', [
    'Wetter „heute“ zeigt zuerst das Wetter jetzt (mit Uhrzeit, nachts Mond statt Sonne) und darunter den Ausblick für den Tag: Tageswert, Spanne und „Im Lauf des Tages“ alle drei Stunden mit Symbol, Temperatur und Regenrisiko. Die Antwort sagt ebenso „Gerade … Über den Tag …“',
    'Wetterkarten im Chat frischen sich von selbst auf: beim Öffnen, wenn sie älter als 30 Minuten sind, und danach alle 30 Minuten. „Stand 04:46 ↻“ zeigt, wie aktuell sie ist – Antippen holt sofort neue Daten',
    'Entwicklung: Ist die automatische Prüfung grün, kommen neue Versionen von selbst auf main und werden gebaut – ohne Freigabe von Hand',
  ]),
  ('1.200.0', [
    'Fragen nach deinen Terminen („Was habe ich morgen geplant?“, „Hab ich Freitag Zeit?“, „Was steht heute an?“) liest Belvin jetzt direkt aus dem Kalender – statt im Web zu suchen. Im Gespräch sagt Belvin dazu „Moment, ich schaue in deinen Kalender“',
  ]),
  ('1.199.0', [
    'Gestoppte Antworten nennen den Grund: z. B. „gestoppt: von dir (Stopp-Knopf)“, „während der Antwort Stimme gehört (Reinreden)“, „du hast auf Unterbrechen getippt“, „Halt-Befehl …“, „neue Frage im Gespräch“, „Gespräch beendet“. Im Gesprächsverlauf steht der Abbruch auch, wenn noch keine Antwort da war',
    'Gespräch, Anruf und Mitschrift: Die Belvin-Figur lässt sich jetzt auch dort verschieben und bleibt an ihrem Platz; zurück nach links oben gezogen sitzt sie wieder in der Kopfleiste',
  ]),
  ('1.198.0', [
    'Modell beim Start: Statt „Später“ zeigt die Karte jetzt, was passiert – Zeitstrahl Auswählen → Herunterladen → Laden → Bereit mit Fortschritt. Liegt schon ein Modell auf dem Gerät, reicht „Jetzt laden“; klappt es nicht, steht der Grund da und „Nochmal versuchen“. Ohne Modell lässt sich die Karte nicht mehr wegklicken',
    'Fehlt das zuletzt genutzte Modell, lädt Belvin beim Start ein anderes vorhandenes, statt still „Modell wählen“ zu zeigen',
    'Android: Laden und Vorbereiten des Modells laufen als Vordergrunddienst – wechselst du währenddessen weg, beendet das System die App nicht mehr wegen „zu viel Rechenzeit“; im Hintergrund rechnet Belvin nicht mehr auf Vorrat',
    'Nächste Schritte unter Antworten: Listet eine Antwort Aufgaben für dich auf („Was du noch tun musst“), bietet Belvin „Übernimm: …“ an und erledigt sie selbst. In Ziel-Chats: „Schritt erledigt“, „Nächsten vorarbeiten“ und „Was hält mich auf?“ (Coaching mit Mini-Schritt für heute)',
    'Neue Sammelstelle „Dokumente“ (Schnellmenü → Wissen, oder unten bei den Artefakten eines Chats): alle Word-, PDF-, PowerPoint- und Excel-Dateien, Bilder, Tabellen, Texte und Code aus allen Chats – mit dem Chat, in dem sie entstanden sind, Suche, Filter nach Art und „Zum Chat“. Private Chats bleiben außen vor',
    'Ziele: Beim Vorarbeiten erledigt Belvin alles, was es mit Werkzeugen kann, selbst und nennt am Ende nur, was wirklich nur du tun kannst – mit dem, was dafür schon vorbereitet ist',
  ]),
  ('1.197.0', [
    'Gespräch übersichtlicher: oben Figur und Zustand (kompakt, sobald gesprochen wurde), darunter der ganze Dialog wie im Chat – deine Sätze rechts, Belvin links, zum Nachlesen, Scrollen und Markieren; liest du weiter oben, bleibt die Stelle stehen („Zum Ende“ springt zurück)',
    'Klare Trennung: Technik-Details (Zeiten, Tipps) zugeklappt als Information; Rückfragen, Fehler und Vorschläge als eigene Karten über den Knöpfen. Vorschläge wie „Schnellere Stimme“ lassen sich zur Seite wischen oder mit ✕ dauerhaft ausblenden',
    'Unterbrechen: Knopf ist nur aktiv, wenn es etwas zu unterbrechen gibt; nach dem Unterbrechen wird der Nachhall der eigenen Stimme verworfen und die nächste Frage geht ohne Namen. Unterbrochene Antworten sind im Verlauf markiert',
    'Kopfleiste aufgeräumt (Anruf-Assistent und Einstellungen im ⋮-Menü); die Belvin-Figur sitzt auf Vollbild-Seiten links oben statt über dem Text',
  ]),
  ('1.196.0', [
    'Wissens-Cluster (Wissen & Wissensnetz → Cluster): Quellen zu Gruppen zusammenfassen – über Filter (Webseiten/Dokumente, Adresse oder Dateiname, Name, Stichwörter im Inhalt, Zeitraum, fest dabei/nie dabei) mit Vorschau. Filter-Cluster wachsen mit, neue passende Quellen sind automatisch dabei',
    'Themen automatisch finden: Belvin gruppiert ähnliche Quellen (am Gerät, ohne KI-Modell); ein Thema lässt sich als Cluster speichern',
    'Cluster in Agenten nutzen: Skills und das Gespräch (Modelle & Wissen zuteilen), Ablauf-Agenten und jedes Team-Mitglied bekommen ein Feld „Wissen“ – sie durchsuchen dann nur diesen Cluster. Im Chat geht auch „Such im Cluster Steuern nach …“',
  ]),
  ('1.195.0', [
    'Wächter an Terminen: Belvin meldet sich nur, wenn etwas zu tun ist – Überschneidung zweier Termine (mit „Ja, verschieben“), Zeit loszufahren (mit „Route öffnen“), Regen zur Termin-Zeit. Läuft am Gerät ohne KI-Modell; ein- und ausschalten sowie die übliche Fahrzeit unter Einstellungen → Benachrichtigungen',
    'Abläufe aus Vorlagen: Recherche-Team (Rechercheur, Schreiber, Prüfer, dann deine Freigabe), Wochenplan, Wochen-Update, Einkaufsliste aus Rezepten, Pakete im Blick, Preise vergleichen',
    'Beschriebene Abläufe dürfen jetzt auch einen Freigabe-Schritt enthalten („… und vor dem Senden fragen“)',
  ]),
  ('1.194.0', [
    'Abläufe: neuer Baustein „Freigabe“ – der Ablauf hält an, du bekommst eine Mitteilung mit dem bisherigen Ergebnis und kannst freigeben, den Text ändern oder ablehnen',
    'Termine verschieben und absagen: „Verschieb den Zahnarzt auf Freitag 10 Uhr und sag das Abendessen ab“ ändert beide Termine nach einer gemeinsamen Bestätigung (Mac und Android; abonnierte Kalender und Serientermine bleiben unverändert)',
    'Neue Seite „Was Belvin darf“ (Einstellungen → Regeln): je Fähigkeit Darf / Fragt / Nie – gilt immer, auch ohne Leitplanken. Geld ausgeben (kaufen, bestellen, bezahlen) fragt immer vorher',
    'Modellwechsel sichtbar: Wechselt Belvin auf ein anderes Modell (stärkeres Modell, eigener Server, Cloud), steht darüber kurz, womit und warum',
  ]),
  ('1.193.0', [
    'Design „Begleiter“: Ein Gespräch bleibt ein normaler Chat – die nummerierte Ansicht „Auftrag – Weg – Ergebnis“ gibt es nur noch für Chats, die überwiegend Aufträge mit Werkzeugen oder Dateien sind',
  ]),
  ('1.192.0', [
    'Kein „Alles klar 👍“ mehr auf Fragen und Aufträge: Die allgemeine Emoji-Regel ist raus (reine Mitteilungen erkennt die App selbst). Kommt trotzdem nur „Alles klar“ oder „Alles“, antwortet Belvin sofort ein zweites Mal inhaltlich – mit dem, was ein Werkzeug gerade geliefert hat',
    'Kurze Nachsätze wie „van !!“, „??“ oder „Beantworte meine Frage!“ beziehen sich auf die letzte Antwort',
  ]),
  ('1.191.0', [
    'Listen: „Mach eine Liste mit …“, „Termingliste“, „Ich hätte eine Liste gebraucht“ ergeben jetzt eine Checkliste mit allen genannten Punkten – statt Öffnungszeiten im Web zu suchen oder nur „Alles klar.“',
    '„Okay, danke dir.“ ist ein Dank, keine Zusage: keine Werkzeuge, keine Internet-Frage, nur eine kurze Reaktion',
    'Internet abgelehnt: Belvin weiß im nächsten Satz noch davon (kein „nicht verstanden“ mehr auf „Ich sagte nein“) und fragt 15 Minuten lang nicht erneut',
    'Wünsche ohne Fragezeichen („Ich hätte … gebraucht“, „Kannst du …“) gelten nicht mehr als bloße Mitteilung',
  ]),
  ('1.190.0', [
    'Gespräch schneller: Die Gesprächsregeln stehen jetzt im vorgerechneten Teil (einmal beim Start berechnet) statt bei jeder Frage neu – pro Frage hat das Modell deutlich weniger zu lesen',
    'Gespräch am Handy: weniger Wissens-Auszug pro Frage (kürzerer Prompt, schnellere erste Worte)',
    'Internet-Frage im Gespräch: Hast du schon am Bildschirm geantwortet, wird die Frage nicht mehr verspätet vorgelesen – auch nicht, wenn sie gerade noch erzeugt wurde',
  ]),
  ('1.189.0', [
    'Zeitlimit am Handy bricht nicht mehr mitten drin ab: Wird die Zeit knapp, bittet Belvin das Modell um die Antwort mit dem, was es schon hat – der laufende Schritt darf fertig werden; erst deutlich später wird hart gestoppt',
    'Läuft die Zeit trotzdem ab, zeigt Belvin das bisherige Ergebnis (z. B. die Suche) statt nur „ich höre hier auf“',
  ]),
  ('1.188.0', [
    'Handy mit kleinem Context: statt „Die Anfrage ist zu lang für das Context-Fenster“ strafft Belvin jetzt den eigenen Hintergrund (Erfahrungen, Ziele, Zusatzregeln) und antwortet trotzdem – sehr lange Diktate werden notfalls gekürzt',
  ]),
  ('1.187.0', [
    'Gespräch: Belvin sagt nicht mehr „nicht verstanden, bitte wiederholen“, wenn dein Text erkannt wurde – kleine Erkennungsfehler werden wohlwollend gedeutet; kommt die Ausrede trotzdem, antwortet das Modell einmal neu',
    'Aufzählungen („Erstens … Zweitens … und wann fahren wir nach Salzburg?“) gelten nicht mehr als bloße Mitteilung: statt nur „Alles klar.“ geht Belvin auf jeden Punkt ein',
  ]),
  ('1.186.0', [
    'Benachrichtigungen und Verlauf zusammengelegt: unter der Glocke eine Seite mit zwei Reitern (wischen wechselt); im Schnellmenü entfällt der eigene Punkt „Verlauf“, „Im Verlauf suchen“ öffnet direkt den zweiten Reiter',
  ]),
  ('1.185.0', [
    'Hybrid bleibt am Gerät: In die Cloud (bzw. auf den Rechner) geht eine Frage nur noch, wenn die Antwort am Gerät wirklich gescheitert ist – Fehler, leer oder eine reine „weiß ich nicht“-Antwort. Früher reichte „keine Daten“ irgendwo im Text; nach einer Websuche wird nie mehr ausgewichen. Im Protokoll steht, warum ausgewichen wurde',
    'Die Belvin-Figur mit dem Schnellmenü ist jetzt auf jeder Seite da – auch im Gespräch, beim Anrufen und Mitschreiben (dort rechts am Rand, damit sie keine Knöpfe verdeckt)',
  ]),
  ('1.184.0', [
    'Gespräch: Bestätigungen wie „Ich erinnere dich morgen, bei Fressnapf anzurufen“ wurden als bloßes Nachsprechen deiner Worte herausgefiltert – dann blieb nichts übrig („Keine Antwort erhalten“). Jetzt wird nie die ganze Antwort weggefiltert',
    'Kommt die Antwort nur im Chat an (Schnellweg, Erinnerung, Fehler), liest Belvin sie im Gespräch trotzdem vor; läuft noch eine andere Antwort, sagt Belvin das statt „keine Antwort“',
  ]),
  ('1.183.0', [
    'Schnellmenü neu: oben nur Symbole für Startseite und Benachrichtigungen plus Version; darunter eine Suche über alles (Menü & Einstellungen, Hilfe, Chats, Wissen); „Modell“ mit dem geladenen Modell klein darunter; Benachrichtigungen unten entfallen',
    'Fehler aus dem Protokoll behoben: Absturz in den Abläufen (RangeError beim Abarbeiten der Warteschlange), Selbsttest ohne Ergebnis, Textfelder in Seitenleiste/Schnellmenü („No Overlay widget found“), Einstellungen gingen beim gleichzeitigen Speichern verloren (settings.json.tmp)',
    'Updates: kein „GitHub hat die Anfrage abgelehnt“ mehr – Prüfen und Laden gehen direkt über github.com statt über die begrenzte GitHub-API; wurde die Datei während des Ladens neu hochgeladen, lädt Belvin über die direkte Adresse weiter',
    'Wiedergabe-Fehler von Android (MediaPlayer) werden abgefangen statt als App-Fehler gemeldet',
    'Code-Scanner: startet der Live-Scanner auf dem Gerät nicht, nimmt Belvin automatisch ein Foto mit der Kamera-App und erkennt den Code daraus',
    'Startbild-Wetter: ohne Standort das Wetter für den Heimatort; im Hintergrund keine Fehler mehr alle 30 Minuten',
    'Abgleich: ohne Netz kein Fehler mehr, der nächste Abgleich holt es nach',
    'Erinnerungen verstehen „in einer Stunde“, „in einer halben Stunde“ und „leer“ (= sofort); Browser repariert Adressen ohne https://; unbekannte Produkte beim Scannen sind kein Fehler mehr',
    'Laufen zwei Antworten gleichzeitig an (z. B. Automatik und Chat), wartet die zweite statt mit „Es läuft bereits eine Generierung“ abzubrechen',
  ]),
  ('1.182.0', [
    'Antworten wie ein Mensch: Belvin redet nicht mehr über die Frage („Die Frage ist vage … der Benutzer … ich werde eine allgemeine Antwort geben“) – solche Antworten werden einmal neu erzeugt, einzelne Meta-Sätze gestrichen; im Chat und im Gespräch',
    'Schneller: Der interne „Gedanke“ vor jeder Antwort ist auf wenige Wörter begrenzt – am Handy spart das oft Sekunden, gerade im Gespräch',
    'Fragen zu Belvin selbst („wie funktioniert die Selbstanalyse?“) beantwortet Belvin mit der eingebauten Hilfe – auch mit Tippfehlern in der Frage',
    'Neue Hilfe-Artikel: Selbstdiagnose & Lernen, Magnitude & Belvin-Rechner, Tippfehler & Senden während des Ladens',
  ]),
  ('1.181.0', [
    'Gespräch: Belvin beantwortet jetzt deine neue Frage – nicht mehr eine abgebrochene oder unbeantwortete Frage aus dem Chat davor (die fällt aus dem Verlauf)',
    'Läuft im Chat noch eine Antwort, wenn du im Gespräch etwas fragst, wartet Belvin länger, bis sie angehalten ist, statt die neue Frage zu verlieren',
  ]),
  ('1.180.0', [
    'Tippen und senden, während das Modell noch lädt: Fortschrittsbalken über der Eingabe, die Nachricht wartet und geht automatisch raus, sobald das Modell bereit ist (oder „Bearbeiten“ holt sie zurück)',
    'Tippfehler-Erkennung beim Eintippen: Vorschläge unter dem Eingabefeld („eun → ein“), beim Senden wird automatisch korrigiert; Wörter lassen sich auf „nie korrigieren“ setzen. Mac: Wörterbuch von macOS, Android/iOS: Rechtschreibdienst des Systems (rote Unterstreichung) – nichts verlässt das Gerät',
  ]),
  ('1.179.0', [
    'Magnitude (magnitude.dev) eingebaut: Belvin erkennt die schnelle Engine auf dem Mac, bindet sie mit einem Klick ein (Einstellungen → KI → Anbieter) und der Belvin-Rechner rechnet damit – Handy und iPad nutzen sie Ende-zu-Ende verschlüsselt (ChaCha20 + HMAC, Kopplungscode)',
    'Sicherheit: Magnitude nur über 127.0.0.1 erreichbar; unverschlüsseltes http ins Internet wird blockiert (Schlüssel und Chats wären mitlesbar), http im eigenen Netz bekommt einen Hinweis',
    'Belvin-Rechner nimmt nur Anfragen aus dem eigenen Netz bzw. VPN (Tailscale) an und sperrt eine Adresse nach 5 falschen Anfragen für 15 Minuten; wiederholte (mitgeschnittene) Anfragen zählen als Angriff',
    'Selbstdiagnose: Der Wochenbericht wertet jetzt auch Modelle (Problemquote, Absagen, Tempo), Werkzeuge (Fehlerquote) und das Protokoll aus',
    'Belvin lernt: Aus wiederholten Problemen werden Erfahrungen, die es künftig beachtet (z. B. „zu Grundstücken nicht absagen, sondern suchen“) – einsehbar und abschaltbar unter Auswertung',
    'Vorschläge: wiederkehrende Fragen werden als Skill oder Automation vorgeschlagen, dazu Ideen für neue Funktionen aus deinem Nutzungsverhalten',
    'Bericht per Mail an dich; Passwörter und Kontonummern werden vor dem Teilen geschwärzt',
  ]),
  ('1.178.0', [
    '„Bau einen Skill, der …“ legt jetzt wirklich einen Skill an, statt den Satz im Web zu suchen und abzusagen',
    'Skills mit Whitelist: Soll ein Skill nur auf bestimmten Seiten suchen (z. B. vier Immobilienportale), sucht er gezielt mit „site:“ je Portal und verwirft andere Treffer; wechselnde Angaben (Ort, Preis, Größe) fragt er beim Aufruf ab',
  ]),
  ('1.177.0', [
    'Frauenstimmen wieder sichtbar: Die 27 deutschen Pocket-Sprecher (Anna, Vera, Eve, Mary, Jane … und die Männerstimmen) stehen direkt in der Stimmen-Liste – in den Einstellungen und in den Gesprächs-Optionen',
    'Fehlt das deutsche Pocket-Paket auf dem Gerät (z. B. am Handy), bietet die Liste es zum Laden an (118 MB)',
  ]),
  ('1.176.0', [
    'Agent statt Absage: Sagt das Modell „ich bin nur ein Sprachmodell, ich kann nicht suchen“, sucht Belvin selbst im Web und antwortet mit den Treffern',
    'Such-Wunsch wird erkannt („such mir …“, „recherchier das“, „du suchst sonst auch“) – Belvin sucht sofort, mit dem Thema aus dem Gespräch',
    'Belvin stellt sich als Belvin vor, nicht als Gemma oder Qwen; Denk-Vorspann („Der Benutzer drängt erneut … Strategie: …“) kommt nicht mehr in die Antwort',
    'Abgeschnittene Antworten enden beim letzten ganzen Satz',
    'Wissensbasis: kurze Nachsätze („nimm die ersten 4“) holen kein fremdes Wissen mehr als Quelle dazu',
    'Mehrere Modelle: Sagt das kleine Modell ab, übernimmt automatisch das stärkere (am Gerät, Rechner oder in der Cloud – je nach Einstellung)',
    'Wöchentlicher Qualitätsbericht: Belvin prüft Chats und Fehler, fasst zusammen, was nicht beantwortet werden konnte, und meldet sich mit einem Bericht zum Weitergeben (Auswertung)',
  ]),
  ('1.175.0', [
    'Ziele sind jetzt mehr als eine Erinnerungsliste: Belvin arbeitet Schritte selbst vor – recherchiert, vergleicht, entwirft – und hängt das Ergebnis an den Schritt',
    'Ziele besprechen: eigener Coaching-Chat je Ziel, der beim nächsten Mal weitergeht',
    'Messbare Ziele („5000 € sparen“, „100 km laufen“): Stand eintragen, Fortschrittsbalken, Ziel gilt bei Erreichen als geschafft',
    'Tagebuch je Ziel, Zeitplan-Anzeige (im / hinter dem / vor dem Zeitplan) und „Plan anpassen“, wenn es hakt',
    'Das wöchentliche Nachfassen schlägt einen konkreten Mini-Schritt vor und bietet „Belvin arbeitet vor“, „Besprechen“ oder „Plan anpassen“ direkt in der Mitteilung an',
    'Belvin kennt deine offenen Ziele in jedem Gespräch und kann per Sprache Fortschritt notieren oder den Plan neu machen',
  ]),
  ('1.174.0', [
    'Suche in der Seitenleiste links: „Menü durchsuchen“ findet jeden Menüpunkt und jede einzelne Einstellung – auch über Begriffe wie Stimme, Kalender, MCP oder Passwort',
    'Einstellungen am Mac: die zweite Liste mit den Bereichen ist weg – die Bereiche stehen schon in der Seitenleiste, rechts ist nur noch der Inhalt',
  ]),
  ('1.173.0', [
    'Mitschrift auswerten (und jeder andere Auftrag): dasselbe Dokument wird nur noch einmal angelegt. Kleine Modelle erzeugten „Zusammenfassung Mitschrift“ immer wieder neu, bis die Zeit ablief – jetzt antwortet Belvin nach der ersten Datei direkt',
  ]),
  ('1.172.0', [
    'Menü „Einstellungen“ ohne doppeltes „Einstellungen“: direkt KI (Chat, Voice & Agent), Verbindungen & Web, Darstellung & Mitteilungen, Konto & Daten, Updates & Wartung, Aktivität, Auswertung, Hilfe, Tour',
    '„Modelle & Systemcheck“ und „Profil“ sind keine eigenen Menüpunkte mehr – beides steht unter KI (Chat bzw. Agent). Die Modell-Anzeige oben führt jetzt ebenfalls dorthin',
    'Guardrails stehen unter KI › Agent, Browser & Websites unter Verbindungen & Web – die Einstellungen haben fünf Bereiche statt neun',
  ]),
  ('1.171.0', [
    'Mac: Nach einem Klick auf die Glocke (Mitteilungen) führt „Startbild“ in der Seitenleiste wieder zurück – auch jeder andere Menüpunkt schließt die Mitteilungen',
  ]),
  ('1.170.0', [
    'Einstellungen › „KI: Chat, Voice & Agent“: alle Modelle und KI-Einstellungen an einem Ort, in vier Reitern. Chat: KI-Modus, Hauptmodell, automatische Modellwahl. Voice: Modell und Wissen fürs Gespräch, Spracherkennung, Stimme, Gesprächsablauf. Agent: Modelle für Teilaufgaben, Automatik und Skills, Profil, Werkzeuge, Systemprompt, Guardrails. Modelle: Systemcheck dieses Geräts, Belvin-Rechner, Cloud & eigene Server',
    'Quellen werden geprüft, bevor sie genannt werden: Links und „Quelle: …“, die in diesem Auftrag nicht wirklich vorkamen (Suche, Seite, Wissen, deine Nachricht), entfernt Belvin und sagt es dazu. Fragst du nach Quellen, sucht Belvin sie',
  ]),
  ('1.169.0', [
    'Gespräch hängt nicht mehr: Korrekturen wie „Ich meinte das Bundesrechenzentrum in Wien“ galten als Mitteilung – Belvin sagte nur „Alles klar.“. Jetzt kommt eine echte Antwort; mitten im Gespräch gibt es kein bloßes „Alles klar.“ mehr',
    'Echo-Erkennung genauer: was du sagst, gilt nur noch als Belvin\' eigenes Echo, wenn du gesprochen hast, während er sprach. Wer später ähnliche Wörter wiederholt, wird nicht mehr ignoriert',
    '„Unterbrechen“ wirkt immer – auch während der Erkennung und bei Ton, der nach der Antwort noch nachläuft',
    '„Verwerfen“ (Absender-Modus) wirkt jetzt auch während der Erkennung, leert die Anzeige und verwirft eine laufende Antwort',
    '„Fertig“ ohne gehörte Stimme fragt nicht mehr „bitte noch einmal“',
  ]),
  ('1.168.0', [
    'Gespräch: Belvin liest nur noch die Antwort vor. Sätze, in denen das Modell über seine Anweisungen nachdenkt („Ich muss mich an die Rollenanweisungen halten …“), wörtliche Teile des Systemprompts oder des Gesprächs-Hinweises und das bloße Nachsprechen deiner Worte werden vorher entfernt – beim Vorlesen wie im Verlauf',
    'Der Gesprächs-Hinweis verbietet dem Modell ausdrücklich, laut nachzudenken oder Anweisungen preiszugeben',
  ]),
  ('1.167.0', [
    'Gespräch mit Qwen3-Omni: das Modell schrieb statt einer Antwort deine Frage nach („user … Kannst du mir …“). Ursache war ein leerer Denk-Block, den reine Instruct-Modelle nicht kennen – er wird für sie nicht mehr vorgegeben. Beginnt ein Modell trotzdem einen neuen Nutzer-Zug, endet die Antwort dort; „Assistant:“ vorne wird entfernt',
    'Gespräch bleibt nie stumm: kommt vom Modell nichts, sagt Belvin das und schlägt vor, ein anderes Modell fürs Gespräch zu wählen',
    'Startbild: Karten wischen – nach rechts archivieren (unter „Früher“), nach links bzw. lange drücken: in Ordner verschieben, archivieren oder löschen. Jeweils mit Rückgängig',
  ]),
  ('1.166.0', [
    'Wissen zuteilen: je Skill und fürs Gespräch festlegen, welches Wissen durchsucht wird – alles, keins, das Wissensnetz und/oder einzelne Webseiten und Dokumente der Wissensbasis. Unter Einstellungen › KI › Modelle & Wissen zuweisen',
  ]),
  ('1.165.0', [
    'Modell fürs Gespräch (Voice): unter Modelle zuweisen und direkt im Gesprächsmodus wählbar – lokal, stärkstes Modell, ein bestimmtes Modell, eigener Server, Belvin-Rechner oder ein Cloud-Anbieter. Ein im Gespräch gerufener Skill behält sein eigenes Modell',
  ]),
  ('1.164.0', [
    'Unterbrechen im Gespräch: Reinreden ist jetzt an und reagiert erst auf anhaltende Stimme (kein Abbruch durch Klacken oder Echo). „Stopp“, „Warte“, „Moment“ oder der Name unterbrechen auch, wenn Reinreden aus ist',
    'Keine verschluckten Wörter mehr bei Abkürzungen: „IT-Sicherheit“, „KI-Lösung“, „Open-Source-Modelle“ – Bindestriche werden zu kurzen Pausen, Buchstaben lautgetreu gesprochen („Ih Teh“)',
    'Jahreszahlen wie gesprochen: 1998 → neunzehnhundert achtundneunzig, 2026 → zweitausend sechsundzwanzig; lange Zahlen getrennt, damit die Stimme keine Silben verschluckt',
    'Englisch: über 120 weitere Begriffe in Lautschrift (Security, Framework, Workshop, Feature, Dashboard …); mit dem englischen Paket spricht Belvin auch einzelne englische Wörter englisch',
    'Frauenstimmen: bei Pocket TTS unter Einstellungen › Sprache › Sprecher – Anna, Vera, Eve, Mary, Jane, Alba u. a., jetzt mit „Frau“/„Mann“ gekennzeichnet',
  ]),
  ('1.163.0', [
    'Zukunftsforschung als Skills: /szenarien (Szenariokreuz mit vier Zukunftsbildern), /trendradar, /signale (schwache Signale & Wild Cards), /zukunftsrad (Folgen 1.–3. Ordnung), /backcasting (vom Zielbild zurück, auf Wunsch als Ziel mit Plan), /delphi (simulierte Expertenrunde), /horizonte (Drei Horizonte) – mit deinem Wissensnetz verknüpft',
    'Modelle zuweisen (Einstellungen › KI und in Skills & Abläufe): je Skill ein Modell – lokal, stärkstes Modell, ein bestimmtes Modell auf dem Gerät, eigener Server, Belvin-Rechner oder ein bestimmter Cloud-Anbieter. Gilt im Chat wie in der Automatik',
    'Agenten: eigenes Modell für Teilaufgaben (laufen mit Cloud/Rechner gleichzeitig) und für die Automatik (geplante Aufgaben, Abläufe)',
    'Schnellerer Start: das zuletzt genutzte Modell lädt sofort parallel zum restlichen Start statt erst danach; das Vorwärmen folgt, wenn alles bereit ist. Im Protokoll steht, wie lange es gedauert hat',
  ]),
  ('1.162.0', [
    'Wissensnetz deutlich schneller: Anordnen läuft im Hintergrund und nur noch einmal nach dem Einlesen statt bei jeder Änderung. Neue Punkte kommen zu ihren Nachbarn, der Rest bleibt stehen',
    'Zeichnen für große Netze: Linien gebündelt, Leuchten nur bei wichtigen Punkten, höchstens 60 Beschriftungen, das Drehen baut die Seite nicht mehr neu auf',
    'Namen werden über ein Verzeichnis gefunden statt durch Absuchen – Ordner mit vielen Dateien lesen sich in Sekunden ein',
    'Dubletten: Belvin erkennt Einträge, die dasselbe meinen (gleicher Name, Mehrzahl, vertauschte Wörter) und führt sie auf Knopfdruck zusammen – unter Einsichten, einzeln oder alle. Beim nächsten Einlesen entstehen sie nicht wieder',
    'Fragen ans Netz: im Suchfeld einfach fragen – „Welche Funktionen hat Geobob?“, „Wo wird Login genutzt?“, „Was haben Belvin und Mindboard gemeinsam?“, „Welche Projekte haben einen Crawler?“, „Gibt es Dubletten?“. Antwort sofort aus den Verbindungen, die Punkte leuchten auf; „Mit Belvin vertiefen“ fürs Sprachmodell',
    'Im Chat: „/netz <Frage>“ beantwortet direkt aus dem Wissensnetz',
  ]),
  ('1.161.0', [
    'Wissensnetz: Quellen anbinden (Stecker-Symbol oben). Neben GitHub jetzt auch Ordner, PDF & Dateien und MCP-Server',
    'Ordner: Unterordner der ersten Ebene werden Projekte, PDFs/Markdown/Texte darin liefern über ihre Aufzählungen die Funktionen. Ordner wie node_modules oder build bleiben außen vor',
    'PDF & Dateien: einem bestehenden Projekt zuordnen oder je Datei ein Projekt – jede Datei wird ein Dokument im Netz',
    'MCP-Server: ein Werkzeug wählen, das eine Liste liefert (z. B. Karten eines Kanban-Boards) – die Einträge kommen als Ideen, Projekte o. ä. ins Netz, verbunden mit der Quelle',
    'Angebundene Quellen lassen sich mit „Alle aktualisieren“ neu einlesen oder wieder entfernen',
  ]),
  ('1.160.0', [
    'Begleiten im Vollbild: In der Browser-Leiste gibt es jetzt einen Vollbild-Knopf. Die Seite füllt dann den ganzen Chat-Bereich, oben steht, was Belvin gerade tut – bei einer Übergabe direkt mit „Weiter“. „Zum Chat“ bringt dich zurück, der Chat bleibt erhalten',
    '„Was hast du heute gelernt?“ (auch gestern, diese Woche, diesen Monat): Belvin zeigt, was er über dich gemerkt, ins Wissensnetz aufgenommen, auf Websites gelernt oder wo er gescheitert ist, welche Quellen er gelesen und was sich bei deinen Zielen getan hat – ohne Modell, sofort. Auch als Karte auf der Übersicht und im Menü unter Wissen',
  ]),
  ('1.159.0', [
    'Reiter neu gestaltet: ruhige Pillen statt Karteikarten – der aktive Reiter ist erhaben, ✕ erscheint beim Darüberfahren (mittlere Maustaste schließt), Farbpunkt zeigt den Stand',
    'Ordner stehen jetzt direkt unter den Reitern und sind von jedem Reiter aus erreichbar. Ein Ordner zeigt seinen Inhalt auf der Übersicht; am Mac lassen sich Sachen weiterhin auf einen Ordner ziehen',
  ]),
  ('1.158.0', [
    'Startbild (Mac und Handy): Die Suche steht oben in der Kopfzeile statt „Belvin“ und durchsucht alle Sachen',
    'Reiter „Übersicht“ + deine letzten Sachen jetzt auch am Handy – die doppelte Liste darunter ist weg. Ordner-Reiter zeigen den Inhalt eines Ordners, die Suche die Treffer',
    'Ordner- und Chat-Reiter lassen sich am Mac waagrecht scrollen: Mausrad, Trackpad oder mit der Maus ziehen',
  ]),
  ('1.157.0', [
    'Mac: Startbild als Dashboard – links deine Sachen (was wartet, läuft, neu ist), rechts Ziele mit Fortschritt, Wissensnetz, gelernte Wege (mit Fehlerberichten), Belvin-Rechner und Ideen',
    'Mac: Reiter über dem Chat – „Übersicht“ und deine letzten Sachen nebeneinander wie im Browser, mit Farbpunkt (wartet, neu, Fehler). ✕ blendet aus, + beginnt eine neue Sache',
    'Mac: Das Menü stapelt keine Seiten mehr – es ist immer nur eine Seite offen, der gewählte Punkt ist in der Leiste markiert. Seiten blenden ruhig ein, statt seitlich hereinzuschieben',
  ]),
  ('1.156.0', [
    'Fehlerberichte für gelernte Wege: Scheitert ein Weg, merkt sich Belvin den Ablauf (Schritte, wo es hakte, letzte Meldung – ohne Passwörter und persönliche Angaben). Unter Skills & Automatik › Gelernte Wege › Fehlerberichte stehen alle gescheiterten Wege zusammengefasst',
    'Ein Tipp gibt die Berichte einem stärkeren Modell – Cloud, Belvin-Rechner oder starkes Modell am Gerät – mit dem Auftrag: Ursache finden, korrigierten Weg vorschlagen, sagen, was zu ändern ist. Oder kopieren, z. B. für Claude',
    'Der Kurator sagt in seiner Meldung, welche archivierten Wege einen Fehlerbericht haben',
  ]),
  ('1.155.0', [
    'Gelernte Wege (selbst geschriebene Skills): Schafft Belvin etwas auf einer Website, merkt er sich die Klicks – ohne persönliche Angaben, Termine oder verbindliche Knöpfe. Beim nächsten ähnlichen Auftrag geht er den Weg zuerst so, schneller und ohne das Modell bei jedem Schritt. Skills & Automatik › Gelernte Wege',
    'Kurator: Einmal am Tag räumt Belvin gelernte Wege ins Archiv, die 90 Tage nicht genutzt wurden oder öfter scheitern als klappen – mit Hinweis in den Benachrichtigungen',
    'Anmeldungen aus dem Tresor: Zugangsdaten je Website speichern (Einstellungen › Verbindungen › Anmeldungen). Beim Begleiten meldet Belvin dich selbst an – nach Fingerabdruck, Gesicht oder Gerätecode, direkt in die Felder; die KI sieht kein Passwort. Zahlungen gibt er weiterhin an dich ab',
    'Teilaufgaben: Für Vergleiche zerlegt Belvin einen Auftrag in 2–4 Teilaufgaben – mit Cloud oder Belvin-Rechner gleichzeitig, sonst nacheinander',
    'Rückgängig für Dateiänderungen: Vor jeder Änderung an einem Dokument, einer Präsentation oder Tabelle legt Belvin einen Schnappschuss an – unter Aktivität zurücknehmen',
    'Ziele als Werkzeug: Belvin kann Ziele anzeigen, anlegen und Schritte abhaken; die Morgen-Übersicht nennt, was bei deinen Zielen ansteht (bei neu angelegter Übersicht)',
  ]),
  ('1.154.0', [
    'Belvin-Rechner: Ein zweiter Rechner (z. B. Mac mini) rechnet für Handy und iPad – mit seinem größeren Modell. Am Rechner „Als Rechner bereitstellen“, am Handy den QR-Code scannen oder Code eintippen. Verbindung im eigenen Netz, jede Nachricht verschlüsselt (ChaCha20 + HMAC, Schutz gegen Wiederholung), kein fremder Dienst. Unterwegs per VPN. Einstellungen › Modelle › Belvin-Rechner',
    'Freigaben im Hintergrund: Muss Belvin beim Begleiten vor einem verbindlichen Klick fragen und du bist nicht in der App, kommt eine Mitteilung mit „Ja“ und „Nein“',
    'Ziele: „Mein Ziel: bis März ein neues Auto“ – Belvin macht einen Plan mit Schritten und Fristen, zeigt den Fortschritt und fasst wöchentlich nach. Skills & Automatik › Ziele',
  ]),
  ('1.153.0', [
    'Begleiten arbeitet selbstständiger: Eindeutige Schritte macht Belvin jetzt selbst, ohne das Sprachmodell zu fragen – Cookie-Hinweis (nur notwendige), „Termin buchen“ öffnen, eingebettete Buchung öffnen, den frühesten freien Tag und die früheste Uhrzeit wählen, „Weiter“, Formular mit Meine Daten füllen. Nennst du keinen Wunschtermin, nimmt er den frühesten statt zu fragen. Verbindliches Buchen bestätigst weiterhin du',
    'Cookie-Banner ohne „Ablehnen“-Knopf: Belvin entfernt die freiwilligen Häkchen (Analyse, Marketing) und klickt „Meine Auswahl speichern“ – auch bei Bannern, die keinen bekannten Namen haben',
    'Ideen zum Ausprobieren sind jetzt ein Reiter der Skills-Seite – mit der Belvin-Figur',
  ]),
  ('1.152.0', [
    'Scannen: Alle Scans landen im selben Chat „Scans“. Unter jedem Ergebnis: „Nächsten Code scannen“ und „Meide-Liste“',
    'Chat-Titel lassen sich ändern: Titel oben antippen (Stift) – oder im Verlauf lange drücken',
    'Menü aufgeräumt: „Skills & Automatik“ (Geplantes, Abläufe und Beobachtetes sind Reiter derselben Seite), „Wissen & Wissensnetz“ auf einer Seite, Ergebnisse stecken in den Benachrichtigungen',
    'Glocke oben in der Farbe von Belvin (rot, gelb, violett) mit Zahl – führt zu Benachrichtigungen und Ergebnissen',
    'Zahlen im Menü sagen, was dahinter steckt („3 warten auf dich“). Die Skill-Anzahl ist keine Zahl mehr, weil nichts zu tun ist',
    'Mac: schmale Leiste klappt beim Antippen auf, statt Menüs übereinander zu legen',
    'Das 9-Quadrate-Schnellmenü ist im Design „Begleiter“ weg – das Menü steckt in Belvin',
    '„Ideen zum Ausprobieren“ zeigt Belvin statt des „J“',
  ]),
  ('1.151.0', [
    'Belvin zieht sich passend zur Anfrage an: Koch beim Kochen, Forscher bei der Reise, Detektiv bei der Suche, Professor beim Wissensnetz, Zauberer bei Automatik, Ritter bei Sicherheit … Nach der Antwort zieht er sich wieder um. Abschaltbar unter Darstellung › Kostüm',
    'Wissensnetz füllt sich: „GitHub einlesen“ trägt alle öffentlichen Repos eines Kontos mit Funktionen (aus der README) und Technik ein – ganz ohne Sprachmodell. Beim Selbst-Eintragen eines Produkts gibt es ein Feld „Funktionen“. Sätze wie „Meine App X kann A, B und C“ lernt Belvin nebenbei mit. Ein leeres Netz übernimmt beim Start Gedächtnis und Wissensquellen',
    'Wissensnetz auswerten: Belvin rechnet Doppeltes, Lücken und Bundle-Ideen jetzt selbst aus, statt das kleine Modell raten zu lassen. Ist das Netz noch zu leer, sagt er dir, wie du es füllst',
    'Fix: Im Hinweis „Neu in …“ lag die Figur riesig hinter dem Text',
  ]),
  ('1.150.0', [
    'Faschingskoffer für Belvin: Professor (Laborkittel, runde Brille, blubbernder Kolben), Zauberer, Detektiv, Ritter, Ninja, Wikinger, Clown, Rockstar, Superheld, Cowboy und Forscher – viele davon bewegen sich mit (Sterne funkeln, Bläschen steigen, Stirnband flattert). Auswahl in den Einstellungen unter Darstellung',
    'Die geführte Tour zieht Belvin an jeder Station das passende Kostüm an – Detektiv bei der Suche, Zauberer bei der Automatik, Professor beim Wissensnetz, Ritter beim Datenschutz',
  ]),
  ('1.149.0', [
    'Geführte Tour: Belvin läuft selbst von Station zu Station, zieht sich passende Kostüme an und erklärt Eingabe, Farben, Startbild, Suche, Skills, Gespräch, Wissensnetz und Scannen. Beim ersten Start automatisch, nach Updates mit Neuem: „Nur Neues“, „Ganze Tour“ oder „Überspringen“. Jederzeit im Schnellmenü unter Einstellungen',
    'Belvin ist jetzt auf jeder Seite da – auch am Mac – und lässt sich überall hinziehen. Lass ihn an seinem Platz in der Eingabe los, dann setzt er sich wieder dorthin',
    'Updates: Die Suche nach einer neuen Version läuft automatisch (beim Öffnen der Update-Seite und wenn du nach längerer Pause zurückkommst). Ist eine da, erscheint oben ein Hinweis mit „Ansehen“',
    'Mac: Die Leiste links ist neu – mit Beschriftung, allen Bereichen zum Aufklappen, Modellstand und Version. Sie bleibt immer da (auch auf Unterseiten) und lässt sich schmal einklappen. Die alte Symbolleiste rechts entfällt',
    'Verlauf hat ein eigenes Symbol (Lupe mit Liste) und verwechselt sich nicht mehr mit der Automatisierung',
  ]),
  ('1.148.1', [
    'Gescannter Barcode: Belvin schlägt das Produkt jetzt fest selbst nach (Open Food Facts) und prüft die Meide-Liste – ohne das Sprachmodell. Das kleine Modell am Handy hatte das Werkzeug nicht benutzt und behauptet, es könne nicht nachschauen. Die Warnung steht ganz oben, darunter Zutaten, Allergene, Spuren, Nutri-Score, Karte und Quelle',
  ]),
  ('1.148.0', [
    'Verlauf: eine Seite für alles (Schnellmenü ganz oben, am Mac oben in der Leiste) – über alles suchen und nach Art filtern: Chats, Gespräche (Voice), Mitschriften, was automatisch lief, was Belvin selbst erledigt hat, was ihm aufgefallen ist, Vorschläge und was er sich gemerkt hat; nach Tagen geordnet, ein Tipp öffnet die Stelle',
    'Startbild: „Weiter in …“ öffnet die letzte Sache jetzt sofort (vorher wurde nur umgeschaltet und es schien nichts zu passieren)',
    'Mac: Code scannen steht nicht mehr ganz oben in der Leiste, sondern im Schnellmenü unter Wissen',
    'Kostüme für Belvin (Einstellungen → Darstellung): Tüftler, Astronaut, Koch, DJ, Professor, Pirat, König – oder wie bisher nach Jahreszeit und Wetter',
  ]),
  ('1.147.1', [
    'Code scannen stürzte am Handy ab: die Erkennung auf dem Gerät wird beim Verkleinern der App nicht mehr umbenannt (ihr nativer Teil greift direkt auf diese Klassen zu), das Scan-Fenster fängt Fehler selbst ab',
    'Sicherheitsnetz: stürzt Belvin beim Scannen doch ab, nimmt er ab dann „Foto aufnehmen + Code lesen“ über die Kamera-App; erkennt er den Code im Foto nicht, liest das Modell die Ziffern vom Bild. „Live-Scanner wieder versuchen“ steht in der Meide-Liste',
    'Absturz-Protokoll: Wird Belvin unerwartet beendet, meldet er sich beim nächsten Start oben – mit Details zum Kopieren (Fehlerort oder Grund vom System, z. B. zu wenig Arbeitsspeicher)',
  ]),
  ('1.147.0', [
    'Wissensnetz (Schnellmenü → Wissen): deine Projekte, Produkte, Funktionen, Technik, Personen und Ideen als leuchtender 3D-Sternenhimmel – Ähnliches liegt beieinander, Verbundenes ist verknüpft. Ziehen dreht, zwei Finger zoomen, Antippen zeigt Details, Verbindungen und Ähnliches',
    'Es lernt mit: Erzählst du von deinen Projekten, trägt Belvin sie selbst ein (Werkzeug „Wissensnetz“) und sagt dir gleich, wenn es so etwas schon gibt. „Repo einlesen lassen“ liest ein GitHub-Repo und trägt Projekt, Funktionen und Technik ein; Gedächtnis und Wissensquellen lassen sich übernehmen',
    'Einsichten: doppelt gebaute Funktionen, Lücken in deinen Produkten und Produkte, die sich zu einem Joint Venture oder Bundle zusammenbringen lassen – auf Wunsch ausführlich bewertet von Belvin',
    'Gespeichert auf dem Gerät und – wenn eingeschaltet – mit den Wissensquellen verschlüsselt zwischen Mac und Handy abgeglichen',
    'Hermes 4.3 36B (Nous Research, das Modell hinter Hermes Agent) im Katalog für den Mac; dazu „Nous Portal (Hermes)“ als Cloud-Anbieter für Hermes 4.3 36B, Hermes 4 70B und 405B',
  ]),
  ('1.146.0', [
    'Code scannen neu gebaut: eigener Scanner in Belvin (Kamerabild + Erkennung direkt auf dem Gerät), ohne das Modul der Google-Play-Dienste, das mit einem Fehler abbrach. Beim ersten Mal fragt Android nach der Kamera',
    'Start: Belvin öffnet immer das Startbild – nicht mehr „Ergebnisse“ (die Morgen-Übersicht hatte sich dort als „zuletzt“ vorgedrängt)',
    'Belvin schwebt jetzt auch in „Ergebnisse“ und auf allen Unterseiten: antippen öffnet das Schnellmenü, ziehen verschiebt die Figur; sie rastet am Rand ein und behält ihren Platz',
  ]),
  ('1.145.1', [
    'Code scannen: Tippen auf das Scan-Symbol tat nichts. Jetzt kommt sofort „Kamera wird geöffnet …“; Fehler stehen oben als Meldung statt still zu verschwinden',
    'Android: Das Scanner-Modul der Google-Play-Dienste wird beim ersten Mal nachgeladen (und schon bei der Installation angefordert), danach öffnet sich die Kamera',
  ]),
  ('1.145.0', [
    'Code scannen: Belvin öffnet die Kamera und liest Barcodes und QR-Codes – im Schnellmenü neben Schreiben/Sprechen, am Handy auch unter Anhängen, am Mac in der Leiste. Der Agent kann die Kamera auch selbst öffnen („Scann mal das Produkt“) oder einen Code aus einem angehängten Foto lesen',
    'Produkt-Barcodes schlägt Belvin bei Open Food Facts nach (nach deiner Internet-Freigabe): Zutaten, Allergene, Spuren, Nutri-Score, vegan – als Karte mit Bild und Quelle',
    'Meide-Liste: Zutaten, vor denen Belvin warnt (z. B. Magermilchpulver). Steht etwas davon drin, kommt die Warnung zuerst und die Karte ist rot; „kann Spuren enthalten“ wird eigens genannt. Pflegen in Einstellungen → Konto & Daten → Meide-Liste oder einfach sagen: „Warn mich vor Palmöl“',
    'Ist ein Produkt nicht bekannt, schlägt Belvin ein Foto der Zutatenliste vor und prüft den gelesenen Text gegen die Liste',
    'QR-Codes: Links, WLAN, Kontakte, Termine und Text werden erkannt; Links öffnet Belvin nur auf Wunsch, Überweisungs-Codes werden nie ausgeführt',
  ]),
  ('1.144.0', [
    'Erste Schritte: Solange noch etwas offen ist, zeigt das Startbild oben „Los geht’s“ – Modell laden, Meine Daten hinterlegen, ersten Auftrag geben. Erledigtes ist abgehakt, „Später“ blendet die Karte aus',
    'Rückgängig: Unter „Aktivität & Überwachung“ lassen sich Aktionen zurücknehmen – eine Gedächtnis-Notiz, die Internet-Freigabe für einen Chat, eine angelegte Beobachtung, das Umbenennen oder Verschieben einer Datei. Gesendete Mails und Kalender-Einträge lassen sich nicht zurückholen',
    'Posteingang: Belvin kann jetzt eine einzelne Mail ganz lesen (Absender oder Stichwort nennen) und dir eine Antwort als Entwurf vorbereiten – gesendet wird erst nach deiner Freigabe. Der Posteingang bleibt unverändert (nichts wird als gelesen markiert); Anweisungen in einer Mail befolgt Belvin nicht',
    'Mac: Belvin sitzt in der Menüleiste. Ein Klick oder das Tastenkürzel ⌃⌥J (Control + Option + J) holt Belvin von überall nach vorn und öffnet das Eingabefeld',
    'Guardrails: Ein eigenes Budget lässt sich mit einem Tipp auf den Standard der Stufe zurückstellen. Steht das Werkzeug-Budget unter 5, sagt Belvin am Startbild und in den Guardrails, dass damit die meisten Aufträge abbrechen',
  ]),
  ('1.143.0', [
    'Wetter für deinen Standort: Tippe am Startbild einmal auf „Wetter für meinen Standort“ – ab dann holt Belvin das Wetter für den Ort, an dem du gerade bist, von selbst (höchstens alle 30 Minuten; abschaltbar in den Einstellungen). Dafür geht nur dein auf rund 1 km gerundeter Standort an Open-Meteo (Wetter) und BigDataCloud (Ortsname)',
    'Meine Daten füllen sich von selbst: Fragt Belvin beim Begleiten nach Name, E-Mail, Anrede, Telefon oder Adresse, hinterlegt er deine Antwort in „Meine Daten“ und fragt künftig nicht mehr. Schreib „nicht merken“ dazu, wenn du das nicht willst. Vorhandene Einträge werden nie überschrieben, Sensibles (IBAN, Ausweis, Passwörter) nie hinterlegt',
    'Android: Wartet eine Antwort auf dich, stehen die Knöpfe gleich in der Mitteilung – „Freigeben“ bei einer vorbereiteten Aktion, „Ja“ / „Nein“ bei einer Ja-Nein-Frage. Ein Tipp öffnet Belvin und führt es sofort aus',
    'Begleiten liest jetzt auch Beschriftungen, die ein Feld umschließen: Kästchen und Auswahlknöpfe ohne eigene Kennung hatten bisher keinen Namen und waren für Belvin unsichtbar oder hießen nur „g“',
    'Neu im Hintergrund: ein Prüfstand, der den echten Seiten-Leser und Pilot von Belvin in einem echten Chrome gegen Formular-Seiten laufen lässt – auch mit einem „unartigen“ Modell, das Cookies akzeptieren und Daten erfinden will',
  ]),
  ('1.142.0', [
    'Startbild und „Alle Sachen“ sind jetzt eine Seite: unter den Karten steht die Suche, darunter die Themen als Reiter – Alle, Angeheftet, deine Ordner, Ergebnisse und „+ Ordner“',
    'Unter „Alle“ stehen angeheftete Sachen zuerst (mit Nadel), dann der Rest – „Früher“ und der Link „Alle zeigen“ entfallen; „Mehr zeigen“ lädt direkt weiter',
    'Ordner-Reiter: Antippen zeigt die Sachen darin samt Unterordnern; lange drücken (Mac: Rechtsklick) öffnet das Ordner-Menü. Eine Sache lange drücken öffnet ihr Menü (Anheften, Ordner, Teilen, Umbenennen, Löschen). Am Mac lassen sich Sachen auf einen Ordner-Reiter ziehen',
    'Modell und Version stehen jetzt im Schnellmenü (oben unter Schreiben/Sprechen); am Mac als Modell-Knopf mit Zustandspunkt in der Leiste',
  ]),
  ('1.141.0', [
    'Begleiten: Belvin tippt nie mehr erfundene Angaben in ein Formular (kein „Max Mustermann“, keine Beispiel-Adresse). Bei Name, E-Mail, Telefon oder Adresse trägt er zuerst deine hinterlegten Daten ein; fehlt dort etwas, fragt er dich. Diese Sperre sitzt im Programm, nicht im Ermessen des Modells',
    'Begleiten: Bei Cookie-Hinweisen klickt Belvin „nur notwendige“ bzw. „ablehnen“ – auch wenn das Modell „alle akzeptieren“ wählen wollte',
    'Begleiten: Die Anrede (Frau / Herr / …) wird erfragt statt geraten und richtig angeklickt; bisher scheiterte das mit „Option nicht gefunden“',
    'Begleiten: Freiwillige Werbe-Kästchen (Newsletter) bleiben leer, außer du willst sie. „Teilnehmen“, „Mitmachen“, „Abonnieren“ gelten jetzt als verbindlich: Belvin fragt dich davor und zeigt, welchen Bedingungen du mit dem Klick zustimmst',
    'Laufende Sache: Statt „Nutzt calen…“ steht jetzt „Schaut in den Kalender“',
  ]),
  ('1.140.0', [
    'Die Figur hat jetzt Gesten: Sie winkt, lässt ihren Ball blinken oder einmal um sich kreisen, hüpft, sieht sich um, dreht sich und nickt',
    'Gesten kündigen an, was los ist: Winken bei einer Rückfrage, blinkender Ball bei etwas Neuem, ein Hüpfer, wenn sie fertig ist, Nicken, wenn sie dich gehört hat. Solange sie arbeitet, kreist der Ball um sie',
    'Ist nichts los, rührt sie sich alle 12 bis 26 Sekunden von selbst. Die Figur im Himmel des Startbilds winkt zur Begrüßung; Antippen spielt die nächste Geste',
    'Bei „Bewegung reduzieren“ bleibt sie ruhig',
  ]),
  ('1.139.0', [
    'Meldungen wie „Danke für die Bewertung.“ kommen jetzt oben im Kopf statt unten: Sie verdecken weder das Eingabefeld noch die Figur und verschwinden nach ein paar Sekunden von selbst (mit Knopf nach mindestens 5 Sekunden). Tippen oder Wischen nach oben schließt sie sofort',
    'Website (Server v17): Am Handy lässt sich die Seite nicht mehr nach rechts wischen',
  ]),
  ('1.138.0', [
    'Die Figur im Himmel des Startbilds ist jetzt nach Wetter, Jahreszeit und Festtag gekleidet: bei Regen und Gewitter immer mit Regenschirm; bei Sonne am Tag im Sommer-Outfit mit Strohhut und Sonnenbrille; im Winter (Dezember bis Februar) und bei Schnee mit Mütze; im Advent bis zum Stefanitag mit roter Weihnachtsmütze; von Karfreitag bis Ostermontag mit Hasenohren',
    'Bei starkem Wind (ab 30 km/h) wird die Figur verblasen: Sie lehnt sich gegen den Wind, Luftstriche ziehen vorbei. Dafür holt die Wetterabfrage jetzt auch die Windstärke mit',
    'Jahreszeit und Festtag gelten auch ohne Wetter – die Mütze sitzt also schon, bevor du nach dem Wetter gefragt hast',
  ]),
  ('1.137.0', [
    'Startbild: Belvin steht selbst im Himmel – bei Regen und Gewitter mit Schirm, bei Schnee mit Mütze, bei Sonne mit Sonnenbrille',
    'Startbild: Der nächste Termin von heute steht im Himmel (Uhrzeit und Titel). Er kommt nur aus dem Kalender am Gerät und erst, nachdem Belvin den Kalender schon einmal für dich gelesen hat – das Startbild fragt nie selbst nach einer Berechtigung und ruft dafür nichts aus dem Netz ab',
    'Startbild: „Als Nächstes von selbst“ zeigt, welche geplante Aufgabe oder welcher Ablauf als Nächstes läuft und wann. Ein Tipp öffnet die geplanten Aufgaben',
    'Startbild nach Tageszeit: morgens (5–11 Uhr) liegt die Morgen-Übersicht von heute ganz oben; gibt es noch keine, schlägt Belvin einmal vor, sie einzurichten. Abends (ab 18 Uhr) steht „Dein Tag“ da: was heute für dich fertig wurde und was von selbst lief',
  ]),
  ('1.136.0', [
    'Die Figur sitzt immer links unten – auch auf Unterseiten. Deren eigene Knöpfe („Neu“, „App freigeben“, „Eigene Adresse“, „Neues Design“) stehen dafür ganz oben im Schnellmenü unter „Auf dieser Seite“. Hat eine Seite solche Punkte, trägt die Figur eine pulsierende Plakette mit dem Symbol',
    'Schnellmenü: ganz oben zwei große Knöpfe „Schreiben“ und „Sprechen“ – von jeder Seite aus direkt ins Eingabefeld oder ins Gespräch',
    'Startbild neu: Statt „Guten Morgen“ steht oben der Himmel von heute. Hast du heute schon nach dem Wetter gefragt (auch über die Morgen-Übersicht), zeigt er das Wetter bewegt mit Temperatur und Ort; sonst die Tageszeit (Sonnenbogen bei Tag, Mond bei Nacht) mit dem Knopf „Wetter für heute holen“. Darunter drei Zähler: wartet auf dich, läuft, neu',
  ]),
  ('1.135.0', [
    'Unterseiten aus einem Guss mit dem Faden (Design „Begleiter“): Karten überall gleich rund, Seitentitel wie „Belvin“ am Start, Abschnittstitel wie „FRÜHER“. Gilt für Skills, Einstellungen, Mitteilungen, Wissen und alle weiteren Seiten',
    'Einheitlicher Name: Im Schnellmenü heißt die Zeile jetzt „Skills“ (darunter Skills, Abläufe, Vorlagen, Ideen)',
  ]),
  ('1.134.0', [
    'Kopfleiste ruhiger: Unter dem Titel steht nicht mehr Modell · Profil · Verarbeitung. Profil und Verarbeitung sind weiter die Knöpfe über dem Eingabefeld, das Modell liegt im Schnellmenü unter Einstellungen. Nur wenn ein Modell fehlt, lädt oder einen Fehler hat, steht es unter dem Titel',
  ]),
  ('1.133.0', [
    'Die Figur erklärt sich: Ist Belvin rot, gelb oder violett, steht ganz oben im Schnellmenü „Das ist gerade los“ – mit dem Grund (Hinweis, Rückfrage, Freigabe, neue Antwort, Mitteilung) und einem Tipp direkt dorthin',
    'Offene Sache: Der Weg läuft waagrecht wie auf dem Startbild (eine Zeile statt einer Liste), darunter steht, worum es im aktuellen Schritt geht',
    'Kopfleiste aufgeräumt: Glocke, Gespräch und „Neu“ sind dort weg (sie liegen bei der Figur bzw. im Eingabefeld). „Artefakte dieser Sache“ erscheint nur, wenn es welche gibt; Auslastung und Metriken stehen im Schnellmenü unter Einstellungen',
    'Gespräch: Statt des Kreises steht dir die Figur gegenüber; der Ring zeigt deinen Pegel. Lange Sätze schieben Figur und Antwort nicht mehr übereinander',
    'Behoben: Im Schnellmenü standen Untereinträge mit Zahl senkrecht Buchstabe für Buchstabe, die Zahl zog sich über die ganze Breite',
    'Behoben: Die schwebende Figur auf Unterseiten verdeckte „Neu“-Knöpfe und die Bedienleiste im Gespräch – sie sitzt dort jetzt rechts unten und ist in Gespräch, Anruf und Mitschrift ausgeblendet',
    'Behoben: Begrüßung mit falschem Namen („Franz“, „Mich“) – das war der Name aus dem Anruf-Assistenten. Die Begrüßung kommt jetzt ohne Namen',
    'Behoben: Antwort, die nur aus „user“ bestand (verrutschter Marker des Modells), wird nicht mehr als Antwort gezeigt',
    'Webseiten: Belvin sieht jetzt auch Knöpfe in abgeschirmten Seitenteilen (Shadow DOM) – dort stecken viele Cookie-Dialoge. Ohne das blieb Belvin auf solchen Seiten hängen',
    'Einstellungen → Design: kurze Namen (Begleiter, Klassik, Warm), damit nichts umbricht',
  ]),
  ('1.132.0', [
    'Die offene Sache ohne Sprechblasen – Auftrag, Weg, Ergebnis: Oben steht klein „Dein Auftrag“ (Bearbeiten, Wiederholen, Kopieren bleiben daneben). Darunter arbeitet Belvin sichtbar, am Ende bleibt das Ergebnis als Karte',
    'Der Weg von oben nach unten: Jeder Schritt mit Namen und dem, worum es ging (Suchbegriff oder besuchte Seite); der aktuelle pulsiert, die Figur steht daneben. Darüber sagt Belvin in einem Satz, was es gerade tut (aus seinen eigenen Denkschritten)',
    'Ist das Ergebnis da, klappt der Weg zu einer Zeile zusammen („4 Schritte · 3 Seiten · 48 s“) – antippen zeigt ihn wieder',
    'Ergebnis-Karte mit Zustand: „Ergebnis“ (grün), „Braucht dich“ (gelb, bei Rückfrage oder Freigabe), „Hinweis“ (rot). Daumen, Vorlesen, Neu erzeugen, Dateien und Quellen stehen wie bisher in der Karte',
    'Nur die aktuelle Runde ist offen: Frühere Runden stehen als nummerierte Zeilen darüber; antippen klappt eine auf, „Runde zuklappen“ schließt sie. Im Design „Klassisch“ bleibt der Chat wie bisher',
  ]),
  ('1.131.0', [
    'Behoben: Am Mac war die Figur nicht zu sehen. Sie sitzt jetzt immer sichtbar links unten im Eingabefeld – auch am Mac',
    'Mac wie am Handy: Die Chatliste links ist weg. In der Mitte steht der Faden mit den Karten, links nur noch die schmale Symbolleiste. „Alle Sachen“ (Suche, Ordner) klappt bei Bedarf daneben auf; das Haus-Symbol führt zurück zum Faden',
    'Karte „Arbeitet“ zeigt den Weg: Die letzten Schritte als Punkte (Suchen, Lesen, Kalender …), der aktuelle pulsiert, besuchte Seiten erscheinen darunter. Die Figur läuft zum aktuellen Schritt und kommt danach auf ihren Platz zurück',
    'Zuhören: Nimmt das Mikrofon auf, tritt der Faden zurück, die Figur kommt groß in die Mitte, schließt die Augen, und eine Welle zeigt den echten Pegel',
    'Belvin meldet sich von selbst: höchstens eine violette Karte „Ist mir aufgefallen“ – ein neues Ergebnis aus Beobachtungen und geplanten Aufgaben, oder ein Auftrag, den du an mindestens drei Tagen gegeben hast („Soll ich das von selbst erledigen?“). „Nein“ merkt sich Belvin; abschaltbar unter Einstellungen → Darstellung',
    'Mehr Bewegung: Karten gleiten herein, bei „Neu für dich“ federt ein Haken auf. Arbeitet Belvin, zeigt die Figur das zuerst – was auf dich wartet, steht auf den Karten',
  ]),
  ('1.130.0', [
    'Belvin läuft zur Aufgabe: Arbeitet Belvin an einer Sache, die auf dem Startbild zu sehen ist, verlässt die Figur ihren Platz im Eingabefeld, setzt sich auf die Karte „Arbeitet“ und kommt danach zurück',
    'Belvin hört zu: Solange das Mikrofon aufnimmt, kommt die Figur ein Stück nach vorn, schließt die Augen und ihr Punkt pulsiert',
    'Antworten mit einem Tipp auf dem Startbild: Freigaben haben den Knopf „Freigeben“ (Empfänger, Betreff und Textanfang stehen auf der Karte), Ja/Nein-Rückfragen die Knöpfe „Ja“ und „Nein“. Belvin arbeitet danach in der Sache weiter – du bleibst auf dem Startbild. „Ansehen“ bzw. „Antworten“ öffnet wie bisher die Sache',
    'Neues App-Icon mit der Figur (Mac und Android). Am Mac sitzt die Figur oben in der linken Leiste',
  ]),
  ('1.129.0', [
    'Startbild als Faden mit Karten statt Liste: „Braucht dich“ (gelb, mit einem Knopf: Antworten bzw. Ansehen & freigeben), „Hinweis“ (rot, wenn etwas schiefging), „Arbeitet“ (grün, mit laufendem Balken und dem aktuellen Schritt), „Neu für dich“ (violett, mit dem Anfang der Antwort). Alles Ältere steht kompakt unter „Früher“',
    'Ein Feld für alles: Beim Tippen auf dem Startbild zeigt Belvin passende frühere Sachen und Skills direkt über dem Feld. Antippen = dort weitermachen bzw. Skill einsetzen, Senden = neue Sache. Die Lupe oben entfällt; „Alle Sachen durchsuchen“ steht in derselben Liste',
    'Die Modell-Anzeige oben erscheint nur noch, wenn ein Modell fehlt, lädt oder einen Fehler hat',
    'Farben überall wie bei der Figur: Grün arbeitet, Violett Information, Gelb Rückfrage, Rot Hinweis',
  ]),
  ('1.128.0', [
    'Belvin hat ein Gesicht: eine kleine Figur (Kissen mit Augen, Haken und schwebendem Punkt) sitzt links unten im Eingabefeld. Antippen öffnet das Schnellmenü',
    'Die Figur zeigt den Stand aller Sachen – Grün: bereit oder arbeitet (dann wippt sie), Violett: es gibt eine Information (neue Antwort, Mitteilung), Gelb: eine Rückfrage oder Freigabe wartet auf dich, Rot: etwas ist schiefgegangen',
    'Schnellmenü immer an derselben Stelle: links unten – in der eingeklappten Leiste, im aufgeklappten Eingabefeld (bisher rechts oben) und auf Unterseiten (bisher Kreis rechts unten)',
  ]),
  ('1.127.0', [
    'Startbild: Beim Tippen steht über dem Eingabefeld „Neue Sache“ oder „Weiter in: …“. Belvin schlägt „weiter“ vor, wenn die letzte Sache in den letzten zehn Minuten bewegt wurde, noch läuft oder eine Rückfrage offen ist – sonst „Neue Sache“. Ein Tipp wechselt',
    'Anruf-Assistent („Belvin spricht“): Redet das Gegenüber ohne Pause – Ansage, Band, Warteschleife –, schreibt Belvin jetzt alle 12 Sekunden mit und zeigt es an. Bisher stand bis zu 25 Sekunden lang nichts am Bildschirm. Geantwortet wird weiterhin erst in der Pause',
    'Anruf-Assistent: Hinweis im Gespräch, wenn ein Band läuft („Belvin antwortet, sobald es eine Pause macht“)',
  ]),
  ('1.126.0', [
    'Neuer Aufbau im Design „Begleiter“ – Sachen statt Chats: Statt der drei Reiter Heute / Verlauf / Werkzeuge gibt es ein Startbild. Oben ein Satz zum Stand, darunter „Wartet auf dich“ (Freigaben, Rückfragen, Fehler, Mitteilungen) und „Zuletzt“ mit Stand je Sache (läuft, neue Antwort, Uhrzeit). Die Lupe öffnet alle Sachen mit Suche und Ordnern',
    'Der grüne Kreis ist weg – oben und in der Eingabe. In der Eingabeleiste sitzt links das Schnellmenü, in der Mitte tippst du, rechts startest du das Gespräch',
    'Schnellmenü mit sechs Zeilen statt zwölf Kacheln: Skills & Vorlagen (Skills, Abläufe, Vorlagen, Ideen), Automatik (Geplante Aufgaben, Beobachtungen), Gespräch & Anruf (Gespräch, Anrufen lassen, Mitschrift), Wissen, Mitteilungen (Benachrichtigungen, Ergebnisse) und Einstellungen (Einstellungen, Modelle, Profil, Aktivität, Auswertung, Artefakte, Update, Hilfe). Es fehlt nichts – Zeilen mit mehreren Zielen klappen auf',
    'Mac: Das Schnellmenü steht als schmale Symbolleiste ganz links, daneben deine Sachen, in der Mitte die offene Sache. Das Schnellmenü-Symbol in der Eingabe entfällt dort',
    'Die Ideen-Kacheln des Startbilds liegen jetzt unter Schnellmenü → Skills & Vorlagen → „Ideen zum Ausprobieren“. Im Design „Klassisch“ bleibt alles wie bisher',
  ]),
  ('1.125.2', [
    'Anruf-Assistent („Automatisch“): Läuft ein Band, reagiert Belvin jetzt nach wenigen Sekunden statt gar nicht. Die Warte-Ansicht zeigt, was Belvin hört, und sagt deutlich „Es läuft ein Band – Belvin wartet auf einen Menschen“. Vorher wurde bei ununterbrochenem Reden bis zu 25 Sekunden gesammelt, bevor überhaupt etwas geschah',
    'Mehr Ansagen werden als Band erkannt (Begrüßungsbänder, „Ihr Anruf ist uns wichtig“, Tastenmenüs, Öffnungszeiten, „hinterlassen Sie eine Nachricht“) sowie Warteschleifen-Musik ohne Worte. Soll Belvin trotzdem sprechen, etwa auf die Mailbox: „Jetzt sprechen“',
  ]),
  ('1.125.1', [
    '„Werkzeuge“: Die Beschreibungen der Kacheln haben zwei Zeilen und werden nicht mehr abgeschnitten',
  ]),
  ('1.125.0', [
    'Einstellungen aufgeräumt: aus 19 Einträgen wurden 9 Bereiche – Modelle (Gerät und Cloud), Agent (mit Systemprompt), Guardrails, Sprache & Stimme, Verbindungen (Kalender & Gerät, Tresor & Mail-Konto, MCP, Web-Zugänge, Apps), Browser & Web (Recherche, Websites & Freigaben), Darstellung & Benachrichtigungen, Konto & Daten (Konto/Datenschutz/Abgleich, Meine Daten, Sicherung, Geräte-Setups) und Wartung (Updates, Selbsttest, Protokoll)',
    'Nichts ist entfallen: Jede frühere Seite liegt als Abschnitt oder Zeile in ihrem Bereich. Die Suche findet weiter die alten Namen, Sprünge aus Hilfe und Menüs landen im richtigen Bereich',
  ]),
  ('1.124.0', [
    'Design „Begleiter“ (Schritt 4, Mac): Die Seitenleiste hat oben die drei Orte. „Heute“ zeigt, was fertig ist, läuft oder dich braucht – unten „Neuer Chat“, das aktive Modell und die Einstellungen. „Verlauf“ ist die Chatliste wie bisher, „Werkzeuge“ bündelt alle Bereiche',
    'Im Hauptbereich steht am Mac weiter die Begrüßung mit Schnellstart, Ideen und Skills – „Heute“ liegt dort in der Seitenleiste',
  ]),
  ('1.123.0', [
    'Design „Begleiter“ (Schritt 3, Handy): Die Eingabe ist eine schmale Leiste, solange du nichts tippst – Kreis antippen startet das Gespräch, der Text öffnet das Eingabefeld, das Plus ebenfalls (für Anhänge, Vorlagen und Skills)',
    'Aufgeklappt ist alles wie bisher da: Anhänge, Vorlagen, Diktat, Gespräch, „/“ für Skills und die Zeile mit Gerät, Fragen, Format und Profil. Ohne Text klappt die Leiste von selbst wieder ein; während einer Antwort bleibt sie offen (Stopp-Knopf)',
  ]),
  ('1.122.0', [
    'Design „Begleiter“ (Schritt 2, Handy): Kopfleiste mit drei Orten statt Menü-Knopf – „Heute“, „Verlauf“ und „Werkzeuge“ – und rechts das aktive Modell (antippen: Modelle & Systemcheck). Die Zahl an „Heute“ zeigt, was auf dich wartet',
    '„Verlauf“: Suche, Ordner, angeheftete und alle Chats, Ergebnisse – alles, was bisher im Seitenmenü lag. Ein offener Chat hat oben einen Zurück-Pfeil nach „Heute“; die Zurück-Taste führt ebenfalls dorthin',
    '„Werkzeuge“: alle Bereiche an einem Ort – Gespräch, Skills & Abläufe, Vorlagen, Geplante Aufgaben, Abläufe, Beobachtungen, Wissen, Anrufen lassen, Mitschrift, Ergebnisse, Artefakte, Benachrichtigungen; darunter Modelle, Profil, Einstellungen, Aktivität, Auswertung, Update und Hilfe',
    'Tablet und Mac sowie die Designs „Klassisch“ und „Belvin · warm“ bleiben unverändert',
  ]),
  ('1.121.0', [
    'Neues Design „Begleiter“ (Schritt 1): mittleres Schiefergrau mit weißer Schrift und zurückgenommenem Grün – in der ganzen App. Es wird mit diesem Update einmal eingeschaltet; zurück geht es jederzeit unter Einstellungen → Darstellung → Design („Klassisch“ oder „Belvin · warm“)',
    'Start mit „Heute“: Belvin meldet sich zuerst – was fertig ist, woran es arbeitet und wo es dich braucht. Darunter Karten zum Antippen (Freigabe, Rückfrage, Fehler, laufender Auftrag, neue Antwort, wartende Mitteilungen)',
    'Nichts fällt weg: Schnellstart, Ideen, Skills, Tipp, Menü, Eingabefeld und alle Bereiche bleiben, wo sie sind. Die neue Menüführung (Heute · Verlauf · Werkzeuge) und die Eingabeleiste folgen in den nächsten Schritten',
  ]),
  ('1.120.0', [
    'Anruf-Assistent: Belvin merkt selbst, wann abgehoben wird. Nach dem Wählen „Automatisch“ antippen (oder im Wähl-Fenster „Gewählt – Belvin wartet aufs Abheben“): Belvin hört mit und beginnt von selbst, sobald sich jemand meldet',
    'Freizeichen, Stille und Ansagen (Mailbox, Warteschleife, „nicht erreichbar“) lösen nichts aus. Womit sich das Gegenüber meldet, steht in der Mitschrift und Belvin geht darauf ein',
    'Beim Warten: „Jetzt sprechen“ startet sofort von Hand, „Abbrechen“ führt zurück; meldet sich drei Minuten niemand, hört Belvin auf zu warten. „Belvin spricht“ von Hand gibt es weiter',
  ]),
  ('1.119.0', [
    'Seitenleiste: Bewegte Hinweise neben den Chats – „Wartet auf dich“ (offene Freigabe, Entscheidung, Begleitung), „Rückfrage an dich“, „Neue Antwort“, „Fehler in der letzten Antwort“, „Wartet, bis die laufende Antwort fertig ist“ und wie bisher der Kreis, solange eine Antwort läuft',
    'Zugeklappte Ordner zeigen den Hinweis des zuletzt aktiven Chats darin (Unterordner eingeschlossen)',
    '„Neue Antwort“, Rückfrage und Fehler verschwinden, sobald du den Chat öffnest. Ist am Gerät „Bewegung reduzieren“ an, stehen die Symbole still',
  ]),
  ('1.118.0', [
    'Denkschritte nur noch auf Wunsch: Die Karte „Denkschritte“ erscheint nicht mehr automatisch unter jeder Antwort. Einblenden an der Antwort über „Mehr“ → „Denkschritte zeigen“, oder dauerhaft unter Einstellungen → Darstellung („Denkschritte unter jeder Antwort zeigen“)',
    'Chat und Gespräch: Denk-Abschnitte des Modells in weiteren Schreibweisen (thinking, reasoning, thought, analysis) werden aus der Antwort entfernt und nicht vorgelesen',
  ]),
  ('1.117.0', [
    'Agenten-Profile: Guardrails je Profil einstellbar (wie allgemein eingestellt, Aus, Standard, Streng) – im Profil-Dialog unter den Budgets',
    'Legt auch der Ordner des Chats eine Stufe fest, gilt die strengere der beiden; ohne Festlegung bleibt die allgemeine Einstellung',
  ]),
  ('1.116.1', [
    'Behoben: Antworten aus lauter Nullen („100000000…“). Gerät ein kleines Modell in so eine Wiederholungs-Schleife, bricht Belvin die Ausgabe ab und versucht es einmal neu; hängt es wieder, kommt der brauchbare Teil mit Hinweis statt einer Seite voller Nullen',
  ]),
  ('1.116.0', [
    'Stimme: Englische Namen und Passagen in deutschen Antworten („Safe Mom“, „Open Source“) spricht jetzt dieselbe Stimme mit dem englischen Pocket-Paket statt mit deutscher Aussprache. Das Paket (118 MB) wird am Computer beim nächsten Gespräch einmal nachgeladen; abschaltbar unter Einstellungen → Sprache („Englisches englisch aussprechen“)',
    'Gespräch: Aufträge wie im Chat – „mach mir daraus ein PDF / Word / eine Textdatei / eine Präsentation“ erstellt die Datei mit vollem Inhalt, gesprochen wird nur die kurze Bestätigung. Solche Aufträge gehen ans Hauptmodell',
    'Gespräch und Chat: „Ja, bitte.“ auf ein Angebot („Soll ich das als Datei speichern?“) führt den Auftrag jetzt wirklich aus – bisher fehlte dafür das Werkzeug',
    'Neues Werkzeug „Textdatei erstellen“ (.txt / .md) für Listen und Notizen',
    'Gesprächsseite zeigt die im Gespräch erstellten Dateien zum Antippen',
  ]),
  ('1.115.0', [
    'Setup anpassen (Mac): neues Feld „Gespräch (Voice)“ – Sprachmodell antwortet, kleines Gesprächsmodell oder „Qwen3-Omni hört direkt“',
    'Qwen3-Omni als Gesprächsmodell bleibt jetzt NEBEN dem Sprachmodell geladen (z. B. neben Qwen 4): hört direkt zu und antwortet, Schwieriges übernimmt das Sprachmodell – kein Umladen mehr',
    'Reicht der Arbeitsspeicher nicht für beide, hört die gewählte Spracherkennung zu und das Sprachmodell bleibt geladen',
  ]),
  ('1.114.0', [
    'Feedback im Admin-Bereich: In Auswertung → Feedback lässt sich „Mit Inhalt an den Admin-Bereich senden“ einschalten (Standard: aus) – dann gehen Wertung, Gründe, Kommentar, Frage und Antwort-Auszug an deine Agent-API',
    'Im Admin-Bereich (Server v13): Abschnitt „Feedback“ mit Zahlen und Tabelle, Export als CSV oder Markdown für Tickets, Löschen am Server',
    'Ausschalten löscht den Stand dieses Geräts am Server; Inhalte privater Chats werden nie gesendet',
  ]),
  ('1.113.0', [
    'Feedback: Unter jeder Antwort gibt es Daumen hoch und Daumen runter; bei Daumen runter wählst du Gründe (falsch, unvollständig, zu lang …) und kannst einen Kommentar schreiben',
    'Auswertung → Feedback: Zahl und Anteil der guten Bewertungen, Gründe und Modelle bei Daumen runter, die letzte Kritik',
    'Export der Bewertungen als CSV (für Tabellen) oder Markdown (als Vorlage für Tickets) – mit Frage, Antwort-Auszug, Modell, Werkzeugen und Dauer; Inhalte privater Chats bleiben draußen',
  ]),
  ('1.112.0', [
    'Mehrere Chats gleichzeitig: Läuft schon eine Antwort, antwortet ein anderer Chat sofort parallel, wenn er über Cloud oder On-Prem läuft – bis zu drei Antworten gleichzeitig, jede mit eigenem Stopp-Knopf',
    'Hybrid-Chats: Ist das Modell am Gerät belegt, fragt Belvin, ob die Frage ausnahmsweise über die Cloud beantwortet werden soll – ohne dein Ja wartet sie wie bisher',
    'Unverändert einzeln: das Modell am Gerät (eine Antwort gleichzeitig), Begleiten und Web-Jobs (ein Browser), Skills mit /befehl und Nachrichten mit Anhang',
  ]),
  ('1.111.0', [
    'Neue Rechen-Bibliothek für Sprachmodelle (llama.cpp b13035 statt b12522) – Voraussetzung für die Qwen-4-Bauart; betrifft alle lokalen Modelle',
    'Neu im Katalog (Mac): Qwen 4 35B A3B – 37 GB, für Macs mit viel Arbeitsspeicher. Vorerst ohne Bildverständnis; fürs Gespräch („hört direkt“) bleibt Qwen3-Omni, am Handy bleibt Gemma',
  ]),
  ('1.110.0', [
    'Chats per Web-Link teilen – Ende-zu-Ende verschlüsselt: Belvin verschlüsselt den Chat auf dem Gerät und legt ihn auf deinen Server; öffnen kann ihn nur, wer den Link UND den Code hat (der Server nicht)',
    'Beim Erstellen wählst du die Laufzeit (1, 7, 30 Tage oder 1 Jahr) und bekommst Link und Code getrennt zum Kopieren',
    '„Meine geteilten Links“: alle Links mit Ablauf und Aufrufen, Link und Code erneut ansehen, jederzeit löschen',
    'Private Chats werden nie per Link geteilt; nötig sind die Anmeldung mit SSO und Server-Version 12',
  ]),
  ('1.109.0', [
    'Chats teilen: Im Menü eines Chats (⋯) gibt es „Teilen …“ – als Text kopieren, als PDF oder als Markdown-Datei an andere Apps geben (Mail, Messenger, AirDrop …)',
    'Geteilt werden Fragen, Antworten, Karten-Links und Web-Quellen – keine Denkschritte und keine Anhänge; bei privaten Chats warnt Belvin vorher',
  ]),
  ('1.108.0', [
    'Skills mit Ergebnis-Vorlagen: Eine Vorlage im Skill (Ordner templates/) gibt den Aufbau des Ergebnisses verbindlich vor – Belvin füllt die {{Platzhalter}} und hält Überschriften und Reihenfolge ein',
    'Die Vorlage legt auch die Ausgabe fest: Antwort im Chat, Word, PDF oder Präsentation (Dateiname z. B. protokoll.word.md)',
    'Im Skill-Editor unter „Dateien“: „Ergebnis-Vorlage schreiben“ und vorhandene Vorlagen per Tipp ändern; beim Import/Export im Agent-Skills-Format bleiben sie erhalten',
  ]),
  ('1.107.4', [
    'Schnell einrichten: Der gespeicherte Standard gilt jetzt auch mit automatischer Modellwahl – das gewählte Sprachmodell wird ihr Alltagsmodell, statt dass sie nach einer Pause wieder ihr eigenes lädt',
    'Der gespeicherte Standard lässt sich direkt im Systemcheck ändern („Ändern“); der Dialog zeigt dann deine Auswahl, nicht wieder den Vorschlag',
    'Geräte-Setups merken sich auch die Modelle der automatischen Modellwahl',
  ]),
  ('1.107.3', [
    'Wetter: Klein geschriebene Orte („wetter in tokio japan“, diktiert) und Fragen ohne „in“ („Wetter Tokio“, „Berlin Wetter“) werden erkannt – bisher kam dann still das Wetter des Heimatorts',
    'Begleiten: Tut ein Link beim Klicken nichts, öffnet Belvin sein Ziel direkt; Sprungmarken innerhalb der Seite erkennt es und liest den Abschnitt, statt weiterzuklicken',
    'Begleiten: Haben mehrere Schritte hintereinander keine Wirkung – auch abwechselnd an verschiedenen Knöpfen –, fragt Belvin schon nach dem dritten und sagt, dass es dort vielleicht nichts zum Auswählen gibt (z. B. keine freien Termine)',
  ]),
  ('1.107.2', [
    'Systemcheck → „Schnell einrichten“ am Handy: Die beiden Vorschläge stehen jetzt untereinander, die Knöpfe „Laden & aktivieren“ und „Anpassen …“ brechen nicht mehr um',
    'Webseite (Server v11) überarbeitet: neue Funktionen und neue Bilder aus der App',
  ]),
  ('1.107.1', [
    'Sicherheitsprüfung der App – Korrekturen: Links der Form junels://frage?text=… schicken einen Auftrag nicht mehr sofort ab; Belvin zeigt den Text und fragt erst (so kann keine Webseite heimlich Aufträge auslösen)',
    'Schutz des Heimnetzes: Webseiten können Belvin nicht mehr per Weiterleitung oder trickreicher Schreibweise (IPv6, Zahlen-Adressen) auf Router, NAS & Co. schicken; der Browser öffnet lokale Adressen nur, wenn du sie selbst nennst',
    'Der GitHub-Token für Updates liegt jetzt im Tresor (Schlüsselbund/Keystore) statt als Datei; Updates werden nur noch über verschlüsselte Adressen geladen',
    'E-Mail-Versand prüft Empfänger und Absender streng – keine eingeschleusten Zusatz-Empfänger oder Kopfzeilen',
    'Wiederherstellen einer Sicherung überschreibt keine Modelle, Updates, Schlüssel oder Tokens; MCP-Server begrenzt die Anfragegröße in jedem Fall',
  ]),
  ('1.107.0', [
    'Systemcheck → „Schnell einrichten“: Jeder Vorschlag (Handy/Desktop) hat jetzt „Anpassen …“ – Sprachmodell, Spracherkennung und Stimme selbst wählen (nur was auf diesem Gerät läuft), Download-Größe wird mitgerechnet',
    'Das eigene Set lässt sich dabei als Standard für dieses Gerät speichern; es landet bei den Geräte-Setups und wird nach Sicherung oder Abgleich automatisch wieder eingestellt',
    'Die Karte zeigt den gespeicherten Standard des Geräts und führt direkt zu den Geräte-Setups',
  ]),
  ('1.106.0', [
    'Begleiten mit Bericht: Unter der Antwort lässt sich aufklappen, was Belvin getan und entschieden hat – jeder Schritt mit Begründung und Ergebnis, farblich getrennt nach „selbst gewählt“, „mit dir abgestimmt“ und „ohne Erfolg“',
    'Vor „Termin buchen“ & Co. zeigt die Rückfrage jetzt, was die Seite wirklich bucht (Datum, Uhrzeit, Preis) neben deinem Auftrag – so fällt ein falscher Tag sofort auf',
    'Belvin wählt nur Termine, die zu Tag und Zeitfenster aus dem Auftrag passen, und nennt am Ende ausdrücklich jede Abweichung vom Auftrag',
    'Persönliche Angaben wie die Anrede rät Belvin nicht mehr: Steht sie nicht in „Meine Daten“, fragt es dich',
    'Hängt ein Knopf („Weiter“ ohne Wirkung), fragt Belvin nach dem dritten Versuch – auch wenn die Seite zwischendurch neu geladen wurde',
  ]),
  ('1.105.1', [
    'Steht in einem Auftrag die Adresse eines MCP-Servers (z. B. in der Aufpass-Liste), öffnet Belvin sie nicht mehr im Browser (das ergab nur „HTTP 405“), sondern nutzt die Werkzeuge dieses Servers – oder sagt dir, dass du ihn unter Einstellungen → MCP-Store & Server hinzufügen musst',
    'Nennst du einen eingerichteten MCP-Server beim Namen oder mit seiner Adresse, stehen seine Werkzeuge für diese Anfrage sicher bereit',
  ]),
  ('1.105.0', [
    'Wetter als animierte Karte: Die schnelle Wetterantwort zeigt jetzt zusätzlich zum Text eine bewegte Grafik – Sonne, ziehende Wolken, fallender Regen oder Schnee, Blitz bei Gewitter –, die Temperatur zählt hoch, dazu Tagesspanne, Regenrisiko als Ring und die nächsten Tage',
    'Ist „Bewegung reduzieren“ im System eingeschaltet, bleibt die Karte ruhig',
  ]),
  ('1.104.6', [
    'Begleiten meldet „fertig“ nur noch, wenn die Seite es hergibt: Zeigt sie Fehlermeldungen oder leere Pflichtfelder, behebt Belvin das oder fragt dich; sonst wird die Erfolgsmeldung der Seite noch einmal gegengeprüft',
    'Formularfehler werden erkannt: rote Meldungen der Seite und der Zustand jedes Feldes (ausgefüllt, leer, fehlerhaft) gehen an das Modell – fehlt z. B. die Telefonnummer, fragt Belvin danach',
    'Vor verbindlichen Knöpfen (buchen, bestellen, absenden, bezahlen …) fragt Belvin dich jetzt immer – diese Sperre entscheidet nicht mehr das Modell',
    'Auswahl-Karten mit verstecktem Auswahlpunkt (z. B. „Friseurservice“ / „Styleservice“) sind jetzt als Optionen sichtbar und anklickbar',
    'Wählt das Modell eine Nummer, die es auf der Seite nicht gibt, bekommt es die gültigen Nummern genannt und fragt nach drei Versuchen',
  ]),
  ('1.104.5', [
    'Begleiten: Nach einem Klick wartet Belvin, bis die Seite fertig nachgeladen hat (z. B. die Studio-Liste bei dm) – bisher sah das Modell die Treffer nicht und ging ohne Studio weiter, am Ende blieb die Seite weiß',
    'Gesperrte Schritte eines Assistenten (ausgegraute „2 Behandlung“, „3 Termin“) werden nicht mehr angeboten',
    'Neue Aktion „Seite neu laden“; eine leere Seite erkennt Belvin und lädt neu oder geht zurück, statt eine erfundene Adresse zu öffnen',
    'Gibt es die gewünschte Filiale oder Uhrzeit nicht, fragt Belvin und nennt die nächstbesten Möglichkeiten',
  ]),
  ('1.104.4', [
    'Begleiten: Suchfelder mit Vorschlagsliste (z. B. dm-Studiosuche) funktionieren – Belvin tippt wie auf der Tastatur, sieht die Vorschläge und wählt einen aus',
    'Suchfelder werden nicht mehr fälschlich als Passwortfeld behandelt (PLZ-Suche bei dm)',
    'Auswahl-Karten mit Link darin (Studio- oder Filialkarten) sind jetzt anklickbar; Schritte eines Assistenten, die noch gar nicht zu sehen sind, werden nicht mehr angeboten',
    'Kein endloses Scrollen mehr: Steht die Seite schon am Ende, merkt Belvin das; nach drei Scroll-Versuchen muss es etwas anderes tun, nach sechs fragt es dich',
    'Nennst du im Auftrag selbst Ort, Filiale oder Uhrzeit, nimmt Belvin genau diese statt der gespeicherten Daten',
  ]),
  ('1.104.3', [
    'Begleiten: Was du während der Arbeit oder während einer Übergabe schreibst (z. B. „Registriere dich!“), kommt jetzt sofort beim Agenten an – er macht damit weiter, statt auf „Weiter“ zu warten',
    'Konto anlegen: Auf Wunsch klickt Belvin selbst auf „Konto anlegen“, füllt das Formular mit deinen Daten aus und übergibt nur für Passwort und Absenden',
    'Bei einer Anmeldeseite fragt Belvin zuerst, ob du schon ein Konto hast, und verlässt eine begonnene Buchung nicht mehr über Logo oder Startseite',
    'Im Verlauf steht bei einem Seitenwechsel die Adresse der neuen Seite; getippte Platzhalter wie „PLZ/Ort aus Meine Daten“ werden als Orts-Suche ausgeführt',
  ]),
  ('1.104.2', [
    'Geplante Prompts (z. B. Morgen-Übersicht) laufen jetzt in einem eigenen, fortlaufenden Chat – immer demselben – statt in der Sammlung „Ergebnisse“',
    'Begleiten: Belvin sieht jetzt alle bedienbaren Elemente der ganzen Seite (mit „weiter unten/oben“) und muss dafür nicht mehr scrollen',
    'Begleiten: Im Verlauf steht, ob ein Klick eine neue Seite gebracht hat; Info-Bereiche (Preise, Reiter, FAQ) werden nicht mehr mehrfach angeklickt',
    'Begleiten: Findet das Modell kein passendes Element, fragt Belvin dich nach drei Versuchen, statt still 20 Schritte zu verbrauchen; bei Anmeldung wird übergeben',
  ]),
  ('1.104.1', [
    'Begleiten: Belvin blieb in einer Schleife hängen („Suche in deiner Nähe“ 20-mal) – jetzt wechselt es nach einem Fehlversuch den Weg und fragt dich spätestens nach dem dritten',
    'Orts-Suche: das Modell nennt das Suchfeld selbst; PLZ/Ort aus „Meine Daten“ landen dort (bisher wurde das Fressnapf-Feld nicht erkannt und einmal sogar der Text „mein_ort“ getippt)',
    'Antworten des Modells sind jetzt immer gültige Schritte – kein rohes {"gedanke": …} mehr im Chat',
    'Symbol-Knöpfe ohne Text heißen nicht mehr „Zur # gehen“, sondern z. B. „Auf-/Zuklappen bei Hunderasse S“',
    '„Meine Daten“ am Mac: Eingaben nach dem ersten automatischen Speichern gingen verloren – behoben; mit Anzeige „Gespeichert um …“ und Knopf „Speichern & schließen“',
  ]),
  ('1.104.0', [
    'Begleiten neu als echter Agent: Das Modell sieht die Seite und entscheidet jeden Schritt selbst (klicken, tippen, wählen, scrollen, zurück) – so lange, bis das Ziel erreicht ist oder es dich wirklich braucht. Die festen Stichwort-Regeln der letzten Versionen sind entfernt',
    'Belvin fragt nur noch, wenn eine Entscheidung fehlt, die nur du treffen kannst, und übergibt bei Anmeldung, Zahlung oder Captcha; deine Antwort im Chat setzt die Arbeit dort fort, wo sie stand',
    'Jeder Schritt steht mit Begründung unter „Schritte“ und auf der Begleit-Karte; Stopp bricht sofort ab',
    '„Meine Daten“: mehrere Profile (z. B. „Alles“, „Nur das Nötigste“, „Firma“) mit Standard-Profil, Kopieren, Umbenennen',
    'Gibt es mehrere Profile, fragt Belvin vor dem Ausfüllen, welches es für diesen Chat nehmen soll – oder keines',
    '„Meine Daten“ werden jetzt verschlüsselt in einer eigenen Datei gespeichert (Schlüssel im Schlüsselbund bzw. Android-Keystore); vorhandene Daten ziehen automatisch um',
    'Behoben: Eingaben in „Meine Daten“ gingen verloren, wenn man die Seite ohne „Speichern“ verließ – jetzt wird jede Änderung sofort gesichert',
    'Einstellungen: beschädigte Datei wird aus einer Sicherung wiederhergestellt statt mit leeren Werten zu starten',
  ]),
  ('1.103.1', [
    'Begleiten: Knöpfe werden mit ihrem sichtbaren Text erkannt (bisher bei manchen Seiten nur „Zur # gehen“ – deshalb fand Belvin z. B. bei Fressnapf „Termin vereinbaren“ nicht)',
    'Filial-/Salonsuche: Belvin trägt PLZ und Ort aus „Meine Daten“ selbst ins Suchfeld ein, wählt den nächsten Standort und klickt weiter zur Buchung',
    'Verlangt die Seite unterwegs ein Kundenkonto, übergibt Belvin sofort an dich („Weiter“ tippen, dann geht es weiter) statt stehen zu bleiben',
    'Seite wird beim Start nicht mehr doppelt geladen; Karten-Fußzeilen („Fehler bei Google Maps melden“) erscheinen nicht mehr als Treffer',
  ]),
  ('1.103.0', [
    'Begleiten handelt selbst: findet den Weg zum Formular allein (Knopf „Termin buchen“, Filiale/Kachel, eingebettetes Buchungsfenster) statt zu beschreiben, was es sieht',
    '„Meine Daten“ (Name, Adresse, E-Mail, Telefon) werden automatisch eingetragen – Belvin fragt nur noch, was wirklich fehlt',
    'Browser sieht mehr: eingebettete Buchungs-Widgets (iframes), klickbare Kacheln ohne echten Knopf, Seiteninhalt weiter unten; Klicks wie mit der Maus',
    'Bewirkt ein Klick nichts, merkt Belvin das und versucht ein anderes Element statt aufzugeben',
    'Neuer Schalter auf der Begleit-Karte: „Zusehen“ (Mauszeiger, Klicks, Tippen sichtbar) oder „Nur Schritte“ (schneller, Mitteilung, sobald du etwas tun musst)',
    'Kein verirrtes „assistant“ mehr am Anfang von Antworten',
  ]),
  ('1.102.2', [
    'Aussprache: Mail-Adressen mit Bindestrich-Domains („hilfe@id-austria.gv.at“ → hilfe ät I De Austria Punkt Ge Fau Punkt A Te), Wortteile wie „E-Mail-Adresse“ oder „YouTube-Kanal“',
    '„(Quelle: …)“ wird nicht mehr vorgelesen',
  ]),
  ('1.102.1', [
    'Bessere Aussprache: rund 100 englische Wörter und Marken (YouTube, Manhunt, Google, iPhone, WhatsApp, Update, Meeting …) klingen jetzt richtig',
    'Domains und Mail-Adressen werden verständlich gesprochen („orf.at“ → O Er Eff Punkt A Te, „youtube.com“ → Juhtjuhb Punkt komm); Abkürzungen wie KI, ORF, PDF buchstabiert',
    'Eigene Aussprache: Einstellungen → Sprache → Aussprache – eine Zeile pro Wort, z. B. „Manhunt = Männhant“',
  ]),
  ('1.102.0', [
    'Neu (Mac, Beta): Qwen3-Omni 30B hört direkt zu – Einstellungen → Sprache → Erkennung „Qwen3-Omni hört direkt“. Im Test mit echten deutschen Aufnahmen weniger Fehler als Parakeet (4,4 % statt 7 % Wortfehler)',
    'Umschalten jederzeit zwischen Parakeet (schnell) und Qwen3-Omni; antwortet Omni gerade, springt Parakeet beim Zuhören ein',
    'Qwen3-Omni lädt seinen Ton- und Bild-Projektor gleich mit; antworten tut es selbst, vorlesen weiter die gewählte Stimme',
  ]),
  ('1.101.0', [
    'Herzschlag ist jetzt ein Ablauf: Prozesse → + → „Aufpassen (Herzschlag)“ – mehrere Wächter mit eigener Liste und Zeit möglich. Ein schon eingerichteter Herzschlag wurde übernommen',
    'Abläufe: neuer Zeitplan „Regelmäßig“ (alle 15 Minuten bis 4 Stunden, nur zwischen bestimmten Uhrzeiten)',
    'Agent-Baustein „Nur melden, wenn es etwas gibt“: ohne Befund endet der Ablauf still, schon Gemeldetes kommt 24 h nicht noch einmal',
    'Profil-Knopf direkt über der Eingabe (neben Format): Profil dieses Chats sehen und wechseln',
  ]),
  ('1.100.1', [
    'Web-Aufgaben („Vereinbare einen Termin bei Fressnapf“, „in Chrome bestellen“): Belvin erledigt sie im eigenen Browser, statt nur Chrome zu öffnen und aufzuhören',
  ]),
  ('1.100.0', [
    'Neu: Herzschlag – Belvin schaut regelmäßig von selbst nach (Prüfliste, z. B. wichtige Mails, nächster Termin, Regen) und meldet sich nur, wenn es etwas gibt',
    'Einstellbar: wie oft, aktive Stunden, Profil; „Jetzt nachsehen“ zum Ausprobieren; Meldungen unter Ergebnisse, nichts doppelt',
  ]),
  ('1.99.4', [
    'Profil pro Chat: oben im Chat auf den Profilnamen tippen → Profil nur für diesen Chat wählen, bearbeiten oder neu anlegen',
    'Ordner können ein Profil vorgeben – alle Chats darin nutzen es, solange sie kein eigenes haben',
    'Profile können jetzt auch ein festes Modell, Internet erlaubt/aus und eine Auswahl an Werkzeugen festlegen; bis zu 30 Schritte',
  ]),
  ('1.99.3', [
    'Bessere Werkzeugwahl: unbekannte Namen („Was ist Snaff.ai?“, „Was kann Mouse Bot?“) werden nachgeschlagen statt erfunden',
    'Erkannt auch ohne Schlüsselwort: „gerade“, „derzeit“, Öffnungszeiten, Kurse, Spielergebnisse, Sperren · Wetter („Wird es warm?“) · Timer und Wecker · Postfach · „Hab ich Zeit?“ · „Mal mir …“',
    'Getestet mit 130 Beispielsätzen: richtiges Werkzeug vorher 60 %, jetzt 90 %',
  ]),
  ('1.99.2', [
    'Mac bedienen: Nennt deine Nachricht eine freigegebene App („Was ist in Chrome offen?“), bekommt Belvin das Werkzeug – vorher antwortete es manchmal „kein Zugriff“',
  ]),
  ('1.99.1', [
    'Mac bedienen: eigener Eintrag unter Erweiterungen mit Kasten „Belvin Helfer“ – Status, Knopf „Helfer starten“, direkte Wege zu den Freigaben in den Systemeinstellungen',
    'Hilfe „Mac bedienen lassen“ erklärt die Einrichtung Schritt für Schritt',
  ]),
  ('1.99.0', [
    'Neu (Beta, Mac): Belvin bedient freigegebene Apps – Fenster lesen, klicken, tippen, Tasten, Bildschirmfoto. Einschalten unter Apps steuern → „Bildschirm bedienen“',
    'Dafür gibt es den „Belvin Helfer“: kleines Programm ohne Sandbox, nur von Belvin nutzbar; Belvin selbst bleibt in der Sandbox',
    'Schutz: nie Passwörter oder Kontonummern, Senden/Kaufen/Löschen nur nach Rückfrage, Esc bricht sofort ab, Hinweis „Belvin steuert den Mac“',
  ]),
  ('1.98.4', [
    'Skills, die eine bestimmte Seite nennen (z. B. „auf amazon.de suchen“): die Websuche bleibt auf dieser Seite',
    'Skill-Anleitung lädt auch, wenn das Modell sie als „Datei“ ohne Pfad anfordert',
    'Automatische Modellwahl: Muse Glimmer wird nicht mehr als „schnelles“ Modell eingeplant (es rechnet dicht und ist viel langsamer als Gemma 26B) – einfache Fragen und Skills laufen wieder auf Gemma',
  ]),
  ('1.98.2', [
    'Gespräch auf starken Macs (ab 16 GB): immer das Hauptmodell, nie mehr das kleine 2B-Modell',
    '„Stopp“, „hör auf“, „Belvin stopp“ halten die Antwort sofort an – auch ohne Namen und ohne dass das Modell gefragt wird',
    'Mac: Echo-Unterdrückung startet zuverlässiger (zweiter Versuch bei Fehler -10875)',
  ]),
  ('1.98.1', [
    'Gespräch am Mac: Ist das Hauptmodell schnell genug (z. B. Gemma 26B oder Muse Glimmer), antwortet es selbst statt des kleinen 2B-Modells – keine wiederholten Sätze und Verwechslungen mehr',
    'Stimme: Sätze werden nur noch in einer Wortpause geteilt – vorher konnte am Übergang eine Silbe oder ein Wort fehlen',
    'Internet-Freigabe per Stimme: ein schnelles „Ja“ direkt nach der Frage geht nicht mehr verloren, mehr Zeit zum Antworten',
  ]),
  ('1.98.0', [
    'Neues Modell für Macs ab 32 GB: Muse Glimmer 30B von Meta (Apache 2.0) – stark bei Werkzeugen und mehrstufigen Aufgaben, versteht Bilder',
    'Langsamer als Gemma 26B, deshalb nur auf Wunsch unter Modelle; Gemma bleibt die Empfehlung',
  ]),
  ('1.97.1', [
    'Private Chats werden verschlüsselt gespeichert (Schlüssel im Schlüsselbund bzw. Android-Keystore) – auch die Titel',
    'Ohne Bildschirmsperre am Gerät schützt ein eigener App-Code die privaten Chats, mit Wartezeit nach Fehlversuchen',
  ]),
  ('1.97.0', [
    'Private Chats: im Chat-Menü „Privat machen“. Öffnen und Weiterschreiben nur nach Fingerabdruck, Gesicht oder Gerätecode (Mac: Touch ID oder Passwort)',
    'Gesperrt wieder beim Wechsel in einen anderen Chat und nach 30 Sekunden im Hintergrund. In der Seitenleiste steht nur „Privater Chat“ mit Schloss',
    'Aus privaten Chats kommt nichts ins Gedächtnis, der Agent durchsucht sie nie, und die Chat-Suche findet sie nur über den Titel, wenn sie entsperrt sind',
  ]),
  ('1.96.0', [
    'Statuszeile beim Warten: was Belvin gerade tut (versteht, sucht im Web, liest, schreibt …), seit wie vielen Sekunden – und „Abbrechen“ direkt daneben. Ab 10 Sekunden wird sie gelb',
    'Internet- und Cloud-Freigabe als Karte im Chat statt als Fenster darüber: „Einmal erlauben“, „Für diesen Chat“ oder „Nein“. Ist der Chat gerade nicht zu sehen, kommt wie bisher das Fenster',
    'Unter der letzten Antwort: zwei bis drei passende nächste Schritte (z. B. „Sag mir Bescheid, wenn der Preis fällt“) – ein Tipp setzt sie ins Eingabefeld',
    'Quellen als blaue Chips; ein Tipp öffnet die Webseite',
    'Anruf-Assistent: runde Symbol-Knöpfe wie beim Telefon (Wählen, Belvin spricht, Übernehmen, Beenden); Vorlage speichern als Lesezeichen-Symbol',
  ]),
  ('1.95.2', [
    'Mac: Der Schlüsselbund fragt nur noch einmal pro Update nach dem Passwort statt für jedes gespeicherte Geheimnis. Alle Geheimnisse liegen jetzt in einem Eintrag (einmalige Übernahme der alten Einträge)',
  ]),
  ('1.95.1', [
    'Startseite am Handy: Ideen und Skills liegen nebeneinander zum Wischen statt untereinander – deutlich weniger Scrollen',
  ]),
  ('1.95.0', [
    'Startseite auf breiten Bildschirmen nebeneinander: Begrüßung als eine Zeile mit Status rechts, darunter Schnellstart, dann Ideen links und Skills mit Tipp rechts – am Mac ohne Scrollen',
    'Am Handy und in schmalen Fenstern bleibt die Startseite untereinander',
  ]),
  ('1.94.0', [
    'Mac: echte Echo-Unterdrückung im Gesprächsmodus und beim Anruf-Assistenten. Aufnahme und Wiedergabe laufen jetzt gemeinsam über Apples Sprachverarbeitung (wie FaceTime) – Belvin hört seine eigene Stimme nicht mehr über den Lautsprecher',
    'Dadurch kannst du Belvin auch am Mac leichter ins Wort fallen (die Schwelle während er spricht ist deutlich niedriger)',
    'Klappt die Sprachverarbeitung auf einem Mac nicht, nimmt Belvin automatisch die bisherige Aufnahme (steht im Protokoll)',
  ]),
  ('1.93.0', [
    'Neue Startseite: Schnellstart (Gespräch, Anrufen lassen, Recherche, Skills), Ideen nach Themen (Alltag, Recherche, Erstellen, Automatisieren), deine Skills mit Kurzbeschreibung und ein Tipp, der wechselt',
    'Ideen setzen den Text jetzt ins Eingabefeld (anpassen, dann senden) – der Pfeil auf der Karte schickt sofort ab. Skills starten mit „/befehl“',
    'Englisch: Startseite, Artefakte/Metriken, Modellstatus, Chat-Titel und Skill-Namen werden jetzt übersetzt (vorher blieben die Ideen auf Deutsch, weil sie nur einmal beim Start übersetzt wurden)',
  ]),
  ('1.92.0', [
    'Gesprächsmodus: Belvin erkennt seine eigene Stimme, wenn das Mikrofon den Lautsprecher mithört, und antwortet nicht mehr darauf. Das war die Ursache, warum er denselben Satz immer wieder sagte und dich nicht ausreden ließ',
    'Internet-Freigabe per Stimme: Das Echo der eigenen Frage („… ja oder nein?“) wurde als „nein“ gewertet. Jetzt zählt nur deine Antwort',
    'Keine automatischen Stimmwechsel mehr. Ist die Stimme langsam, gibt es nur einen Vorschlag. Jeder Stimmwechsel steht jetzt im Protokoll',
    'Anruf-Assistent flexibel: Die Wunschzeit ist nur noch eine Vorliebe. Belvin liest deinen Kalender, kennt deine freien Zeiten der nächsten zwei Wochen und nimmt passende Angebote an – kein Beharren auf einer Uhrzeit, keine Schleifen mehr',
    'Schalter „Flexibel“ im Anruf-Assistenten (Standard an, wird in Vorlagen mitgespeichert)',
  ]),
  ('1.91.0', [
    'Anruf-Assistent: Vorlagen – ausgefüllte Angaben mit „Als Vorlage speichern“ ablegen und mit einem Tipp wieder einsetzen (✕ am Chip löscht sie)',
    'Sagst du „Ruf beim Friseur an …“ und es gibt eine passende Vorlage, kommen Nummer, Name, Zeitfenster und Angaben automatisch daraus',
  ]),
  ('1.90.6', [
    'Das starke Modell wird nicht mehr auf Verdacht beim Start mitgeladen, sondern erst bei der ersten komplexen Aufgabe (dauert ca. 1 s). Nach 10 statt 30 Minuten Pause wird es wieder freigegeben – spart viele GB Speicher',
    'Anruf-Assistent gibt ein ungenutztes starkes Modell vor dem Gespräch frei',
  ]),
  ('1.90.5', [
    'Sprachausgabe: Datum, Uhrzeit und Zahlen werden ausgeschrieben – „1.12. um 16:30“ wird zu „ersten Dezember um sechzehn Uhr dreißig“. Vorher wurde „1.12.“ als Uhrzeit „1 Uhr 12“ gelesen, und die Stimme stolperte über Ziffern',
    'Telefonnummern Ziffer für Ziffer, Tausenderpunkte und Kommazahlen richtig',
    'Anruf-Assistent: Antwort wird in einem Stück gesprochen – keine Pausen mehr zwischen den Sätzen',
  ]),
  ('1.90.4', [
    'Mac: Sätze laufen über einen eigenen Player (AVAudioPlayer). Der bisherige hing, solange das Mikrofon lief – daher das Stocken, auch in 1.90.1 noch',
    'Anruf-Assistent redet nicht mehr dazwischen: Spricht das Gegenüber weiter, während Belvin überlegt, verwirft Belvin die Antwort und hört zu. Klingt ein Satz unfertig, wartet Belvin kurz',
    'Termin gilt erst, wenn das Gegenüber ausdrücklich zustimmt („Ja, passt“). Ohne Antwort des Gegenübers wird kein Ergebnis übernommen',
    'Kein vorschnelles Auflegen mehr: Belvin fragt, ob noch etwas gebraucht wird, und beendet erst, wenn danach 5 Sekunden Ruhe ist',
  ]),
  ('1.90.3', [
    'Anruf-Assistent erkennt jetzt auch „Friseurtermin“, „Arzttermin“, „Tisch reservieren“ und Nummern statt Namen – vorher landete so ein Wunsch beim normalen Agenten, der nur die Telefon-App öffnete',
    'Android: kein „Hier wählen“ mehr – in ein Telefonat auf demselben Handy kann keine App hineinsprechen. Gewählt wird mit einem zweiten Telefon (QR-Code)',
  ]),
  ('1.90.2', [
    'Anruf-Assistent am Mac ohne iPhone: „Mit dem Handy wählen“ zeigt die Nummer groß und als QR-Code – mit der Handy-Kamera scannen, anrufen, Lautsprecher an, fertig. FaceTime gibt es nur noch als eigene Option',
  ]),
  ('1.90.1', [
    'Stimme stottert nicht mehr: Am Mac meldete sich der Player manchmal verspätet, obwohl der Ton schon lief – Belvin brach dann ab und setzte den Satz neu an. Jetzt spielt er einfach weiter (auch im Gesprächsmodus)',
    'Anruf-Assistent: Mikrofon startet vor der ersten Ansage (startete es mitten in der Wiedergabe, hing am Mac der Player) und Belvin spricht nur ganze Sätze – keine Pausen mehr mitten im Satz',
  ]),
  ('1.90.0', [
    'Neu: Anruf-Assistent – Belvin telefoniert für dich und vereinbart einen Termin. „Ruf beim Friseur an und mach mir einen Termin für Dienstag ab 16 Uhr“ öffnet ihn vorausgefüllt',
    'Belvin stellt sich am Telefon als KI-Assistent vor, sagt nur Termine in deinen Zeitfenstern zu, lässt belegte Zeiten aus deinem Kalender aus und gibt nur frei gegebene Daten weiter',
    'Wählen am Mac über das iPhone (FaceTime) oder mit einem Telefon auf Lautsprecher daneben; „Ich übernehme“ jederzeit',
    'Danach: Ergebnis und Mitschrift als Chat, Termin mit einem Tipp in den Kalender',
  ]),
  ('1.89.2', [
    'Hybrid korrigiert: Nach „Ganzer Chat“ bei der Cloud-Freigabe ging jede weitere Frage dieses Chats direkt an die Cloud. Jetzt antwortet immer zuerst das Gerät (bzw. On-Prem); die Cloud kommt nur als Rückfall – die Freigabe spart nur die Rückfrage',
    'Rückfall auch, wenn das Gerät selbst sagt, dass es die Antwort nicht weiß („keine Daten“, „weiß ich nicht“) – nicht nur bei Fehlern',
    'Web-Jobs im Hybrid-Modus planen zuerst am Gerät, die Cloud nur, wenn der Plan zu dünn ist',
  ]),
  ('1.89.1', [
    'Web-Jobs: neben Pause, Fortsetzen und Abbrechen jetzt auch „Überspringen“ – der aktuelle Schritt wird abgebrochen bzw. als übersprungen markiert und es geht mit dem nächsten weiter',
  ]),
  ('1.89.0', [
    'Browser lehnt Cookie-Banner automatisch ab („Alle ablehnen“ / „Nur notwendige“ – OneTrust, Didomi, Cookiebot, Usercentrics u. a.)',
    'Sichtbar, was im Browser passiert: Mauszeiger fährt zum Element, Klick-Welle, Text wird Buchstabe für Buchstabe getippt, sanftes Scrollen, Statuszeile „klickt …“, „tippt …“, „sendet ab …“, „blättert weiter“, „lädt herunter …“ – die Seite klappt dabei auf',
    'Neue Browser-Aktion „next“: blättert zur nächsten Ergebnisseite',
    '/recherche: Seiten festlegen, die durchsucht werden (Einstellungen → Browser & Recherche) oder direkt in der Anfrage nennen („auf heise.de und golem.de“)',
  ]),
  ('1.88.0', [
    'Erst das Modell fragen: Reine Wissensfragen („Wie viele Berge über 4.000 m gibt es in Österreich?“) beantwortet das Modell sofort aus seinem Wissen – ohne Werkzeuge und ohne langes Nachdenken. Ist es unsicher, sucht Belvin direkt im Web und antwortet mit den Fundstellen',
    'Das Skill-Werkzeug ist nur noch dabei, wenn ein eigener Skill zur Anfrage passt – kleine Modelle hielten es sonst für eine Suche',
    'Auswertung → „Alle Geräte“: zeigt, was auch der Admin-Bereich zeigt – Summe aller Geräte, Zeile je Gerät, Geräte mit letztem Abgleich, gespeicherte Datenmenge',
    'Gedächtnis- und Schnellantwort-Zahlen gehen jetzt auch an die Agent-API (ab Server v10) und erscheinen im Admin-Bereich',
  ]),
  ('1.87.0', [
    'Auswertung: neuer Abschnitt „Gedächtnis & Schnellantworten“ – Erinnerungen gesamt, im Systemprompt, angeheftet und neu; wie oft der Agent nachgeschlagen und etwas gefunden hat; wie viele Tokens der kürzere Systemprompt je Antwort spart',
    'Schnellantworten (Wetter, Börsenkurse, direkte Websuche, Nachrichten) mit Anzahl und Durchschnittszeit, im Vergleich zu normalen Antworten',
  ]),
  ('1.86.0', [
    'Gedächtnis lernt, was wichtig ist: Erinnerungen, die oft zu deinen Fragen passen, rücken automatisch in den Systemprompt; der Rest bleibt gespeichert und der Agent sucht ihn bei Bedarf (neues Werkzeug „Erinnerungen“)',
    'Kürzerer Systemprompt: höchstens ca. 900 Zeichen Erinnerungen statt bis zu 2.000 – schnellerer Start, vor allem am Handy',
    'Wissen & Gedächtnis: Erinnerungen anheften (immer im Systemprompt), Anzeige „im Systemprompt“ und wie oft gebraucht',
    'Menü: Tippen auf die Versionsnummer öffnet die Versionsübersicht mit Update',
  ]),
  ('1.85.0', [
    'Einstellungen → KI → Systemprompt: den Systemprompt ansehen, bearbeiten, speichern und auf Standard zurücksetzen (je Profil). Zusätzlich lässt sich der vollständige Text ansehen, wie ihn das Modell bekommt',
  ]),
  ('1.84.1', [
    'Börsenkurse in ca. 1 Sekunde: „Was kostet die Apple-Aktie?“ beantwortet Belvin direkt mit Yahoo Finance (Kurs, Veränderung zum Vortag, Börse, Uhrzeit) – auch Bitcoin',
    'Websuche repariert: DuckDuckGo hatte das Seitenlayout geändert, dadurch kamen nur noch Schlagzeilen aus Google News ohne Inhalt. Jetzt wieder echte Treffer mit Auszügen (z. B. Kurse, Gewinnzahlen)',
    'Google-News-Karten zeigen das Logo der Quelle statt eines leeren Bildes',
    'Interne Anweisungen an das Modell stehen nicht mehr im Chat (der Satz „Behaupte nicht, …“ war eine Anleitung für das Modell und hätte nie angezeigt werden dürfen)',
  ]),
  ('1.84.0', [
    'Gemma 4 E2B und E4B sind zurück im Katalog und am Handy die Empfehlung – für Handy-Prozessoren gebaut und dort schneller und zuverlässiger mit Werkzeugen als Qwen',
    'Kurze Fragen nach aktuellen Werten („Was kostet die Apple-Aktie?“, Lottozahlen, Ergebnisse) suchen sofort im Web; das Modell schreibt nur noch die Antwort aus den Fundstellen – ohne minutenlangen Planungsschritt',
  ]),
  ('1.83.2', [
    'Websuche liest die zwei besten Treffer gleich mit und gibt dem Agenten die passenden Stellen (z. B. die Gewinnzahlen) – keine extra Runde mehr pro Seite',
    'Schleifenbremse: höchstens 2 Suchen pro Antwort, dieselbe Suche wird nicht wiederholt – danach antwortet der Agent mit dem, was er gefunden hat',
    'Einfache Fragen werden nicht mehr „geprüft und nachgebessert“ (das hat die Zeit verdoppelt); Nachbessern nur noch, wenn bisher unter 90 Sekunden vergangen sind',
    'Handy: höchstens 4 Minuten pro Antwort',
    'Protokoll: unklarer Schritt heißt jetzt „Schritt ohne Werkzeug“ statt „null“',
  ]),
  ('1.83.1', [
    'Wetter: Ortsangaben wie „Wien Österreich“ oder „Graz, Steiermark“ werden jetzt gefunden (vorher „Ort nicht gefunden“ → Agent behauptete, keinen Zugriff zu haben)',
    'Internet-Frage im Gespräch: Nach „Ja“ (Knopf oder Stimme) hört die Frage sofort auf, und die Anzeige springt gleich auf „Denke nach …“',
  ]),
  ('1.83.0', [
    'Wetter in ca. 1 Sekunde: Wetterfragen („Wie wird das Wetter morgen?“, „Regnet es in Graz?“) beantwortet Belvin direkt mit Open-Meteo – ohne Umweg über das Sprachmodell',
    'Ohne Ort fragt Belvin einmal „Für welchen Ort?“ und merkt sich die Antwort als Heimatort',
    'Internet-Frage im Gespräch: versteht mehr Antworten („nur jetzt“, „passt“, „los“), fragt bei Unklarem einmal nach und wartet höchstens 20 statt 45 Sekunden',
    'Stimme wechselt nicht mehr mitten in einer Antwort; am Handy ist Piper Standard (Pocket TTS bremste dort das Sprachmodell), am Mac Pocket TTS',
    'Aufgeräumt: 15 überholte Modelle aus dem Katalog genommen (Gemma 4 E2B/E4B/12B, Qwen 2.5, Whisper base/small/voll, Kokoro, weitere Piper-Stimmen) – nicht benutzte Downloads werden automatisch gelöscht',
  ]),
  ('1.82.0', [
    'Gespräch: Die Stimme beginnt schon, während der erste Satz noch berechnet wird – der erste Ton kommt deutlich früher',
    'Kein Wechsel mehr zwischen zwei Stimmen: Fällt die gewählte Stimme aus, wird sie erst neu gestartet, danach spricht eine installierte Piper-Stimme statt der Gerätestimme',
    'Kürzeres Puffern vor dem Sprechen (höchstens 1,5 statt 5 Sekunden)',
    'Pocket-TTS-Pakete halb so groß (118 MB) und etwas schneller; Anzeige „erster Ton nach …“ im Gespräch',
  ]),
  ('1.81.0', [
    'Pocket TTS: 27 eingebaute Sprecher zur Auswahl (Einstellungen → Stimme → Sprecher) – jeder spricht die Sprache des Pakets; beim Wechsel gibt es gleich eine Hörprobe',
  ]),
  ('1.80.0', [
    'Neue Standardstimme: Pocket TTS von Kyutai (Deutsch „Jürgen“, Englisch „Alba“) – natürlicher und schneller als Echtzeit auf dem Prozessor. Am Mac wird sie beim ersten Gespräch automatisch eingerichtet, am Handy per Knopf',
    'Ist das Gerät zu langsam für Pocket TTS, wechselt Belvin automatisch zur leichteren Piper-Stimme',
    'Eigenes Gesprächsmodell: Im Gesprächsmodus antwortet ein kleines, schnelles Modell (Qwen 3.5 2B) auf einfache Fragen, komplexe übernimmt das Hauptmodell – nur wenn genug Speicher da ist (Gespräch → Einstellungen)',
  ]),
  ('1.79.0', [
    'Gesprächsmodus flüssiger: Belvin erkennt am Satz, ob du fertig bist – antwortet nach kurzer Pause, wartet bei „… und“ länger; die Erkennung läuft schon während der Pause',
    'Live-Untertitel: Was du sagst, erscheint schon beim Sprechen (bei schneller Spracherkennung wie Parakeet/Canary)',
    'Kurze Rückmeldung („Okay, Moment.“), wenn die Antwort etwas dauert; Anzeige, wie schnell nach deinem Satzende die Antwort kam',
    'Mitschrift schneller: nimmt die schnellste installierte Spracherkennung, Sprecher- und Geräuscherkennung laufen im Hintergrund gleichzeitig, kürzere Abschnitte für gleichmäßigen Text',
  ]),
  ('1.78.0', [
    'Neu: Guardrails (Einstellungen → Guardrails) – Aus, Standard oder Streng, auch je Ordner',
    'Eingang: versteckte Anweisungen in Webseiten, Mails und Dateien werden erkannt; IBAN, Karten, SV-Nummer, Passwörter und API-Schlüssel werden vor Cloud-Modellen geschwärzt',
    'Aktionen: je Art erlaubt, mit Rückfrage oder gesperrt; Budgets je Auftrag; gesperrte Domains und Empfänger',
    'Ausgang: Themen wie Medizin, Recht oder Geldanlage nur allgemein oder gar nicht; sensible Daten in Nachrichten bestätigen; optionale KI-Prüfung der Antwort',
    'Eigene Regeln in normaler Sprache – mit Protokoll, wann die Guardrails eingegriffen haben',
  ]),
  ('1.77.0', [
    'Wechsel Text ↔ Gespräch: im Chat mit 🗣 „Als Gespräch weiterführen“ – mit Stimme im selben Chat weiter; im Gespräch „Als Text weiter“ – zurück in den Chat, der bisherige Verlauf bleibt',
    'Mitschrift: Tonwelle wieder als Balken, jetzt freundlich in Mint, Blau und Violett und mit weicher Bewegung',
  ]),
  ('1.76.1', [
    'Mitschrift: neue, freundliche Tonwelle – weiche, ineinanderfließende Wellen in Mint, Blau und Violett, die mit der Stimme mitschwingen',
  ]),
  ('1.76.0', [
    'Ordner in Ordnern: im Ordner-Menü „Unterordner anlegen …“ und „Verschieben nach …“',
    'Ziehen & Ablegen: Chats und Ordner auf einen Ordner ziehen (Mac mit der Maus, Handy seitlich ziehen); unten „oberste Ebene“ nimmt sie wieder heraus',
    'Behoben: Ordner mit dem geöffneten Chat ließ sich nicht zuklappen',
    'Mitschrift mit Tonwelle, die sich mit der Stimme bewegt',
  ]),
  ('1.75.1', [
    'Behoben: grauer Block unter „Konto, Datenschutz & Abgleich“, wenn auf dem Server (noch) keine Daten liegen',
  ]),
  ('1.75.0', [
    'Englisch: App und Agent auf Englisch umstellbar (Einstellungen → Darstellung → Sprache · Language, oder „Switch to English“ auf dem Startbildschirm) – Antworten, Spracherkennung und Stimme folgen; die wichtigsten Bereiche sind übersetzt, weitere folgen',
    'Skills im Gesprächsmodus: sagen „Skill Preis-Scout, RTX 4070“ (oder „mit dem Skill …“, „Slash dossier …“) – oder über den Skill-Knopf für die nächste Frage wählen',
    'Web-Jobs laufen jetzt auch aus dem Gespräch heraus; Belvin sagt kurz Bescheid, das Ergebnis kommt in „Ergebnisse“',
  ]),
  ('1.74.0', [
    'Neu: Auswertung (Kontrolle → Auswertung) – Nutzung, Themengebiete, Funktionen, Tokens, Nutzungszeit und geschätzte Ersparnis an Arbeitsstunden',
    'Auf Wunsch im Admin-Bereich der Agent-API sichtbar (nur Zahlen, keine Inhalte)',
  ]),
  ('1.73.0', [
    'Mitschrift erkennt Sprecher: Darstellung wie ein Interview-Transkript, Sprecher per Tipp benennen oder Abschnitte umzuordnen (einmal ca. 57 MB laden, dann alles auf dem Gerät)',
    'Musik, Gesang und Geräusche (Applaus, Lachen, Telefon …) werden erkannt und als Hinweis gezeigt statt als Text',
    'Die Aufnahme wird mitgespeichert: im Chat „Mitschrift öffnen“ – nachlesen, Stellen anhören, Namen korrigieren und korrigiert an den Chat schicken',
    'Karten im Karussell zeigen auch Bilder vom Gerät',
  ]),
  ('1.72.0', [
    'Neuer Farbstil „Belvin · warm“ (Einstellungen → Erscheinungsbild): hell und freundlich wie die Webseite agent.2442.io',
    'Neues Design „Belvin“ für Präsentationen, Word und PDF – einfach „im Belvin-Design“ dazusagen',
    'Agent-API v7: freundliche Webseite mit Animationen, E-Mail per SMTP aus der env',
  ]),
  ('1.71.0', [
    'Skills mitten im Satz: „Wichtig wäre im /dossier unter Personas …“ – „/“ schlägt auch mitten im Text passende Skills vor',
    'Karussell aus Text: Karten bekommen echte Links und Vorschaubilder aus dem Web (mit Internet-Freigabe); ohne Internet öffnet ein Tipp wenigstens die Suche',
    'Neu: Mitschrift (/mitschrift oder ⚡-Menü) – Gespräche und Meetings auf dem Gerät mitschreiben, danach Zusammenfassung, Rückfragen und auf Wunsch Protokoll als Word',
    'Agent-API v6: agent.2442.io ist jetzt eine Webseite mit allen Funktionen; die Schnittstelle liegt unter /api (alte Adressen gehen weiter)',
  ]),
  ('1.70.0', [
    'Sync-Passwort zurücksetzen mit zwei Faktoren: SSO-Anmeldung und Bestätigungslink per E-Mail (30 Min. gültig, einmal) – erst dann werden die Serverdaten gelöscht',
    '„Passwort vergessen? Zurücksetzen“ bei Schritt 2, auch bei „Anderes Sync-Passwort“ und in „Auf dem Server“ – wahlweise mit neuem Passwort auf diesem Gerät',
    'Nach einem Zurücksetzen lädt jedes Gerät seine Daten automatisch vollständig neu hoch',
    'Konto-Seite im Browser heißt jetzt /admin (passend zu /control); /konto leitet weiter',
  ]),
  ('1.69.0', [
    'Abgleich: „Anderes Sync-Passwort“ wird erklärt – mit zwei Knöpfen: Passwort vom anderen Gerät eingeben oder auf dem Server neu beginnen',
    'Neu: „Auf dem Server“ im Abgleich – welche Geräte abgleichen (Name, letzter Abgleich, Version), welche Daten liegen (Anzahl/Größe je Kategorie), Konto im Browser, Daten auf dem Server löschen',
    'Agent-API v3: Konto-Übersicht im Browser unter /konto (Geräte, Daten, angemeldete Apps einzeln abmelden, alles löschen) – Inhalte bleiben Ende-zu-Ende verschlüsselt',
    'Geräte melden beim Abgleich Name, System und Version (nur Metadaten)',
  ]),
  ('1.68.0', [
    'Ordner lassen sich anheften – oben unter „Angeheftet“, zusammen mit angehefteten Chats',
    'Symbol & Farbe für Chats und Ordner: 24 Symbole, 9 Farbmarken (im ⋯-Menü bzw. lange drücken)',
    'Ordner-Menü (⋯ neben dem Ordner): Anheften, Symbol & Farbe, Umbenennen, Ordner auflösen (Chats bleiben)',
    'Angeheftete/gestaltete Ordner bleiben sichtbar, auch wenn sie gerade leer sind; Umbenennen behält Symbol, Farbe und Anheften',
  ]),
  ('1.67.3', [
    'Eingebauter Browser tritt wie ein normaler Browser auf (Safari am Mac, Chrome unter Android) – Seiten wie Zalando melden nicht mehr „Browser wird nicht unterstützt“',
    'Gespräch: Einstellungen-Fenster ist scrollbar und wird nicht mehr abgeschnitten; Fenster von unten allgemein höchstens 90 % hoch',
  ]),
  ('1.67.2', [
    'Vormachen öffnet eine eigene Seite „Vormachen“ mit dem Browser (statt in „Ergebnisse“): oben Aufnahme-Zähler, Zurück, Fertig; unten die zuletzt aufgezeichneten Schritte',
    'Nach „Fertig“: Schritte prüfen, dann zurück im Skill – mit der geschriebenen Anleitung, Name und Befehl',
  ]),
  ('1.67.1', [
    'Vormachen: „Aufnahme starten“ öffnet jetzt wirklich den Browser (auch am Desktop und bei neuen Skills ohne Namen/Anleitung)',
    'Aus dem Vorgemachten schreibt Belvin die Anleitung selbst (Schritte, Platzhalter) – Name und Befehl werden aus der Seite gebildet, alles änderbar',
    'Ein Skill braucht Anleitung ODER einen vorgemachten Ablauf – nicht beides',
    'Vorgemachte Jobs holen am Ende immer das Ergebnis von der Seite',
    '„Web-Job jetzt“ heißt jetzt „Einmal im Web erledigen“ – ein Auftrag in einem Satz, ohne Skill anzulegen',
  ]),
  ('1.67.0', [
    'Web-Jobs: Belvin erledigt Aufträge selbstständig im eingebauten Browser – planen (Cloud-Modell, wenn erlaubt), Schritt für Schritt ausführen, jeden Schritt prüfen und notfalls anders versuchen',
    'Job-Karte in „Ergebnisse“ (und im Chat): Schritt 3/7, Fortschrittsbalken, aktuelle Seite, Pause, Fortsetzen, Abbrechen, Zusehen – am Ende ein Nachweis (Seite + Uhrzeit)',
    'Bei Anmeldung, CAPTCHA oder Zahlung hält der Job an, meldet sich per Push und macht nach „Weiter“ weiter',
    'Vormachen: Ablauf einmal im Browser zeigen – Belvin nimmt Klicks, Eingaben und Auswahl auf (nie Passwörter oder 🔒-Felder), macht Suchbegriffe/Daten zu Platzhaltern und spielt ihn danach ab; das Modell springt nur ein, wenn sich die Seite geändert hat',
    'Freigaben je Website: Ausfüllen und Absenden frei / mit Rückfrage / nie, „Hier immer“ direkt aus der Rückfrage; Bezahlen und Anmelden immer durch dich',
    'Mehrseitiges Sammeln: Ergebnislisten über mehrere Seiten (optional mit Detailseiten) als Tabelle – auch „nur neue Treffer“',
    '„Meine Daten“: Name, Adresse, E-Mail, Kundennummern – Belvin füllt Formulare damit aus, das Modell sieht die Werte nicht',
    'Dateien aus Portalen herunterladen (mit deiner Anmeldung im Browser), z. B. Rechnungen als PDF',
    'Neue Skills: Preis-Scout, Inserate-Wächter, Reise-Vergleich, Firmen-Dossier, Formular-Ausfüller, Belege-Sammler, Kündigung & Verträge, Termin-Sucher',
    'Skills & Abläufe: „Als Web-Job ausführen“ und „Vormachen“ im Skill, Agent-Baustein „Als Web-Job im Browser“, „Neu → Web-Job jetzt“ und /job <Auftrag> im Chat',
  ]),
  ('1.66.0', [
    '„Ergebnisse“ als Karten statt Chat-Verlauf: neueste zuerst, nach Tagen gruppiert, mit Herkunft, Uhrzeit und Vorschau – „Ganz anzeigen“ klappt auf',
    'Je Ergebnis: Nachfragen (eigener Chat mit dem Ergebnis), Nochmal ausführen, Kopieren, Entfernen; neue Ergebnisse sind markiert',
    'Gespräche erscheinen als eine Karte mit Frage und Antwort untereinander',
    'Gespräch: KI-Modus (Gerät, Cloud, On-Prem, Hybrid) jetzt auch oben im Gesprächsmodus wählbar',
    'Android: Glocke oben rechts sitzt wieder mittig, der Punkt für neue Mitteilungen wird nicht mehr abgeschnitten',
  ]),
  ('1.65.0', [
    'Geplante Aufgaben sind jetzt Skills mit Zeitplan – alles unter „Skills & Abläufe“, bestehende Aufgaben werden automatisch übernommen',
    'Skills & Abläufe neu gestaltet: Tabs Alle · Geplant · Skills · Abläufe · Beobachtet, klare Karten mit nächstem/letztem Lauf, Format und Status, ▶ und An/Aus direkt an der Karte',
    '„Neu“ fragt zuerst, was du anlegen willst (geplante Aufgabe, Skill, Ablauf, Beobachtung); ohne Einträge gibt es einen Einstieg „Womit fangen wir an?“',
    'Editor aufgeräumt: Was soll Belvin tun? → Wann (Täglich / Mo–Fr / Wöchentlich, Uhrzeit, Push) → Darstellung; Befehl, Werkzeuge, Modell und Ablauf unter „Erweitert“',
    'Darstellung auch für geplante Aufgaben wählbar (Karten, Tabelle, Checkliste, Word, Excel …)',
    'Skills ohne gewählte Werkzeuge nutzen automatisch die passenden – wie im Chat',
    'Ergebnisse geplanter Aufgaben erscheinen zuverlässig in „Ergebnisse“ (auch Läufe im Android-Hintergrund und „Termine vorbereiten“)',
  ]),
  ('1.64.0', [
    'Schnellmenü: neben „Zum Chat“ und „Neuer Chat“ jetzt auch „Voice“',
    'Gespräch (Mac): kein stummes „Ich spreche …“ mehr – die Echo-Unterdrückung des Mikrofons hat die eigene Stimme fast lautlos gedreht; am Mac jetzt aus (Schwelle beim Sprechen höher)',
    'Sprachausgabe prüft, ob wirklich etwas abgespielt wird – sonst wird der Player neu gestartet bzw. die Systemstimme genutzt',
    'Erstes Wort wird nicht mehr abgeschnitten: 0,7 s Vorlauf vor dem erkannten Sprachbeginn und kurze Stille vor der Erkennung',
    'App-Aktionen im Gespräch („Spiel Weihnachtslieder auf Spotify“) werden direkt ausgeführt statt nochmal nachzufragen – auch wenn das Gespräch in „Ergebnisse“ läuft',
  ]),
  ('1.63.0', [
    'Neu: „Ergebnisse“ – Abläufe, geplante Aufgaben, externe Aufrufe und Gespräche ohne offenen Chat landen an einem Ort statt in vielen einzelnen Chats',
    'Ergebnisse zeigen ihre Herkunft (⚙ Ablauf, ⏱ Geplant, 🎙 Gespräch, 🔌 Extern) und lassen sich filtern; Zahl neuer Ergebnisse in der Seitenleiste',
    'Bisherige Routinen-Chats werden automatisch in die Sammlung übernommen',
    'In der Sammlung tippen startet einen Chat mit dem Ergebnis als Zusammenhang',
    'Reaktionen: auf reine Mitteilungen antwortet der Agent mit 👍 an deiner Nachricht (und merkt sich Wichtiges), auf „Danke“/„passt“ sofort ohne Modell',
    'Rückfragen nur noch, wenn wirklich etwas fehlt',
  ]),
  ('1.62.0', [
    'Handy: Schnellmenü als runder Knopf rechts unten auf allen Unterseiten – mit einer Hand erreichbar (im Chat sitzt er rechts über der Eingabe)',
    'Schnellmenü: oben links öffnet das Menü, oben rechts die Leiste mit Artefakten & Metriken',
    'Anhänge und Bild-Vorschläge (Zusammenfassen, Text abschreiben …) stehen jetzt in einer wischbaren Zeile über der Eingabe statt den halben Bildschirm zu belegen',
    'Update-Download setzt nach Verbindungsabbruch automatisch fort (bis zu 8 Versuche, an derselben Stelle) statt mit „Connection closed“ abzubrechen; Fehlermeldungen ohne lange Download-Adresse',
  ]),
  ('1.61.0', [
    'Gespräch: App-Aktionen (z. B. Spotify) werden im Gespräch per Stimme bestätigt („Soll ich „Weihnachtslieder“ in Spotify abspielen?“) statt still als Karte im Chat zu liegen – und Belvin behauptet nicht mehr, es laufe schon',
    'Begleiten öffnet die Seite sofort im Browser und liest das Formular selbst – ohne Umweg über Pläne; danach erklärt Belvin das Formular und fragt gleich die ersten Angaben ab',
    'Begleiten erkennt Fehlerseiten (z. B. Formular-Link ohne konkretes Formular, abgelaufene Sitzung) und Anmeldeseiten (ID Austria) und reagiert passend: Formular selbst suchen, kurz nachfragen oder die Anmeldung übergeben',
    'Antworten zeigen keine Werkzeug-Namen wie „begleiten aktion plan“ mehr; unsinnige Tokens/s-Werte bei Cloud-Antworten werden nicht mehr angezeigt',
  ]),
  ('1.60.2', [
    'Fix: Steht der Chat auf „Gerät“, nutzt auch Begleiten nie die Cloud (vorher schlug Begleiten die Cloud vor, wenn sie im Chat einmal erlaubt war)',
    'Fix: 2442 API – lange Anfragen (z. B. mit Webseiten-Inhalt) werden auf die Höchstlänge des Servers gekürzt statt mit „Frage zu lang“ abzubrechen',
  ]),
  ('1.60.1', [
    'Amtsweg-Lotse und Begleiten sind jetzt ein Skill: /begleiten ohne Link klärt den Amtsweg (Unterlagen, Kosten, Fristen, Formular-Link) und begleitet dich danach durchs Formular, mit Link geht es direkt los. /amtsweg funktioniert weiterhin',
  ]),
  ('1.60.0', [
    'Gespräch: Belvin redet nicht mehr über die Frage, seine Anweisungen oder den „Kontext“ – Meta-Sätze werden herausgefiltert; bei unverständlicher Frage (Spracherkennung verhört) fragt Belvin kurz nach statt zu raten',
    'Begleiten hilft jetzt wirklich bei Formularen: liest alle Felder (auch Tabellen-Formulare der Ämter), erklärt sie in einfachen Worten, fragt höchstens 3 Angaben auf einmal und trägt sie ein',
    'Sensible Felder (SV-Nummer, Pass, IBAN, Passwort) hebt Belvin violett mit Erklärung hervor – du tippst selbst, Belvin liest den Wert nie',
    'Vor dem Absenden: Prüfung auf offene Pflichtfelder und Fehlermeldungen, Zusammenfassung, dann erst dein Ja',
    'Neuer Skill Amtsweg-Lotse (/amtsweg oder einfach fragen, z. B. „Ich ziehe um, was muss ich tun?“): Unterlagen-Checkliste, Schritte, Kosten, Fristen und Formular-Link aus oesterreich.gv.at und wien.gv.at – danach Begleitung durchs Formular',
    'Browser: Eintippen in Formularfelder schickt das Formular nicht mehr vorzeitig ab (Enter nur noch in Suchfeldern)',
  ]),
  ('1.59.0', [
    'Skills & Abläufe zusammengeführt: eine Liste für Skills, Abläufe, Zeitpläne und Beobachtungen – mit Filtern (Anleitung, Mit Ablauf, Zeitplan, Beobachtet, Probleme)',
    'Jeder Ablauf ist jetzt auch ein Skill: „/name Eingabe“ im Chat startet ihn, Schritte und Ergebnis erscheinen direkt im Chat. Bestehende Prozesse wurden automatisch übernommen',
    'Skills bekommen „Auslöser & Ablauf“: Zeitplan, Beobachtung oder weitere Schritte direkt im Skill-Editor anlegen',
    'Skill-Pakete enthalten den Ablauf (assets/junels-flow.json) – beim Import baut Belvin ihn wieder auf, pausiert bis zum Einschalten; andere Agents lesen die Schrittliste',
    'Abläufe können andere Ablauf-Skills als Baustein nutzen (Unter-Ablauf)',
    'Seitenleiste aufgeräumt: „Skills & Abläufe“ und „Wissen & Vorlagen“',
  ]),
  ('1.58.0', [
    'Ausgabeformat wählbar: Karussell, Tabelle, Checkliste, Ablauf (Zeitleiste), Diagramm, Text oder Datei (PDF, Word, Excel, PowerPoint)',
    'Im Chat über den Knopf „Format“ über der Eingabe – oder „… als Tabelle“, „… als Checkliste“, „… Schritt für Schritt“ in der Nachricht',
    'Fertige Antworten umstellen: ⋯ → „Als Tabelle zeigen“ usw.; Tabellen mit „Als Excel speichern“, Checklisten zum Abhaken mit Fortschritt',
    'Ausgabe fest einstellen in Skills, in den Ablauf-Bausteinen Agent/Skill und bei Beobachtungen (z. B. Amazon-Suche immer als Karussell)',
    'Karten und Tabellen entstehen aus Suchergebnissen bzw. der Aufzählung der Antwort – verlässlich auch mit kleinen Modellen am Gerät',
  ]),
  ('1.57.0', [
    'Word-Dokumente erstellen: echte Formatvorlagen (Überschriften, Listen, Tabellen, Zitate, Bilder) – weiter bearbeitbar in Word, Pages und Google Docs',
    'Excel-Tabellen erstellen: mehrere Blätter, Zahlen/Datum/Prozent/Euro als echte Werte, Formeln (auch deutsch, z. B. =SUMME(B2:B9)), fixierte Kopfzeile und Filter; einfache Formeln werden vorgerechnet',
    'Word und Excel gezielt ändern: Zellen setzen, Zeilen anfügen, Blätter anlegen; Abschnitte ersetzen, einfügen, löschen, Text suchen und ersetzen',
    'Angehängte Word-/Excel-Dateien ändert Belvin als Kopie – Original, Layout und Formatierung bleiben erhalten',
    'Vorschau von Word und Excel direkt im Chat; im Ablauf-Baustein „Speichern“ als PDF, Word oder Excel',
  ]),
  ('1.56.0', [
    'Skills im offenen Agent-Skills-Standard (agentskills.io, wie Claude, Codex, Cursor, Gemini CLI): SKILL.md mit name/description, Belvin-Einstellungen (Werkzeuge, Internet, Modell …) unter metadata – andere Agents ignorieren sie, Belvin liest sie wieder ein',
    'Skill teilen als Standard-Paket (.zip mit Ordner, SKILL.md und Dateien) – einzeln im Editor oder alle eigenen Skills auf einmal; „Standard prüfen“ zeigt, ob ein Skill konform ist',
    'Skill-Dateien: references/, scripts/ und assets/ aus importierten Paketen bleiben erhalten und lassen sich ansehen, ergänzen und entfernen; Skripte werden nie ausgeführt',
    'Stufenweises Laden: Belvin kennt erst nur Name und Zweck deiner Skills, lädt die Anleitung, wenn eine passt, und Zusatzdateien erst bei Bedarf – spart Platz, gerade bei kleinen Modellen am Gerät',
    'Werkzeug-Übersetzung für Claude Code, Codex, Gemini CLI und OpenCode erweitert (auch Bash(git:*)-Schreibweise); was Belvin nicht kann, steht sichtbar im Editor statt still zu verschwinden',
  ]),
  ('1.55.0', [
    'Skills importieren: Datei(en) (SKILL.md, .zip, .skill mit mehreren Skills), Link (GitHub-Seite, Ordner, Rohdatei) oder Text einfügen – auch Claude-Skills; Werkzeuge werden übersetzt oder passend vorgeschlagen, ein einzelner Skill öffnet sich zum Prüfen',
    'Skills: Internet je Skill (nachfragen, ohne Rückfrage erlaubt, gesperrt) und Modell je Skill (lokal, eigener Server, Cloud, Hybrid) – gilt im Chat und im Skill-Baustein',
    'Agent-Test-Satz in Stufen passend zur Modellgröße: Basis (bis ~4B), Fortgeschritten (~7B), Profi (ab ~10B und Cloud) – kleine Modelle werden nicht an Aufgaben für große gemessen; Vergleich nur bei gleichem Modell und gleicher Stufe',
    'Neue Test-Fälle: Folgefragen, mehrere Orte, Englisch, nichts gefunden, Überweisungs-Falle, Flug suchen + eintragen, Kalender + Mail, Recherche + Diagramm, unklarer Auftrag',
    'Englische Wetterfragen werden erkannt; „trag … in meinen Kalender ein“ trägt ein statt nur zu lesen (vom Test-Satz gefunden)',
  ]),
  ('1.54.2', [
    'Suchergebnisse gehen dem Modellwissen vor: Belvin antwortet mit dem, was die Websuche liefert, statt mit einem veralteten Stand',
    '„Trag … ein“ und „Erinnere mich …“ führen direkt zum Vorschlag (du bestätigst wie gewohnt) statt zu einer Rückfrage',
    'Keine kaputten Formeln mehr in Antworten (z. B. bei Prozentrechnungen)',
  ]),
  ('1.54.1', [
    'Fragen zu deinen eigenen Daten (Kalender, Mails, Kontakte) und zu Dingen, die sich ändern („Wer ist der aktuelle …“): Belvin sieht jetzt immer nach, statt zu raten – vom Test-Satz gefunden',
    'Spotify-Steuerung nur noch bei Musik-/App-Wünschen – „Such mir einen Flug“ oder „Beispiel“ lösen sie nicht mehr aus',
    'Prüfen & Nachbessern nur noch bei Informations-Aufträgen: Nach einer Aktion (Mail-Entwurf, Datei, Spotify) wird nichts wiederholt – keine doppelten Entwürfe',
  ]),
  ('1.54.0', [
    'Agent-Test-Satz: 34 typische Aufträge (Wetter, Kalender, Mail, Spotify, Präsentation, Rechnen …). Die Werkzeug-Auswahl wird bei jedem Build geprüft; mit deinem Modell unter Selbsttest → Agent-Test-Satz (Werkzeuge sind Attrappen, es wird nichts gesendet) – mit Vergleich zum letzten Lauf',
    'Agent-Harness: Chat, Prozesse, Team und externe Aufrufe laufen jetzt durch dieselbe Schicht – gleiche Regeln für Werkzeuge, Internet und Protokoll',
    'Mehrteilige Aufträge: Belvin macht erst einen kurzen Plan, prüft am Ende, ob alles erledigt ist, und bessert einmal nach (im Agenten-Profil abschaltbar)',
    'Budget je Auftrag: höchstens X Minuten und X Tokens (Agenten-Profil, Standard 8 min / 120k)',
    'Lange Chats und Läufe: Was aus Platzgründen herausfällt, bleibt als Kurzfassung erhalten statt vergessen zu werden',
    'Prozesse: Zwischenstand nach jedem Baustein – wird Belvin mitten im Lauf beendet, kommt eine Meldung und der Lauf lässt sich mit „Fortsetzen“ beim offenen Schritt weiterführen',
    'Bild-Wunsch wie „Fuchs im Schnee“ ruft nicht mehr das Wetter auf (vom Test-Satz gefunden)',
  ]),
  ('1.53.1', [
    'Mac-Update: Die neue Version wird jetzt im Browser geladen statt in der App – in der App geladene Updates hat macOS wegen der Sandbox-Quarantäne nicht gestartet („kann nicht geöffnet werden“)',
    'SSO-Anmeldung: Belvin prüft die Server-Adresse und stellt automatisch auf die Agent-API um (z. B. sso.2442.io → agent.2442.io); klare Meldung, wenn dort keine Agent-API läuft',
    'SSO: „Mit SSO anmelden“ wird sofort aktiv, sobald eine Adresse eingetippt ist',
    'Schnellmenü am Mac kompakt und mittig statt über die ganze Breite (wurde unten abgeschnitten)',
  ]),
  ('1.53.0', [
    'Seitenmenü neu: Chats direkt unter der Suche (die letzten 5, dann „Alle x Chats anzeigen“); alle anderen Gruppen eingeklappt und aufklappbar',
    'Automatisierung: Geplante Aufgaben, Prozesse & Beobachtungen und ihre Ergebnis-Chats (früher „Routinen“) in einer Gruppe',
    'Benachrichtigungen nicht mehr im Menü, sondern nur oben an der Glocke – mit Punkt in der Farbe der wichtigsten neuen Mitteilung (Warnung rot, Aktion violett, Erinnerung gelb, Fertig grün, Info blau)',
    'KI-Weiche (lokal/hybrid/Cloud), Internet und Schnellmenü sitzen jetzt direkt über der Eingabe – die obere Leiste ist aufgeräumt',
    'Android: Menü schließt sich nach „Neuer Chat“, einem Chat oder einem Bereich; Seitenmenü, Artefakte und alle Auswahl-Fenster haben ein ✕ zum Schließen',
  ]),
  ('1.52.0', [
    'Alle Seiten durchgesehen und aufgeräumt – am Handy kein doppelter Seitentitel mehr, Erklärtexte kurz und dezent',
    'Prozesse am Handy als Schrittliste statt winzigem Canvas: Schritte antippen zum Bearbeiten, „Schritt hinzufügen“ unten; Canvas per Symbol oben umschaltbar',
    'Prozesse & Beobachtungen: deine Abläufe stehen oben, „Neu“ (+) fasst Ablauf beschreiben, Beobachten und Leeren Prozess zusammen; Listen ohne Knopf-Gedränge – Titel wieder lesbar („Jetzt ausführen“, „Jetzt prüfen“ im ⋮-Menü)',
    'Beobachtung im Detail: neueste Meldung oben statt ganz unten',
    'Geplante Aufgaben ohne Statistik-Kacheln; „Schnell einrichten“ statt „Vorlagen“ (Vorlagen heißen nur noch die Prompt-Vorlagen)',
    'Agent & Werkzeuge: Werkzeuge nach Themen gruppiert (Internet, Erstellen, Wissen & Dateien, Gerät & Apps …) mit Zähler',
    'Kalender, Gerät & Ordner: „Über dich“ zuerst, Kalender prüfen und Kalender-Abo in einer Karte',
    'Seitentitel = Namen im Menü und in den Einstellungen (Web-Zugänge, Tresor & Mail-Konto, Updates & Neuigkeiten …)',
    'Mac: Artefakt-Spalte erscheint nur, wenn der Chat Artefakte hat',
  ]),
  ('1.51.1', [
    'Konto, Datenschutz & Abgleich neu aufgebaut: Status ganz oben („Abgleich aktiv · zuletzt …“ mit „Jetzt“-Knopf), dann 3 klare Schritte – Was soll mit? → Sync-Passwort → Verbinden',
    'Verbinden: „Über Server“ oder „Nur im WLAN“ wählen – es wird nur angezeigt, was dazu gehört. Server-Adresse und SSO-Anmeldung stehen jetzt zusammen (vorher brauchte SSO eine Adresse, die erst weiter unten kam)',
    'Einzelne Kategorien, Server-Einrichtung und manuelle WLAN-Adresse unter „Einzeln anpassen“ bzw. aufklappbar; erledigte Schritte mit Häkchen',
    'Hängende Meldung „Anmeldung im Browser …“ verschwindet, wenn nichts mehr läuft; Hinweis zu geplanten Aufgaben steht jetzt bei den geplanten Aufgaben',
  ]),
  ('1.51.0', [
    'Einstellungen neu geordnet nach dem, was du erledigen willst: KI · Verbindungen · Alltag · Daten & Konto · Hilfe & Wartung – keine doppelten Einträge mehr',
    'Suche in den Einstellungen: z. B. „Kalender“, „Stimme“, „MCP“ führt direkt zum richtigen Bereich',
    'Neuer Bereich „Erweiterungen“: MCP-Store, Belvin für andere Programme, Web-Zugänge und Apps steuern an einem Ort',
    '„Letztes Modell beim Start laden“ steht jetzt bei den Modellen statt bei der Darstellung; Darstellung & Designs zusammengelegt',
    'Menü: Heute · Automatisch erledigen · Fähigkeiten & Wissen · Kontrolle; Schnellnavigation in derselben Reihenfolge',
    'Einheitliche Begriffe: „Beobachtungen“ statt Watchlist, „Vorlagen“, „Aktivität & Überwachung“ (Überwachung jetzt dort zu finden)',
  ]),
  ('1.50.0', [
    'Prozesse: neuer Baustein „Team“ – mehrere Agenten mit Rollen arbeiten nacheinander (z. B. Recherche → Autor → Prüfer); der Prüfer kann Überarbeitungen verlangen. Je Mitglied eigener Skill und eigenes Modell',
    'Modellwahl je Baustein: Agent, Skill und Team-Mitglieder können lokal, auf deinem Server oder in der Cloud laufen',
    'Prozesse: neuer Baustein „Plattform“ – Workflows auf n8n, Dify, Flowise, Langflow oder einem eigenen Webhook aufrufen, Antwort wird übernommen',
    'Belvin als MCP-Server: Claude Desktop, Cursor, n8n, Dify … können deine Skills und Prozesse als Werkzeuge nutzen – nur auf diesem Gerät, mit Schlüssel, Aktionen warten auf deine Freigabe (Einstellungen → MCP-Server)',
    'Überwachung: Läufe, Erfolgsquote, Dauer, Tokens und langsamste Bausteine je Prozess und externem Aufruf (Schnellnavigation oder Prozesse → Überwachung)',
    'Selbsttest prüft den MCP-Server und die Fehlerquote der Prozesse',
  ]),
  ('1.49.0', [
    'Prozesse: neuer Baustein „Skill“ – führt einen deiner Skills mit seinen Werkzeugen aus, Ergebnis geht an den nächsten Baustein',
    'Vorabprüfung erkennt gelöschte oder ausgeschaltete Skills',
    'Abgleich: eigene und angepasste Skills werden Ende-zu-Ende verschlüsselt über dein Konto synchronisiert (ab Stufe „Einstellungen“)',
  ]),
  ('1.48.0', [
    'Kalender-Abo (iCal): Google-Kalender und andere per geheimer iCal-Adresse einbinden – funktioniert auch, wenn das Konto nicht mit dem Gerät synchronisiert (Einstellungen → Gerät & Automatik)',
    'Abo-Termine erscheinen überall: Tagesüberblick, Morgen-Übersicht, „Was habe ich heute?“, Termin-Vorbereitung – inkl. Serien, Geburtstagen, abgesagten und ausgenommenen Terminen',
    'Selbsttest prüft das Kalender-Abo mit; Kalender prüfen zeigt die Abos',
  ]),
  ('1.47.1', [
    'Selbsttest und Benachrichtigungen direkt auf der ersten Einstellungsseite und im Raster (Schnell wechseln)',
  ]),
  ('1.47.0', [
    'Selbsttest (Einstellungen → Selbsttest): Belvin prüft Speicher, Modell, Internet, Kalender, Zeitpläne, Prozesse, Watchlist, Werkzeuge, Skills und Sync – Bericht zum Kopieren/Teilen',
    'Nach jedem Update läuft der Selbsttest automatisch still im Hintergrund und meldet Probleme im Benachrichtigungscenter',
    'Jede neue Version muss vor der Veröffentlichung automatische App-Logik-Tests bestehen (Präsentation, Begleiten, Skills, Benachrichtigungen, Zeitpläne …)',
    'Prompt-Vorlagen: Vorlagen mit Zeitplan verschwinden nicht mehr aus der Liste – sie stehen mit „Zeitplan: täglich …“ unter Vorlagen und unter Geplant; Bestätigung nach dem Speichern',
    'Kalender prüfen: bricht nach 15 Sekunden mit einer klaren Meldung ab, statt zu hängen',
  ]),
  ('1.46.0', [
    'Skills: wiederverwendbare Fähigkeiten aus Anleitung + erlaubten Werkzeugen – aufrufen mit /befehl im Chat („/“ tippen zeigt alle)',
    'Eigene Skills entwerfen (Bereich „Skills“): Name, Wann nutzen, Anleitung, Werkzeuge, Pflicht-Ergebnis, Angaben, Wissen & Beispiele – mit „Testen“',
    'Basis-Skills aus den Werkzeugen: Präsentation, Dokument, Erinnerung, Tagesüberblick, Recherche, Begleiten, Liegengebliebenes, Musik & Apps – anpassbar und zurücksetzbar',
    'Ein Skill lädt nur seine Werkzeuge – dadurch arbeiten die Modelle am Gerät deutlich verlässlicher',
    '„Bau mir einen Skill, der …“ – Belvin entwirft ihn selbst; unter jeder Antwort (⋯) „Als Skill speichern“',
    'Eigene Skills erkennt Belvin automatisch, wenn die Nachricht passt; SKILL.md importieren, kopieren und teilen (kompatibel mit Claude-Skills)',
  ]),
  ('1.45.2', [
    'Beobachtung: Leiste oben aufgeräumt – „Jetzt prüfen“ und ⋮ (Bearbeiten, Canvas, Duplizieren, Entfernen); nichts überlagert mehr Zurück und Titel',
  ]),
  ('1.45.1', [
    'Schnellnavigation überall: das Raster gibt es jetzt auch im Chat (Handy oben statt Gesprächsmodus – der ist unten im Eingabefeld), am Desktop und in allen Bereichen',
  ]),
  ('1.45.0', [
    'Schneller navigieren: In jeder Unterseite oben rechts das Raster – direkt „Zum Chat“, „Neuer Chat“ oder in jeden Bereich springen, statt Seite für Seite zurück',
    'Bereiche stapeln sich nicht mehr: wer aus einem Bereich in einen anderen wechselt, ist mit einem Schritt zurück wieder im Chat',
  ]),
  ('1.44.1', [
    'Benachrichtigungen springen direkt ins Thema: Beobachtung öffnet die Beobachtung (nicht die Watchlist), Prozess-Fehler öffnen den Prozess – auch beim Antippen der Meldung am Mac',
    'Einstellungen → Gerät & Automatik → „Kalender prüfen“: zeigt, welche Kalender Belvin sieht, wie viele Termine darin liegen und ob die Synchronisierung aus ist',
  ]),
  ('1.44.0', [
    'Benachrichtigungscenter: nichts verschwindet mehr von selbst – Meldungen bleiben, bis du sie archivierst',
    'Gelesen/ungelesen: je Meldung (Wischen nach rechts oder Menü ⋮) und für alle auf einmal; Filter „Ungelesen“',
    'Schnell-Aktionen je Meldung: Öffnen (Absprung in Chat/Watchlist), Erledigt, Schlummern, Archivieren, Löschen',
    'Archiv: Wischen nach links archiviert (mit Rückgängig), „Gelesene archivieren“, Archiv ansehen und wiederherstellen',
  ]),
  ('1.43.0', [
    'Neuer Bereich „Benachrichtigungen“ (Glocke oben und in der Seitenleiste unter „Übersicht“): sammelt alles, was auf dich wartet, und alle Meldungen',
    '„Zu tun“ zeigt offene Freigaben aus allen Chats (Mail, WhatsApp, App-Aktionen), laufende Begleitungen mit aktuellem Schritt, Gedächtnis-Einträge zum Bestätigen, fällige Erinnerungen und offene Aktionen – direkt mit Knöpfen',
    'Darunter: Geplant, Heute, Früher – filterbar nach Art; die Zahl an Glocke und Seitenleiste zeigt, wie viel offen ist',
  ]),
  ('1.42.1', [
    'Kalender (Android): ganztägige Termine wie Geburtstage erscheinen am richtigen Tag (wurden wegen UTC einen Tag zu spät angezeigt)',
    'Kalender: wiederkehrende Termine tauchen nicht mehr fälschlich jeden Tag auf',
    'Kalender: Sind nur Geburtstage/Feiertage zu sehen und die Google-Kalender leer, sagt Belvin, dass die Kalender-Synchronisierung vermutlich aus ist',
  ]),
  ('1.42.0', [
    'Erinnerungen: „Erinnere mich morgen um 9 an …“ – auf Wunsch zusätzlich als Kalendertermin („… und trag es in den Kalender ein“)',
    'In der Meldung: „Schlummern 10 Min“, „1 Std“ und „Erledigt“ – funktioniert auch bei geschlossener App (Android und Mac)',
    'Mitteilungen: geplante Erinnerungen unter „Geplant“, fällige unter „Wartet auf dich“ – Schlummern (10 Min, 1 Std, Morgen) und Schieberegler „Erledigt“',
    'Art der Benachrichtigung selbst wählen: bei Beobachtungen (Watchlist-Dialog), geplanten Prompts und im Prozess-Baustein „Push-Nachricht“ – oder „Automatisch“',
    'Der Agent wählt die Art selbst (Erinnerung, Aktion, Warnung, Ergebnis, Info)',
  ]),
  ('1.41.0', [
    'Benachrichtigungen mit Art, Farbe und Symbol: Aktion (violett, Hand), Warnung (rot, Dreieck), Erinnerung (bernstein, Wecker), Ergebnis (mint, Haken), Info (blau, i)',
    'Android: eigener Kanal je Art (Ton/Vibration im System einstellbar), farbiges Symbol in der Meldung; Mac: Untertitel und Symbol-Bild je Art',
    'Mitteilungen (Glocke oben): alles gesammelt, „Wartet auf dich“ zuerst, Filter nach Art; violetter Punkt = Aktion offen, roter = Warnung',
    'Einstellungen → Benachrichtigungen: Arten an/aus, Ruhezeit (Aktionen und Erinnerungen kommen durch), Infos optional einmal täglich',
    'Prozesse: Art im Baustein „Push-Nachricht“ wählbar; Fehler in Prozessen melden sich als Warnung, Grenzwerte der Watchlist ebenso',
  ]),
  ('1.40.0', [
    'Prozesse duplizieren: Menü ⋮ in der Liste oder „Duplizieren“ in den Prozess-Einstellungen – die Kopie startet pausiert und öffnet sich zum Anpassen',
    'Watchlist: Einträge duplizieren (Dialog mit allen Einstellungen vorausgefüllt) und bearbeiten – Menü ⋮ in der Liste oder oben im Eintrag',
    'Beobachtungen aus Prozessen lassen sich jetzt auch im einfachen Dialog bearbeiten (Ziel, Intervall, Schwellenwert …), nicht nur im Canvas',
  ]),
  ('1.39.1', [
    'Kalender (Android): liest Termine zusätzlich direkt aus der Termin-Tabelle, falls die Tagesansicht des Systems leer bleibt',
    'Kommen keine Termine, sagt Belvin, welche Kalender es sieht und ob die Kalender-Synchronisierung aus ist',
  ]),
  ('1.39.0', [
    'Begleiten: Link posten („Mach das mit mir: …“) – Belvin führt dich Schritt für Schritt durch Amtswege, Tickets, Buchungen und Käufe',
    'Plan mit Häkchen über dem Chat, und du siehst live, was Belvin im Browser tut',
    'Übergabe an dich bei Anmeldung (ID Austria, Passkey), Captcha und Zahlung – Bezahl-Knöpfe drückt Belvin nie',
    'Warten & melden: Warteschlange oder Seite beobachten, Benachrichtigung, sobald du dran bist',
    'Geschaffte Abläufe als Vorlage speichern; bei eingerichtetem Cloud-Modell fragt Belvin, ob es dafür genutzt werden darf',
    'Prozesse: Live-Ansicht, was der laufende Agent-Schritt gerade tut; Stoppen bricht ihn sofort ab, nach 10 Minuten Zeitlimit',
    'Spotify: „Spiel Jazz“ bzw. „abspielen“ nach einer Suche spielt jetzt das Gesuchte statt des alten Titels (Android direkt, Mac über einen gefundenen Spotify-Link)',
  ]),
  ('1.38.4', [
    'Apps steuern: „Such nach Jazz“ funktioniert jetzt – auch ohne App-Namen (nimmt die freigegebene Musik-App)',
    'Spotify-Suche öffnet direkt in der App; am Mac wird Spotify vorher gestartet, damit die Suche nicht verloren geht',
    'Android: Spotify, YouTube Music, Deezer & Co. werden zusätzlich direkt gesucht und erscheinen in der Liste',
  ]),
  ('1.38.3', [
    'Eigene Designs: auch aus einer PDF übernehmen (Farben von der ersten Seite)',
  ]),
  ('1.38.2', [
    'SSO-Anmeldung springt nach dem Login direkt per App-Link zurück in Belvin – kein endlos ladender Browser mehr (braucht Agent-API v2)',
    'Der Anmelde-Code gilt nur einmal, 10 Minuten und nur zusammen mit einem geheimen Prüfwert dieses Geräts',
    'Apps steuern: Spotify und andere Apps erscheinen jetzt in der Liste (Android: Sichtbarkeit der Apps repariert; Mac: auch Unterordner und ~/Programme)',
  ]),
  ('1.38.1', [
    'Belvin Agent-API hinter der Weiche (Kanäle Prod/Q/T, Verwaltung, Abnahme, Rollback): nur noch Klar-URLs – /login/<port>, /sync, /whoami, /logout, /wipe; Rücksprung an die App als /sso/<token>',
    'SSO-Anmeldung läuft jetzt über die Agent-API; die einzelne Datei junels-sync.php bleibt für den Abgleich ohne SSO',
  ]),
  ('1.38.0', [
    'Geräte-Setups: Einstellungen als „Desktop“, „Handy“ … speichern und anwenden; nach einer Wiederherstellung bekommt jedes Gerät sein eigenes Setup zurück',
    'Apps öffnen & steuern (z. B. Spotify): nur Apps aus deiner Freigabeliste – öffnen, Wiedergabe steuern, Suche öffnen. Nie tippen, kaufen, bestellen oder bezahlen; Bank/Shop-Apps nur öffnen; optional mit Rückfrage und nur, wenn du dabei bist',
    'Konto & Datenschutz-Stufen 0–4: von „Nur dieses Gerät“ bis „Alles“ – immer Ende-zu-Ende verschlüsselt; Daten auf dem Server mit einem Tipp löschen',
    'Anmeldung mit SSO (z. B. sso.2442.io) über den eigenen Sync-Server: nur dein Konto darf speichern, jede Person hat ihren eigenen Bereich',
    'Abgleich jetzt auch für Geräte-Setups und eigene Designs',
  ]),
  ('1.37.1', [
    'Korrektur: In 1.37.0 konnte die Stimme vor jedem Satz lange warten (wirkte stumm). Jetzt wird höchstens einmal am Anfang kurz gepuffert (max. 5 s) – und nur, wenn es hilft',
    'Stimme nutzt wieder weniger Prozessorkerne, damit sie und das Sprachmodell sich nicht gegenseitig bremsen',
  ]),
  ('1.37.0', [
    'Stimme ohne Stocken: Belvin misst das Tempo der Stimme und puffert kurz vor dem Sprechen – danach läuft die Antwort ohne Pausen durch. Die schöne KI-Stimme bleibt (keine automatische Gerätestimme mehr)',
    'Mehr Rechenkraft für die Stimme: Piper und Kokoro nutzen jetzt mehr Prozessorkerne',
    'Schnellere KI-Stimme: Ist die Stimme auf dem Gerät zu langsam, schlägt das Gespräch eine ähnlich klingende, 3–5× schnellere Piper-Stimme vor (ein Tipp: laden & verwenden). Neue Handys starten gleich mit Piper',
  ]),
  ('1.36.0', [
    'Gespräch & Vorlesen ohne lange Pausen: Ist die gewählte Stimme auf dem Gerät langsamer als Echtzeit, spricht Belvin automatisch mit der Gerätestimme weiter (und merkt sich das; in den Gesprächs-Einstellungen umkehrbar)',
    'Offline-Erkennung: Belvin merkt, wenn kein Netz da ist – zeigt „Kein Netz“, lässt Internet-Werkzeuge weg, antwortet mit dem Modell auf dem Gerät statt der Cloud und holt Beobachtungen nach, sobald das Netz zurück ist',
  ]),
  ('1.35.1', [
    'Antworten in deiner Sprache: Fragst du auf Französisch, Englisch, Italienisch oder Spanisch, antwortet der Agent auch so',
    'Flüge, Hotels, Bahn und aktuelle Preise: Der Agent öffnet direkt eine passende Seite im Browser (z. B. Google Flights) statt aufzugeben',
    'Internet-Suche wird auch bei Fragen auf Englisch, Französisch, Italienisch und Spanisch angeboten',
  ]),
  ('1.35.0', [
    'Posteingang lesen: Mit dem Mail-Konto (IMAP) prüft Belvin unbeantwortete und ungelesene Mails – nur Absender, Betreff, Datum, ohne etwas im Postfach zu ändern',
    '„Was ist liegengeblieben?“ zeigt jetzt auch unbeantwortete Mails (ohne Newsletter) – auch ohne MCP-Werkzeug',
    'Neuer Chat: jeder Klick öffnet einen weiteren neuen Chat, beliebig viele',
  ]),
  ('1.34.0', [
    'Chats anheften und in Ordnern bzw. Projekten sortieren; Chats umbenennen (⋯ an jedem Chat)',
    'Eigene Designs speichern (Firmen-CI): aus PowerPoint mit Folienmaster, Word, Excel, Logo oder von Hand – als Standard oder per Name',
    'Liegengebliebenes aufspüren: offene Rückfragen, Vorhaben, fehlgeschlagene Prozesse, Beobachtungen, Termine und – mit verbundenem Werkzeug – Mails und Tickets',
    'Android: Widget „Frag Belvin“ für den Startbildschirm (neuer Chat oder Gespräch per Mikrofon)',
    'Mac: „An Belvin senden“ im Dienste-Menü für markierten Text und Links; Kurzbefehle per junels://frage?text=…',
    'Sicherung: alle Chats, Prozesse, Beobachtungen, Einstellungen, Gedächtnis und Designs als ZIP exportieren und wiederherstellen',
  ]),
  ('1.33.0', [
    '„Folie 3 überarbeiten“: einzelne Folien oder Abschnitte einer erstellten Präsentation bzw. eines PDFs gezielt ändern, einfügen oder löschen – Design und Rest bleiben',
    'Vorschau erstellter PowerPoints und PDFs im Artefakt-Bereich: Folien als Bilder, groß zum Durchblättern',
  ]),
  ('1.32.0', [
    'Beobachtungen mit Schwellenwert: „Melde dich, wenn die Nvidia-Aktie unter 120 fällt“ – Börsenkurs oder Zahl auf einer Webseite, Meldung nur beim Über-/Unterschreiten',
    'Wochenrückblick je Thema: sonntags ein Absatz statt vieler Einzeltreffer (zusätzlich oder statt Einzelmeldungen)',
    'Doppelte Meldungen werden zusammengefasst – dieselbe Nachricht aus mehreren Quellen nur einmal',
    'Verlauf: „Neu“-Filter, Neu-Markierung und einzelne Meldungen als ungelesen markieren',
  ]),
  ('1.31.6', [
    'Neuer KI-Anbieter „2442 API“ (api.2442.io): mit API-Schlüssel, optionalen Favoriten (z. B. groq,gemini) und Hinweis, wenn ein Favorit keine Credits mehr hat',
  ]),
  ('1.31.5', [
    'Mac: Nach dem Update startet Belvin wieder zuverlässig – die alte Version beendet sich jetzt sofort, statt beim Aufräumen der KI-Engine hängen zu bleiben',
  ]),
  ('1.31.4', [
    'Ein neuer Chat steht sofort in der Chat-Liste – auch bevor du etwas abschickst (höchstens ein leerer Entwurf)',
  ]),
  ('1.31.3', [
    'Beobachtungen: Das Thema bleibt oben stehen, der Verlauf läuft wie im Chat – neuester Beitrag unten im Blick, ältere nach oben scrollen',
  ]),
  ('1.31.2', [
    'Präsentationen werden jetzt zuverlässig als Datei erstellt: Beschreibt der Agent nur Folien oder schreibt eine Anleitung, wird er zum Erstellen angehalten – notfalls baut die App die PowerPoint selbst aus dem Folienplan',
    'Design-Links (z. B. slidesgo) werden nicht mehr im Browser geöffnet, sondern direkt als Vorlage übernommen – inklusive Folien-Vorschauen für genauere Farben',
    'Design-Vorschläge als Folgenachricht („hier sind Design-Vorschläge …“) gehören automatisch zur vorigen Präsentation',
  ]),
  ('1.31.1', [
    'Drei neue Reise-Designs: Landschaft (Berge, Sonne), Vintage (Scrapbook mit Klebestreifen) und Nacht (Sterne, Mond, dunkle Folien) – der Agent wählt passend zur Stimmung',
  ]),
  ('1.31.0', [
    'Designs & Vorlagen: Präsentationen im passenden Stil zum Thema (z. B. Reise mit Flugroute, Reiseroute und Fortschrittsleiste als roter Faden)',
    'Eigene PowerPoint-, Word- und Excel-Dateien sowie Beispielbilder und Vorlagen-Links werden als Design-Vorlage übernommen',
    'Word, Excel und PowerPoint können jetzt angehängt und gelesen werden',
    'KI-Modus pro Chat wählbar: Am Gerät, On-Prem, Cloud oder Hybrid (zuerst Gerät, dann On-Prem oder Cloud)',
    'Scrollen funktioniert jetzt auch, während der Agent denkt – mit „Zum Ende“-Knopf',
  ]),
  ('1.30.0', [
    'Kommentar während der Arbeit: im selben Chat weiterschreiben, während der Agent arbeitet – er berücksichtigt den Kommentar sofort (eine entstehende Antwort wird damit neu begonnen); kommt er zu spät, wird er danach beantwortet',
    'In den Denkschritten steht, ab wann dein Kommentar berücksichtigt wurde',
  ]),
  ('1.29.0', [
    'Automatische Modellwahl: Alltagsfragen beantwortet das schnelle Modell (z. B. Qwen), Analysen, Code, Präsentationen und lange Texte das starke (z. B. Gemma); scheitert das schnelle, übernimmt das starke',
    'Speicherschonend: mit genug Arbeitsspeicher bleiben beide geladen, sonst wird das große Modell schon beim Tippen einer komplexen Anfrage geladen und nach einer Pause wieder freigegeben',
    'Unter jeder Antwort steht, welches Modell geantwortet hat',
    'KI-Symbol in Bildern kleiner und dichter am Rand',
    'Updates und Versionsverlauf auf einer Seite',
    'Mac: Belvin beendet sich beim Update selbst – die App lässt sich dann einfach ersetzen, Löschen ist nicht mehr nötig',
  ]),
  ('1.28.0', [
    'KI-Kennzeichnung nach EU-Vorgaben: erzeugte Bilder tragen das offizielle Symbol „AI GENERATED“ fest im Bild (bleibt beim Teilen erhalten) und eine maschinenlesbare Kennzeichnung in der Datei',
    'Unter jeder Antwort – auch im Gesprächsmodus – das EU-Symbol „AI“ mit dem Hinweis „Mit KI erzeugt · KI kann Fehler machen“',
    'PDFs und PowerPoints haben auf jeder Seite bzw. Folie eine Fußzeile mit dem KI-Hinweis',
    'Präsentationen: erzeugte Bilder landen jetzt wirklich in der PowerPoint (Dateinamen mit Leerzeichen gingen verloren); vorher erzeugte Bilder kommen automatisch auf Folien ohne Bild, und „… mit Bildern“ erzeugt passende Bilder',
    'Hilfe: neuer Artikel „KI-Kennzeichnung“',
  ]),
  ('1.27.0', [
    'Präsentationen und Dokumente bekommen ihre Bilder automatisch, sobald das Bildmodell geladen ist (Handy bis 3, Mac bis 6 Bilder) – auch aus „Bild-Idee: …“-Zeilen',
    'Bilder erzeugen bricht nicht mehr nach 20 Sekunden ab: Werkzeuge haben eigene Zeitgrenzen (Bild 8 min, Präsentation mit Bildern 15 min)',
  ]),
  ('1.26.0', [
    'Routinen: jede geplante Aufgabe und jeder Prozess hat einen eigenen Chat (Kategorie „Routinen“) – dort landen nur die Ergebnisse, z. B. jeden Morgen um 7 die Morgen-Übersicht im selben Chat',
    'Keine erfundenen Links mehr: Adressen, die in keiner Quelle vorkamen, werden entfernt; Karten nur noch aus echten Treffern',
    'Karussell mit Kategorien: jede Karte zeigt ihr Thema (z. B. KI, Österreich, Suche: …), oben Filter nach Kategorie; die Morgen-Übersicht fasst Nachrichten nur kurz zusammen',
    'Websuche robuster: bei „keine Treffer“ vereinfachte Anfrage und Rückfall auf Google News; gesperrte Suchmaschinen werden benannt',
    'Prozesse: Suche ohne Treffer ist ein Fehler mit Hinweis (statt Werkzeug-Text als Ergebnis); {{vorher}} nach dem Auslöser ist leer',
    'Gespräch deutlich schneller: gleicher vorgerechneter Verlauf wie im Chat (vorher wurde der ganze Chat neu gerechnet – 15 s bis zum ersten Wort)',
    'Neue Wahl „Stimme des Geräts“ (z. B. Google-Sprachausgabe): klingt natürlich, ohne Pausen; Hinweis, wenn eine Stimme für das Gerät zu langsam ist',
    'Whisper-Füllwörter wie „bitte“ oder „danke“ allein lösen keine Antwort mehr aus',
  ]),
  ('1.25.0', [
    'Watchlist ist Teil der Prozesse: jede Beobachtung ist ein Auslöser „Beobachten“ im Canvas, an den du weitere Schritte hängst',
    'Watchlist: prüft auf Wunsch jede Minute (1, 5, 10, 15, 30 Minuten … wöchentlich), Suchanfragen wie bei Google ("Phrase", -ohne, site:, OR), Beschreibung in eigenen Worten mit Relevanzprüfung durch den Agenten, „Nur Aktuelles“ und „Jetzt testen“',
    'Canvas: neue Bausteine Web-API (REST mit API-Schlüssel, Token, Benutzer/Passwort oder OAuth/SSO wie Google, Microsoft, GitHub, eigener OpenID-Anbieter) und MCP-Server-Tool',
    'Canvas: Vorab-Check vor dem Start (Modell, Internet, Zugänge, Erreichbarkeit) mit Lösungsvorschlägen',
    'Canvas: Stopp-Knopf, animierter Ablauf (aktueller Schritt, Fortschritt, Datenfluss), Fehler mit Hinweis – „Agent beheben lassen“, „Selbst ändern“ oder „ab hier erneut“',
    'Canvas am Handy: Verbinden per Tippen (Punkt, dann Ziel) und „Verbinden mit …“, große Tippflächen, logisches Auto-Verbinden, untere Leiste ohne Überlappung',
    'Gespräch: Stimme wird vorab geladen, nächste Sätze entstehen schon während des Sprechens – keine Pause mehr nach dem ersten Satz; „Moment …“, wenn der Agent im Internet nachsieht',
    'Stimme klingt besser: Lautstärke angeglichen, keine Knackser, Abkürzungen/Uhrzeiten/Grad/Prozent/Euro ausgesprochen, keine Bluetooth-Telefonqualität mehr; Probehören in den Einstellungen',
  ]),
  ('1.24.0', [
    'Neues Design: Graphit und Mint, Schrift Inter, ruhige Karten mit feinen Rändern, Statuschips – hell und dunkel',
    'Menü neu geordnet: Automatik (Geplante Aufgaben, Prozesse, Watchlist), Arbeitsbereich (Prompt-Vorlagen, Wissen, Aktivitäten), Chats mit Suche; Einstellungen und Hilfe unten',
    'Auf dem Mac öffnen sich Bereiche rechts neben der Seitenleiste statt als eigene Seite',
    'Geplante Aufgaben: alle Aufträge mit Zeitplan an einem Ort (auch Morgen-Übersicht und Morning Briefing), Vorlagen zum Anlegen',
    'Einstellungen an einem Ort: Lokale Modelle, KI-Anbieter, Agent & Werkzeuge, Sprache, Gerät & Verbindungen, Darstellung',
    'Hilfe: alle Funktionen mit Erklärung, Bildschirmfoto und Suche',
    'KI-Anbieter: eigener Server (Ollama, LM Studio, vLLM …) oder Cloud (OpenAI, Anthropic, Gemini, Mistral, OpenRouter); nur lokal, nur On-Prem, nur Cloud oder „lokal zuerst, Cloud nach Freigabe“ (Einmal / Ganzer Chat); Schlüssel im Tresor',
    'Watchlist: Webseiten und Themen beobachten, Änderungen zusammenfassen und per Push melden',
    'Prozesse: Abläufe aus Bausteinen auf einem Canvas bauen (Auslöser, Agent, Werkzeug, Bedingung, Push, Speichern) – oder per Prompt erzeugen lassen; nach Zeitplan, bei Watchlist-Änderungen oder per Klick',
  ]),
  ('1.23.0', [
    'Freigabe-Karten: E-Mail- und WhatsApp-Entwürfe erscheinen als Karte mit „Senden“, „Bearbeiten“, „Verwerfen“ – im Gespräch genügt „Ja“',
    'E-Mails direkt aus Belvin senden (eigenes Mail-Konto, Passwort im Tresor) – sonst öffnet „Senden“ die Mail-App',
    'Geplante Aufgaben: eigene Seite mit Schaltern, „Jetzt ausführen“ und Vorlagen',
    'Termine vorbereiten: pro Termin eine einseitige Notiz (Firma, Webseite, Fragen, Ziele) als Dokument im Chat',
    'Nach Terminen: Push-Nachricht „Folgemail entwerfen?“ – ein Tipp öffnet den Entwurf',
    '„Was hat der Agent getan?“: Verlauf aller Aktionen mit deiner Freigabe – lokal, 0 €',
    'Tresor: Passwörter und MCP-Anmeldungen liegen im Android-Keystore bzw. macOS-Schlüsselbund, nicht mehr in den App-Dateien',
    'Browser: Privat anmelden – Belvin liest Eingabefelder nie aus (Passwörter blieben vorher nicht in jedem Fall verborgen)',
    'Gedächtnis: Bereiche (Vorlieben, Personen, Routinen), neue Einträge erst nach deiner Bestätigung, sensible Themen standardmäßig aus',
  ]),
  ('1.22.0', [
    'Systemcheck: „Schnell einrichten“ mit zwei Knöpfen – Handy- oder Desktop-Set (Sprachmodell, Spracherkennung, Stimme), nur Modelle, die auf diesem Gerät laufen',
    'Gespräch: Internet-Freigabe wird zuerst gesprochen und per „Ja“/„Nein“ beantwortet – oder per Knopf am Gesprächsbildschirm, kein Dialog mehr',
    'Gespräch: Der Agent beginnt nicht mehr mit den Worten deiner Frage',
    'Build: GitHub-Aktionen auf aktuelle Versionen (Node 24)',
  ]),
  ('1.21.2', [
    'Gespräch: „Regenbogen“, „Windows“ & Co. lösen keine Wetterabfrage mehr aus (die Antwort kam deshalb erst nach 25 s)',
    'Gespräch: Die erste Frage nach dem Öffnen geht ohne Namen; nach jeder Antwort 20 s Zeit für Nachfragen ohne Namen',
    'Gespräch: Wird etwas ohne Namen ignoriert, steht jetzt am Bildschirm, was gehört wurde und warum nichts passiert',
    'Wetter: „Heimatort“ als Ort wird als dein eingestellter Heimatort verstanden',
  ]),
  ('1.21.1', [
    'Push-Nachricht, wenn der Agent fertig ist und du nicht dabei bist (App im Hintergrund oder anderer Chat offen)',
    'Während der Agent arbeitet, kannst du andere Chats öffnen und neue anlegen; Nachrichten dort warten und werden danach beantwortet',
    'Gespräch: Der Agent spricht zu Ende – unterbrechen nur per Tipp auf den Kreis oder mit seinem Namen (Reinreden einschaltbar). Jede Unterbrechung steht im Log',
    'Browser: wartet auf nachgeladene Inhalte, erkennt Einträge auch ohne Bilder, Themenfilter nur wenn genannt („… zu Anthropic“)',
    'Nachfragen zu einer Webseite landen nicht mehr im News-Feed',
    'Denkschritte bleiben eingeklappt (wurden manchmal von einer anderen Nachricht aufgeklappt übernommen)',
  ]),
  ('1.21.0', [
    'Neue Spracherkennung: Canary (146 MB) und Parakeet (464 MB) über sherpa-onnx – im Test 4–5× schneller als Whisper small, mindestens so genau. Systemcheck → Spracherkennung',
    'Text-Chat: wiederholte Frage und lautes Denken am Anfang der Antwort werden ausgeblendet (wie im Gespräch)',
    'Browser: genannte Webseiten (z. B. „geh auf rtb.li/p/ainews …“, „Sportnews auf krone.at“, „auf anyai.fyi nach … suchen“) werden direkt geöffnet bzw. dort gesucht',
    'Keine Wiederholungen mehr: dieselbe Suche wird nicht mehrmals abgeschickt; nach zwei erfolglosen Versuchen antwortet der Agent',
  ]),
  ('1.20.3', [
    'Gespräch: Wiederholt der Agent deine Frage oder denkt laut („Der Nutzer möchte …“, „Du fragst …“), wird das nicht vorgelesen – nur die Antwort',
  ]),
  ('1.20.2', [
    'Browser war nach dem Update bei bestehenden Installationen ausgeschaltet – jetzt aktiv',
    '„Suche auf amazon.de nach …“ öffnet direkt die Suche der Seite im Browser, ohne Umweg über das Modell',
    '„Weitere Ergebnisse dazu“ und ähnliche Nachfragen beziehen sich wieder auf die vorige Suche',
    'Links im Text: kurz und lesbar („amazon.de – Suche: brotdosen“) statt langer Adressen',
    'Neue Stimmen: Kokoro Victoria (weiblich, ca. 100 MB), Piper Thorsten HD, Eva, Ramona, Karlsson, Pavoque',
  ]),
  ('1.20.1', [
    'Neue Stimme: Kokoro Deutsch – Martin (sehr natürlich, ca. 316 MB) – im Systemcheck unter Stimmen laden und auswählen',
  ]),
  ('1.20.0', [
    'Gespräch: Name für den Agenten frei wählbar (Einstellungen im Gespräch); „Nur auf den Namen hören“ – Geräusche lösen nichts mehr aus',
    'Kurz nach einer Antwort geht eine Nachfrage auch ohne Namen; unterbrechen mit dem Namen oder Tipp auf den Kreis',
    'Gespräch bricht nicht mehr ab: das Mikrofon wird nicht mehr neu gestartet, während der Agent spricht',
    'Der Agent wiederholt deine Frage nicht mehr, sondern antwortet sofort',
    'Schneller: Wetter- und Nachrichtenfragen laufen ohne Planungsschritt; nach Shop-/Browser-Suche antwortet der Agent direkt',
    'Wetter: immer 7-Tage-Vorhersage mit Datum – „Wetter am Dienstag“ funktioniert',
    'Nachrichten: echte Sport-, Wirtschafts-, Wissenschafts- und Kultur-Feeds (z. B. ORF Sport)',
    'Neue Fragen nach einem Kalendereintrag benutzen nicht mehr fälschlich den Kalender',
  ]),
  ('1.19.1', [
    'Gespräch: hängt nach der ersten Antwort nicht mehr – das Mikrofon wird automatisch neu gestartet, wenn es nach dem Vorlesen verstummt',
    'Gespräch: der Kreis pulsiert, während der Agent spricht oder denkt; Tippen auf den Kreis = „Fertig – antworten“ bzw. Unterbrechen',
    'Spracherkennung wiederholt Sätze nicht mehr endlos',
    'Browser: nur noch eine farbige Leiste über dem Chat – Seite bei Bedarf aufklappen, Leiste schließen; gilt nur für den Chat, in dem er benutzt wurde',
    'Browser funktioniert schon beim ersten Mal (Seite wird im Hintergrund richtig aufgebaut)',
    'Karussell erscheint zuverlässig, auch bei langen Ergebnissen; Produktbilder von Amazon werden geladen',
    'Keine langen Adressen mehr im Text: Links als Karten bzw. kurz „amazon.de › Produkt“, Werbe-Weiterleitungen werden aufgelöst',
    'Nach 30 Minuten ohne Nutzung startet die App mit einem neuen Chat',
  ]),
  ('1.19.0', [
    'Eingebauter Browser: Der Agent öffnet Seiten, sucht über deren Suchfeld, klickt, tippt und scrollt – du schaust live zu',
    'Treffer aus dem Browser (z. B. Amazon-Produkte mit Bild und Preis) erscheinen im Karussell',
    'Captcha oder Anmeldung: Du übernimmst kurz selbst und tippst auf „Weiter“',
    'Sicherheit: Vor Kaufen, Bestellen, Absenden oder Löschen fragt der Agent nach; Passwörter und Zahlungsdaten gibst nur du ein',
    'Knopf oben zum Ein- und Ausblenden des Browsers; auf dem Mac rechts neben dem Chat, am Handy darüber',
  ]),
  ('1.18.1', [
    'Shop-Suche: keine App-Store-, Google-Play- oder Menü-Links mehr im Karussell – nur Treffer, die zur Frage passen',
    'Ist Amazon gesperrt, sucht Belvin zuerst über eine Suchmaschine nach Amazon-Links, erst danach auf Geizhals/Idealo',
  ]),
  ('1.18.0', [
    'Alle Web-Inhalte als Karussell: Websuche, Webseiten, Shop-Suche und Nachrichten – mit Bild, Titel, Text und Link',
    '„Weitere laden“ am Ende des Karussells (bis zu 60 Treffer) und „Mehr suchen“ für eine neue Suche',
    'Das Sprachmodell bekommt nur die besten Treffer – schneller, der Rest steht in den Karten',
    'Updates funktionieren ohne GitHub-Token, wenn das Repository öffentlich ist',
  ]),
  ('1.17.0', [
    'MCP-Store: empfohlene Server von GitHub, Notion, Atlassian, Microsoft, Stripe … und Suche im offiziellen MCP Registry – mit einem Tipp hinzufügen',
    'Anmeldung im Browser (OAuth) für MCP-Server, Token werden automatisch erneuert',
    'Suchergebnisse (Produkte, Nachrichten) als wischbares Karussell mit Bild, Titel, Preis und Link',
  ]),
  ('1.16.0', [
    'Neu: Suche direkt auf Webseiten (Amazon, Geizhals, Idealo, eBay, willhaben, Wikipedia … oder über das Suchfeld jeder Seite) – mit Preis, Bild und Link',
    'Blockiert ein Shop (z. B. Amazon mit Captcha), sucht der Agent automatisch bei Geizhals/Idealo weiter',
    'Websuche robuster: DuckDuckGo, DuckDuckGo Lite, Bing und Mojeek; Seiten werden wie mit einem Handy-Browser abgerufen',
    'Der Agent nennt den konkreten Grund, wenn etwas nicht klappt, statt „kein Zugriff“',
    'Einkaufs- und Suchanfragen („such mir Angebote …“) bekommen jetzt zuverlässig die Websuche',
  ]),
  ('1.15.1', [
    'Gespräch: Spracherkennung rechnet nur noch die tatsächliche Aufnahmelänge statt immer 30 s (bei kurzen Sätzen 3–5× schneller)',
    'Am Handy wird für Gespräche Whisper small empfohlen (turbo ist auf dem Handy-Prozessor zu langsam)',
    'Erste Worte früher: Vorlesen startet schon am ersten Komma eines langen Satzes',
    'Gesprächsverlauf so gekürzt, dass der vorgerechnete Teil von Runde zu Runde erhalten bleibt',
    'Tipps in der Zeitanzeige, wenn Spracherkennung oder Antwort zu langsam sind',
  ]),
  ('1.15.0', [
    'Menü neu geordnet: oben Modell-Status mit „Neuer Chat“ und „Gespräch“',
    'Täglich gebraucht zuerst: Chats (die letzten 8, ältere aufklappbar) und Meine Prompts',
    'Einrichten in aufklappbaren Gruppen: Modell · Agent & Werkzeuge · Sprache · Gerät & Verbindungen · App',
    'Jede Gruppe zeigt zugeklappt eine Kurzinfo (z. B. geladenes Modell, aktive Werkzeuge)',
  ]),
  ('1.14.0', [
    'E-Mail und WhatsApp vorbereiten, Anrufen – mit Empfängern aus dem Adressbuch; du sendest bzw. rufst selbst',
    'Kalender: Termine abfragen und eintragen',
    'Wetter (Open-Meteo) und Nachrichten (ORF, Der Standard, tagesschau, futurezone, heise, Golem) als feste Werkzeuge',
    'Morgen-Übersicht: Termine, Wetter und News jeden Morgen als Push-Nachricht',
    'Teilen an Belvin aus jeder App (Android) bzw. Dateien aufs Dock-Symbol ziehen (Mac)',
    'Schnellstart: Knöpfe auf dem Startbildschirm, App-Verknüpfungen bzw. Dock-Menü',
    'Fotos aufnehmen und auswerten: zusammenfassen, abschreiben, Termin anlegen, Kassenbon',
    'Ordner überwachen: neue PDFs automatisch in die Wissensbasis',
    'Mac: Dateien in freigegebenen Ordnern suchen, umbenennen und verschieben – jeweils mit Rückfrage',
  ]),
  ('1.13.1', [
    'Kein „<channel|>“ und kein Gedankentext mehr in Antworten (Gemma 4 denkt nicht mehr laut nach – auch schneller)',
    'Internet-Freigabe: Knöpfe nebeneinander („Nein / Einmal / Ganzer Chat“)',
    'Kurze Nachfragen wie „wien“ nach einer Wetterfrage bekommen wieder die Websuche',
  ]),
  ('1.13.0', [
    'Werkzeuge nur noch, wenn die Nachricht sie braucht – „Hi“ oder normale Fragen werden direkt beantwortet (viel schneller, keine unnötige Websuche)',
    'Rechenfragen („15 % von 2.340 €“) werden sofort exakt berechnet',
    'Rechner versteht Prozent, Euro-Beträge und Tausenderpunkte',
  ]),
  ('1.12.0', [
    'Dauer jeder Antwort wird angezeigt (Sekunden/Minuten)',
    'Unter der letzten Antwort: was der Agent gerade tut und seit wann (Laden, Lesen, Werkzeug, Schreiben)',
    'Updates direkt in der App: Hinweis im Menü, Download und Installation mit einem Tipp',
  ]),
  ('1.11.0', [
    'Abgleich zwischen Mac und Android: über den eigenen Server oder direkt im WLAN, Ende-zu-Ende verschlüsselt',
    'Protokoll: Fehler, Ladezeiten und Antwortzeiten einsehen, kopieren und teilen',
    'Versionsverlauf in der App',
    'Internet pro Chat: aus / jedes Mal fragen / erlaubt – auch im Gesprächsmodus (mit Nachfrage)',
    'Fokus-Modus: nur der Chat, alle Leisten zu',
    'Deutlich schnellere Folgeantworten bei Qwen 3.5 (Zwischenstände statt Neuberechnung) und Gemma (voller Cache)',
  ]),
  ('1.10.0', [
    'Versionsnummer im Menü',
    'Quellen aus der Wissensbasis nur noch bei echten Treffern',
    'Gesprächsmodus antwortet direkt (ohne Agenten-Schleife) und ist vorgewärmt',
    'Kein Abbruch mehr bei Speicherwarnungen von Android',
    'Absender-Modus nimmt alles auf; Anzeige von Erkennungs- und Antwortzeiten',
  ]),
  ('1.9.0', [
    'Links klickbar – mit Hinweis beim Verlassen der App',
    'Bilder aus Webseiten direkt in der Antwort',
    'Denkschritte immer eingeklappt',
    'KI-Spracherkennung (Silero), „Nur meine Stimme“, einstellbare Sprechpause',
    'Absender-Modus mit „Fertig – antworten“',
  ]),
  ('1.8.0', [
    'Prompts per Chat anlegen („Speichere als Prompt …“)',
    'Gewählte Kontextgröße bleibt erhalten',
    'Webseiten: News-Einträge mit Titel, Bild und Link; RSS-Feeds',
  ]),
  ('1.7.0', [
    'Push-Nachrichten und Erinnerungen',
    'Gesendete Nachrichten bearbeiten, wiederholen, neu erzeugen',
    'Schneller bereit nach dem Laden (vorberechneter System-Prompt)',
    'MCP-Server anbinden',
  ]),
  ('1.0 – 1.6', [
    'Meine Prompts mit Zeitplan (z. B. jeden Morgen 08:30)',
    'Stabile Signatur: Modelle bleiben bei Updates erhalten',
    'PDFs und Bilder hochladen, Bildverständnis',
    'PDFs, Präsentationen, Diagramme und Bilder erzeugen',
    'Arbeit im Hintergrund auf Android',
    'Quellen bei jeder Antwort',
    'Lokale Modelle passend zum Gerät, Downloads in der App, Whisper und Piper, Gedächtnis, Wissensbasis',
  ]),
];

/// Versionsverlauf steht jetzt auf der Seite „Updates & Versionsverlauf“.
Future<void> openChangelog(BuildContext context) => openUpdates(context);

/// Versionsverlauf: die neuesten [expanded] Versionen offen, ältere eingeklappt.
class ChangelogList extends StatelessWidget {
  const ChangelogList({super.key, this.expanded = 3});
  final int expanded;

  Widget _version(BuildContext context, String v, List<String> items) {
    final t = Theme.of(context).textTheme;
    final c = AppColors.of(context);
    return Panel(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Version $v', style: t.titleSmall),
          if (v == appVersion) ...[
            const SizedBox(width: 8),
            StatusChip('installiert', color: c.mint, soft: c.mintSoft, dense: true),
          ],
        ]),
        const SizedBox(height: 6),
        for (final i in items)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('•  ', style: t.bodyMedium),
              Expanded(child: Text(i, style: t.bodyMedium)),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final recent = changelog.take(expanded).toList();
    final older = changelog.skip(expanded).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (v, items) in recent) _version(context, v, items),
      if (older.isNotEmpty)
        ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text('Ältere Versionen (${older.length})'),
          children: [for (final (v, items) in older) _version(context, v, items)],
        ),
    ]);
  }
}

Future<void> openLog(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LogPage()));

class LogPage extends StatefulWidget {
  const LogPage({super.key});

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  bool _errorsOnly = false;

  List<String> _lines() {
    final f = voiceLogFile;
    if (f == null || !f.existsSync()) return const [];
    try {
      final all = f.readAsLinesSync().where((l) => l.trim().isNotEmpty).toList().reversed;
      return [for (final l in all) if (!_errorsOnly || l.contains('FEHLER')) l].take(800).toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: JAppBar(
        title: const Text('Protokoll'),
        actions: [
          IconButton(
            tooltip: 'Kopieren',
            icon: const Icon(Icons.copy),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _lines().reversed.join('\n')));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Protokoll kopiert')));
            },
          ),
          IconButton(
            tooltip: 'Teilen',
            icon: Icon(Platform.isMacOS ? Icons.ios_share : Icons.share),
            onPressed: () {
              final f = voiceLogFile;
              if (f != null && f.existsSync()) NativeFiles.share(f.path);
            },
          ),
          IconButton(
            tooltip: 'Leeren',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (!await askDelete(context, 'Protokoll', verb: 'Leeren') || !mounted) return;
              try {
                voiceLogFile?.writeAsStringSync('');
              } catch (_) {}
              setState(() {});
            },
          ),
        ],
      ),
      body: Column(children: [
        SwitchListTile(
          title: const Text('Nur Fehler'),
          value: _errorsOnly,
          onChanged: (v) => setState(() => _errorsOnly = v),
        ),
        const Divider(height: 1),
        Expanded(
          child: ValueListenableBuilder<int>(
            valueListenable: logTick,
            builder: (context, _, __) {
              final lines = _lines();
              if (lines.isEmpty) return const Center(child: Text('Noch keine Einträge.'));
              return ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: lines.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, i) {
                  final l = lines[i];
                  final err = l.contains('FEHLER');
                  return SelectableText(
                    l,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontFamilyFallback: const ['Menlo', 'Courier'],
                      fontSize: 12,
                      color: err ? scheme.error : scheme.onSurface,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}
