// Sichtbar machen, was der Agent im Browser tut: Mauszeiger, Klick-Welle, Tippen Buchstabe für Buchstabe,
// sanftes Scrollen und eine Statuszeile – plus Cookie-Banner automatisch ablehnen.
// Alles nur Darstellung in der Seite (pointer-events: none), es verändert keine Inhalte.

import 'dart:convert';

const _overlay = r'''
  var root=document.getElementById('__junels_fx');
  if(!root){
    root=document.createElement('div');root.id='__junels_fx';
    root.style.cssText='position:fixed;inset:0;pointer-events:none;z-index:2147483647';
    root.innerHTML='<div id="__jcur" style="position:fixed;left:40px;top:40px;width:26px;height:26px;transition:left .35s ease,top .35s ease;'+
      'filter:drop-shadow(0 2px 3px rgba(0,0,0,.35))"><svg viewBox="0 0 24 24" width="26" height="26"><path d="M4 2l15 9.5-6.6 1.2 3.9 7.3-2.9 1.5-3.9-7.3L4 19z" '+
      'fill="#111827" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg></div>'+
      '<div id="__jpill" style="position:fixed;left:50%;bottom:16px;transform:translateX(-50%);max-width:86%;background:rgba(17,24,39,.88);color:#fff;'+
      'font:600 13px/1.35 -apple-system,system-ui,sans-serif;padding:7px 14px;border-radius:999px;opacity:0;transition:opacity .2s;white-space:nowrap;'+
      'overflow:hidden;text-overflow:ellipsis"></div>';
    (document.body||document.documentElement).appendChild(root);
  }
  var cur=document.getElementById('__jcur'),pill=document.getElementById('__jpill');
  var say=function(t){if(!t)return;pill.textContent='Belvin · '+t;pill.style.opacity='1';clearTimeout(window.__jpillT);
    window.__jpillT=setTimeout(function(){pill.style.opacity='0';},2600);};
''';

/// Zeiger zum Element bewegen, Element umranden und in der Statuszeile sagen, was passiert.
String browserPointJs(String attr, int id, String status) => '''
(function(){$_overlay
  var e=document.querySelector('[$attr="$id"]'),fe=null;
  if(!e){var fr=document.querySelectorAll('iframe');for(var i=0;i<fr.length&&!e;i++){try{e=fr[i].contentDocument.querySelector('[$attr="$id"]');if(e)fe=fr[i];}catch(y){}}}
  if(!e)return "{}";
  if(e.scrollIntoView)e.scrollIntoView({block:'center',behavior:'smooth'});
  setTimeout(function(){
    var r=e.getBoundingClientRect(),ox=0,oy=0;if(fe){var fr2=fe.getBoundingClientRect();ox=fr2.left;oy=fr2.top;}
    cur.style.left=Math.round(ox+r.left+Math.min(r.width/2,60))+'px';cur.style.top=Math.round(oy+r.top+Math.min(r.height/2,20))+'px';
    var o=e.style.outline,oo=e.style.outlineOffset;e.style.outline='3px solid #34d399';e.style.outlineOffset='2px';
    setTimeout(function(){e.style.outline=o;e.style.outlineOffset=oo;},1800);
  },180);
  say(${jsonEncode(status)});
  return "{}";
})()
''';

/// Klick-Welle an der Zeigerposition.
const browserClickFxJs = '''
(function(){$_overlay
  var x=parseInt(cur.style.left)||40,y=parseInt(cur.style.top)||40;
  var w=document.createElement('div');
  w.style.cssText='position:fixed;left:'+(x-6)+'px;top:'+(y-6)+'px;width:12px;height:12px;border-radius:50%;'+
    'border:3px solid #34d399;opacity:.95;transition:all .45s ease-out';
  root.appendChild(w);
  requestAnimationFrame(function(){w.style.left=(x-24)+'px';w.style.top=(y-24)+'px';w.style.width='48px';w.style.height='48px';w.style.opacity='0';});
  setTimeout(function(){w.remove();},500);
  cur.style.transform='scale(.85)';setTimeout(function(){cur.style.transform='';},140);
  return "{}";
})()
''';

/// Text sichtbar Buchstabe für Buchstabe eintippen (nur Anzeige – den endgültigen Wert setzt die eigentliche Aktion).
/// Dauer in ms: [typingMs].
String browserTypeFxJs(String attr, int id, String text) => '''
(function(){$_overlay
  var e=document.querySelector('[$attr="$id"]');
  if(!e||!(e.tagName==='INPUT'||e.tagName==='TEXTAREA'))return "{}";
  var v=${jsonEncode(text)},i=0,step=Math.max(1,Math.ceil(v.length/45));
  var p=e.tagName==='TEXTAREA'?HTMLTextAreaElement.prototype:HTMLInputElement.prototype;
  var d=Object.getOwnPropertyDescriptor(p,'value');
  try{e.focus();}catch(x){}
  var t=setInterval(function(){i=Math.min(v.length,i+step);var s=v.slice(0,i);if(d&&d.set)d.set.call(e,s);else e.value=s;if(i>=v.length)clearInterval(t);},35);
  return "{}";
})()
''';

int typingMs(String text) => (text.length / ((text.length / 45).ceil().clamp(1, 1000)) * 35).round() + 150;

/// Sanft scrollen, mit Statuszeile.
String browserScrollFxJs(bool up) => '''
(function(){$_overlay
  say(${jsonEncode(up ? 'scrollt nach oben' : 'scrollt nach unten')});
  window.scrollBy({top:${up ? '-' : ''}Math.round(innerHeight*0.8),behavior:'smooth'});
  return "{}";
})()
''';

/// Nur die Statuszeile in der Seite.
String browserSayJs(String status) => '''
(function(){$_overlay say(${jsonEncode(status)});return "{}";})()
''';

/// „Weiter“ / nächste Seite einer Ergebnisliste finden und als data-jnext="1" markieren.
const browserNextButtonJs = r'''
(function(){
  var vis=function(e){var r=e.getBoundingClientRect();return r.width>1&&r.height>1;};
  var c=Array.prototype.slice.call(document.querySelectorAll('a[rel=next],link[rel=next],[aria-label*="nächste" i],[aria-label*="next" i],'+
    '[aria-label*="weiter" i],a,button')).filter(function(e){return e.tagName==='LINK'||vis(e);});
  var t=function(e){return ((e.getAttribute('aria-label')||'')+' '+(e.innerText||'')).replace(/\s+/g,' ').trim().toLowerCase();};
  var hit=c.find(function(e){return e.getAttribute('rel')==='next';})||
    c.find(function(e){return /^(weiter|nächste( seite)?|next( page)?|mehr (laden|anzeigen)|load more|show more|›|»|>)$/.test(t(e));})||
    c.find(function(e){return /(nächste seite|next page|weitere ergebnisse|more results)/.test(t(e));});
  if(!hit)return JSON.stringify({ok:false});
  if(hit.tagName==='LINK'){location.href=hit.href;return JSON.stringify({ok:true,nav:true,label:'nächste Seite'});}
  document.querySelectorAll('[data-jnext]').forEach(function(e){e.removeAttribute('data-jnext');});
  hit.setAttribute('data-jnext','1');
  return JSON.stringify({ok:true,label:t(hit).slice(0,40)||'weiter'});
})()
''';

/// Cookie-/Einwilligungs-Banner ablehnen („Alle ablehnen“, „Nur notwendige“ …). Rückgabe {clicked: Beschriftung|null}.
const cookieRejectJs = r'''
(function(){
  var vis=function(e){if(!e)return false;var r=e.getBoundingClientRect();if(r.width<2||r.height<2)return false;var s=getComputedStyle(e);return s.visibility!=='hidden'&&s.display!=='none';};
  var txt=function(e){return ((e.innerText||e.textContent||e.value||e.getAttribute('aria-label')||'')+'').replace(/\s+/g,' ').trim();};
  var click=function(e,how){try{e.click();}catch(x){return null;}return JSON.stringify({clicked:txt(e).slice(0,40)||how});};
  // bekannte Einwilligungs-Werkzeuge
  var known=['#onetrust-reject-all-handler','.ot-pc-refuse-all-handler','#didomi-notice-disagree-button','.didomi-continue-without-agreeing',
    '#CybotCookiebotDialogBodyButtonDecline','#CybotCookiebotDialogBodyLevelButtonLevelOptinDeclineAll','button[data-cookiefirst-action=reject]',
    '.cmpboxbtnno','#cmpbntnotxt','.cmpboxbtn.cmpboxbtnno','button.sp_choice_type_REJECT_ALL','.qc-cmp2-summary-buttons button[mode=secondary]',
    '#truste-consent-required','.cc-deny','.cky-btn-reject','#cookiescript_reject','.iubenda-cs-reject-btn','[data-testid=uc-deny-all-button]',
    'button[data-action=reject]','#tarteaucitronAllDenied2','.osano-cm-denyAll','.fc-cta-do-not-consent'];
  for(var i=0;i<known.length;i++){var e=document.querySelector(known[i]);if(vis(e))return click(e,'abgelehnt');}
  // Usercentrics und andere im Shadow-DOM
  var hosts=document.querySelectorAll('#usercentrics-root,#usercentrics-cmp-ui,aside#usercentrics-cmp-ui,[id*=consent i]');
  for(var h=0;h<hosts.length;h++){var sr=hosts[h].shadowRoot;if(!sr)continue;
    var b=sr.querySelector('[data-testid=uc-deny-all-button],button[data-action-type=deny]');if(b)return click(b,'abgelehnt');}
  // Texte – nur in Bannern/Dialogen, die nach Cookies/Einwilligung aussehen
  var deny=/^(alle |alles )?(ablehnen|verweigern)$|^nur (technisch )?(notwendige|erforderliche|essenzielle|essentielle)( cookies)?( (akzeptieren|zulassen|erlauben|verwenden))?$|^(ohne (zustimmung|einwilligung)|ohne akzeptieren) (fortfahren|weiter)|^(reject|decline|deny)( all)?( cookies)?$|^(only )?(necessary|essential|required)( cookies)?( only)?$|^continue without (accepting|agreeing)|^refuse|^tout refuser|^rifiuta/i;
  var boxes=Array.prototype.slice.call(document.querySelectorAll('[role=dialog],[aria-modal=true],[id*=cookie i],[class*=cookie i],[id*=consent i],[class*=consent i],[id*=gdpr i],[class*=gdpr i],[class*=cmp i],[id*=cmp i]')).filter(vis);
  // eigene Banner ohne bekannte Namen: fest am Rand stehende Kästen, in denen es um Cookies geht
  Array.prototype.slice.call(document.querySelectorAll('div,section,aside,form,dialog,footer')).forEach(function(e){
    if(boxes.length>40||boxes.indexOf(e)>=0||!vis(e))return;var p=getComputedStyle(e).position;
    if((p==='fixed'||p==='sticky')&&/cookie/i.test(txt(e).slice(0,1500)))boxes.push(e);});
  for(var k=0;k<boxes.length;k++){
    if(!/cookie|einwillig|zustimm|datenschutz|privacy|consent|tracking/i.test(txt(boxes[k]).slice(0,2500)))continue;
    var bs=boxes[k].querySelectorAll('button,a,[role=button],input[type=button],input[type=submit]');
    for(var j=0;j<bs.length;j++){if(vis(bs[j])&&deny.test(txt(bs[j])))return click(bs[j],'abgelehnt');}
  }
  // Kein „Ablehnen“: freiwillige Häkchen (Analyse, Marketing …) entfernen, dann „Auswahl speichern“
  var save=/^(meine |ihre |deine )?auswahl (speichern|best(ä|ae)tigen|(ü|ue)bernehmen|akzeptieren)$|^(einstellungen|auswahl) (speichern|best(ä|ae)tigen)$|^speichern$|^save (my )?(selection|choices|preferences|settings)$|^confirm (my )?(choices|selection)$|^accept selected$/i;
  var needed=/notwendig|erforderlich|essen[zt]iell|technisch|necessary|essential|required|strictly/i;
  for(var k2=0;k2<boxes.length;k2++){
    if(!/cookie|einwillig|consent/i.test(txt(boxes[k2]).slice(0,2500)))continue;
    var bs2=boxes[k2].querySelectorAll('button,a,[role=button],input[type=button],input[type=submit]');
    for(var j2=0;j2<bs2.length;j2++){
      if(!vis(bs2[j2])||!save.test(txt(bs2[j2])))continue;
      boxes[k2].querySelectorAll('input[type=checkbox],[role=switch],[role=checkbox]').forEach(function(c){
        var lab='';try{lab=(c.id&&document.querySelector('label[for="'+CSS.escape(c.id)+'"]'))?txt(document.querySelector('label[for="'+CSS.escape(c.id)+'"]')):txt(c.closest('label')||c.parentElement||c);}catch(x){}
        var on=c.checked===true||c.getAttribute('aria-checked')==='true';
        if(on&&!c.disabled&&!needed.test(lab)){try{c.click();}catch(x){}}});
      return click(bs2[j2],'nur notwendige gespeichert');
    }
  }
  // Nur „Zustimmen“ (oder zahlen) möglich: nichts anklicken, nur melden – das entscheidet der Mensch
  var yes=/^(jetzt |hier )?(alle[ms]? |allen )?(cookies )?(zustimmen|akzeptieren|annehmen|erlauben|einverstanden|accept|agree|allow)( all| alle[ms]?)?( cookies)?( und| and|$)|^(ich )?(stimme zu|bin einverstanden)|^i (agree|accept)/i;
  for(var k3=0;k3<boxes.length;k3++){
    if(!/cookie|einwillig|zustimm|consent|tracking/i.test(txt(boxes[k3]).slice(0,2500)))continue;
    var bs3=boxes[k3].querySelectorAll('button,a,[role=button],input[type=button],input[type=submit]');
    for(var j3=0;j3<bs3.length;j3++){var y=txt(bs3[j3]);
      if(vis(bs3[j3])&&y.length<70&&yes.test(y)){bs3[j3].setAttribute('data-jcookie','1');return JSON.stringify({clicked:null,wall:y.slice(0,60)});}}
  }
  return JSON.stringify({clicked:null});
})()
''';

/// Den Zustimmen-Knopf drücken, den [cookieRejectJs] gemeldet hat – nur nach einem Ja des Nutzers.
const cookieAcceptJs = "(function(){var e=document.querySelector('[data-jcookie]');if(!e)return '0';e.click();return '1';})()";
