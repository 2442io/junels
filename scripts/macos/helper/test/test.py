import json, os, signal, socket, subprocess, sys, threading, time
out = sys.argv[1]
port, token, log = 47311, 'pruefschluessel-0123456789', out + '/app.log'
app = subprocess.Popen([out + '/BelvinTest.app/Contents/MacOS/TestApp'], env={**os.environ, 'LOG': log})
helper = subprocess.Popen([out + '/helfer'], env={**os.environ, 'PORT': str(port), 'TOKEN': token})
time.sleep(4)
ID, bad = 'io.t24.test', []

def call(cmd, **a):
    s = socket.create_connection(('127.0.0.1', port), timeout=40)
    s.sendall((json.dumps({'cmd': cmd, 'token': token, **a}) + '\n').encode())
    buf = b''
    while not buf.endswith(b'\n'):
        d = s.recv(65536)
        if not d: break
        buf += d
    s.close()
    return json.loads(buf)

def lines(): return open(log).read().split('\n') if os.path.exists(log) else []
def check(ok, name, info=''):
    print(('  ok    ' if ok else '  FEHLT ') + name + ('' if ok else f'  → {info}'), flush=True)
    if not ok: bad.append(name)
def mouse(*to): return subprocess.check_output([out + '/BelvinTest.app/Contents/MacOS/TestApp', 'maus', *map(str, to)]).decode().split()
def nr(label):
    r = call('read', app=ID, activate=False, keep=True)
    for l in r.get('text', '').split('\n'):
        if l.startswith('[') and label in l: return int(l[1:l.index(']')])
    print(r); return 0

try:
    st = call('status'); print('Freigaben', st)
    check(call('ping')['ok'], 'Helfer antwortet')
    if not st['accessibility']:
        print('KEINE BEDIENUNGSHILFEN – nur Übersetzen geprüft'); sys.exit(3)
    subprocess.call(['open', '-a', 'Finder']); time.sleep(1)
    r = call('read', app=ID, activate=False, keep=True); print(r)
    check('„Zählen“' in r['text'] and '(Hinweis: Name)' in r['text'], 'Fenster gelesen', r)
    m0 = mouse(700, 90)
    n = nr('Zählen'); r = call('click', nr=n)
    check(r.get('effect') == 'ja' and r.get('how') == 'direkt' and 'zählen 1' in lines(), 'Knopf direkt gedrückt', r)
    check(mouse() == m0, 'deine Maus blieb, wo sie war', mouse())
    f = call('front'); check(f.get('id') == 'com.apple.finder', 'App blieb beim direkten Drücken im Hintergrund', f)
    r = call('click', nr=nr('Tot')); check(r.get('effect') in ('nein', 'unklar') and lines().count('tot') == 1, 'toter Knopf: kein Effekt gemeldet, nur ein Klick', r)
    r = call('click', nr=nr('Summen')); check(r.get('effect') == 'ja', 'Häkchen gesetzt', r)
    n = nr('Zählen'); app.send_signal(signal.SIGUSR2); time.sleep(.5); r = call('click', nr=n)
    check(r.get('ok') and 'zählen 2' in lines(), 'gewanderter Knopf getroffen', r)
    n = nr('Zählen'); app.send_signal(signal.SIGUSR1); time.sleep(.5); r = call('click', nr=n)
    check(not r['ok'] and not any('löschen' in l for l in lines()), 'aus „Zählen“ wurde „Löschen“: nicht geklickt', r)
    app.send_signal(signal.SIGUSR1); time.sleep(.4)
    m0 = mouse(700, 90); r = call('click', nr=nr('Nurmaus'))
    check(r.get('how') == 'maus' and lines().count('nurmaus 1') == 1, 'Mausklick kommt an', r)
    check(mouse() == m0, 'Maus zurückgestellt', mouse())
    r = call('type', nr=nr('Name'), text='Grüße aus Wien 🙂 – Straße 7'); check(r.get('effect') == 'ja', 'Text getippt', r)
    r = call('type', nr=nr('Grüße'), text='Neu') if nr('Grüße') else call('type', nr=nr('Textfeld'), text='Neu'); check(r.get('effect') == 'ja' and 'Grüße' not in call('read', app=ID, activate=False, keep=True)['text'], 'Text ersetzt', r)
    threading.Timer(1.6, lambda: subprocess.call([out + '/BelvinTest.app/Contents/MacOS/TestApp', 'taste'])).start()
    r = call('type', nr=nr('Textfeld'), text='abcdefgh ' * 200); check(not r['ok'] and 'getippt' in r['error'], 'du tippst: Belvin hört auf', r)
    time.sleep(2)
    n = nr('Zählen'); call('read', app='com.apple.finder', activate=False); r = call('click', nr=n)
    check(r.get('label') == 'Zählen', 'Mitlesen in einer anderen App stört die Nummern nicht', r)
    n = nr('Zählen'); call('click', nr=nr('Fenster auf')); time.sleep(.5); r = call('click', nr=n)
    print('Klick mit alter Nummer bei neuem Fenster:', r)
    app.send_signal(signal.SIGHUP); time.sleep(.5)
    n0 = nr('Zählen'); r = call('numbers', app=ID); print(r)
    k = {i['label']: i['nr'] for i in r.get('items', [])}; check('Zählen' in k and 'Tot' in k, 'Nummern gezeigt', r)
    subprocess.call(['screencapture', '-x', out + '/nummern.png'])
    r2 = call('numbers', app=ID); check({i['label']: i['nr'] for i in r2['items']} == k, 'Nummern bleiben gleich', r2)
    r = call('number', nr=k['Zählen']); check(r.get('label') == 'Zählen' and 'zählen 4' not in lines(), 'Nummer nur nachgeschaut', r)
    r = call('number', nr=k['Zählen'], go=True); check(r.get('ok') and 'zählen 4' in lines(), 'Klick auf Nummer', r)
    r = call('number', nr=k['Zählen'], go=True); check(not r['ok'], 'Nummern sind danach verbraucht', r)
    if st['screen']:
        r = call('screenshot', app=ID, path=out + '/fenster.png'); check(r['ok'] and os.path.getsize(out + '/fenster.png') > 2000, 'Fensterbild', r)
        x, y = 100 / 520 * 1000, 1000 - 70 / (420 + 28) * 1000
        r = call('crop', app=ID, x=x, y=y, path=out + '/nah.png'); check(r['ok'], 'Nahaufnahme', r); print(r)
        r = call('clickat', app=ID, x=x, y=y); check(not r['ok'], 'ungeprüfte Stelle wird nicht geklickt', r)
        r = call('mark', app=ID, x=x, y=y); check(r['ok'], 'Stelle markiert', r)
        r = call('clickat', app=ID, x=x, y=y); check(r.get('effect') == 'ja' and lines().count('bild') == 1, 'Klick am Bild', r)
        r = call('mark', app=ID, x=x, y=y); app.send_signal(signal.SIGWINCH); time.sleep(.5); r = call('clickat', app=ID, x=x, y=y)
        check(not r['ok'] and lines().count('bild') == 1, 'Bild hat sich geändert: nicht geklickt', r)
    else: print('KEINE BILDSCHIRMAUFNAHME – Bildklick nicht geprüft')
    r = call('key', app=ID, keys='tab'); check(r['ok'], 'Taste in der App', r)
    r = call('done'); check(r['ok'], 'fertig')
    # Belvin über allen Fenstern
    import base64
    call('look', png=base64.b64encode(open('../../../android/test/belvin.png', 'rb').read()).decode(), lang='de'); call('float', on=True)
    subprocess.call(['open', '-a', 'Finder']); time.sleep(1)
    got = {}
    def later(cmd, **a): threading.Thread(target=lambda: got.update({cmd: call(cmd, **a)}), daemon=True).start()
    def press(x, y): subprocess.call([out + '/BelvinTest.app/Contents/MacOS/TestApp', 'klick', str(x), str(y)]); time.sleep(.6)
    W, H = map(int, subprocess.check_output([out + '/BelvinTest.app/Contents/MacOS/TestApp', 'schirm']).decode().split()[:2])
    vis = subprocess.check_output([out + '/BelvinTest.app/Contents/MacOS/TestApp', 'schirm']).decode().split()
    bottom, right = float(vis[2]), float(vis[3])  # sichtbarer Bereich ohne Dock
    bx, by = right - 60, bottom - 60
    for t in ('Rezept gelesen', 'Notiz angelegt', 'Trägt „Sekt, 2 Flaschen“ ein'): call('banner', text=t)
    time.sleep(.6); subprocess.call(['screencapture', '-x', out + '/schritte.png'])
    call('done'); later('events'); press(bx, by); subprocess.call(['screencapture', '-x', out + '/menue.png'])
    subprocess.call([out + '/BelvinTest.app/Contents/MacOS/TestApp', 'schreib']); time.sleep(1)
    check(any(e.get('type') == 'prompt' and e.get('text') == 'hallo' for e in got.get('events', {}).get('events', [])), 'Auftrag aus der Karte kommt an', got)
    call('done'); later('ask', text='Diese Nachricht an Sarah senden?', yes='Senden', change=True); time.sleep(.8); subprocess.call(['screencapture', '-x', out + '/frage.png'])
    call('float', on=False); time.sleep(.5); check(got.get('ask', {}).get('answer') == 'no', 'Karte zu heißt Nein', got)
    print('Protokoll der Test-App:', [l for l in lines() if l])
finally:
    app.kill(); helper.kill()
print('PRÜFLAUF', 'ok' if not bad else f'FEHLT: {bad}')
sys.exit(1 if bad else 0)
