# Bedient im Emulator eine Ziel-App über JunelsHands – dieselben Befehle, die Belvin schickt.
import json, os, re, socket, subprocess, sys, time
OUT, bad = '/tmp/handsbild', []
os.makedirs(OUT, exist_ok=True)
Z = 'io.t24.ziel'
def adb(*a): return subprocess.run(['adb', *a], capture_output=True).stdout
def sh(c): return adb('shell', c).decode()
def call(cmd, **a):
    s = socket.create_connection(('127.0.0.1', 47311), timeout=70)
    s.sendall((json.dumps({'cmd': cmd, **a}) + '\n').encode()); b = b''
    while not b.endswith(b'\n'):
        d = s.recv(65536)
        if not d: break
        b += d
    s.close(); return json.loads(b or b'{}')
def ask(**a):  # ohne zu warten
    s = socket.create_connection(('127.0.0.1', 47311), timeout=70); s.sendall((json.dumps({'cmd': 'ask', **a}) + '\n').encode()); return s
def check(ok, name, info=''):
    print(('  ok    ' if ok else '  FEHLT ') + name + ('' if ok else f'  → {info}'), flush=True)
    if not ok: bad.append(name)
def pic(n): open(f'{OUT}/{n}.png', 'wb').write(adb('exec-out', 'screencap', '-p'))
def read(): return call('read', app=Z, activate=False)
def nr(label):
    for l in read().get('text', '').split('\n'):
        m = re.match(r'\[(\d+)\] ', l)
        if m and label.lower() in l.lower(): return int(m[1])
    return 0
# feste Stellen (Pixel 6, 1080 × 2400): „uiautomator dump“ würde die Bedienungshilfe abschalten
AT = {'Senden': (185, 2206), 'Nein': (690, 2206), 'Stopp': (921, 2212), 'Danke': (172, 2212), 'Belvin fragen': (980, 1545)}
def tap_text(t): sh('input tap %d %d' % AT[t]); return True

for m in ('belvin', 'ziel'): print(adb('install', '-r', f'/tmp/hands/{m}/build/outputs/apk/debug/{m}-debug.apk').decode().strip())
sh('settings put global window_animation_scale 0; settings put global transition_animation_scale 0; settings put global animator_duration_scale 0')
sh('am start -n io.t24.test/.HomeActivity'); time.sleep(3)
adb('forward', 'tcp:47311', 'tcp:47311')
st = call('status'); print(st); check(st.get('accessibility') is False, 'ohne Freigabe: aus', st)
r = call('read', app=Z); check(not r['ok'] and 'Bedienungshilfe' in r['error'], 'ohne Freigabe klare Meldung', r)
sh('settings put secure enabled_accessibility_services io.t24.test/io.t24.test.JunelsHands; settings put secure accessibility_enabled 1'); time.sleep(3)
st = call('status'); check(st.get('accessibility') is True, 'Bedienungshilfe läuft', st)
adb('push', 'scripts/android/test/belvin.png', '/data/local/tmp/belvin.png'); sh('chmod 644 /data/local/tmp/belvin.png')
call('look', path='/data/local/tmp/belvin.png', lang='de'); call('float', on=True); time.sleep(1)
pic('0_belvin')
r = call('open', app=Z); check(r['ok'], 'App geöffnet', r)
time.sleep(1); pic('1_symbol')
r = call('read', app=Z); print(r.get('text', r))
T = r.get('text', '')
check('Knopf „ZÄHLEN“' in T and 'Textfeld „Was fehlt noch?“' in T and 'Passwortfeld (gesperrt)' in T and 'Einkauf für Silvester' in T, 'Bildschirm gelesen', r)
check('Eintrag „Artikel' in T and 'Menge' in T, 'Listenzeile mit ihrem Inhalt', T[-300:])
r = call('click', nr=nr('Zählen')); check(r.get('effect') == 'ja' and 'Stand 1' in read()['text'], 'Knopf gedrückt', r)
r = call('click', nr=nr('Tot')); check(r.get('effect') in ('nein', 'unklar'), 'toter Knopf: keine Wirkung gemeldet', r)
n = nr('Wandel A'); a = nr('Umbenennen'); call('click', nr=a)
r = call('click', nr=n) ; check(not r['ok'] and 'geändert' in r['error'], 'aus „Wandel A“ wurde „Löschen“: nicht getippt', r)
call('read', app=Z); r = call('type', nr=nr('Was fehlt noch?'), text='Sekt, 2 Flaschen – Größe L'); check(r.get('effect') == 'ja', 'Text getippt', r)
r = call('type', nr=nr('Kennwort'), text='geheim'); check(not r['ok'] and 'Passwort' in r['error'], 'Passwortfeld bleibt leer', r)
call('banner', text='Trägt „Sekt, 2 Flaschen“ ein', n=3); time.sleep(1); pic('2_arbeitet')
r = call('key', app=Z, keys='return'); check(r.get('ok') and 'Gesendet: Sekt' in read()['text'], 'Eingabe gedrückt', r)
r = call('click', nr=nr('Erinnern')); check('„Erinnern“ (an)' in read()['text'], 'Schalter umgelegt', r)
r = call('scroll', nr=0, dir='runter'); check(r.get('effect') == 'ja', 'gescrollt', r)
r = call('scroll', nr=0, dir='hoch')
r = call('screenshot', app=Z, path='/data/data/io.t24.test/files/a.png') if sh('run-as io.t24.test mkdir -p files') is not None else {}
check(r.get('ok') and r.get('height', 0) > 900, 'Bildschirmfoto', r)
r = call('mark', app=Z, x=500, y=300); r2 = call('clickat', app=Z, x=500, y=300); check(r.get('ok') and r2.get('ok'), 'Stelle am Bild angetippt', (r, r2))
r = call('clickat', app=Z, x=500, y=300); check(not r['ok'], 'ungeprüfte Stelle abgelehnt', r)
r = call('read', app='com.android.settings'); check(not r['ok'] and 'machst du selbst' in r['error'], 'Einstellungen gesperrt', r)
r = call('open', app='com.android.vending'); check(not r['ok'] and 'ausgenommen' in r['error'], 'Shop gesperrt', r)
call('open', app=Z)
s = ask(text='Diese Nachricht an Sarah senden?', yes='Senden', change=True); time.sleep(1.2); pic('3_fragt')
check(tap_text('Senden'), 'Frage sichtbar'); b = s.recv(4096); check(b'"yes"' in b, 'Antwort Ja kommt an', b)
s = ask(text='Noch einmal?', yes='Senden', change=True); time.sleep(1); tap_text('Nein'); b = s.recv(4096); check(b'"no"' in b, 'Antwort Nein kommt an', b)
call('banner', text='Sucht den Knopf', n=4); time.sleep(1); check(tap_text('Stopp'), 'Stopp sichtbar'); time.sleep(.5)
r = call('click', nr=1); check(not r['ok'] and 'gestoppt' in r['error'], 'Stopp sperrt', r)
check(any('"stop"' in json.dumps(e) for e in call('events')['events']), 'Stopp kommt in der App an')
call('fresh'); call('result', text='Auf deiner Liste stehen 30 Artikel. Neu dazugekommen ist: Sekt, 2 Flaschen.'); time.sleep(1); pic('4_antwort'); tap_text('Danke'); time.sleep(.6)
check(tap_text('Belvin fragen'), 'Symbol da'); time.sleep(1.5); pic('5_menue')
sh('input tap 300 2200'); time.sleep(2.5); pic('6_tastatur')
sh('input text Hallo'); time.sleep(.8); pic('7_getippt'); sh('input keyevent 66'); time.sleep(1.5)  # Enter sendet
e = [x for x in call('events')['events'] if x.get('type') == 'prompt']
check(e and e[-1]['text'] == 'Hallo' and e[-1]['app'] == 'Einkaufsliste' and 'Silvester' in e[-1]['screen'], 'Auftrag mit Bildschirminhalt kommt an', e)
pic('8_denkt')
call('done'); call('fresh')
for l in ('de', 'en'):  # Bilder für die Webseite
    call('look', path='/data/local/tmp/belvin.png', lang=l); sh(f'am force-stop {Z}; am start -n {Z}/.TargetActivity --es artikel {l}'); time.sleep(3)
    tap_text('Belvin fragen'); time.sleep(1.5); pic('web_' + l); sh('input keyevent 4'); time.sleep(1)
sh('am start -n io.t24.test/.HomeActivity'); time.sleep(1.5); pic('9_in_belvin')
print('ERGEBNIS', 'alles ok' if not bad else 'FEHLT: ' + ', '.join(bad)); sys.exit(1 if bad else 0)
