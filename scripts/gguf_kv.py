"""Liest die Metadaten (KV) aus dem Anfang einer GGUF-Datei – reicht für Chat-Template & Architektur."""
import struct, sys
f = open(sys.argv[1], 'rb')
def r(fmt): return struct.unpack('<' + fmt, f.read(struct.calcsize('<' + fmt)))[0]
def s(): return f.read(r('Q')).decode('utf-8', 'replace')
def val(t):
    return {0: lambda: r('B'), 1: lambda: r('b'), 2: lambda: r('H'), 3: lambda: r('h'), 4: lambda: r('I'), 5: lambda: r('i'),
            6: lambda: r('f'), 7: lambda: r('?'), 8: s, 10: lambda: r('Q'), 11: lambda: r('q'), 12: lambda: r('d')}[t]() if t != 9 else arr()
def arr():
    t, n = r('I'), r('Q')
    v = [val(t) for _ in range(n)]
    return f'[{n} items] ' + repr(v[:8])
assert f.read(4) == b'GGUF'
r('I'); r('Q'); n = r('Q')
for _ in range(n):
    k = s(); v = val(r('I'))
    print(k, '=', v if k == 'tokenizer.chat_template' else str(v)[:200])
