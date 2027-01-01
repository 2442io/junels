// Fertiges Interactive „Touren-Karte (GPX)“: GPX-Datei einlesen, Tour auf OpenStreetMap zeigen, Kilometer, Höhenmeter
// und Dauer berechnen, Start und Ziel in Google Maps öffnen. Touren bleiben gespeichert (vereinfacht, ohne Zeitstempel).

const gpxTourHtml = r'''<!doctype html><html lang="de"><head><meta charset="utf-8"><title>Touren-Karte</title>
<style>
:root{--bg:#f6f7f5;--card:#fff;--ink:#1f2a24;--muted:#6b7a72;--acc:#3f8f6b;--line:#e3e8e4}
@media (prefers-color-scheme:dark){:root{--bg:#22272b;--card:#2c3236;--ink:#eef2ef;--muted:#a3b0a9;--acc:#8fd0b0;--line:#3a4247}}
*{box-sizing:border-box}body{margin:0;font:15px/1.4 -apple-system,system-ui,Roboto,sans-serif;background:var(--bg);color:var(--ink);padding:14px}
h1{font-size:19px;margin:2px 0 10px}.row{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
button{border:0;border-radius:12px;padding:10px 14px;font:600 14px inherit;font-family:inherit;background:var(--acc);color:#fff;cursor:pointer}
button.ghost{background:var(--card);color:var(--ink);border:1px solid var(--line)}
.card{background:var(--card);border:1px solid var(--line);border-radius:14px;padding:12px;margin:10px 0}
.stats{display:grid;grid-template-columns:repeat(auto-fit,minmax(92px,1fr));gap:8px;margin:10px 0}
.stat{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:10px;text-align:center}
.stat b{display:block;font-size:19px}.stat span{font-size:12px;color:var(--muted)}
#map{height:340px;margin:10px 0}.muted{color:var(--muted);font-size:13px}
#prof{width:100%;height:90px}.list div{padding:8px 0;border-top:1px solid var(--line);cursor:pointer}.list div:first-child{border-top:0}
.drop{border:2px dashed var(--line);border-radius:14px;padding:18px;text-align:center;color:var(--muted)}
</style></head><body>
<h1>Touren-Karte</h1>
<div class="row"><button id="pick">GPX-Datei wählen</button><span class="muted" id="fname"></span></div>
<div id="empty" class="drop" style="margin-top:12px">Wähle eine GPX-Datei (z. B. aus Komoot, Garmin, Strava, Outdooractive) – oder zieh sie hierher.</div>
<div id="view" style="display:none">
  <div class="stats" id="stats"></div>
  <div id="map"></div>
  <div class="card"><div class="muted">Höhenprofil</div><svg id="prof" viewBox="0 0 320 90" preserveAspectRatio="none"></svg></div>
  <div class="row"><button class="ghost" id="gStart">Start in Google Maps</button><button class="ghost" id="gEnd">Ziel in Google Maps</button><button class="ghost" id="gRoute">Anfahrt zum Start</button></div>
  <p class="muted" id="note"></p>
</div>
<div class="card" id="saved" style="display:none"><b>Gespeicherte Touren</b><div class="list" id="list"></div></div>
<script>
let DATA = {tours: []}, CUR = null;
const $ = id => document.getElementById(id);
const fmt = (v, d) => v.toLocaleString('de-AT', {minimumFractionDigits: d, maximumFractionDigits: d});
const hav = (a, b) => { const R = 6371.0088, r = Math.PI / 180, dLa = (b[0] - a[0]) * r, dLo = (b[1] - a[1]) * r;
  const x = Math.sin(dLa / 2) ** 2 + Math.cos(a[0] * r) * Math.cos(b[0] * r) * Math.sin(dLo / 2) ** 2; return 2 * R * Math.asin(Math.sqrt(x)); };
const dur = h => { const m = Math.round(h * 60); return Math.floor(m / 60) + ':' + String(m % 60).padStart(2, '0') + ' h'; };

function parse(text) {
  const doc = new DOMParser().parseFromString(text, 'application/xml');
  if (doc.getElementsByTagName('parsererror').length) throw new Error('Die Datei ist kein gültiges GPX (XML).');
  const pick = n => Array.from(doc.getElementsByTagName('*')).filter(e => e.localName === n);
  let nodes = pick('trkpt'); if (!nodes.length) nodes = pick('rtept'); if (!nodes.length) nodes = pick('wpt');
  const pts = nodes.map(e => {
    const ch = n => Array.from(e.children).find(c => c.localName === n);
    const el = ch('ele'), tm = ch('time');
    return {la: +e.getAttribute('lat'), lo: +e.getAttribute('lon'), e: el ? parseFloat(el.textContent) : null, t: tm ? Date.parse(tm.textContent) : null};
  }).filter(p => isFinite(p.la) && isFinite(p.lo));
  if (pts.length < 2) throw new Error('In der Datei sind keine Trackpunkte.');
  const nm = pick('name')[0];
  return {name: nm ? nm.textContent.trim() : '', pts};
}

function analyse(pts) {
  let km = 0, up = 0, down = 0, last = null, hi = -1e9, lo = 1e9;
  const prof = [];
  for (let i = 0; i < pts.length; i++) {
    if (i) km += hav([pts[i - 1].la, pts[i - 1].lo], [pts[i].la, pts[i].lo]);
    const e = pts[i].e;
    if (e != null && isFinite(e)) {
      hi = Math.max(hi, e); lo = Math.min(lo, e);
      // GPS-Rauschen filtern: erst ab 3 m Änderung zählen
      if (last == null) last = e; else if (Math.abs(e - last) >= 3) { if (e > last) up += e - last; else down += last - e; last = e; }
      prof.push([km, e]);
    }
  }
  const t0 = pts.find(p => p.t), t1 = [...pts].reverse().find(p => p.t);
  const rec = t0 && t1 && t1.t > t0.t ? (t1.t - t0.t) / 3600000 : null;
  // Gehzeit nach DIN 33466: 4 km/h, 300 Hm/h bergauf, 500 Hm/h bergab
  const a = km / 4, b = up / 300 + down / 500, walk = Math.max(a, b) + Math.min(a, b) / 2;
  return {km, up, down, rec, walk, hi: hi > -1e9 ? hi : null, lo: lo < 1e9 ? lo : null, prof};
}

function simplify(pts, max) {
  if (pts.length <= max) return pts;
  const step = (pts.length - 1) / (max - 1), out = [];
  for (let i = 0; i < max; i++) out.push(pts[Math.round(i * step)]);
  return out;
}

function show(t) {
  CUR = t;
  $('empty').style.display = 'none'; $('view').style.display = '';
  $('fname').textContent = t.name;
  const s = [[fmt(t.km, 1) + ' km', 'Strecke'], [fmt(t.up, 0) + ' m', 'bergauf'], [fmt(t.down, 0) + ' m', 'bergab'],
    [t.rec ? dur(t.rec) : dur(t.walk), t.rec ? 'Dauer (aufgezeichnet)' : 'Gehzeit (geschätzt)']];
  if (t.rec) s.push([dur(t.walk), 'Gehzeit (DIN 33466)']);
  if (t.hi != null) s.push([fmt(t.hi, 0) + ' m', 'höchster Punkt']);
  $('stats').innerHTML = s.map(x => '<div class="stat"><b>' + x[0] + '</b><span>' + x[1] + '</span></div>').join('');
  const line = t.track.map(p => [p[0], p[1]]), a = line[0], b = line[line.length - 1];
  Junels.map($('map'), {lines: [line], markers: [{lat: a[0], lon: a[1], label: 'Start', color: '#2e9d5b'}, {lat: b[0], lon: b[1], label: 'Ziel', color: '#d64545'}]});
  // Höhenprofil
  const pr = t.prof || [];
  if (pr.length > 1) {
    const mx = pr[pr.length - 1][0] || 1, hs = pr.map(p => p[1]), mn = Math.min(...hs), rg = (Math.max(...hs) - mn) || 1;
    const pl = pr.map(p => (p[0] / mx * 320).toFixed(1) + ',' + (86 - (p[1] - mn) / rg * 80).toFixed(1)).join(' ');
    $('prof').innerHTML = '<polygon fill="var(--acc)" fill-opacity=".18" points="0,90 ' + pl + ' 320,90"/><polyline fill="none" stroke="var(--acc)" stroke-width="2" points="' + pl + '"/>';
  } else $('prof').innerHTML = '<text x="8" y="50" font-size="12" fill="var(--muted)">Keine Höhendaten in der Datei</text>';
  $('note').textContent = t.rec ? '' : 'Die Datei hat keine Zeitstempel – die Dauer ist nach DIN 33466 geschätzt.';
  const g = p => 'https://www.google.com/maps/search/?api=1&query=' + p[0].toFixed(6) + ',' + p[1].toFixed(6);
  $('gStart').onclick = () => Junels.open(g(a));
  $('gEnd').onclick = () => Junels.open(g(b));
  $('gRoute').onclick = () => Junels.open('https://www.google.com/maps/dir/?api=1&destination=' + a[0].toFixed(6) + ',' + a[1].toFixed(6));
}

function list() {
  $('saved').style.display = DATA.tours.length ? '' : 'none';
  $('list').innerHTML = DATA.tours.map((t, i) => '<div data-i="' + i + '"><b>' + (t.name || 'Tour').replace(/[<&]/g, '') + '</b> · '
    + fmt(t.km, 1) + ' km · ' + fmt(t.up, 0) + ' Hm' + (t.date ? ' <span class="muted">· ' + t.date + '</span>' : '') + '</div>').join('');
  Array.from($('list').children).forEach(d => d.onclick = () => show(DATA.tours[+d.dataset.i]));
}

function load(name, text) {
  try {
    const g = parse(text), r = analyse(g.pts);
    const t = Object.assign({}, r, {name: g.name || name.replace(/\.[^.]+$/, ''), date: new Date().toLocaleDateString('de-AT'),
      track: simplify(g.pts, 400).map(p => [+p.la.toFixed(5), +p.lo.toFixed(5)]), prof: simplify(r.prof, 160).map(p => [+p[0].toFixed(3), Math.round(p[1])])});
    show(t);
    DATA.tours = [t].concat(DATA.tours.filter(x => x.name !== t.name)).slice(0, 25);
    Junels.save(DATA); list();
  } catch (e) { $('empty').style.display = ''; $('empty').textContent = e.message; }
}

$('pick').onclick = async () => { const f = await Junels.pickFile(['gpx']); if (f && f.text) load(f.name || 'Tour', f.text); };
document.addEventListener('dragover', e => e.preventDefault());
document.addEventListener('drop', e => { e.preventDefault(); const f = e.dataTransfer.files[0]; if (!f) return;
  const r = new FileReader(); r.onload = () => load(f.name, String(r.result)); r.readAsText(f); });
Junels.load().then(d => { if (d && Array.isArray(d.tours)) DATA = d; list(); if (DATA.tours.length) show(DATA.tours[0]); }).catch(() => {});
</script></body></html>''';
