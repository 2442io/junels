/* Versionsverwaltung – Oberfläche (ohne Abhängigkeiten) */
(function () {
  'use strict';
  const root = document.getElementById('app');
  if (!root) return;
  const B = JSON.parse(root.dataset.boot);
  const APP = B.app || { name: 'blastified', domain: 'blastified.ai', zip: 'brand2social-v50.zip', maintenance: 'Wir machen gerade ein Update. Deine Kampagnen und Daten sind sicher.', paths: ['/_q/', '/_t/'] };
  let S = null;              // Zustand vom Server
  let R = null;              // Update-Liste von GitHub (ab 1.5.0): {web, weiche, local} oder {error}
  let busy = false;
  const openMt = new Set();   // offene Wartungs-Bereiche über Neuladen hinweg merken

  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const CH = Object.keys(B.channels);
  const LABEL = { prod: 'Prod', q: 'Q', t: 'T' };
  const when = iso => { if (!iso) return ''; const d = new Date(iso); return d.toLocaleDateString('de-AT', { day: '2-digit', month: '2-digit', year: '2-digit' }) + ' ' + d.toLocaleTimeString('de-AT', { hour: '2-digit', minute: '2-digit' }); };
  const ago = iso => {
    if (!iso) return '';
    const s = (Date.now() - new Date(iso)) / 1000;
    if (s < 90) return 'gerade eben'; if (s < 3600) return `vor ${Math.round(s / 60)} Min.`;
    if (s < 86400) return `vor ${Math.round(s / 3600)} Std.`; return `vor ${Math.round(s / 86400)} Tagen`;
  };
  const vnum = v => +String(v || '').replace(/\D/g, '') || 0;

  async function api(action, body, isForm) {
    const r = await fetch(`${B.base}/api/${action}`, {
      method: 'POST', credentials: 'same-origin',
      headers: Object.assign({ 'X-CSRF': B.csrf }, isForm ? {} : { 'Content-Type': 'application/json' }),
      body: isForm ? body : JSON.stringify(body || {}),
    });
    let d = {};
    try { d = await r.json(); } catch (e) { d = { ok: false, error: `Antwort ${r.status}` }; }
    if (!d.ok) throw Object.assign(new Error(d.error || 'Fehler'), { data: d });
    return d;
  }

  function toast(msg, kind = 'ok') {
    let box = document.getElementById('toasts');
    if (!box) { box = document.createElement('div'); box.id = 'toasts'; box.setAttribute('aria-live', 'polite'); document.body.appendChild(box); }
    const t = document.createElement('div');
    t.className = 'toast ' + kind; t.setAttribute('role', 'status'); t.textContent = msg;
    box.appendChild(t);
    setTimeout(() => t.classList.add('out'), 5200); setTimeout(() => t.remove(), 5600);
  }

  async function load() {
    try { S = await api('state'); render(); } catch (e) { root.innerHTML = `<p class="err">${esc(e.message)}</p>`; return; }
    if (S.updates) loadRemote();
  }

  // ─────────────────────────────────────────── Von GitHub holen (ab 1.5.0)
  async function loadRemote() {
    try { R = (await api('remote')).remote; } catch (e) { R = { error: e.message }; }
    const box = document.getElementById('remote');
    if (box) box.innerHTML = remoteHtml();
  }
  const mb = n => n ? ` · ${(n / 1048576).toFixed(1)} MB` : '';
  function remoteHtml() {
    if (!R) return '<p class="hint"><span class="spin"></span> Suche nach Updates…</p>';
    if (R.error) return `<p class="err">${esc(R.error)}</p><button class="btn sm" data-remote="1">Nochmal suchen</button>`;
    const w = R.web, g = R.weiche, bk = (S.weiche_backups || [])[0];
    const webRow = !w ? '' : w.have
      ? `<div class="rrow"><div><b>App ${esc(w.version)}</b><small>neueste auf GitHub – ist schon da ✓</small></div></div>`
      : `<div class="rrow"><div><b>App ${esc(w.version)}</b><small>${w.newer ? 'neu auf GitHub' : 'auf GitHub (nicht neuer als die neueste hier)'}${mb(w.size)}</small></div>
          <label class="chk"><input type="checkbox" id="pull-t" checked> danach auf T</label>
          <button class="btn ${w.newer ? 'primary' : ''} sm" data-pull="1">Holen</button></div>`;
    const weicheRow = !g ? '' : `<div class="rrow"><div><b>Weiche ${esc(S.weiche)}</b><small>${g.newer ? `Version ${esc(g.version)} verfügbar${mb(g.size)} – mit Sicherung und Selbsttest` : 'aktuell ✓'}</small></div>
          ${g.newer ? `<button class="btn sm" data-wupdate="${esc(g.version)}">Weiche aktualisieren</button>` : ''}
          ${bk ? `<button class="btn sm ghost" data-wrestore="1" title="Sicherung ${esc(bk.dir)}">Zurück auf ${esc(bk.version)}</button>` : ''}</div>`;
    return webRow + weicheRow + `<p class="hint">Quelle: GitHub-Release „aktuell“, jede Datei mit Prüfsumme${R.built ? ' · gebaut ' + esc(when(R.built)) : ''}.</p><div id="pull-out" aria-live="polite"></div>`;
  }

  // ─────────────────────────────────────────── Darstellung
  function render() {
    const vers = S.versions;
    const opts = sel => vers.map(v => `<option value="${esc(v.name)}"${v.name === sel ? ' selected' : ''}>${esc(v.name)}${v.full ? ' · ' + esc(v.full) : ''}</option>`).join('');
    const chCard = ch => {
      const c = S.channels[ch];
      const warn = [];
      if (!c.env) warn.push(`Keine Konfiguration <code>env/${ch}.env</code>`);
      if (!c.sso) warn.push('SSO für diese Domain noch nicht gekoppelt');
      const m = c.maintenance || {};
      const localDT = iso => { if (!iso) return ''; const d = new Date(iso); const p = n => String(n).padStart(2, '0'); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}`; };
      const mt = `<details class="mt${m.on ? ' is-on' : ''}" data-mt="${ch}"${openMt.has(ch) ? ' open' : ''}>
          <summary>${m.on ? `<span class="tag tag-maint">Wartung aktiv</span> seit ${esc(ago(m.since))}${m.until ? ' · bis ' + esc(when(m.until)) : ''}` : 'Wartungsmodus'}</summary>
          <form class="mt-form" data-mtform="${ch}">
            <label>Hinweis für Besucher<textarea name="message" rows="2" maxlength="600" placeholder="Standard: ${esc(APP.maintenance)}">${esc(m.message)}</textarea></label>
            <label>Voraussichtlich zurück<input type="datetime-local" name="until" value="${esc(localDT(m.until))}"></label>
            <label class="chk"><input type="checkbox" name="auto_end" ${m.auto_end ? 'checked' : ''}> zu dieser Zeit automatisch beenden</label>
            <label class="chk"><input type="checkbox" name="pause_cron" ${m.pause_cron !== false ? 'checked' : ''}> Automationen (Cron) pausieren</label>
            <div class="mt-acts">
              ${m.on ? `<button class="btn sm" type="submit" name="act" value="save">Speichern</button><button class="btn sm primary" type="submit" name="act" value="off">Wartung beenden</button>`
                : `<button class="btn sm primary" type="submit" name="act" value="on">Wartung starten</button>`}
              <a class="btn sm ghost" href="${esc(B.base)}/maintenance-preview?ch=${ch}" target="_blank" rel="noopener">Wartungsseite ansehen</a>
            </div>
            ${m.on && m.link ? `<div class="mt-link"><span class="hint">Tester-Link (sieht die Seite trotz Wartung, 12 Std.):</span>
              <div class="mt-copy"><input readonly value="${esc(m.link)}" aria-label="Tester-Link"><button class="btn sm" type="button" data-copy="${esc(m.link)}">Kopieren</button><button class="btn sm ghost" type="submit" name="act" value="newlink">Neuer Link</button></div></div>` : ''}
            ${m.expired ? '<p class="hint">Automatisch beendet (Endzeit erreicht).</p>' : ''}
          </form>
        </details>`;
      return `<article class="ch ch-${ch}${m.on ? ' is-maint' : ''}" aria-labelledby="ch-${ch}-h">
        <header><h3 id="ch-${ch}-h">${esc(LABEL[ch])}</h3><span class="ch-sub">${esc({ prod: 'Live', q: 'Abnahme', t: 'Test' }[ch])}</span>${m.on ? '<span class="tag tag-maint">Wartung</span>' : ''}</header>
        <p class="ch-ver">${c.version ? esc(c.version) : '<span class="muted">keine</span>'}</p>
        <p class="ch-meta">${c.since ? 'seit ' + esc(ago(c.since)) : '&nbsp;'}${c.hosts.length ? ' · ' + c.hosts.map(esc).join(', ') : ''}</p>
        <p class="ch-link"><a href="${esc(c.url)}" target="_blank" rel="noopener">${esc(c.url.replace(/^https?:\/\//, ''))}</a></p>
        ${warn.length ? `<ul class="ch-warn">${warn.map(w => `<li>${w}</li>`).join('')}</ul>` : ''}
        <div class="ch-set">
          <label class="sr-only" for="sel-${ch}">Version für ${esc(LABEL[ch])}</label>
          <select id="sel-${ch}" data-sel="${ch}">${opts(c.version)}</select>
          <button class="btn sm" data-check="${ch}">Prüfen</button>
          <button class="btn sm primary" data-assign="${ch}">Aktivieren</button>
        </div>
        ${c.version ? (() => { const lv = ((S.versions.find(x => x.name === c.version) || {}).abnahme || {})['live_' + ch];
          return `<div class="ab-row">${lv && lv.version === c.version ? abBadge(lv.status, 'Live') + `<small>${esc(ago(lv.t))}</small>` : '<small class="muted">Noch kein Live-Test</small>'}
            <button class="btn sm ghost" data-live="${ch}" title="Startseite, Sicherheits-Header, interne Dateien, Health und App-Proben über HTTP prüfen">Live-Test</button></div>`; })() : ''}
        ${c.previous ? `<button class="btn sm ghost" data-rollback="${ch}">Zurück auf ${esc(c.previous)}</button>` : ''}
        <div class="ch-out" id="out-${ch}" aria-live="polite"></div>
        ${c.access ? `<div class="acc${c.access.public ? ' is-public' : ''}">
          <p><b>${c.access.public ? 'Öffentlich erreichbar' : 'Geschützt'}</b> · ${c.access.public ? 'Suchmaschinen bleiben ausgesperrt' : 'nur Admins und mit Zugangs-Link'}</p>
          <div class="mt-copy"><input readonly value="${esc(c.access.link)}" aria-label="Zugangs-Link ${esc(LABEL[ch])}"><button class="btn sm" type="button" data-copy="${esc(c.access.link)}">Kopieren</button><button class="btn sm ghost" type="button" data-acclink="${ch}">Neuer Link</button></div>
          <button class="btn sm ghost" type="button" data-accpub="${ch}" data-on="${c.access.public ? 0 : 1}">${c.access.public ? 'Wieder schützen' : 'Öffentlich machen'}</button>
        </div>` : ''}
        ${mt}
      </article>`;
    };
    const arrow = (from, to) => {
      const v = S.channels[from].version, same = v === S.channels[to].version;
      return `<div class="promote"><button class="btn sm" data-promote="${from}>${to}" ${!v || same ? 'disabled' : ''} title="${same ? 'Gleiche Version' : 'Version von ' + LABEL[from] + ' übernehmen'}">
        ${esc(LABEL[from])} → ${esc(LABEL[to])}${v && !same ? `<span>${esc(v)}</span>` : ''}</button></div>`;
    };
    const prot = new Set(S.protected);
    const onCh = v => CH.filter(ch => S.channels[ch].version === v);
    const verRow = v => {
      const tags = onCh(v.name).map(ch => `<span class="tag tag-${ch}">${esc(LABEL[ch])}</span>`).join('');
      return `<tr>
        <th scope="row"><span class="vname">${esc(v.name)}</span> ${tags}<span class="vfull">${esc(v.full)}</span></th>
        <td>${v.mtime ? esc(when(new Date(v.mtime * 1000).toISOString())) : ''}</td>
        <td>${v.migrations || (v.health ? 0 : '–')}</td>
        <td class="ab">${abCell(v)}</td>
        <td class="notes">${v.notes ? `<details><summary>Änderungen</summary><div>${esc(v.notes).replace(/\n/g, '<br>')}</div></details>` : '<span class="muted">–</span>'}</td>
        <td class="acts">
          <select data-pvch="${esc(v.name)}" aria-label="Vorschau-Kanal für ${esc(v.name)}">${CH.map(ch => `<option value="${ch}">${esc(LABEL[ch])}</option>`).join('')}</select>
          <button class="btn sm" data-preview="${esc(v.name)}">Vorschau</button>
          <button class="btn sm ghost danger" data-del="${esc(v.name)}" ${prot.has(v.name) ? 'disabled title="Aktiv oder Rückfall-Ziel"' : ''}>Löschen</button>
        </td></tr>`;
    };
    const hist = S.history.filter(h => h.action !== 'preview').slice(0, 25).map(h => {
      const what = {
        assign: `${esc(LABEL[h.channel] || h.channel)}: ${esc(h.from || '–')} → <b>${esc(h.to)}</b>`,
        promote: `${esc(LABEL[h.channel] || h.channel)}: ${esc(h.from || '–')} → <b>${esc(h.to)}</b> (befördert)`,
        rollback: `${esc(LABEL[h.channel] || h.channel)}: zurück auf <b>${esc(h.to)}</b>`,
        upload: `<b>${esc(h.to)}</b> hochgeladen`, live_failed: `${esc(LABEL[h.channel] || '')}: Live-Test ${esc(h.to)} rot`, delete: `${esc(h.to)} gelöscht`, check_failed: `${esc(LABEL[h.channel] || '')}: Prüfung ${esc(h.to)} fehlgeschlagen`,
        pull: `<b>${esc(h.to)}</b> von GitHub geholt`, weiche_update: `Weiche ${esc(h.from || '')} → <b>${esc(h.to)}</b>`, weiche_failed: `Weiche ${esc(h.to)}: Update fehlgeschlagen`, weiche_restore: `Weiche zurück auf <b>${esc(h.to)}</b>`,
        hosts: 'Domains geändert', settings: 'Zugang geändert',
        access: `${esc(LABEL[h.channel] || '')}: Zugang geändert`,
        maintenance_on: `${esc(LABEL[h.channel] || '')}: Wartungsmodus gestartet`, maintenance_off: `${esc(LABEL[h.channel] || '')}: Wartungsmodus beendet`, setup: 'Eingerichtet', emergency_login: 'Notzugang benutzt', emergency_failed: 'Notzugang: falscher Versuch',
      }[h.action] || esc(h.action);
      return `<li class="h-${esc(h.action)}"><time datetime="${esc(h.t)}">${esc(when(h.t))}</time><span>${what}${h.note ? `<small>${esc(h.note)}</small>` : ''}</span><em>${esc(h.user || '')}</em></li>`;
    }).join('');
    const hostRows = Object.entries(S.hosts).concat([['', 'prod']]).map(([h, ch], i) => `<div class="hrow">
        <input data-host="${i}" value="${esc(h)}" placeholder="z. B. q.${esc(APP.domain)}" aria-label="Domain">
        <select data-hostch="${i}" aria-label="Kanal">${CH.map(c => `<option value="${c}"${c === ch ? ' selected' : ''}>${esc(LABEL[c])}</option>`).join('')}</select></div>`).join('');

    root.innerHTML = `
      <header class="top">
        <div><p class="eyebrow">${esc(APP.name)}</p><h1>Versionen</h1></div>
        <div class="me">${B.me.via === 'emergency' ? '<span class="tag tag-warn">Notzugang · 30 Min.</span>' : esc(B.me.email || B.me.name)}${B.me.mfa ? '' : ' <span class="tag" title="Anmeldung ohne zweiten Faktor">ohne 2FA</span>'}
          <a href="${esc(B.dir)}/admin">Admin</a><a href="${esc(B.base)}/logout">Abmelden</a></div>
      </header>

      ${S.app_source && S.app_source.startsWith('erkannt') ? `<p class="err" style="margin:0 0 1rem">App-Profil: ${esc(S.app_source)}. Bitte die Profil-Datei als <code>data/app.php</code> ablegen (bleibt beim Ersetzen von <code>weiche/</code> erhalten).</p>` : ''}
      <section aria-labelledby="h-ch" class="block">
        <h2 id="h-ch">Kanäle</h2>
        <div class="chans">${chCard('t')}${arrow('t', 'q')}${chCard('q')}${arrow('q', 'prod')}${chCard('prod')}</div>
      </section>

      ${S.updates ? `<section aria-labelledby="h-gh" class="block">
        <h2 id="h-gh">Updates von GitHub</h2>
        <div id="remote" class="remote">${remoteHtml()}</div>
      </section>` : ''}

      <section aria-labelledby="h-up" class="block">
        <h2 id="h-up">Neue Version hochladen</h2>
        <form id="up" class="up">
          <label class="drop"><input type="file" name="zip" accept=".zip,application/zip" required><span>ZIP wählen oder hierher ziehen</span><small>wie geliefert, z. B. ${esc(APP.zip)} · max. ${Math.round(B.maxUpload / 1048576)} MB</small></label>
          <div class="up-opts">
            <label>SHA-256 (optional)<input name="sha256" placeholder="Prüfsumme, falls mitgeliefert" autocomplete="off"></label>
            <label class="chk"><input type="checkbox" name="to_t" value="1" checked> danach direkt auf T aktivieren</label>
            <button class="btn primary" type="submit">Hochladen</button>
          </div>
          <div id="up-out" aria-live="polite"></div>
        </form>
      </section>

      <section aria-labelledby="h-v" class="block">
        <h2 id="h-v">Vorhandene Versionen <span class="count">${vers.length}</span></h2>
        <div class="tbl"><table><thead><tr><th scope="col">Version</th><th scope="col">Hochgeladen</th><th scope="col">Migrationen</th><th scope="col">Abnahme</th><th scope="col">Neu</th><th scope="col"><span class="sr-only">Aktionen</span></th></tr></thead>
        <tbody>${vers.map(verRow).join('') || '<tr><td colspan="6" class="muted">Noch keine Versionen in versions/.</td></tr>'}</tbody></table></div>
      </section>

      <div class="cols">
        <section aria-labelledby="h-h" class="block">
          <h2 id="h-h">Verlauf</h2>
          <ol class="hist">${hist || '<li class="muted">Noch nichts passiert.</li>'}</ol>
        </section>
        <section aria-labelledby="h-d" class="block">
          <h2 id="h-d">Domains</h2>
          <p class="hint">Welche Domain zeigt welchen Kanal? Alle Domains zeigen beim Hoster auf denselben Ordner.</p>
          <form id="hosts">${hostRows}
            <label class="row">Unbekannte Domains → <select name="default">${CH.map(c => `<option value="${c}"${c === S.default ? ' selected' : ''}>${esc(LABEL[c])}</option>`).join('')}</select></label>
            <label class="chk"><input type="checkbox" name="paths" ${S.paths ? 'checked' : ''}> Kanäle zusätzlich über Pfad erreichbar (<code>${esc(APP.paths[0])}</code>, <code>${esc(APP.paths[1])}</code>)</label>
            <button class="btn sm" type="submit">Domains speichern</button>
          </form>
          <h2 class="mt">Zugang</h2>
          <form id="acc">
            <label>Admins (E-Mail, mit Komma)<input name="admins" value="${esc(S.settings.admins.join(', '))}"></label>
            <p class="hint">Konten mit der SSO-Rolle „admin“ dürfen immer.</p>
            <label class="chk"><input type="checkbox" name="require_mfa" ${S.settings.require_mfa ? 'checked' : ''}> Umschalten, Hochladen und Löschen nur mit zweitem Faktor</label>
            <button class="btn sm" type="submit">Zugang speichern</button>
          </form>
          <p class="foot">Weiche ${esc(S.weiche)}</p>
        </section>
      </div>`;
  }

  // ─────────────────────────────────────────── Abnahme (ab 1.4.0)
  const AB_TXT = { ok: '✓', warn: '!', fail: '✕' };
  const abBadge = (st, label) => `<span class="ab-b ab-${esc(st || 'none')}" title="${esc(label)}: ${esc({ ok: 'grün', warn: 'gelb – ansehen', fail: 'rot – blockiert Q/Prod' }[st] || 'noch nicht geprüft')}">${esc(label)} ${AB_TXT[st] || '–'}</span>`;
  function abCell(v) {
    const a = v.abnahme || {};
    const live = CH.filter(ch => a['live_' + ch] && a['live_' + ch].version === v.name).map(ch => abBadge(a['live_' + ch].status, LABEL[ch]));
    const parts = [a.static ? abHtml(a.static, 'Statisch') : ''].concat(CH.filter(ch => a['live_' + ch]).map(ch => abHtml(a['live_' + ch], 'Live ' + LABEL[ch])));
    return `<div class="ab-cell">${abBadge(a.static && a.static.status, 'Code')}${live.join('')}
      <button class="btn sm ghost" data-audit="${esc(v.name)}" title="Code der Version erneut prüfen">Prüfen</button></div>
      ${parts.join('') ? `<details class="ab-det"><summary>Details</summary>${parts.join('')}</details>` : ''}`;
  }
  function abHtml(r, title) {
    if (!r) return '';
    const order = { fail: 0, warn: 1, info: 2, ok: 3 };
    const items = (r.items || []).slice().sort((a, b) => order[a.level] - order[b.level]);
    return `<div class="abn ab-${esc(r.status)}"><p><b>${esc(title)}: ${esc({ ok: '✓ grün', warn: '! gelb', fail: '✕ rot' }[r.status] || r.status)}</b> · ${esc(when(r.t))}${r.compared_to ? ' · verglichen mit ' + esc(r.compared_to) : ''}${r.url ? ' · ' + esc(r.url.replace(/^https?:\/\//, '')) : ''}${r.ms ? ' · ' + (r.ms / 1000).toFixed(1) + ' s' : ''}</p>
      <ul>${items.map(i => `<li class="l-${esc(i.level)}"><b>${esc(i.test)}</b> ${esc(i.msg)}</li>`).join('')}</ul></div>`;
  }

  function healthHtml(h, verb) {
    if (!h) return '';
    const e = (h.errors || []).map(x => `<li class="bad">${esc(x)}</li>`).join('');
    const w = (h.warnings || []).map(x => `<li class="warn">${esc(x)}</li>`).join('');
    const s = h.schema || {};
    return `<div class="health ${h.ok ? 'ok' : 'fail'}"><p><b>${h.ok ? '✓ ' + verb : '✕ Nicht bereit'}</b> · ${esc(h.version || '')}${s.applied ? ' · Schema ' + esc(s.applied) : ''}${h.php ? ' · PHP ' + esc(h.php) : ''}</p>${e || w ? `<ul>${e}${w}</ul>` : ''}</div>`;
  }

  async function run(btn, fn) {
    if (busy) return;
    busy = true; const old = btn.innerHTML; btn.disabled = true; btn.innerHTML = '<span class="spin"></span>';
    try { await fn(); } catch (e) { toast(e.message, 'bad'); if (e.data && e.data.health) return e.data; }
    finally { busy = false; btn.disabled = false; btn.innerHTML = old; }
  }

  // ─────────────────────────────────────────── Aktionen
  root.addEventListener('click', e => {
    const b = e.target.closest('button');
    if (!b) return;
    const sel = ch => root.querySelector(`[data-sel="${ch}"]`).value;
    if (b.dataset.remote) { R = null; document.getElementById('remote').innerHTML = remoteHtml(); loadRemote(); return; }
    if (b.dataset.pull) {
      const toT = (document.getElementById('pull-t') || {}).checked;
      run(b, async () => {
        const r = await api('pull', { to_t: !!toT });
        toast(`${r.version} von GitHub geholt (${r.files} Dateien).`);
        await load();
        const out = document.getElementById('up-out');
        if (out) out.innerHTML = `<p class="hint">${esc(r.version)} · SHA-256 <code>${esc(r.sha256)}</code></p>` + (r.audit ? abHtml(r.audit, 'Code-Prüfung ' + r.version) : '') + (r.assign ? (r.assign.switched ? healthHtml(r.assign.health, `Auf T aktiv`) + (r.assign.live ? abHtml(r.assign.live, 'Live-Test T') : '') : `<p class="err">Nicht auf T aktiviert: ${esc(r.assign.error || 'Prüfung fehlgeschlagen')}</p>${healthHtml(r.assign.health, '')}`) : '');
      });
      return;
    }
    if (b.dataset.wupdate) {
      if (!confirm(`Weiche auf ${b.dataset.wupdate} aktualisieren?\n\nDie jetzige Weiche wird gesichert. Besteht die neue den Selbsttest nicht, springt sie sofort zurück.`)) return;
      run(b, async () => {
        const r = await api('weiche_update');
        toast(`Weiche ${r.weiche} aktiv.` + (r.selftest && r.selftest.ok === null ? ' Selbsttest nicht möglich – bitte Seite prüfen.' : ''));
        setTimeout(() => location.reload(), 1200);   // neue Oberfläche laden
      });
      return;
    }
    if (b.dataset.wrestore) {
      if (!confirm('Die zuletzt gesicherte Weiche wieder einsetzen?')) return;
      run(b, async () => { const r = await api('weiche_restore'); toast(`Weiche ${r.version} wieder aktiv.`); setTimeout(() => location.reload(), 1200); });
      return;
    }
    if (b.dataset.copy) {
      navigator.clipboard.writeText(b.dataset.copy).then(() => toast('Link kopiert.'), () => toast('Kopieren nicht möglich – Link markieren und kopieren.', 'bad'));
      return;
    }
    if (b.dataset.accpub || b.dataset.acclink) {
      const ch = b.dataset.accpub || b.dataset.acclink, a = S.channels[ch].access;
      const body = b.dataset.accpub ? { channel: ch, public: b.dataset.on === '1' } : { channel: ch, public: a.public, new_link: true };
      if (b.dataset.accpub && body.public && !confirm(`${LABEL[ch]} für alle erreichbar machen?\n\nSuchmaschinen bleiben trotzdem ausgesperrt (noindex), aber jeder mit der Adresse kommt rein.`)) return;
      if (b.dataset.acclink && !confirm('Neuen Zugangs-Link erstellen? Der alte funktioniert dann nicht mehr (bereits freigeschaltete Browser bleiben bis zu 12 Std. drin).')) return;
      run(b, async () => { await api('access', body); toast(b.dataset.accpub ? (body.public ? `${LABEL[ch]} ist öffentlich erreichbar (noindex).` : `${LABEL[ch]} ist wieder geschützt.`) : 'Neuer Zugangs-Link erstellt.'); await load(); });
      return;
    }
    if (b.dataset.audit) {
      const v = b.dataset.audit;
      run(b, async () => { const r = await api('audit', { version: v }); toast(`${v}: Code-Prüfung ${({ ok: 'grün', warn: 'gelb', fail: 'rot' })[r.audit.status]}.`, r.audit.status === 'fail' ? 'bad' : 'ok'); await load(); });
      return;
    }
    if (b.dataset.live) {
      const ch = b.dataset.live;
      run(b, async () => { const r = await api('live', { channel: ch }); await load(); const out = document.getElementById('out-' + ch); if (out) out.innerHTML = abHtml(r.live, 'Live-Test ' + LABEL[ch]); toast(`Live-Test ${LABEL[ch]}: ${({ ok: 'grün', warn: 'gelb', fail: 'rot' })[r.live.status]}.`, r.live.status === 'fail' ? 'bad' : 'ok'); });
      return;
    }
    if (b.dataset.check) {
      const ch = b.dataset.check;
      run(b, async () => { const r = await api('check', { channel: ch, version: sel(ch) }); document.getElementById('out-' + ch).innerHTML = healthHtml(r.health, 'Bereit'); });
    }
    if (b.dataset.assign) {
      const ch = b.dataset.assign, v = sel(ch);
      if (v === S.channels[ch].version) { toast(`${v} ist auf ${LABEL[ch]} schon aktiv.`); return; }
      const prod = ch === 'prod';
      if (!confirm(`${v} auf ${LABEL[ch]} aktivieren?${prod ? '\n\nDas ist die Live-Seite.' : ''}`)) return;
      run(b, () => assign({ channel: ch, version: v }, ch));
    }
    if (b.dataset.promote) {
      const [from, to] = b.dataset.promote.split('>'), v = S.channels[from].version;
      if (!confirm(`${v} von ${LABEL[from]} nach ${LABEL[to]} übernehmen?${to === 'prod' ? '\n\nDas ist die Live-Seite.' : ''}`)) return;
      run(b, () => assign({ from, to }, to, 'promote'));
    }
    if (b.dataset.rollback) {
      const ch = b.dataset.rollback, prev = S.channels[ch].previous;
      if (!confirm(`${LABEL[ch]} sofort zurück auf ${prev}?`)) return;
      run(b, () => assign({ channel: ch }, ch, 'rollback'));
    }
    if (b.dataset.preview) {
      const v = b.dataset.preview, ch = root.querySelector(`[data-pvch="${v}"]`).value;
      run(b, async () => { const r = await api('preview', { channel: ch, version: v }); toast(`Vorschau ${v} auf ${LABEL[ch]} – 2 Stunden, nur für dich.`); window.open(r.url, '_blank', 'noopener'); });
    }
    if (b.dataset.del) {
      const v = b.dataset.del;
      if (!confirm(`${v} endgültig löschen?`)) return;
      run(b, async () => { await api('delete', { version: v }); toast(`${v} gelöscht.`); await load(); });
    }
  });

  async function assign(body, ch, action = 'assign') {
    try {
      const r = await api(action, body);
      if (r.switched === false) {
        await load();
        document.getElementById('out-' + ch).innerHTML = healthHtml(r.health, 'Bereit');
        toast('Nicht umgeschaltet – Prüfung fehlgeschlagen.', 'bad');
        return;
      }
      toast(`${LABEL[ch]} läuft jetzt auf ${r.to}.`);
      await load();
      const out = document.getElementById('out-' + ch);
      if (out) out.innerHTML = healthHtml(r.health, 'Umgeschaltet') + (r.live ? abHtml(r.live, 'Live-Test ' + LABEL[ch]) : '');
      if (r.live && r.live.status === 'fail') toast(`Umgeschaltet, aber Live-Test auf ${LABEL[ch]} ist rot – Details in der Karte.`, 'bad');
    } catch (e) {
      if (/noch nicht auf Q|^Abnahme:/.test(e.message) && confirm(e.message + `\n\nTrotzdem auf ${LABEL[ch]} aktivieren? (wird im Verlauf vermerkt)`)) {
        return assign(Object.assign({}, body, { force: true }), ch, action);
      }
      throw e;
    }
  }

  root.addEventListener('submit', async e => {
    e.preventDefault();
    const f = e.target, btn = f.querySelector('button[type=submit]');
    if (f.id === 'up') {
      const file = f.zip.files[0];
      if (!file) return;
      if (file.size > B.maxUpload) { toast(`Datei zu groß (max. ${Math.round(B.maxUpload / 1048576)} MB).`, 'bad'); return; }
      const fd = new FormData(f);
      run(btn, async () => {
        const r = await api('upload', fd, true);
        toast(`${r.version} hochgeladen (${r.files} Dateien).`);
        await load();
        const out = document.getElementById('up-out');
        out.innerHTML = `<p class="hint">SHA-256 <code>${esc(r.sha256)}</code></p>` + (r.audit ? abHtml(r.audit, 'Code-Prüfung ' + r.version) : '') + (r.assign ? (r.assign.switched ? healthHtml(r.assign.health, `Auf T aktiv`) + (r.assign.live ? abHtml(r.assign.live, 'Live-Test T') : '') : `<p class="err">Nicht auf T aktiviert: ${esc(r.assign.error || 'Prüfung fehlgeschlagen')}</p>${healthHtml(r.assign.health, '')}`) : '');
      });
    }
    if (f.dataset.mtform) {
      const ch = f.dataset.mtform, act = (e.submitter && e.submitter.value) || 'save';
      const on = act === 'off' ? false : act === 'on' ? true : S.channels[ch].maintenance.on;
      if (act === 'on' && !confirm(`Wartungsmodus für ${LABEL[ch]} starten?${ch === 'prod' ? '\n\nBesucher von ' + APP.domain + ' sehen dann nur die Wartungsseite.' : ''}`)) return;
      const body = { channel: ch, on, message: f.message.value, until: f.until.value ? new Date(f.until.value).toISOString() : '', auto_end: f.auto_end.checked, pause_cron: f.pause_cron.checked, new_link: act === 'newlink' };
      openMt.add(ch);
      run(e.submitter || btn, async () => {
        await api('maintenance', body);
        toast(act === 'on' ? `Wartungsmodus auf ${LABEL[ch]} aktiv.` : act === 'off' ? `Wartungsmodus auf ${LABEL[ch]} beendet.` : act === 'newlink' ? 'Neuer Tester-Link erstellt – der alte gilt nicht mehr.' : 'Gespeichert.');
        if (act === 'off') openMt.delete(ch);
        await load();
      });
      return;
    }
    if (f.id === 'hosts') {
      const hosts = {};
      f.querySelectorAll('[data-host]').forEach(i => { const v = i.value.trim().toLowerCase(); if (v) hosts[v] = f.querySelector(`[data-hostch="${i.dataset.host}"]`).value; });
      run(btn, async () => { await api('hosts', { hosts, default: f.default.value, paths: f.paths.checked }); toast('Domains gespeichert.'); await load(); });
    }
    if (f.id === 'acc') {
      const admins = f.admins.value.split(/[\s,;]+/).filter(Boolean);
      run(btn, async () => { await api('settings', { admins, require_mfa: f.require_mfa.checked }); toast('Zugang gespeichert.'); await load(); });
    }
  });

  root.addEventListener('toggle', e => { const d = e.target; if (d.dataset && d.dataset.mt) d.open ? openMt.add(d.dataset.mt) : openMt.delete(d.dataset.mt); }, true);

  // ZIP per Drag & Drop
  root.addEventListener('dragover', e => { const d = e.target.closest('.drop'); if (d) { e.preventDefault(); d.classList.add('over'); } });
  root.addEventListener('dragleave', e => { const d = e.target.closest('.drop'); if (d) d.classList.remove('over'); });
  root.addEventListener('drop', e => {
    const d = e.target.closest('.drop'); if (!d) return;
    e.preventDefault(); d.classList.remove('over');
    const inp = d.querySelector('input[type=file]'); inp.files = e.dataTransfer.files;
    d.querySelector('span').textContent = inp.files[0] ? inp.files[0].name : 'ZIP wählen oder hierher ziehen';
  });
  root.addEventListener('change', e => {
    if (e.target.name === 'zip') e.target.closest('.drop').querySelector('span').textContent = e.target.files[0] ? e.target.files[0].name : 'ZIP wählen oder hierher ziehen';
  });

  load();
})();
