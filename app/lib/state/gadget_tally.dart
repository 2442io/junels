// Mitgeliefertes Interactive „Strichliste“: Striche wie mit Kreide auf der Tafel – 4 senkrecht, der 5. quer durch.
// Ab dem 3. Fünferblock wandern je zwei volle Blöcke als Zähler nach oben neben das Thema.
// Daten: {thema, striche} – passt auch zu Strichlisten, die der Interactive-Bauer früher gebaut hat.

const tallyGadgetHtml = r'''<!doctype html>
<html lang="de"><head><meta charset="utf-8"><title>Strichliste</title>
<style>
.top{align-items:center}
.theme{flex:1;min-width:0}
.theme input{border:0;background:transparent;padding:0;min-height:0;font-size:26px;line-height:1.15;font-weight:800;letter-spacing:-.02em;color:var(--ink);box-shadow:none}
.theme input::placeholder{color:var(--muted);opacity:.7}
.count{font-size:22px;padding:8px 14px;font-variant-numeric:tabular-nums}
.board{position:relative;border-radius:22px;padding:22px 18px 16px;min-height:230px;cursor:pointer;user-select:none;-webkit-user-select:none;
  background:radial-gradient(120% 90% at 20% 0%,#3d4b45 0%,#2c3833 55%,#25302b 100%);
  box-shadow:inset 0 0 0 7px #6b4f36,inset 0 0 0 9px #4e3826,inset 0 2px 30px rgba(0,0,0,.45),var(--sh)}
.board::after{content:"";position:absolute;left:28px;right:28px;bottom:13px;height:7px;border-radius:4px;background:#5a4330;opacity:.9}
.groups{display:flex;flex-wrap:wrap;gap:6px 18px;align-items:center;justify-content:center;min-height:170px;padding-bottom:16px}
.groups svg{width:96px;height:84px;overflow:visible}
.chalk{stroke:rgba(244,244,236,.9);stroke-width:6.5;stroke-linecap:round;fill:none;filter:url(#rough)}
.chalk.new{stroke-dasharray:120;stroke-dashoffset:120;animation:draw .28s ease-out forwards}
@keyframes draw{to{stroke-dashoffset:0}}
.hint{position:absolute;inset:0;display:grid;place-items:center;color:rgba(244,244,236,.55);font-size:15px;pointer-events:none;text-align:center;padding:30px}
.dust{position:absolute;right:22px;top:16px;color:rgba(244,244,236,.6);font-size:13px;font-weight:600;font-variant-numeric:tabular-nums}
.actions button.big{font-size:24px;font-weight:800}
</style></head>
<body>
<svg width="0" height="0" style="position:absolute" aria-hidden="true"><filter id="rough" x="-10%" y="-10%" width="120%" height="120%">
<feTurbulence type="fractalNoise" baseFrequency="1.6" numOctaves="2" seed="4" result="n"/>
<feDisplacementMap in="SourceGraphic" in2="n" scale="3.4" xChannelSelector="R" yChannelSelector="G"/></filter></svg>

<header class="top">
  <div class="theme"><input id="thema" placeholder="Thema …" maxlength="60" aria-label="Thema"><div class="sub" id="sub">Tippe auf die Tafel für einen Strich</div></div>
  <span class="badge count" id="count" hidden></span>
</header>

<div class="board" id="board" role="button" aria-label="Strich hinzufügen">
  <div class="dust" id="total"></div>
  <div class="groups" id="groups"></div>
  <div class="hint" id="hint">Noch keine Striche.<br>Tippen = ein Strich</div>
</div>

<div class="actions">
  <button class="ghost" id="minus" aria-label="Letzten Strich wegwischen">↶ Wegwischen</button>
  <button class="big" id="plus">+1</button>
</div>
<div class="row" style="margin-top:6px"><button class="danger" id="reset">Tafel löschen</button></div>

<script>
(function () {
  let st = { thema: '', striche: 0 }, fresh = -1;
  const $ = id => document.getElementById(id);
  // kleine, immer gleiche Unregelmäßigkeit je Strich – wie von Hand
  const j = (i, k) => { const x = Math.sin(i * 12.9898 + k * 78.233) * 43758.5453; return (x - Math.floor(x)) - .5; };
  const collapsed = n => n > 10 ? 10 * Math.floor((n - 1) / 10) : 0;

  function group(start, count) {
    let s = '';
    for (let k = 0; k < Math.min(count, 4); k++) {
      const i = start + k, x = 16 + k * 19 + j(i, 1) * 4, tilt = 3 + j(i, 2) * 6;
      s += '<path class="chalk' + (i === fresh ? ' new' : '') + '" d="M' + (x + tilt).toFixed(1) + ' ' + (7 + j(i, 3) * 6).toFixed(1)
        + ' Q' + (x + j(i, 4) * 9).toFixed(1) + ' ' + (42 + j(i, 7) * 6).toFixed(1) + ' ' + (x - tilt * .6 + j(i, 5) * 3).toFixed(1) + ' ' + (77 + j(i, 6) * 5).toFixed(1) + '"/>';
    }
    if (count >= 5) {
      const i = start + 4;
      s += '<path class="chalk' + (i === fresh ? ' new' : '') + '" d="M' + (2 + j(i, 1) * 4).toFixed(1) + ' ' + (66 + j(i, 2) * 6).toFixed(1)
        + ' Q48 ' + (40 + j(i, 3) * 8).toFixed(1) + ' ' + (92 + j(i, 4) * 4).toFixed(1) + ' ' + (16 + j(i, 5) * 6).toFixed(1) + '"/>';
    }
    return '<svg viewBox="0 0 96 84">' + s + '</svg>';
  }

  function render() {
    const n = st.striche, c = collapsed(n), shown = n - c;
    let h = '';
    for (let g = 0; g * 5 < shown; g++) h += group(c + g * 5, Math.min(5, shown - g * 5));
    $('groups').innerHTML = h;
    $('hint').style.display = n ? 'none' : '';
    $('count').hidden = c === 0;
    $('count').textContent = c;
    $('total').textContent = n ? 'Gesamt ' + n : '';
    $('sub').textContent = c ? c + ' oben gezählt · ' + shown + ' auf der Tafel' : (n ? n + (n === 1 ? ' Strich' : ' Striche') : 'Tippe auf die Tafel für einen Strich');
    $('minus').disabled = n === 0;
  }

  const save = () => { try { Junels.save(st); } catch (e) {} };
  function add() {
    fresh = st.striche; st.striche++; save(); render(); Junels.tap();
    if (collapsed(st.striche) !== collapsed(st.striche - 1)) { $('count').classList.remove('pop'); void $('count').offsetWidth; $('count').classList.add('pop'); Junels.toast('Zwei Blöcke nach oben gezählt'); }
  }

  $('board').addEventListener('click', add);
  $('plus').addEventListener('click', add);
  $('minus').addEventListener('click', () => { if (st.striche > 0) { fresh = -1; st.striche--; save(); render(); } });
  $('reset').addEventListener('click', async () => {
    if (!st.striche) return;
    if (await Junels.confirm('Tafel löschen? Alle ' + st.striche + ' Striche sind dann weg.')) { st.striche = 0; fresh = -1; save(); render(); }
  });
  $('thema').addEventListener('input', e => { st.thema = e.target.value; save(); });

  (async () => {
    try {
      const d = await Junels.load();
      if (d && typeof d === 'object') { st.thema = String(d.thema || ''); st.striche = Math.max(0, Number(d.striche) || 0); }
    } catch (e) {}
    $('thema').value = st.thema;
    render();
  })();
})();
</script>
</body></html>''';
