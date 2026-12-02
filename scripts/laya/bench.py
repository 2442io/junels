"""Laya als Entscheider für Junels testen: Absicht (welches Werkzeug) und „muss nachschauen?“.
Vergleich mit den Junels-Regeln (rules_baseline.tsv). Misst auch Tempo – PyTorch-CPU und, wenn möglich, ONNX."""
import csv, json, os, platform, sys, time, statistics, traceback

HERE = os.path.dirname(os.path.abspath(__file__))
rows = list(csv.DictReader(open(os.path.join(HERE, 'dataset.tsv'), encoding='utf-8'), delimiter='\t'))
rules = {r['text']: r for r in csv.DictReader(open(os.path.join(HERE, 'rules_baseline.tsv'), encoding='utf-8'), delimiter='\t')}

INTENT = {
    "intent": {
        "type": "choice",
        "instructions": "What does the user want the assistant to do with this message?",
        "criteria": {
            "chat": "just talk, explain, write or translate text, general knowledge that does not change",
            "web": "look up current or unknown information online: news, prices, people in office, products, opening hours, unknown names",
            "app": "operate an app on the computer: music player, browser window, tabs, notes app, click, type, scroll, open an app",
            "calendar": "appointments, meetings, schedule, free time",
            "mail": "email inbox, read, write or answer emails or messages",
            "reminder": "reminders, alarms, timers, notify me later",
            "image": "create, draw or generate a picture, logo or illustration",
            "weather": "weather forecast, rain, temperature, what to wear outside",
            "file": "attached or stored documents, files, PDFs, spreadsheets, presentations, my notes",
            "memory": "remember or forget a personal fact, what the assistant knows about me",
        },
    }
}
LOOKUP = {
    "lookup": {
        "type": "noul",
        "instructions": "Does a correct answer need fresh information looked up online right now (news, prices, current office holders, opening hours, weather, unknown products or names), rather than general knowledge?",
    }
}

def info(*a):
    print(*a, flush=True)

info('Plattform:', platform.platform(), platform.machine(), 'Python', sys.version.split()[0])
import laya
info('laya', getattr(laya, '__version__', '?'), '· Namen:', [n for n in dir(laya) if not n.startswith('_')])

def run(agent, label):
    states = [{"body": r['text']} for r in rows]
    qs = {**INTENT, **LOOKUP}
    # einzeln (wie in der App: eine Nachricht nach der anderen)
    times = []
    out = []
    agent.predict(states[0], qs)  # aufwärmen
    for s in states:
        t = time.perf_counter()
        r = agent.predict(s, qs)
        times.append((time.perf_counter() - t) * 1000)
        out.append(r)
    ok_i = ok_l = 0
    report = []
    for r, res in zip(rows, out):
        a = res.get('answers', res)
        intent = a['intent']
        pi = intent.get('choice') or intent.get('label') or max(intent.get('probs', intent.get('scores', {})).items(), key=lambda x: x[1])[0]
        pl = a['lookup'].get('noul', a['lookup'].get('p_true', a['lookup'].get('prob')))
        lk = '1' if float(pl) >= 0.5 else '0'
        ok_i += pi == r['intent']
        ok_l += lk == r['lookup']
        report.append((r['text'], r['intent'], pi, r['lookup'], f'{float(pl):.2f}'))
    n = len(rows)
    info(f'\n=== {label}: Absicht {ok_i}/{n} ({ok_i*100//n} %), Nachschauen {ok_l}/{n} ({ok_l*100//n} %)')
    info(f'    Tempo je Nachricht (beide Fragen): Median {statistics.median(times):.0f} ms, p90 {sorted(times)[int(n*0.9)]:.0f} ms')
    info('    Beispiel-Antwort:', json.dumps(out[0], default=str)[:600])
    info('\n    Fehler (Text | richtig | Laya | Regeln):')
    for t, g, p, gl, pl in report:
        rr = rules.get(t, {})
        if g != p or (gl == '1') != (float(pl) >= 0.5):
            info(f'    {t[:60]:60} | {g:8} {gl} | {p:8} {pl} | {rr.get("pred","?"):8} {rr.get("pred_lookup","?")}')
    # Wo sind Laya und Regeln zusammen besser? (Laya nur, wenn Regeln „chat“ sagen)
    comb_i = sum((rules.get(t, {}).get('pred') if rules.get(t, {}).get('pred') != 'chat' else p) == g for t, g, p, gl, pl in report)
    comb_l = sum(((rules.get(t, {}).get('pred_lookup') == '1') or float(pl) >= 0.5) == (gl == '1') for t, g, p, gl, pl in report)
    info(f'\n    Kombination (Regeln zuerst, Laya wenn Regeln nichts finden): Absicht {comb_i}/{n}, Nachschauen (Regeln ODER Laya) {comb_l}/{n}')

t0 = time.time()
agent = laya.load("convaiinnovations/laya", subfolder="multilingual")
info(f'Geladen (PyTorch) in {time.time()-t0:.1f} s')
try:
    import torch
    info('torch', torch.__version__, 'Gerät:', getattr(agent, 'device', '?'))
except Exception:
    pass
run(agent, 'Laya multilingual · PyTorch')

# ---- ONNX
try:
    cand = [n for n in dir(laya) if 'onnx' in n.lower() or 'export' in n.lower()]
    info('\nONNX-Namen im Paket:', cand)
    ONNXAgent = getattr(laya, 'ONNXAgent', None)
    if ONNXAgent is None:
        import importlib
        for m in ('laya.onnx', 'laya.onnx_agent', 'laya.runtime.onnx'):
            try:
                mod = importlib.import_module(m)
                ONNXAgent = getattr(mod, 'ONNXAgent', None)
                if ONNXAgent:
                    info('ONNXAgent in', m)
                    break
            except Exception as e:
                info('  kein', m, '-', e)
    if ONNXAgent is None:
        raise RuntimeError('ONNXAgent nicht gefunden')
    import inspect
    info('ONNXAgent Signatur:', inspect.signature(ONNXAgent))
    for n in dir(ONNXAgent):
        if not n.startswith('_'):
            try:
                info('  ', n, inspect.signature(getattr(ONNXAgent, n)))
            except Exception:
                info('  ', n)
    exp = None
    for n in ('export_onnx', 'export', 'to_onnx'):
        if hasattr(laya, n):
            exp = getattr(laya, n)
            info('Export-Funktion:', n, inspect.signature(exp))
            break
    odir = os.path.join(HERE, 'onnx_out')
    os.makedirs(odir, exist_ok=True)
    oagent = None
    tries = []
    if exp is not None:
        tries.append(lambda: exp(agent, odir))
        tries.append(lambda: exp("convaiinnovations/laya", odir, subfolder="multilingual"))
    if hasattr(ONNXAgent, 'from_pretrained'):
        tries.append(lambda: ONNXAgent.from_pretrained("convaiinnovations/laya", subfolder="multilingual"))
    if hasattr(ONNXAgent, 'export'):
        tries.append(lambda: ONNXAgent.export(agent, odir))
    tries.append(lambda: ONNXAgent("convaiinnovations/laya", subfolder="multilingual"))
    for i, f in enumerate(tries):
        try:
            r = f()
            if isinstance(r, ONNXAgent):
                oagent = r
                break
            if os.listdir(odir):
                oagent = ONNXAgent(odir)
                break
        except Exception as e:
            info(f'  ONNX-Versuch {i+1}:', repr(e)[:300])
    if oagent is None:
        raise RuntimeError('kein ONNX-Agent erzeugt')
    if os.path.isdir(odir):
        for f in os.listdir(odir):
            info('  ONNX-Datei', f, os.path.getsize(os.path.join(odir, f)) // (1 << 20), 'MB')
    run(oagent, 'Laya multilingual · ONNX')
except Exception as e:
    info('\nONNX ging nicht:', repr(e))
    traceback.print_exc()
