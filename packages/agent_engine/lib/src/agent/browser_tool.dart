import 'browser_visual.dart';
import 'dart:convert';

import 'link_context.dart';
import 'network_tools.dart';
import 'site_search_tool.dart';
import 'tool.dart';
import 'seen_check.dart';
import 'web_job.dart';

/// Ein echter Browser (WebView), den der Agent bedient. Die App liefert die Umsetzung.
abstract class BrowserDriver {
  /// Browser sichtbar machen (der Nutzer schaut zu).
  Future<void> show();

  /// Adresse laden und warten, bis die Seite fertig ist.
  Future<void> open(Uri url);

  /// JavaScript ausführen; das Skript gibt einen JSON-Text zurück.
  Future<String> eval(String js);

  /// Nach einer Aktion warten, bis eine ausgelöste Navigation fertig ist.
  Future<void> settle();

  Future<void> back();

  /// Ja/Nein beim Nutzer einholen (Bestellen, Absenden …).
  Future<bool> confirm(String title, String detail);

  /// Nutzer übernimmt selbst (Captcha, Anmeldung); kehrt zurück, wenn er „Weiter“ tippt.
  Future<bool> handOver(String message);

  /// Was der Agent gerade tut (Leiste in der App).
  void showActivity(String text) {}

  /// Zeiger, Klick und Tippen in der Seite sichtbar machen.
  bool get showActions => true;
}

/// Liest die Seite: nummerierte Elemente, Text und Produkt-/Ergebnis-Karten.
const browserSnapshotJs = r'''
(function(){
  var vis=function(e){var r=e.getBoundingClientRect();if(r.width<2||r.height<2)return false;if(e.disabled||e.getAttribute('aria-disabled')==='true')return false;try{if(getComputedStyle(e).pointerEvents==='none')return false;}catch(x){}if(e.ownerDocument===document&&(r.right<=1||r.left>=innerWidth-1))return false;if(e.closest&&e.closest('[aria-hidden="true"],[inert]'))return false;var s=getComputedStyle(e);return s.visibility!=='hidden'&&s.display!=='none'&&s.opacity!=='0';};
  var txt=function(s){return (s||'').replace(/\s+/g,' ').trim();};
  var it=function(e){return e?(e.innerText||e.textContent||''):'';};
  // Hauptseite und eingebettete Seiten derselben Herkunft (Buchungs-Widgets stecken oft in iframes)
  var docs=[document],frames=[];
  Array.prototype.slice.call(document.querySelectorAll('iframe')).forEach(function(f){
    var r=f.getBoundingClientRect();if(r.width<160||r.height<120||!vis(f))return;
    try{var d=f.contentDocument;if(d&&d.body){docs.push(d);return;}}catch(x){}
    if(f.src&&/^https?:/.test(f.src)&&!/youtube|vimeo|google\.[a-z.]+\/maps|maps\.google|doubleclick|recaptcha|hcaptcha|facebook|twitter|instagram/i.test(f.src))frames.push(f);
  });
  // offene Shadow-Roots dazunehmen: Cookie-Dialoge (consentmanager, Usercentrics …) und Web-Komponenten stecken oft darin –
  // ohne sie sieht Belvin auf solchen Seiten keine Knöpfe und kommt nicht weiter
  for(var sk=0;sk<docs.length&&docs.length<60;sk++){try{var sx=docs[sk].querySelectorAll('*');for(var sj=0;sj<sx.length&&docs.length<60;sj++){if(sx[sj].shadowRoot)docs.push(sx[sj].shadowRoot);}}catch(x){}}
  docs.forEach(function(d){d.querySelectorAll('[data-jid]').forEach(function(e){e.removeAttribute('data-jid');});});
  var els=[],n=0;
  var sel='a[href],button,input:not([type=hidden]),select,textarea,[role=button],[role=link],[role=searchbox],[role=tab],[role=option],[role=menuitem],[role=checkbox],[role=radio],[role=switch],[role=combobox],[contenteditable=true],summary,[onclick],[tabindex="0"]';
  var all=[];
  docs.forEach(function(d){all=all.concat(Array.prototype.slice.call(d.querySelectorAll(sel)).filter(vis));});
  docs.forEach(function(d){Array.prototype.slice.call(d.querySelectorAll('label')).forEach(function(l){var c=l.control||l.querySelector('input');
    if(!c||!/^(radio|checkbox)$/.test(c.type||''))return;var cr=c.getBoundingClientRect(),cs=getComputedStyle(c);
    var hidden=cr.width<6||cr.height<6||cs.opacity==='0'||cs.visibility==='hidden'||cs.display==='none'||cs.position==='absolute'&&(cr.right<=0||cs.clip!=='auto');
    if(hidden&&vis(l)&&all.indexOf(l)<0)all.push(l);});});
  // Klickbare Kacheln ohne Knopf-Auszeichnung (div/span/li mit Hand-Zeiger) – nur die äußerste
  var ptr=function(x){try{return getComputedStyle(x).cursor==='pointer';}catch(y){return false;}};
  docs.forEach(function(d){
    var mk=new Set(all);
    var cand=d.querySelectorAll('div,span,li,p,img,h1,h2,h3,h4,h5,td');
    for(var k=0,c=0;k<cand.length&&k<5000&&c<120;k++){
      var e=cand[k];
      if(mk.has(e)||!ptr(e))continue;
      var tg=e.tagName;
      if(tg==='UL'||tg==='OL')continue; // die Einträge selbst zählen
      var up=false;for(var p=e.parentElement;p&&!up;p=p.parentElement){if(mk.has(p)||(ptr(p)&&p.tagName!=='UL'&&p.tagName!=='OL'&&(p.innerText||'').length<=160))up=true;}
      if(up)continue;
      var t=(e.innerText||e.getAttribute('aria-label')||e.getAttribute('title')||e.getAttribute('alt')||'').replace(/\s+/g,' ').trim();
      if(!t||t.length>160||!vis(e))continue;
      // enthält die Kachel Links/Knöpfe, zählt sie nur, wenn sie selbst deutlich mehr Text trägt (Karte mit „Details“-Link)
      var inner=e.querySelectorAll?e.querySelectorAll(sel):[];
      if(inner.length){var il=0;for(var q2=0;q2<inner.length;q2++)il+=(inner[q2].innerText||'').replace(/\s+/g,' ').trim().length;if(inner.length>2||il>t.length*0.6)continue;}
      if(t.length>90)t=t.slice(0,90);
      all.push(e);c++;
    }
  });
  var vh=innerHeight;
  var top=function(e){var r=e.getBoundingClientRect().top;var w=e.ownerDocument.defaultView;try{if(w&&w.frameElement)r+=w.frameElement.getBoundingClientRect().top;}catch(x){}return r;};
  all.sort(function(a,b){return top(a)-top(b);});
  // Erst was im sichtbaren Bereich (und darunter) liegt
  var near=all.filter(function(e){var t=top(e);return t>-50&&t<vh*3;});
  var nearCount=near.length;
  // danach der Rest der Seite (weiter oben / weiter unten) – anklickbar, ohne erst zu scrollen
  var nearSet=new Set(near);
  near=near.concat(all.filter(function(e){return !nearSet.has(e)&&top(e)>=vh*3;})).concat(all.filter(function(e){return !nearSet.has(e)&&top(e)<=-50;}));
  frames.forEach(function(f){n++;f.setAttribute('data-jid',String(n));var h='';try{h=new URL(f.src).host;}catch(x){}
    els.push({id:n,kind:'frame',label:'Eingebettetes Fenster ('+h+') – Buchung/Formular? Klicken öffnet es direkt',href:f.src});});
  var dup=new Set();
  for(var i=0;i<near.length&&n<110;i++){
    if(dup.has(near[i]))continue;dup.add(near[i]);
    var e=near[i],tag=e.tagName.toLowerCase(),type=(e.getAttribute('type')||'').toLowerCase();
    var tp=top(e);
    var img=e.querySelector&&e.querySelector('img');
    // Eingabefelder: nie den eingegebenen Wert lesen (Passwörter, persönliche Daten) – nur Beschriftungen
    var isField=(tag==='input'&&!/^(submit|button|image|reset)$/.test(type))||tag==='textarea'||tag==='select';
    var lab=null;try{lab=e.id?e.ownerDocument.querySelector('label[for="'+CSS.escape(e.id)+'"]'):null;}catch(x){}
    // Beschriftung auch aus aria-labelledby und aus einem umschließenden <label> (Kästchen und Auswahlknöpfe stehen oft so da)
    var lblBy='';try{var ab=e.getAttribute('aria-labelledby');if(ab){var rt=(e.getRootNode&&e.getRootNode())||e.ownerDocument;lblBy=txt(ab.split(/\s+/).map(function(id){var x=rt.getElementById?rt.getElementById(id):e.ownerDocument.getElementById(id);return x?it(x):'';}).join(' '));}}catch(x){}
    var wrap='';try{if(isField&&!lab&&e.closest){var wl=e.closest('label');if(wl){var wc=wl.cloneNode(true);Array.prototype.slice.call(wc.querySelectorAll('select,textarea,script,style')).forEach(function(x){x.remove();});wrap=txt(wc.textContent);}}}catch(x){}
    var label=(isField?'':txt(it(e)))||txt(e.getAttribute('aria-label'))||lblBy||txt(lab?it(lab):'')||wrap||txt(e.getAttribute('placeholder'))||txt(e.getAttribute('title'))||(isField?'':txt(e.value))||(img?txt(img.alt):'')||txt(e.getAttribute('name'));
    if(!label&&tag!=='input'&&tag!=='textarea'&&tag!=='select')continue;
    n++;e.setAttribute('data-jid',String(n));
    var kind=tag==='a'?'link':(tag==='input'||tag==='textarea'||e.getAttribute('contenteditable')==='true'||e.getAttribute('role')==='searchbox')?'input':tag==='select'?'select':'button';
    if(tag==='input'&&(type==='submit'||type==='button'||type==='image'))kind='button';
    if(tag==='input'&&(type==='checkbox'||type==='radio'))kind=type;
    var o={id:n,kind:kind,label:label.slice(0,90)};
    if(tag==='label'){var lc=e.control||e.querySelector('input');if(lc){kind=lc.type;o.kind=kind;o.checked=!!lc.checked;}}
    if(kind==='input'||kind==='select'){var fv=(e.value||'');o.filled=fv.trim()?1:0;
      if(e.required||e.getAttribute('aria-required')==='true'||/\*\s*$/.test(label))o.req=1;
      var inv=e.getAttribute('aria-invalid')==='true'||/\b(error|invalid|is-invalid|has-error)\b/i.test((e.className&&e.className.baseVal===undefined?e.className:'')+' '+((e.parentElement&&e.parentElement.className&&e.parentElement.className.baseVal===undefined)?e.parentElement.className:''));
      if(inv)o.err=1;}
    if(kind==='input'){o.type=type||tag;o.ph=txt(e.getAttribute('placeholder')).slice(0,40);o.name=(e.getAttribute('name')||'').slice(0,30);
      var ac=(e.getAttribute('autocomplete')||'').toLowerCase();
      if(type==='password'||ac.indexOf('cc-')===0||/\bcard|cvc|cvv|iban|kreditkarte|kartennummer/i.test(o.name+' '+o.ph))o.secret=1;
      if(type==='search'||/such|search|query|^q$|^k$|^s$|^fs$/i.test(o.name+' '+o.ph+' '+label)||e.getAttribute('role')==='searchbox')o.search=1;}
    if(/^zur\s+#\S*\s+gehen$/i.test(label)||(!label&&kind==='button')){
      var ctxT='';for(var q=e.parentElement,qk=0;q&&qk<3&&!ctxT;q=q.parentElement,qk++){var hh=q.querySelector('h1,h2,h3,h4,h5,[role=heading]');ctxT=hh?txt(it(hh)).slice(0,50):'';}
      var cls=((e.className&&e.className.baseVal!==undefined?e.className.baseVal:e.className)||'')+' '+(e.getAttribute('data-testid')||'');
      var what=/close|schlie|dismiss/i.test(cls)?'Schließen':/expand|toggle|accordion|chevron|arrow|collapse/i.test(cls)?'Auf-/Zuklappen':'Symbol-Knopf';
      label=what+(ctxT?' bei „'+ctxT+'“':'');o.label=label;
    }
    if(tp<=-50)o.pos='up';else if(tp>=vh)o.pos='down';
    if(kind==='link')o.href=e.href;
    if(e.closest&&e.closest('[role=dialog],dialog,[aria-modal="true"]'))o.dlg=1;
    if(kind==='select')o.options=Array.prototype.slice.call(e.options||[]).slice(0,12).map(function(x){return txt(x.text);});
    if(kind==='checkbox'||kind==='radio')o.checked=!!e.checked;
    els.push(o);
  }
  // Karten: Links mit Bild und Text (Produkte, Artikel)
  var cards=[],seen={};
  var boxes=document.querySelectorAll('[data-component-type="s-search-result"],article,li,div[class*="product"],div[class*="item"],div[class*="result"]');
  for(var j=0;j<boxes.length&&cards.length<40;j++){
    var b=boxes[j];if(!vis(b))continue;
    var im=b.querySelector('img');var h=b.querySelector('h2,h3,h4,[class*="title"],[class*="name"]');
    var a=(h&&(h.closest('a')||h.querySelector('a')))||b.querySelector('a[href]');
    if(!im||!a||!a.href||seen[a.href])continue;
    var t=txt(it(h||a))||txt(im.alt);
    if(t.length<8||b.querySelectorAll('img').length>8)continue;
    seen[a.href]=1;
    var m=txt(it(b)).match(/(ab\s*)?(€\s*\d[\d.]*,\d{2}|\d[\d.]*,\d{2}\s*€|EUR\s*\d[\d.]*,\d{2})/);
    var src=im.getAttribute('data-src')||im.getAttribute('data-lazy-src')||im.currentSrc||im.src||'';
    var ss=im.getAttribute('srcset')||im.getAttribute('data-srcset')||'';
    if((!src||src.indexOf('data:')===0||/grey-pixel|transparent|spacer|1x1|blank\./i.test(src))&&ss)src=ss.split(',')[0].trim().split(' ')[0];
    if(src.indexOf('data:')===0)src='';
    try{if(src)src=new URL(src,location.href).href;}catch(x){}
    cards.push({title:t.slice(0,140),link:a.href,image:src,price:m?m[0]:''});
  }
  // Seiten ohne <img> in den Einträgen (Hintergrundbilder, reine Textlisten): Links mit längerem Text
  if(cards.length<3){
    var bg=function(e){for(var k=0;e&&k<4;k++,e=e.parentElement){if(k>0&&e.querySelectorAll('a[href]').length>1)break;var c=getComputedStyle(e).backgroundImage;var mm=c&&c.match(/url\(["']?([^"')]+)/);if(mm)return mm[1];var ii=e.querySelector&&e.querySelector('img');if(ii&&(ii.currentSrc||ii.src))return ii.currentSrc||ii.src;}return '';};
    var as=document.querySelectorAll('a[href]');
    for(var q=0;q<as.length&&cards.length<40;q++){
      var A=as[q];if(!vis(A)||!A.href||A.href.indexOf('#')===A.href.length-1||seen[A.href])continue;
      if(A.closest&&A.closest('header,nav,footer'))continue;
      var hh=A.querySelector('h1,h2,h3,h4,strong,[class*="title"]');
      var T=txt(it(hh||A));
      if(T.length<20)continue;
      seen[A.href]=1;
      var box=A.closest('li,article,div');
      if(!box||box.querySelectorAll('a[href]').length>1)box=A;
      var desc=txt(it(box)).replace(T,'').trim().slice(0,200);
      cards.push({title:T.slice(0,140),link:A.href,image:bg(A),price:'',desc:desc});
    }
  }
  var main=document.querySelector('main,[role=main],#content,#main')||document.body;
  var body=txt(it(main));
  for(var di=1;di<docs.length;di++){try{body+=' | Eingebettet: '+txt(it(docs[di].body)).slice(0,1500);}catch(x){}}
  var captcha=!!document.querySelector('iframe[src*="recaptcha"],iframe[src*="hcaptcha"],iframe[src*="challenges.cloudflare"],#captchacharacters,form[action*="validateCaptcha"]')||/captcha|ich bin kein roboter|i.m not a robot|verify you are human|geben sie die zeichen ein/i.test(body.slice(0,3000));
  var errs=[];docs.forEach(function(d){d.querySelectorAll('[role=alert],[aria-live=assertive],.error,.fehler,.error-message,.form-error,.validation-summary-errors,.field-validation-error,.invalid-feedback,.alert-danger,[class*="error-text"],[class*="errorMessage"],[class*="error__"],[class*="-error"]').forEach(function(x){if(/^(INPUT|SELECT|TEXTAREA|FORM|BODY|HTML)$/.test(x.tagName)||!vis(x))return;var t=txt(it(x));if(t&&t.length>3&&t.length<200&&errs.indexOf(t)<0&&errs.length<8)errs.push(t);});});
  return JSON.stringify({url:location.href,title:document.title,els:els,errors:errs,cards:cards,text:body.slice(0,2500),captcha:captcha,more:all.length>nearCount,scrollY:Math.round(scrollY),height:document.body?document.body.scrollHeight:0});
})()
''';


/// Liest ein Formular vollständig: Felder mit Beschriftung, Abschnitt, Pflicht, Hinweis, Fehlern und ob schon etwas
/// eingetragen ist – NIE den eingetragenen Wert. Felder bekommen data-jfid (Ziel „F3“).
const browserFormJs = r'''
(function(){
  var txt=function(s){return (s||'').replace(/\s+/g,' ').trim();};
  var it=function(e){return e?(e.innerText||e.textContent||''):'';};
  var vis=function(e){var r=e.getBoundingClientRect();var s=getComputedStyle(e);return (r.width>1||r.height>1)&&s.visibility!=='hidden'&&s.display!=='none';};
  var docs=[document];Array.prototype.slice.call(document.querySelectorAll('iframe')).forEach(function(f){try{var d=f.contentDocument;if(d&&d.body&&vis(f))docs.push(d);}catch(x){}});
  for(var sk=0;sk<docs.length&&docs.length<60;sk++){try{var sx=docs[sk].querySelectorAll('*');for(var sj=0;sj<sx.length&&docs.length<60;sj++){if(sx[sj].shadowRoot)docs.push(sx[sj].shadowRoot);}}catch(x){}}
  docs.forEach(function(d){d.querySelectorAll('[data-jfid]').forEach(function(e){e.removeAttribute('data-jfid');});});
  var heads=Array.prototype.slice.call(document.querySelectorAll('h1,h2,h3,h4,legend,.section-title,[role=heading]')).filter(vis);
  var sectionOf=function(e){
    var fs=e.closest&&e.closest('fieldset');var lg=fs&&fs.querySelector('legend');if(lg)return txt(it(lg)).slice(0,80);
    var best='';for(var i=0;i<heads.length;i++){if(heads[i].compareDocumentPosition(e)&Node.DOCUMENT_POSITION_FOLLOWING)best=txt(it(heads[i]));}
    return best.slice(0,80);
  };
  var labelOf=function(e){
    var l='';
    if(e.id){var lf=e.ownerDocument.querySelector('label[for="'+CSS.escape(e.id)+'"]');if(lf)l=txt(it(lf));}
    if(!l&&e.closest){var wl=e.closest('label');if(wl)l=txt(it(wl));}
    if(!l&&e.getAttribute('aria-labelledby')){l=e.getAttribute('aria-labelledby').split(' ').map(function(id){var x=e.ownerDocument.getElementById(id);return x?txt(it(x)):'';}).join(' ');}
    if(!l)l=txt(e.getAttribute('aria-label'));
    if(!l&&e.closest){var td=e.closest('td,dd,.form-group,.field,.row');
      if(td&&td.tagName==='TD'){var tr=td.parentElement;var cells=Array.prototype.slice.call(tr.children);var k=cells.indexOf(td);
        for(var j=k-1;j>=0&&!l;j--)l=txt(it(cells[j]));}
      else if(td&&td.tagName==='DD'){var dt=td.previousElementSibling;if(dt)l=txt(it(dt));}
      else if(td){var c=td.cloneNode(true);c.querySelectorAll('input,select,textarea,option,script,style').forEach(function(x){x.remove();});l=txt(it(c));}}
    if(!l){var p=e.previousElementSibling;if(p&&!/INPUT|SELECT|TEXTAREA/.test(p.tagName))l=txt(it(p));}
    if(!l)l=txt(e.getAttribute('placeholder'))||txt(e.getAttribute('title'))||txt(e.getAttribute('name'));
    return l.slice(0,120);
  };
  var hintOf=function(e){
    var h='';var d=e.getAttribute('aria-describedby');
    if(d)h=d.split(' ').map(function(id){var x=e.ownerDocument.getElementById(id);return x?txt(it(x)):'';}).join(' ');
    if(!h&&e.title)h=txt(e.title);
    if(!h&&e.parentElement){var n=e.parentElement.querySelector('small,.hint,.help,.helptext,.form-text,.description,.info');if(n)h=txt(it(n));}
    return h.slice(0,200);
  };
  var fields=[],n=0,radios={};
  var all=[];docs.forEach(function(d){all=all.concat(Array.prototype.slice.call(d.querySelectorAll('input:not([type=hidden]):not([type=submit]):not([type=button]):not([type=image]):not([type=reset]),select,textarea')));});
  for(var i=0;i<all.length&&fields.length<90;i++){
    var e=all[i];if(!vis(e)||e.disabled)continue;
    var type=(e.getAttribute('type')||e.tagName).toLowerCase();
    var label=labelOf(e);
    var req=!!(e.required||e.getAttribute('aria-required')==='true'||/\*\s*$|\(pflicht|pflichtfeld/i.test(label)||/required|pflicht/i.test(e.className));
    var low=(label+' '+(e.name||'')+' '+(e.getAttribute('autocomplete')||'')).toLowerCase();
    var secret=type==='password'||/passwort|password|kennwort|\bpin\b|\btan\b|sozialversicherung|svnr|sv-nummer|versicherungsnummer|reisepass|passnummer|pass-nr|ausweis|personalausweis|iban|\bbic\b|kontonummer|kreditkarte|kartennummer|cvc|cvv|steuernummer|cc-/.test(low);
    if(type==='radio'){
      var g=e.name||('r'+i);
      var optLabel=labelOf(e);
      if(radios[g]){radios[g].options.push(optLabel);if(e.checked)radios[g].filled=true;continue;}
      n++;e.setAttribute('data-jfid',String(n));
      // Frage zur Gruppe: Text direkt vor dem ersten Knopf (z. B. „Hauptwohnsitz? *“), sonst Tabellenzeile/Legende
      var gl='';var nd=(e.closest&&e.closest('label'))||e;
      for(var pv=nd.previousElementSibling,k2=0;pv&&k2<6&&!gl;pv=pv.previousElementSibling,k2++){if(!pv.querySelector('input')&&!/INPUT|SELECT/.test(pv.tagName))gl=txt(it(pv));}
      if(!gl){var tr2=e.closest&&e.closest('tr');if(tr2&&tr2.firstElementChild&&!tr2.firstElementChild.querySelector('input'))gl=txt(it(tr2.firstElementChild));}
      if(!gl){var grp=e.closest&&(e.closest('fieldset')||e.closest('.form-group'));gl=grp?txt(it(grp.querySelector('legend')||grp.firstElementChild||grp)):optLabel;}
      gl=gl.slice(0,100);
      if(/\*\s*$/.test(gl))req=true;
      radios[g]={id:'F'+n,kind:'radio',label:gl,options:[optLabel],filled:!!e.checked,required:req,section:sectionOf(e),hint:hintOf(e),name:g};
      fields.push(radios[g]);continue;
    }
    n++;e.setAttribute('data-jfid',String(n));
    var o={id:'F'+n,kind:e.tagName==='SELECT'?'select':(type==='checkbox'?'checkbox':(e.tagName==='TEXTAREA'?'textarea':'input')),type:type,label:label,required:req,section:sectionOf(e),hint:hintOf(e)};
    if(o.kind==='select'){o.options=Array.prototype.slice.call(e.options).slice(0,25).map(function(x){return txt(x.text);}).filter(function(x){return x;});o.filled=e.selectedIndex>0||(e.value&&e.selectedIndex>=0&&!/bitte|auswählen|--/i.test(txt(e.options[e.selectedIndex]&&e.options[e.selectedIndex].text)));}
    else if(o.kind==='checkbox')o.filled=!!e.checked;
    else o.filled=!!(e.value&&e.value.length);
    if(e.getAttribute('pattern'))o.pattern=e.getAttribute('pattern').slice(0,40);
    if(e.maxLength>0&&e.maxLength<500)o.max=e.maxLength;
    if(e.getAttribute('aria-invalid')==='true')o.invalid=true;
    if(secret)o.secret=1;
    var ph=txt(e.getAttribute('placeholder'));if(ph&&ph!==label)o.ph=ph.slice(0,50);
    fields.push(o);
  }
  var errs=[];document.querySelectorAll('[role=alert],.error,.fehler,.validation-summary-errors,.field-validation-error,.invalid-feedback,.alert-danger').forEach(function(x){if(vis(x)){var t=txt(it(x));if(t&&errs.indexOf(t)<0)errs.push(t.slice(0,200));}});
  var btns=[];document.querySelectorAll('button,input[type=submit],input[type=button],a.button,a.btn,[role=button]').forEach(function(b){if(!vis(b))return;var t=txt(it(b))||txt(b.value)||txt(b.getAttribute('aria-label'));if(t&&t.length<40&&btns.indexOf(t)<0)btns.push(t);});
  var body=txt(it(document.querySelector('main,[role=main],#content,form')||document.body));
  var step=(body.match(/schritt\s*\d+\s*(von|\/)\s*\d+/i)||[''])[0];
  return JSON.stringify({url:location.href,title:document.title,step:step,fields:fields,errors:errs.slice(0,8),buttons:btns.slice(0,12),intro:body.slice(0,600)});
})()
''';

/// Feld im Browser hervorheben (Rahmen + Sprechblase mit Erklärung), damit der Nutzer sieht, wo er tippen soll.
String browserMarkJs(int fid, String text) => '''
(function(){
  document.querySelectorAll('.junels-mark').forEach(function(x){x.remove();});
  document.querySelectorAll('[data-junels-outline]').forEach(function(x){x.style.outline=x.getAttribute('data-junels-outline');x.removeAttribute('data-junels-outline');});
  var deep=function(root,s){var x=root.querySelector(s);if(x)return x;var xs=root.querySelectorAll('*');for(var j=0;j<xs.length;j++){if(xs[j].shadowRoot){x=deep(xs[j].shadowRoot,s);if(x)return x;}}return null;};
  var e=deep(document,'[data-jfid="$fid"]');
  if(!e){var fr=document.querySelectorAll('iframe');for(var i=0;i<fr.length&&!e;i++){try{e=deep(fr[i].contentDocument,'[data-jfid="$fid"]');}catch(y){}}}
  if(!e)return JSON.stringify({ok:false,error:'Feld F$fid nicht mehr auf der Seite – Formular neu lesen (begleiten aktion formular)'});
  e.scrollIntoView({block:'center'});
  e.setAttribute('data-junels-outline',e.style.outline||'');
  e.style.outline='3px solid #8b5cf6';e.style.outlineOffset='2px';
  var t=${jsonEncode(text)};
  if(t){var b=document.createElement('div');b.className='junels-mark';b.textContent='💬 '+t;
    b.style.cssText='position:absolute;z-index:2147483647;max-width:320px;background:#8b5cf6;color:#fff;font:14px/1.4 system-ui,sans-serif;padding:8px 10px;border-radius:10px;box-shadow:0 4px 14px rgba(0,0,0,.25)';
    var r=e.getBoundingClientRect();b.style.left=Math.max(8,r.left+scrollX)+'px';b.style.top=(r.bottom+scrollY+8)+'px';e.ownerDocument.body.appendChild(b);}
  try{e.focus({preventScroll:true});}catch(x){}
  return JSON.stringify({ok:true});
})()
''';

/// Formular-Daten (JSON aus [browserFormJs]) als Text für das Modell.
String formatForm(Map<String, dynamic> f) {
  final fields = ((f['fields'] as List?) ?? const []).cast<Map>();
  final b = StringBuffer('Formular: ${f['title'] ?? ''}${(f['step'] ?? '').toString().isNotEmpty ? ' – ${f['step']}' : ''}\n');
  var section = '';
  var openReq = 0, req = 0;
  for (final x in fields) {
    final sec = (x['section'] ?? '').toString();
    if (sec.isNotEmpty && sec != section) {
      section = sec;
      b.writeln('Abschnitt „$sec“');
    }
    final required = x['required'] == true;
    if (required) {
      req++;
      if (x['filled'] != true) openReq++;
    }
    final kind = switch (x['kind']) {
      'select' => 'Auswahl: ${((x['options'] as List?) ?? const []).take(10).join(' | ')}',
      'radio' => 'eins wählen: ${((x['options'] as List?) ?? const []).take(10).join(' | ')}',
      'checkbox' => 'Häkchen',
      'textarea' => 'Text, mehrzeilig',
      _ => switch (x['type']) { 'date' => 'Datum', 'email' => 'E-Mail', 'tel' => 'Telefon', 'number' => 'Zahl', _ => 'Text' },
    };
    b.write('  ${x['id']} ${x['label']}${required ? ' *' : ''} ($kind)');
    b.write(x['filled'] == true ? ' – ausgefüllt' : ' – leer');
    if (x['invalid'] == true) b.write(' – ⚠ FEHLER');
    if (x['secret'] == 1) b.write(' – 🔒 trägt der Nutzer selbst ein');
    if ((x['ph'] ?? '').toString().isNotEmpty) b.write(' – Beispiel: ${x['ph']}');
    if ((x['hint'] ?? '').toString().isNotEmpty) b.write(' – Hinweis: ${x['hint']}');
    if (x['max'] != null) b.write(' – max. ${x['max']} Zeichen');
    b.writeln();
  }
  if (fields.isEmpty) b.writeln('(keine Eingabefelder auf dieser Seite)');
  final errs = ((f['errors'] as List?) ?? const []);
  if (errs.isNotEmpty) b.writeln('Fehlermeldungen der Seite: ${errs.join(' · ')}');
  final btns = ((f['buttons'] as List?) ?? const []);
  if (btns.isNotEmpty) b.writeln('Knöpfe: ${btns.join(' · ')} (anklicken: browser read, dann click mit Nummer)');
  if (req > 0) b.writeln('Pflichtfelder: ${req - openReq} von $req ausgefüllt${openReq > 0 ? ' – $openReq offen' : ''}');
  return b.toString();
}

/// Das Skript, mit dem Belvin ein Element bedient (klicken, tippen, ankreuzen, wählen) – für den Prüfstand.
String browserActJs(int id, String action, [String text = '']) => _actJs(id, action, text);

String _actJs(int id, String action, [String text = '', bool submit = false, String attr = 'data-jid']) => '''
(function(){
  var deep=function(root,s){var x=root.querySelector(s);if(x)return x;var xs=root.querySelectorAll('*');for(var j=0;j<xs.length;j++){if(xs[j].shadowRoot){x=deep(xs[j].shadowRoot,s);if(x)return x;}}return null;};
  var q=function(s){var x=deep(document,s);if(x)return x;var fr=document.querySelectorAll('iframe');
    for(var i=0;i<fr.length;i++){try{var d=fr[i].contentDocument;x=d&&deep(d,s);if(x)return x;}catch(y){}}return null;};
  var e=q('[$attr="$id"]');
  if(!e)return JSON.stringify({ok:false,error:'Element $id nicht mehr auf der Seite – lies die Seite neu (action read bzw. Formular neu lesen)'});
  if(e.scrollIntoView)e.scrollIntoView({block:'center'});
  var act=${jsonEncode(action)},v=${jsonEncode(text)};
  if(act==='click'){
    if(e.tagName==='IFRAME'&&e.src){location.href=e.src;return JSON.stringify({ok:true});}
    if(e.tagName==='A'&&e.target==='_blank'&&e.href){location.href=e.href;return JSON.stringify({ok:true});}
    var tg=e.tagName;
    if(/^(A|BUTTON|INPUT|LABEL|SUMMARY|SELECT|OPTION)\$/.test(tg)){e.click();return JSON.stringify({ok:true});}
    // Kacheln/Divs mit eigenen Maus-Handlern: echte Abfolge wie beim Klicken mit der Maus
    var w=e.ownerDocument.defaultView||window,r=e.getBoundingClientRect(),o={bubbles:true,cancelable:true,view:w,clientX:r.left+r.width/2,clientY:r.top+r.height/2,button:0,buttons:1};
    try{e.dispatchEvent(new w.PointerEvent('pointerdown',o));}catch(x){}
    e.dispatchEvent(new w.MouseEvent('mousedown',o));
    if(e.focus)try{e.focus();}catch(x){}
    try{e.dispatchEvent(new w.PointerEvent('pointerup',o));}catch(x){}
    e.dispatchEvent(new w.MouseEvent('mouseup',o));
    e.dispatchEvent(new w.MouseEvent('click',o));
    return JSON.stringify({ok:true});
  }
  if(act==='type'){
    if(!(e.tagName==='INPUT'||e.tagName==='TEXTAREA'||e.isContentEditable))return JSON.stringify({ok:false,error:'Element $id ist kein Eingabefeld'});
    e.focus();
    if(e.isContentEditable){e.textContent=v;}else{
      var p=e.tagName==='TEXTAREA'?HTMLTextAreaElement.prototype:HTMLInputElement.prototype;
      var d=Object.getOwnPropertyDescriptor(p,'value');if(d&&d.set)d.set.call(e,v);else e.value=v;}
    var lc=v?v.charAt(v.length-1):'',kv={key:lc,bubbles:true,cancelable:true};
    e.dispatchEvent(new KeyboardEvent('keydown',kv));e.dispatchEvent(new KeyboardEvent('keypress',kv));
    try{e.dispatchEvent(new InputEvent('input',{bubbles:true,data:lc,inputType:'insertText'}));}catch(x){e.dispatchEvent(new Event('input',{bubbles:true}));}
    e.dispatchEvent(new KeyboardEvent('keyup',kv));
    if(!$submit||!/search/i.test((e.getAttribute('type')||'')+(e.getAttribute('role')||'')))e.dispatchEvent(new Event('change',{bubbles:true}));
    if($submit){
      var ev={key:'Enter',code:'Enter',keyCode:13,which:13,bubbles:true};
      e.dispatchEvent(new KeyboardEvent('keydown',ev));e.dispatchEvent(new KeyboardEvent('keypress',ev));e.dispatchEvent(new KeyboardEvent('keyup',ev));
      var f=e.form;
      if(f){setTimeout(function(){try{if(f.requestSubmit)f.requestSubmit();else f.submit();}catch(x){}},150);}
    }
    return JSON.stringify({ok:true});
  }
  if(act==='select'&&e.type==='radio'){
    var rs=Array.prototype.slice.call(document.querySelectorAll('input[type=radio][name="'+e.name+'"]'));
    var lab=function(r){var l=r.id?document.querySelector('label[for="'+r.id+'"]'):null;return ((l?l.innerText:'')||(r.closest('label')?r.closest('label').innerText:'')||r.value||'').toLowerCase();};
    var hit=rs.find(function(r){return lab(r).indexOf(v.toLowerCase())>=0;});
    if(!hit)return JSON.stringify({ok:false,error:'Option nicht gefunden'});
    hit.click();return JSON.stringify({ok:true});
  }
  if(act==='check'){
    var want=!/^(nein|no|false|aus|0)\$/i.test(v.trim());if(e.checked!==want)e.click();return JSON.stringify({ok:true});
  }
  if(act==='select'){
    var o=Array.prototype.slice.call(e.options||[]).find(function(x){return x.text.toLowerCase().indexOf(v.toLowerCase())>=0;});
    if(!o)return JSON.stringify({ok:false,error:'Option nicht gefunden'});
    e.value=o.value;e.dispatchEvent(new Event('change',{bubbles:true}));return JSON.stringify({ok:true});
  }
  return JSON.stringify({ok:false,error:'unbekannte Aktion'});
})()
''';

/// Wörter, bei denen der Agent vor dem Klick nachfragt.
final _riskyLabel = RegExp(
    r'kaufen|bestell|zur kasse|kasse\b|checkout|bezahl|zahlungspflichtig|jetzt buchen|buchen|buy|order|pay\b|purchase|'
    r'senden|absenden|abschicken|abschließen|submit|send\b|post\b|veröffentlich|löschen|delete|entfernen|kündig|'
    r'abonnier|subscribe|registrier|konto erstellen|sign ?up|bestätig|confirm',
    caseSensitive: false);

/// Zahlung: macht immer der Mensch – Belvin klickt das nie, sondern übergibt.
final _paymentLabel = RegExp(
    r'bezahl|zahlungspflichtig|kostenpflichtig|zahlung (abschließen|bestätigen|ausführen)|jetzt kaufen|kaufen\b|zur kasse|kasse\b|'
    r'checkout|pay now|pay\b|place order|purchase|zahlungsart|kreditkarte|paypal|sofortüberweisung|eps-überweisung|apple pay|google pay',
    caseSensitive: false);

/// Anmelde-Seiten (ID Austria, Handy-Signatur, Passkey, Logins): der Nutzer meldet sich selbst an.
final _loginPage = RegExp(
    r'id-austria|idaustria|eid\.gv\.at|a-trust|handy-signatur|oauth|openid|/login|/signin|/sign-in|/anmeld|/auth|accounts\.|sso\.',
    caseSensitive: false);

/// Ist die Seite eine Anmeldeseite? (Adresse oder Passwortfeld)
bool looksLikeLogin(Map<String, dynamic> snap) {
  final url = (snap['url'] ?? '').toString();
  final text = (snap['text'] ?? '').toString();
  final head = text.length > 1500 ? text.substring(0, 1500) : text;
  final secret = ((snap['els'] as List?) ?? const []).any((e) => e is Map && e['secret'] == 1);
  return _loginPage.hasMatch(url) || secret || RegExp(r'mit id austria anmelden|passkey', caseSensitive: false).hasMatch(head);
}

/// Bereits gesehene Einträge (für „nur neue Treffer“), dauerhaft in der App gespeichert.
abstract class SeenStore {
  Future<Set<String>> load(String key);
  Future<void> save(String key, Set<String> links);
}

class BrowserTool extends AgentTool {
  BrowserTool(this.driver, {this.allow, this.myData, this.seen, this.download});
  final BrowserDriver? Function() driver;

  /// Freigabe je Website: kind fill | submit. null = wie bisher (Rückfrage bei heiklen Knöpfen).
  final Future<bool> Function(String host, String kind, String label)? allow;

  /// „Meine Daten“ zum Ausfüllen (Werte gehen nie ans Modell)
  final Map<String, String> Function()? myData;

  /// Gibt es mehrere Daten-Profile, fragt die App hier den Nutzer, welches er verwenden will ([purpose] wird angezeigt).
  /// null = der Nutzer will keine gespeicherten Daten verwenden.
  Future<Map<String, String>?> Function(String purpose)? pickData;

  Future<Map<String, String>?> _data(String purpose) async {
    final p = pickData;
    if (p != null) return p(purpose);
    return myData?.call() ?? const <String, String>{};
  }

  /// Anmeldung aus dem Tresor: gibt es Zugangsdaten für diese Website?
  Future<bool> Function(String host)? hasLogin;

  /// Zugangsdaten holen – die App fragt vorher nach Fingerabdruck/Gerätecode. null = keine oder nicht bestätigt.
  /// Die Werte gehen direkt in die Felder; das Modell sieht sie nie.
  Future<(String user, String pass)?> Function(String host)? useLogin;

  String get currentHost => _host;

  /// Verbindliche Klicks des laufenden Auftrags (null = nicht mitschreiben)
  CommitLog? commits;

  /// Worauf sich die Freigabe bezieht: Datum, Preise … bzw. was sich seit der letzten Frage geändert hat.
  String approvalNote = '';

  /// Hat der Nutzer genau diesen Klick eben schon bestätigt? Dann gilt nur noch „nie“ aus den Freigaben je Website.
  bool justConfirmed = false;

  /// Vom Web-Piloten: Zu diesem Knopf hat der Nutzer gerade Ja gesagt (gilt für genau einen Klick).
  String approvedLabel = '';

  /// Die zuletzt gelesene Seite, wie der Nutzer sie vor dem Klick auf [label] sieht
  SeenPage seenFor(String label) => SeenPage.of(url: _lastUrl, label: label, text: _lastText, elements: _lastEls);
  String _lastText = '';

  /// Text der zuletzt gelesenen Seite (Titel und Inhalt) – daran werden Belege geprüft
  String get pageText => _lastText;

  /// Aufschriften von Knöpfen, Links und Feldern: Sie belegen für sich nichts
  List<String> get pageButtons => [for (final e in _lastEls) if ('${e['label'] ?? ''}'.trim().isNotEmpty) '${e['label']}'];

  static const _askRounds = 3;

  /// Freigabe für einen heiklen Klick. Liefert (Element, '') oder (null, warum nicht geklickt wird).
  Future<(Map<String, dynamic>?, String)> _approve(BrowserDriver d, Map<String, dynamic> element, String label) async {
    var el = element;
    final log = commits;
    if (log != null && log.lookOnly) return (null, 'Jetzt wird nur nachgesehen: „$label“ klicke ich nicht. Lies die Seite und antworte.');
    final known = approvedLabel.isNotEmpty && approvedLabel == label;
    approvedLabel = '';
    justConfirmed = known;
    if (!known) {
      final prior = log?.before(label) ?? '';
      if (prior.isNotEmpty) {
        if (!await d.confirm('„$label“ noch einmal drücken?', prior)) {
          return (null, 'NICHT geklickt: „$label“ wurde in diesem Auftrag schon einmal gedrückt, und der Nutzer will es nicht noch einmal. Prüfe, ob es geklappt hat.');
        }
        justConfirmed = true;
      }
    }
    try {
      if (_lastText.isEmpty && _lastUrl.isEmpty) await _read(d);
      var seen = seenFor(label);
      approvalNote = seen.facts.isEmpty ? '' : 'Auf der Seite steht: ${seen.facts.take(4).join(' · ')}';
      for (var round = 1; ; round++) {
        if (allow != null) {
          final no = await _denied('submit', label);
          if (no != null) return (null, no);
        } else if (!justConfirmed && !await d.confirm('Im Browser klicken?', '„$label“\nDer Agent möchte diesen Knopf drücken.${approvalNote.isEmpty ? '' : '\n\n$approvalNote'}')) {
          return (null, 'Der Nutzer hat den Klick auf „$label“ abgelehnt. Frag, wie es weitergehen soll.');
        }
        // Das Ja gilt für das, was dastand: neu lesen und vergleichen
        await _read(d);
        final now = seenFor(label);
        if (el['id'] is int) {
          final id = seen.again(now, '${el['id']}');
          final fresh = id == null ? null : _lastEls.where((e) => '${e['id']}' == id).firstOrNull;
          if (fresh == null) return (null, 'NICHT geklickt: „$label“ ist nicht mehr da oder nicht mehr eindeutig – die Seite hat sich geändert.\n${await _snapshot(d)}');
          el = fresh;
        }
        final diff = seen.changes(now);
        if (diff.isEmpty) return (el, '');
        if (round >= _askRounds) {
          return (null, 'NICHT geklickt: Die Seite ändert sich laufend (${_short(diff.join('; '), 160)}). Übergib an den Nutzer, damit er „$label“ selbst drückt.');
        }
        justConfirmed = false;
        approvalNote = 'Seit deinem Ja hat sich die Seite geändert:\n${diff.take(5).join('\n')}';
        seen = now;
      }
    } finally {
      approvalNote = '';
      justConfirmed = false;
    }
  }

  static const _noData = 'Der Nutzer möchte hier keine gespeicherten Daten verwenden. Frag ihn nach den nötigen Angaben und trag sie mit type ein.';

  final SeenStore? seen;

  /// Datei aus dem Browser speichern (mit der Anmeldung der Seite) → Pfad; null = nicht möglich
  final Future<String?> Function(String url, String name)? download;

  String _lastUrl = '';
  String get _host => SitePolicy.hostOf(_lastUrl);

  Future<String?> _denied(String kind, String label) async {
    final a = allow;
    if (a == null) return null;
    if (await a(_host, kind, label)) return null;
    return kind == 'fill'
        ? 'Formulare ausfüllen ist auf $_host nicht freigegeben (Freigaben je Website). Sag dem Nutzer, was einzutragen wäre.'
        : 'Der Nutzer hat „$label“ auf $_host nicht freigegeben. Frag, wie es weitergehen soll.';
  }

  @override
  String get name => 'browser';
  @override
  String get title => 'Browser';
  @override
  String get keywords => 'browser öffne seite webseite klick klicke anmelden formular scroll navigieren surfen amazon shop';
  @override
  String get description =>
      'Bedient einen echten Browser, den der Nutzer sieht. action: "open" (target = Adresse), "search" (target = Webseite, '
      'text = Suchbegriffe; sucht über das Suchfeld der Seite), "click" (target = Nummer), "type" (target = Nummer, text; '
      'Enter nur bei Suchfeldern), "select" (target = Nummer, text = Option), "check" (Häkchen, text = ja/nein), '
      '"scroll" (target = "down"/"up"), "next" (nächste Ergebnisseite / „Weiter“), "back", "read", "form" (liest alle Formularfelder als F1, F2 … mit Beschriftung, '
      'Pflicht, Hinweis, ob ausgefüllt), "mark" (target = F-Nummer, text = kurze Erklärung: hebt das Feld für den Nutzer hervor), '
      '"collect" (sammelt alle Einträge der Ergebnisliste über mehrere Seiten als Tabelle; target = Seitenzahl, z. B. 3; '
      'text = "details" öffnet zusätzlich die Detailseiten, "neu" liefert nur bisher nicht gesehene Einträge), '
      '"autofill" (füllt das Formular aus „Meine Daten“ des Nutzers: Name, Adresse, E-Mail …), '
      '"locate" (trägt PLZ/Ort aus „Meine Daten“ in eine Orts-/Filialsuche ein und sucht – nie den Nutzer nach seinem Ort fragen), '
      '"download" (target = Nummer eines Links oder Adresse, text = Dateiname: speichert die Datei, z. B. eine Rechnung als PDF). '
      'type/select/check gehen auch mit F-Nummern. Nach jeder Aktion bekommst du die Seite mit nummerierten Elementen [n]. '
      'Nie Passwörter, Ausweis-, Sozialversicherungs- oder Zahlungsdaten eingeben (🔒-Felder trägt der Nutzer ein).';
  @override
  bool get requiresNetwork => true;
  @override
  List<ToolParam> get params => const [
        ToolParam('action', ParamType.enumeration, 'Was tun',
            values: ['open', 'search', 'click', 'type', 'select', 'check', 'scroll', 'next', 'back', 'read', 'form', 'mark', 'collect', 'autofill', 'locate', 'download']),
        ToolParam('target', ParamType.string, 'Adresse, Webseite oder Nummer des Elements'),
        ToolParam('text', ParamType.string, 'Text zum Eingeben oder Suchbegriffe (sonst leer)'),
      ];

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext ctx) async {
    final d = driver();
    if (d == null) throw ToolException('Der Browser ist nur verfügbar, wenn die App geöffnet ist');
    final action = (args['action'] ?? 'read').toString().trim().toLowerCase();
    final target = (args['target'] ?? '').toString().trim();
    final text = (args['text'] ?? '').toString();
    await ctx.ensureNetwork(switch (action) {
      'open' => 'Browser: $target öffnen',
      'search' => 'Browser: auf $target nach „$text“ suchen',
      _ => 'Browser bedienen',
    });
    Map<String, dynamic>? clicked;
    await d.show();
    switch (action) {
      case 'open' || 'goto' || 'navigate':
        final dest = _url(target);
        // Geräte im eigenen Netz (Router, NAS …) nur, wenn der Nutzer die Adresse selbst genannt hat
        if (isPrivateHost(dest.host) && !ctx.userRequest.toLowerCase().contains(dest.host.toLowerCase())) {
          throw ToolException('„${dest.host}“ liegt im lokalen Netz. Solche Adressen öffne ich nur, wenn der Nutzer sie selbst nennt.');
        }
        await d.open(dest);
        await d.settle();
        // Inhalte, die per JavaScript nachgeladen werden: kurz warten, bis Einträge da sind
        for (var i = 0; i < 3; i++) {
          final probe = await _read(d);
          if (((probe['cards'] as List?) ?? const []).length >= 3 || probe['captcha'] == true) break;
          await Future<void>.delayed(const Duration(milliseconds: 1500));
        }
        // text = worum es geht (z. B. „News zu Anthropic“): passende Einträge zuerst
        // „im Bereich Sport“, „Sportseite, Fußball-News“: über das Menü der Seite dorthin – die Startseite beantwortet das nicht
        final way = dest.path.isEmpty || dest.path == '/' ? await _toSection(d, '${ctx.userRequest} $text') : const <String>[];
        final r = await _snapshot(d,
            focus: way.isEmpty ? text.trim() : '',
            long: true,
            note: way.isEmpty ? '' : 'Rubrik geöffnet: ${way.join(' → ')}. Das ist ihr Inhalt.');
        if ((text.trim().isNotEmpty || way.isNotEmpty) && parseResultCards(r).isNotEmpty) ctx.answerNow = true;
        return r;
      case 'search':
        if (text.trim().isEmpty) throw ToolException('text (Suchbegriffe) fehlt');
        d.showActivity('sucht auf ${_short(target, 30)} nach „${_short(text)}“');
        final r = await _search(d, target, text.trim());
        // Genug Treffer → direkt antworten statt weiterzuklicken
        if (parseResultCards(r).length >= 3) ctx.answerNow = true;
        return r;
      case 'click':
        var el = await _element(d, target);
        final label = (el['label'] ?? '').toString();
        if (_paymentLabel.hasMatch(label)) {
          approvedLabel = '';
          if (commits?.lookOnly ?? false) return 'Jetzt wird nur nachgesehen: „$label“ klicke ich nicht. Lies die Seite und antworte.';
          // Bezahlen/Kaufen: immer der Mensch – Belvin drückt diesen Knopf nie
          final ok = await d.handOver('💳 Zahlung machst du selbst: „$label“. Prüfe Betrag und Angaben, bezahle im Browser '
              'und tippe dann auf „Weiter“ (oder „Abbrechen“).');
          if (ok) await commits?.mark(label);
          return _snapshot(d,
              note: ok
                  ? 'Der Nutzer hat die Zahlung („$label“) selbst übernommen. Prüfe die Seite (Bestätigung?) und sag, wie es weitergeht.'
                  : 'Der Nutzer hat die Zahlung abgebrochen. Frag, wie es weitergehen soll.');
        }
        if (_riskyLabel.hasMatch(label) || approvedLabel == label) {
          final (ok, why) = await _approve(d, el, label);
          if (ok == null) return why;
          el = ok;
          await commits?.mark(label);
        }
        final submit = _riskyLabel.hasMatch(label) || '${el['type'] ?? ''}' == 'submit';
        await _point(d, el, submit ? 'sendet ab: „${_short(label)}“' : 'klickt „${_short(label)}“');
        await _clickFx(d);
        clicked = el;
        await _act(d, _actJs(_num(el['id']), 'click', '', false, _attr(el)));
      case 'next' || 'weiter':
        final n = _decode(await d.eval(browserNextButtonJs));
        if (n['ok'] != true) return 'Keine „Weiter“-/Nächste-Seite-Schaltfläche gefunden. ${await _snapshot(d)}';
        if (n['nav'] != true) {
          final el = <String, dynamic>{'id': 1, 'label': n['label']};
          d.showActivity('blättert weiter: „${_short(n['label'])}“');
          if (d.showActions) {
            await d.eval(browserPointJs('data-jnext', 1, 'blättert weiter'));
            await Future<void>.delayed(const Duration(milliseconds: 650));
            await _clickFx(d);
          }
          await _act(d, _actJs(1, 'click', '', false, 'data-jnext'));
          el.clear();
        }
      case 'type' || 'fill':
        final el = await _element(d, target);
        if (el['secret'] != 1) {
          final no = await _denied('fill', '${el['label'] ?? ''}');
          if (no != null) return no;
        }
        if (el['secret'] == 1) {
          if (_attr(el) == 'data-jfid') await d.eval(browserMarkJs(_num(el['id']), 'Bitte hier selbst eintragen – Belvin liest das nicht.'));
          await d.handOver('🔒 Gib „${el['label'] ?? 'dieses Feld'}“ selbst im Browser ein (Passwort, Ausweis-, SV- oder Zahlungsdaten) '
              'und tippe dann auf „Weiter“. Belvin liest diese Felder nie – die KI sieht die Angabe nicht.');
          return _attr(el) == 'data-jfid' ? await _form(d, note: 'Der Nutzer hat ${el['id']} selbst ausgefüllt.') : _snapshot(d, note: 'Der Nutzer hat das Feld selbst ausgefüllt.');
        }
        // Enter nur bei Suchfeldern – in Formularen würde Enter vorzeitig absenden
        await _point(d, el, 'tippt in „${_short(el['label'] ?? 'Feld')}“');
        if (d.showActions && text.isNotEmpty) {
          try {
            await d.eval(browserTypeFxJs(_attr(el), _num(el['id']), text));
            await Future<void>.delayed(Duration(milliseconds: typingMs(text).clamp(200, 1900)));
          } catch (_) {}
        }
        if (el['search'] == 1 && _attr(el) == 'data-jid') {
          final note = await _typeSearch(d, el, text);
          if (note != null) return _format(await _read(d), note: note);
        } else {
          await _act(d, _actJs(_num(el['id']), 'type', text, false, _attr(el)));
        }
        if (_attr(el) == 'data-jfid') return _form(d, note: '${el['id']} eingetragen.');
      case 'select':
        final el = await _element(d, target);
        final noSel = await _denied('fill', '${el['label'] ?? ''}');
        if (noSel != null) return noSel;
        await _point(d, el, 'wählt „${_short(text)}“');
        await _clickFx(d);
        await _act(d, _actJs(_num(el['id']), 'select', text, false, _attr(el)));
        if (_attr(el) == 'data-jfid') return _form(d, note: '${el['id']}: „$text“ gewählt.');
      case 'check':
        final el = await _element(d, target);
        await _point(d, el, 'setzt Häkchen bei „${_short(el['label'] ?? '')}“');
        await _clickFx(d);
        await _act(d, _actJs(_num(el['id']), 'check', text, false, _attr(el)));
        if (_attr(el) == 'data-jfid') return _form(d, note: '${el['id']}: Häkchen ${RegExp(r'^(nein|no|false|aus|0)$', caseSensitive: false).hasMatch(text.trim()) ? 'entfernt' : 'gesetzt'}.');
      case 'form' || 'formular':
        return _form(d);
      case 'autofill' || 'ausfüllen':
        return _autofill(d);
      case 'login' || 'anmelden':
        return _login(d);
      case 'locate' || 'standort':
        return _locate(d, target);
      case 'collect' || 'sammeln':
        final r = await _collect(d, int.tryParse(target.replaceAll(RegExp(r'[^0-9]'), '')) ?? 3, text.toLowerCase(), ctx.userRequest);
        ctx.answerNow = true;
        return r;
      case 'download' || 'herunterladen':
        d.showActivity('lädt herunter${text.trim().isEmpty ? '' : ': ${_short(text)}'}');
        if (d.showActions) {
          try {
            await d.eval(browserSayJs('lädt herunter${text.trim().isEmpty ? '' : ': ${_short(text)}'}'));
          } catch (_) {}
        }
        return _download(d, target, text, ctx);
      case 'mark' || 'zeigen':
        final el = await _element(d, target.toUpperCase().startsWith('F') ? target : 'F$target');
        await _act(d, browserMarkJs(_num(el['id']), text.trim()));
        ctx.answerNow = true;
        return '${el['id']} „${el['label']}“ ist im Browser hervorgehoben${text.trim().isEmpty ? '' : ' mit der Erklärung „${text.trim()}“'}. '
            'Sag dem Nutzer kurz, was er dort eintragen soll.';
      case 'scroll':
        final up = target.toLowerCase().contains('up') || target.toLowerCase().contains('hoch');
        d.showActivity(up ? 'scrollt nach oben' : 'scrollt nach unten');
        await d.eval(d.showActions
            ? browserScrollFxJs(up)
            : '(function(){window.scrollBy(0,${up ? '-' : ''}Math.round(innerHeight*0.8));return "{}";})()');
        await Future<void>.delayed(Duration(milliseconds: d.showActions ? 700 : 400));
      case 'back':
        d.showActivity('geht zurück');
        await d.back();
      case 'reload' || 'neu_laden':
        if (_lastUrl.isEmpty) throw ToolException('Es ist noch keine Seite offen.');
        d.showActivity('lädt die Seite neu');
        await d.open(Uri.parse(_lastUrl));
      case 'read' || 'snapshot':
        break;
      default:
        throw ToolException('Unbekannte action „$action“');
    }
    if (action != 'read' && action != 'snapshot' && action != 'scroll') await d.settle();
    final before = _sig;
    final beforeY = lastScrollY;
    var out = await _snapshot(d);
    if (action == 'click' || action == 'select' || action == 'check' || action == 'back') {
      // Inhalte kommen oft erst kurz nach dem Klick (Trefferlisten, nächster Schritt): warten, bis die Seite zur Ruhe kommt
      for (var i = 0; i < 4; i++) {
        final s0 = _sig;
        await Future<void>.delayed(Duration(milliseconds: i == 0 ? 700 : 600));
        out = await _snapshot(d);
        if (_sig == s0) break;
      }
    }
    if (action == 'click' && _sig == before && before.isNotEmpty && clicked != null) {
      final label = _short('${clicked['label'] ?? ''}');
      final href = Uri.tryParse('${clicked['href'] ?? ''}');
      final here = Uri.tryParse(_lastUrl);
      if ((lastScrollY - beforeY).abs() > 120) {
        // Sprungmarke: Der Link hat nur zu einem anderen Abschnitt derselben Seite gescrollt
        return 'Der Klick auf „$label“ ist zu einem anderen Abschnitt DERSELBEN Seite gesprungen (kein Seitenwechsel). '
            'Lies, was jetzt zu sehen ist, und mach dort weiter – denselben Link nicht noch einmal klicken.\n$out';
      }
      if (href != null && here != null && (href.scheme == 'https' || href.scheme == 'http') && href.removeFragment() != here.removeFragment() &&
          (!isPrivateHost(href.host) || isPrivateHost(here.host))) {
        // Link, der beim Klicken nichts tut (neues Fenster, per Skript abgefangen): Ziel direkt öffnen
        await d.open(href);
        await d.settle();
        out = await _snapshot(d);
        if (_sig != before) return 'Der Link „$label“ hat beim Klicken nichts getan – sein Ziel wurde direkt geöffnet.\n$out';
      } else if (href != null && here != null && href.hasFragment && href.removeFragment() == here.removeFragment()) {
        out = 'HINWEIS: „$label“ ist nur eine Sprungmarke auf dieser Seite (#${href.fragment}) und führt nirgendwohin. '
            'Der Inhalt dazu steht schon auf der Seite – lies den Text (z. B. ob es überhaupt freie Termine gibt) oder scroll; '
            'gibt es dort nichts zum Auswählen, sag das dem Nutzer.\n$out';
        return out;
      }
    }
    if ((action == 'click' || action == 'next' || action == 'weiter') && _sig == before && before.isNotEmpty) {
      out = 'HINWEIS: Nach dem Klick hat sich auf der Seite nichts sichtbar verändert. Nicht denselben Knopf noch einmal – '
          'nimm ein anderes Element (z. B. die Kachel/den Text daneben oder ein „Fenster“-Element) oder scroll; '
          'erst wenn wirklich nichts geht, frag den Nutzer.\n$out';
    }
    return out;
  }

  String _sig = '';

  static Uri _url(String target) {
    var t = target.trim();
    if (t.isEmpty) throw ToolException('target (Adresse) fehlt');
    if (!t.contains('://')) {
      if (!t.contains('.')) t = normalizeSite(t);
      t = 'https://$t';
    }
    final u = Uri.tryParse(t);
    if (u == null || !(u.scheme == 'https' || u.scheme == 'http') || u.host.isEmpty) {
      throw ToolException('„$target“ ist keine gültige Adresse');
    }
    return u;
  }

  Future<String> _search(BrowserDriver d, String site, String q) async {
    final s = normalizeSite(site);
    final tpl = siteSearchTemplates[s];
    if (tpl != null) {
      await d.open(Uri.parse(tpl.replaceAll('{q}', Uri.encodeQueryComponent(q))));
      return _snapshot(d, note: 'Auf $s nach „$q“ gesucht.');
    }
    await d.open(_url(site));
    var snap = await _read(d);
    if (snap['captcha'] == true) snap = await _captcha(d);
    final els = (snap['els'] as List).cast<Map<String, dynamic>>();
    final field = els.where((e) => e['kind'] == 'input' && e['search'] == 1).firstOrNull ??
        els.where((e) => e['kind'] == 'input' && (e['type'] == 'text' || e['type'] == 'input') && e['secret'] != 1).firstOrNull;
    if (field == null) {
      return _format(snap, note: 'Kein Suchfeld gefunden. Such selbst einen passenden Link oder Knopf (z. B. Lupe) und klicke ihn.');
    }
    await _point(d, field, 'tippt „${_short(q)}“ ins Suchfeld');
    if (d.showActions) {
      try {
        await d.eval(browserTypeFxJs('data-jid', field['id'] as int, q));
        await Future<void>.delayed(Duration(milliseconds: typingMs(q).clamp(200, 1900)));
      } catch (_) {}
    }
    await _act(d, _actJs(field['id'] as int, 'type', q, true));
    await d.settle();
    return _snapshot(d, note: 'Suchfeld [${field['id']}] ausgefüllt und abgeschickt.');
  }

  /// Zeigen, was gleich passiert: Leiste, Zeiger zum Element, Umrandung. Danach kurz warten, damit man es sieht.
  static Future<void> _point(BrowserDriver d, Map<String, dynamic> el, String status) async {
    d.showActivity(status);
    if (!d.showActions) return;
    try {
      await d.eval(browserPointJs(_attr(el), _num(el['id']), status));
      await Future<void>.delayed(const Duration(milliseconds: 650));
    } catch (_) {}
  }

  static Future<void> _clickFx(BrowserDriver d) async {
    if (!d.showActions) return;
    try {
      await d.eval(browserClickFxJs);
      await Future<void>.delayed(const Duration(milliseconds: 220));
    } catch (_) {}
  }

  static String _short(Object? s, [int n = 40]) {
    final t = (s ?? '').toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length > n ? '${t.substring(0, n - 1)}…' : t;
  }

  static Future<void> _act(BrowserDriver d, String js) async {
    final r = _decode(await d.eval(js));
    if (r['ok'] != true) throw ToolException((r['error'] ?? 'Aktion fehlgeschlagen').toString());
  }

  static int _num(Object? id) => id is int ? id : int.parse(id.toString().replaceAll(RegExp(r'[^0-9]'), ''));
  static String _attr(Map<String, dynamic> el) => el['id'] is String && (el['id'] as String).startsWith('F') ? 'data-jfid' : 'data-jid';

  List<Map<String, dynamic>> _lastFields = const [];

  /// Formular lesen (Felder F1 …), merken und als Text liefern
  Future<String> _form(BrowserDriver d, {String note = ''}) async {
    final f = _decode(await d.eval(browserFormJs));
    _lastFields = ((f['fields'] as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();
    lastForm = f;
    return '${note.isEmpty ? '' : '$note\n'}${formatForm(f)}';
  }

  /// Zuletzt gelesenes Formular (für Begleiten: Fortschritt, Prüfen vor dem Absenden)
  Map<String, dynamic>? lastForm;

  /// Formular aus „Meine Daten“ füllen – die Werte gehen nie ans Modell, nur welche Felder gefüllt wurden.
  Future<String> _autofill(BrowserDriver d) async {
    final data = await _data('Formular auf ${_host.isEmpty ? 'dieser Seite' : _host} ausfüllen');
    if (data == null) return _noData;
    if (data.values.every((v) => v.trim().isEmpty)) {
      return '„Meine Daten“ sind noch leer. Sag dem Nutzer: Einstellungen → Meine Daten (Name, Adresse, E-Mail …) einmal ausfüllen.';
    }
    await _form(d);
    final plan = autofillPlan(_lastFields, data);
    if (plan.isEmpty) return '${await _form(d, note: 'Kein Feld passt zu „Meine Daten“.')}';
    if (_lastUrl.isEmpty) await _read(d);
    final no = await _denied('fill', 'Formular mit „Meine Daten“ ausfüllen');
    if (no != null) return no;
    final done = <String>[];
    for (final e in plan.entries) {
      final f = _lastFields.where((x) => x['id'] == e.key).firstOrNull;
      if (f == null) continue;
      try {
        final isSelect = '${f['type']}' == 'select';
        await _act(d, _actJs(_num(e.key), isSelect ? 'select' : 'type', e.value, false, 'data-jfid'));
        done.add('${e.key} „${f['label']}“');
      } catch (_) {}
    }
    return _form(d,
        note: done.isEmpty
            ? 'Ausfüllen aus „Meine Daten“ hat nicht geklappt.'
            : 'Aus „Meine Daten“ ausgefüllt (die Werte sieht nur der Nutzer): ${done.join(', ')}. '
                'Prüfe, was noch offen ist; 🔒-Felder trägt der Nutzer selbst ein, absenden tut der Nutzer.');
  }

  /// Mit den Zugangsdaten aus dem Tresor anmelden (Benutzername + Passwort direkt in die Felder).
  Future<String> _login(BrowserDriver d) async {
    final use = useLogin;
    if (use == null) return 'FEHLGESCHLAGEN: Anmelden aus dem Tresor ist hier nicht eingerichtet.';
    if (_lastUrl.isEmpty) await _read(d);
    await _form(d);
    final pw = _lastFields.where((f) => '${f['type']}' == 'password').firstOrNull;
    if (pw == null) return 'FEHLGESCHLAGEN: Auf dieser Seite ist kein Passwortfeld.';
    final cred = await use(_host);
    if (cred == null) {
      return 'FEHLGESCHLAGEN: Für $_host liegt keine Anmeldung im Tresor oder der Nutzer hat nicht bestätigt. Übergib die Anmeldung an den Nutzer (uebergabe).';
    }
    final idx = _lastFields.indexOf(pw);
    final user = [
      for (final f in _lastFields.take(idx))
        if ('${f['kind']}' == 'input' && const {'email', 'text', 'input', 'tel', ''}.contains('${f['type'] ?? ''}')) f
    ].lastOrNull;
    d.showActivity('meldet dich an (Tresor)');
    if (user != null && cred.$1.isNotEmpty) await _act(d, _actJs(_num(user['id']), 'type', cred.$1, false, 'data-jfid'));
    await _act(d, _actJs(_num(pw['id']), 'type', cred.$2, false, 'data-jfid'));
    return _form(d,
        note: 'Anmeldedaten aus dem Tresor eingetragen (der Nutzer hat mit Fingerabdruck/Code bestätigt; die Werte sieht die KI nicht). '
            'Jetzt auf den Knopf zum Anmelden klicken.');
  }

  /// In ein Suchfeld tippen: Erscheinen Vorschläge oder Treffer von selbst, bleibt es dabei (das Modell wählt aus);
  /// sonst Enter. Rückgabe: Hinweis fürs Modell, wenn Vorschläge/Treffer erschienen sind.
  Future<String?> _typeSearch(BrowserDriver d, Map<String, dynamic> el, String text) async {
    final before = _sig;
    final label = '${el['label']}';
    await _act(d, _actJs(_num(el['id']), 'type', text, false));
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await _read(d);
    if (_sig != before) {
      return 'Getippt. Unter dem Feld sind Vorschläge oder Treffer erschienen – klick jetzt den passenden Eintrag an (nicht noch einmal tippen oder „Suche“ drücken).';
    }
    // nichts erschienen: Enter drücken (Feld nach dem Neu-Lesen wiederfinden)
    final again = _lastEls.where((e) => e['kind'] == 'input' && '${e['label']}' == label).firstOrNull;
    if (again != null) {
      await _act(d, _actJs(_num(again['id']), 'type', text, true));
      await d.settle();
    }
    return null;
  }

  /// Ob die Seite ganz oben / ganz unten steht (für „Scrollen bringt nichts mehr“)
  int lastScrollY = 0;

  /// Fehlermeldungen, die die Seite gerade zeigt (Formularprüfung)
  List<String> lastErrors = const [];

  /// Was auf der Seite noch gegen „fertig“ spricht: Fehlermeldungen, fehlerhafte oder leere Pflichtfelder.
  List<String> get openIssues => [
        ...lastErrors,
        for (final e in _lastEls)
          if ((e['kind'] == 'input' || e['kind'] == 'select') && e['search'] != 1 && (e['err'] == 1 || (e['req'] == 1 && e['filled'] != 1)))
            'Feld „${e['label']}“ ${e['err'] == 1 ? 'ist fehlerhaft' : 'ist leer (Pflicht)'}',
      ];

  /// Orts-/Filialsuche („Salon in deiner Nähe“, PLZ-Suche): PLZ und Ort aus „Meine Daten“ eintragen und suchen.
  Future<String> _locate(BrowserDriver d, [String target = '']) async {
    if (_lastUrl.isEmpty) await _read(d);
    final data = await _data('Standort-Suche auf ${_host.isEmpty ? 'dieser Seite' : _host} (PLZ/Ort)');
    if (data == null) return _noData;
    final place = [data['plz'] ?? '', data['ort'] ?? ''].map((x) => x.trim()).where((x) => x.isNotEmpty).join(' ');
    if (place.isEmpty) {
      return 'In „Meine Daten“ stehen weder PLZ noch Ort. Frag den Nutzer nach PLZ oder Ort und trag es mit action type ins Suchfeld ein.';
    }
    final snap = await _read(d);
    // Das Modell nennt das Feld (Nummer) – sonst das Feld, das nach Ort/PLZ/Adresse aussieht, sonst das einzige Suchfeld
    final wanted = RegExp(r'\d+').firstMatch(target)?.group(0);
    bool usable(Map<String, dynamic> e) =>
        e['kind'] == 'input' && e['secret'] != 1 && !const {'password', 'email', 'checkbox', 'radio', 'file'}.contains('${e['type'] ?? ''}');
    final searches = [for (final e in _lastEls) if (usable(e) && e['search'] == 1) e];
    final el = (wanted == null ? null : _lastEls.where((e) => '${e['id']}' == wanted && usable(e)).firstOrNull) ??
        locationField(_lastEls) ??
        (searches.length == 1 ? searches.first : null);
    if (el == null) {
      return _format(snap,
          note: 'FEHLGESCHLAGEN: Kein Orts-Suchfeld gefunden. Gib bei mein_ort die Nummer des Feldes als ziel an – '
              'oder scrolle, bis das Feld zu sehen ist.');
    }
    final no = await _denied('fill', 'Ort aus „Meine Daten“ in die Suche eintragen');
    if (no != null) return no;
    await _point(d, el, 'sucht in deiner Nähe');
    final before = _sig;
    final label = '${el['label']}';
    final hit = await _typeSearch(d, el, place);
    if (hit == null) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      await _read(d);
      if (_sig == before) {
        // Enter hat nichts ausgelöst: den Such-Knopf neben dem Feld drücken
        final again = _lastEls.where((e) => e['kind'] == 'input' && '${e['label']}' == label).firstOrNull;
        try {
          await d.eval(_searchButtonJs(_num((again ?? el)['id'])));
          await d.settle();
          await Future<void>.delayed(const Duration(milliseconds: 1500));
        } catch (_) {}
      }
    }
    return _snapshot(d,
        note: 'PLZ/Ort aus „Meine Daten“ ins Suchfeld „${el['label']}“ eingetragen und gesucht (den Wert sieht nur der Nutzer). '
            'Wähl jetzt den passenden Eintrag oder Vorschlag (der erste ist meist der nächste) und klick dort weiter Richtung Ziel.');
  }

  /// Ergebnisliste über mehrere Seiten sammeln (optional mit Detailseiten) → Tabelle
  Future<String> _collect(BrowserDriver d, int pages, String mode, [String question = '']) async {
    final clock = Stopwatch()..start();
    pages = pages.clamp(1, 10);
    final details = mode.contains('detail');
    final onlyNew = mode.contains('neu') || mode.contains('new');
    final start = _lastUrl.isNotEmpty ? _lastUrl : ((await _read(d))['url'] ?? '').toString();
    final items = <PageItem>[];
    final seenLinks = <String>{};
    var read = 0;
    for (var p = 0; p < pages; p++) {
      final snap = await _read(d);
      read++;
      for (final c in ((snap['cards'] as List?) ?? const []).cast<Map<String, dynamic>>()) {
        final link = cleanLink((c['link'] ?? '').toString());
        final title = (c['title'] ?? '').toString();
        if (link.isEmpty || isJunkLink(link, title) || isEngineChrome(link, from: '${snap['url'] ?? ''}') || !seenLinks.add(link)) continue;
        items.add(PageItem(title, link, (c['image'] ?? '').toString(),
            summary: (c['price'] ?? '').toString().isNotEmpty ? 'Preis: ${c['price']}' : (c['desc'] ?? '').toString()));
      }
      if (p == pages - 1) break;
      final next = _decode(await d.eval(browserNextPageJs));
      if (next['ok'] != true) break;
      await d.settle();
    }
    var list = items;
    var newNote = '';
    // Trefferseite einer Suchmaschine: Anzeigen, Navigation und Doppeltes raus, bevor etwas geöffnet wird
    if (isSearchEngine(start)) {
      final searched = Uri.tryParse(start)?.queryParameters['q'] ?? '';
      final titles = <String>{};
      final fits = [for (final i in items) if (fitsTopic(i.title, i.summary, query: searched, question: question) && titles.add(i.title.toLowerCase().trim())) i];
      if (fits.isNotEmpty) {
        if (fits.length < items.length) newNote = '${items.length - fits.length} unpassende oder doppelte Treffer weggelassen.';
        list = fits;
      }
    }
    final store = seen;
    if (onlyNew && store != null) {
      final key = Uri.tryParse(start)?.replace(fragment: '').toString() ?? start;
      final old = await store.load(key);
      list = [for (final i in list) if (!old.contains(i.link)) i];
      await store.save(key, {...old, ...items.map((i) => i.link)});
      newNote = old.isEmpty
          ? 'Erster Durchlauf: alle ${items.length} Einträge gemerkt – ab jetzt kommen nur neue.'
          : '${list.length} neue von ${items.length} Einträgen (bisher gesehene ausgelassen).';
    }
    // Detailseiten: Preis, Verfügbarkeit, Merkmale
    final facts = <String, Map<String, dynamic>>{};
    if (details && list.isNotEmpty) {
      for (final i in list.take(8)) {
        // nur so viele Seiten, wie ins Zeitlimit passen – sonst wäre alles verloren und der Browser liefe trotzdem weiter
        if (clock.elapsed > const Duration(seconds: 12)) break;
        try {
          await d.open(Uri.parse(i.link));
          await d.settle();
          facts[i.link] = _decode(await d.eval(browserDetailJs));
        } catch (_) {}
      }
      try {
        await d.open(Uri.parse(start));
      } catch (_) {}
    }
    final keys = <String>[];
    for (final f in facts.values) {
      for (final k in ((f['facts'] as Map?) ?? const {}).keys) {
        if (!keys.contains('$k') && keys.length < 4) keys.add('$k');
      }
    }
    String cell(String s) => s.replaceAll('|', '/').replaceAll('\n', ' ').trim();
    final b = StringBuffer()
      ..writeln('Gesammelt: ${list.length} Einträge von $read Seite${read == 1 ? '' : 'n'} ($start).${newNote.isEmpty ? '' : ' $newNote'}')
      ..writeln()
      ..writeln('| Nr | Titel | Preis | ${details ? 'Verfügbar | ${keys.map(cell).join(' | ')}${keys.isEmpty ? '' : ' | '}' : ''}Link |')
      ..writeln('|---|---|---|${details ? '---|${'---|' * keys.length}' : ''}---|');
    var n = 0;
    for (final i in list.take(60)) {
      n++;
      final f = facts[i.link];
      final price = (f?['price'] ?? '').toString().isNotEmpty ? '${f!['price']}' : i.summary.replaceFirst('Preis: ', '');
      final ff = (f?['facts'] as Map?) ?? const {};
      b.writeln('| $n | ${cell(i.title)} | ${cell(price.length > 40 ? '' : price)} | '
          '${details ? '${cell('${f?['availability'] ?? ''}')} | ${keys.map((k) => cell('${ff[k] ?? ''}')).join(' | ')}${keys.isEmpty ? '' : ' | '}' : ''}'
          '${i.link} |');
    }
    if (list.isEmpty) b.writeln('(keine ${onlyNew ? 'neuen ' : ''}Einträge)');
    b
      ..writeln()
      ..writeln('Gib die Tabelle (oder eine passende Auswahl) dem Nutzer aus – Links dürfen in der Tabelle stehen.');
    if (list.isNotEmpty) b..write(moreCardsMarker)..write(formatCardItems(list.take(40)));
    return b.toString().trim();
  }

  /// Datei speichern (Link-Nummer oder Adresse)
  Future<String> _download(BrowserDriver d, String target, String name, ToolContext ctx) async {
    final dl = download;
    if (dl == null) throw ToolException('Herunterladen geht hier nicht');
    var url = target.trim();
    if (!url.contains('://')) {
      final el = await _element(d, target);
      url = (el['href'] ?? '').toString();
      if (name.trim().isEmpty) name = (el['label'] ?? '').toString();
      if (url.isEmpty) throw ToolException('[${el['id']}] ist kein Link mit Adresse – klicke ihn oder nimm einen anderen');
    }
    final path = await dl(url, name.trim().isEmpty ? 'Datei' : name.trim());
    if (path == null) throw ToolException('Download fehlgeschlagen (Datei nicht erreichbar oder zu groß)');
    final file = path.split(RegExp(r'[/\\]')).last;
    final kind = file.toLowerCase().endsWith('.pdf') ? 'pdf' : (RegExp(r'\.(png|jpe?g|webp)$').hasMatch(file.toLowerCase()) ? 'image' : 'file');
    ctx.onArtifact(Artifact(title: file, kind: kind == 'file' ? 'pdf' : kind, content: path));
    return 'Gespeichert: $file. Weiter mit dem nächsten Schritt (oder fertig).';
  }

  Future<Map<String, dynamic>> _element(BrowserDriver d, String target) async {
    if (RegExp(r'^\s*F\d+\s*$', caseSensitive: false).hasMatch(target)) {
      if (_lastFields.isEmpty) await _form(d);
      final fid = 'F${target.replaceAll(RegExp(r'[^0-9]'), '')}';
      final f = _lastFields.where((e) => e['id'] == fid).firstOrNull;
      if (f == null) throw ToolException('Feld $fid gibt es nicht – Formular neu lesen (action form)');
      return f;
    }
    final id = int.tryParse(target.replaceAll(RegExp(r'[^0-9]'), ''));
    if (id == null) throw ToolException('target muss die Nummer eines Elements sein, z. B. 3');
    var els = _lastEls;
    if (els.isEmpty) els = ((await _read(d))['els'] as List).cast<Map<String, dynamic>>();
    final el = els.where((e) => e['id'] == id).firstOrNull;
    if (el == null) throw ToolException('Element [$id] gibt es nicht – lies die Seite neu (action read)');
    return el;
  }

  List<Map<String, dynamic>> _lastEls = const [];

  /// Elemente der zuletzt gelesenen Seite (für Begleiten: Weg zum Formular selbst finden)
  List<Map<String, dynamic>> get lastElements => _lastEls;

  Future<Map<String, dynamic>> _read(BrowserDriver d) async {
    var snap = _decode(await d.eval(browserSnapshotJs));
    _sig = '${snap['url']}|${(snap['text'] ?? '').toString().hashCode}|${(snap['els'] as List?)?.length}';
    lastScrollY = (snap['scrollY'] as num?)?.toInt() ?? 0;
    lastErrors = [for (final x in (snap['errors'] as List? ?? const [])) '$x'];
    // Seite noch nicht fertig aufgebaut (oder Browser gerade erst erstellt) → kurz warten, nochmal
    for (var i = 0; i < 3 && ((snap['els'] as List?) ?? const []).isEmpty && (snap['text'] ?? '').toString().length < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      snap = _decode(await d.eval(browserSnapshotJs));
    }
    _lastEls = ((snap['els'] as List?) ?? const []).cast<Map<String, dynamic>>();
    _lastUrl = (snap['url'] ?? _lastUrl).toString();
    _lastText = (snap['text'] ?? '').toString();
    return snap;
  }

  Future<Map<String, dynamic>> _captcha(BrowserDriver d) async {
    final ok = await d.handOver('Die Seite will eine Sicherheitsabfrage (Captcha). Bitte löse sie und tippe dann auf „Weiter“.');
    if (!ok) throw ToolException('Sicherheitsabfrage nicht gelöst – der Nutzer hat abgebrochen');
    await d.settle();
    return _read(d);
  }

  /// Folgt bis zu drei Menü-Links, die der Nutzer beim Namen nennt. Liefert den Weg („Sport“, „Fußball“).
  Future<List<String>> _toSection(BrowserDriver d, String request) async {
    final way = <String>[];
    try {
      var words = sectionWords(request);
      while (way.length < 3 && words.isNotEmpty) {
        final hit = sectionLink(_lastEls, words, _lastUrl);
        if (hit == null) break;
        words = [for (final w in words) if (w != hit.$1) w];
        d.showActivity('öffnet „${_short(hit.$2)}“');
        await d.open(hit.$3);
        await d.settle();
        await _read(d);
        way.add(hit.$2);
      }
    } on ToolException {
      // Seite lässt sich gerade nicht lesen: mit dem weitermachen, was offen ist
    }
    return way;
  }

  Future<String> _snapshot(BrowserDriver d, {String note = '', String focus = '', bool long = false}) async {
    var snap = await _read(d);
    if (snap['captcha'] == true) snap = await _captcha(d);
    return _format(snap, note: note, focus: focus, long: long);
  }

  static Map<String, dynamic> _decode(String raw) {
    Object? v = raw;
    // Android liefert das Ergebnis doppelt als JSON-Text
    for (var i = 0; i < 3 && v is String; i++) {
      try {
        v = jsonDecode(v);
      } catch (_) {
        break;
      }
    }
    if (v is Map<String, dynamic>) return v;
    throw ToolException('Seite konnte nicht gelesen werden');
  }

  /// Seite als Text für das Modell; Karten nach dem Marker nur fürs Karussell.
  static String formatSnapshot(Map<String, dynamic> snap, {String note = ''}) => _format(snap, note: note);

  static String _format(Map<String, dynamic> snap, {String note = '', String focus = '', bool long = false}) {
    final b = StringBuffer();
    if (note.isNotEmpty) b.writeln(note);
    b.writeln('Seite: ${snap['title'] ?? ''} (${snap['url'] ?? ''})');
    final cards = [
      for (final c in ((snap['cards'] as List?) ?? const []).cast<Map<String, dynamic>>())
        if (!isJunkLink((c['link'] ?? '').toString(), (c['title'] ?? '').toString()) && !isEngineChrome((c['link'] ?? '').toString(), from: '${snap['url'] ?? ''}'))
          PageItem((c['title'] ?? '').toString(), cleanLink((c['link'] ?? '').toString()), (c['image'] ?? '').toString(),
              summary: (c['price'] ?? '').toString().isNotEmpty ? 'Preis: ${c['price']}' : (c['desc'] ?? '').toString()),
    ];
    if (focus.isNotEmpty) {
      // Passende Einträge nach vorne, der Rest danach (fürs Karussell)
      final hit = relevantItems(cards, focus);
      if (hit.isNotEmpty) {
        cards
          ..removeWhere(hit.contains)
          ..insertAll(0, hit);
      }
    }
    if (cards.isNotEmpty) {
      b.writeln('Treffer (der Nutzer sieht sie als Karten):');
      b.write(formatCardItems(cards.take(5)));
    }
    b.writeln('Elemente:');
    for (final e in ((snap['els'] as List?) ?? const []).cast<Map<String, dynamic>>().take(95)) {
      final kind = switch (e['kind']) {
        'frame' => 'Fenster',
        'input' => e['search'] == 1 ? 'Suchfeld' : (e['secret'] == 1 ? 'Geheimfeld (nicht ausfüllen)' : 'Eingabe'),
        'link' => 'Link',
        'select' => 'Auswahl',
        'checkbox' => 'Kästchen${e['checked'] == true ? ' ✓' : ''}',
        'radio' => 'Option${e['checked'] == true ? ' ●' : ''}',
        _ => 'Knopf',
      };
      var extra = e['kind'] == 'select' ? ' (${(e['options'] as List?)?.take(6).join(' | ')})' : '';
      if ((e['kind'] == 'input' && e['search'] != 1) || e['kind'] == 'select') {
        extra += e['err'] == 1
            ? ' – FEHLER: Eingabe fehlt oder ist ungültig'
            : e['filled'] == 1
                ? ' – ausgefüllt'
                : (e['req'] == 1 ? ' – LEER (Pflichtfeld)' : ' – leer');
      }
      b.writeln('[${e['id']}] $kind „${e['label']}“$extra${e['dlg'] == 1 ? ' (im offenen Fenster)' : ''}'
          '${e['pos'] == 'up' ? ' (weiter oben)' : e['pos'] == 'down' ? ' (weiter unten)' : ''}');
    }
    final errs = [for (final x in (snap['errors'] as List? ?? const [])) '$x'];
    if (errs.isNotEmpty) b.writeln('FEHLERMELDUNGEN AUF DER SEITE: ${errs.join(' | ')}');
    if (snap['more'] == true) b.writeln('(weiter unten gibt es mehr – action scroll)');
    if (looksLikeLogin(snap)) {
      b.writeln('ANMELDUNG: Das ist eine Anmeldeseite (z. B. ID Austria, Passkey, Passwort). Der Nutzer meldet sich selbst an – '
          'übergib an ihn (Werkzeug begleiten, aktion uebergabe – sonst bitte ihn, sich im Browser anzumelden) statt etwas einzutippen.');
    }
    final text = (snap['text'] ?? '').toString();
    final stems = focus.isEmpty ? const <String>[] : queryStems(focus);
    if (stems.isNotEmpty) {
      // Sätze der Seite, die zum Thema passen
      final hits = [
        for (final m in RegExp(r'[^.!?]{20,300}[.!?]?').allMatches(text))
          if (stems.any(m.group(0)!.toLowerCase().contains)) m.group(0)!.trim(),
      ];
      b.writeln(hits.isEmpty
          ? 'Zum Thema „$focus“ steht auf dieser Seite nichts im sichtbaren Teil (eventuell weiter unten – action scroll).'
          : 'Passende Stellen: ${hits.take(6).join(' … ')}');
    } else if (text.isNotEmpty) {
      b.writeln('Text: ${text.length > (long ? 1800 : 600) ? '${text.substring(0, long ? 1800 : 600)}…' : text}');
    }
    b.writeln('Antworte, sobald du genug weißt; sonst nächste Aktion. Nenne Produkte mit Namen und Preis, '
        'aber schreib keine Adressen (URLs) in die Antwort – die Karten zeigen die Links. '
        'Bei Anmeldung und Zahlung: der Nutzer macht das selbst.');
    if (cards.length > 5) b..write(moreCardsMarker)..write(formatCardItems(cards.skip(5).take(35)));
    return b.toString().trim();
  }
}

String _sectionKey(String x) => x.toLowerCase().replaceAll('ß', 'ss').replaceAll(RegExp(r'[^a-zäöü0-9]+'), '');

/// Wörter des Auftrags, die eine Rubrik nennen könnten – in ihrer Reihenfolge, ohne Adressen und Füllwörter.
List<String> sectionWords(String request) {
  const stop = {
    'news', 'nachrichten', 'neuigkeiten', 'seite', 'webseite', 'website', 'startseite', 'bereich', 'rubrik', 'suche', 'suchen', 'such', 'heute', 'home',
    'login', 'anmelden', 'kontakt', 'hilfe', 'menu', 'menü', 'schau', 'bitte', 'dort', 'neues', 'neue', 'neuesten', 'letzten', 'aktuelle', 'aktuellen',
    'öffne', 'gehe', 'zeig', 'zeige', 'mehr', 'alle', 'video', 'videos', 'begleiten', 'chrome', 'browser', 'artikel', 'links', 'gibt', 'nach', 'über',
  };
  final t = request.replaceAll(RegExp(r'(?:https?://)?(?:[a-z0-9-]+\.)+[a-z]{2,}(?:/\S*)?', caseSensitive: false), ' ');
  final out = <String>[];
  for (final w in t.split(RegExp(r'[^\wäöüÄÖÜß]+'))) {
    if (w.length < 4 || stop.contains(w.toLowerCase())) continue;
    final k = _sectionKey(w);
    if (!out.contains(k)) out.add(k);
  }
  return out;
}

/// Menü-Link derselben Website, der so heißt wie eines der [words]: (Wort, Beschriftung, Ziel).
/// „Sportseite“ und „Fußballnews“ passen auch zu „Sport“ und „Fußball“.
(String, String, Uri)? sectionLink(List<Map<String, dynamic>> els, List<String> words, String here) {
  String site(String host) => host.split('.').reversed.take(2).toList().reversed.join('.');
  final from = Uri.tryParse(here);
  if (from == null || from.host.isEmpty) return null;
  final tail = RegExp(r'^(?:s|en)?(?:seiten?|bereich|teil|news|nachrichten|rubrik|ressort|themen|meldungen|artikel)?$');
  for (final w in words) {
    for (final e in els) {
      if (e['kind'] != 'link') continue;
      final k = _sectionKey('${e['label'] ?? ''}');
      if (k.length < 4 || !(k == w || (w.startsWith(k) && tail.hasMatch(w.substring(k.length))))) continue;
      final to = Uri.tryParse('${e['href'] ?? ''}');
      if (to == null || !(to.scheme == 'https' || to.scheme == 'http') || site(to.host) != site(from.host)) continue;
      if (to.removeFragment() == from.removeFragment()) continue;
      return (w, '${e['label']}'.trim(), to);
    }
  }
  return null;
}

/// Suchfeld für Ort/PLZ/Adresse (Filial- oder Salonsuche) unter den Elementen einer Seite – kein Mail- oder Geheimfeld.
Map<String, dynamic>? locationField(List<Map<String, dynamic>> els) {
  final want = RegExp(r'adress|address|\bplz\b|postleitzahl|\bort\b|standort|stadt|location|\bzip\b|postal|city|umkreis|in deiner nähe|in ihrer nähe|filiale suchen|markt suchen',
      caseSensitive: false);
  final not = RegExp(r'mail|newsletter|passwor', caseSensitive: false);
  for (final e in els) {
    if (e['kind'] != 'input' || e['secret'] == 1) continue;
    final t = '${e['label'] ?? ''} ${e['name'] ?? ''} ${e['ph'] ?? ''}';
    final type = '${e['type'] ?? ''}';
    if (type == 'email' || type == 'password' || type == 'tel' || type == 'checkbox' || type == 'radio') continue;
    if (want.hasMatch(t) && !not.hasMatch(t)) return e;
  }
  return null;
}

String _searchButtonJs(int id) => '''
(function(){
  var e=document.querySelector('[data-jid="$id"]');if(!e)return "{}";
  for(var p=e.parentElement,k=0;p&&k<4;p=p.parentElement,k++){
    var bs=p.querySelectorAll('button,input[type=submit]');
    for(var i=0;i<bs.length;i++){var b=bs[i];
      if(b!==e&&!/zurücksetzen|reset|clear|löschen|schließen|close|standort/i.test((b.getAttribute('aria-label')||'')+' '+(b.innerText||''))){b.click();return "{}";}}
  }
  return "{}";
})()
''';

/// Einen aufgenommenen Schritt abspielen. Gibt null zurück, wenn es geklappt hat, sonst den Grund
/// (dann springt das Modell ein). [params] füllt Platzhalter wie {suchbegriff}.
Future<String?> replayMacroStep(BrowserDriver d, MacroStep s, Map<String, String> params,
    {Future<bool> Function(String host, String kind, String label)? allow, CommitLog? commits}) async {
  Map<String, dynamic> dec(String raw) {
    Object? v = raw;
    for (var i = 0; i < 3 && v is String; i++) {
      try {
        v = jsonDecode(v);
      } catch (_) {
        break;
      }
    }
    return v is Map<String, dynamic> ? v : const {};
  }

  if (s.kind == 'open') {
    final u = Uri.tryParse(fillPlaceholders(s.url, params));
    if (u == null) return 'Adresse ungültig';
    await d.open(u);
    await d.settle();
    return null;
  }
  if (s.secret) {
    final ok = await d.handOver('🔒 „${s.label}“ trägst du selbst ein (Belvin liest das nie). Danach „Weiter“.');
    return ok ? null : 'Nutzer hat abgebrochen';
  }
  final found = dec(await d.eval(browserFindJs(s.hints)));
  if (found['ok'] != true) return 'Element „${s.label}“ nicht gefunden – die Seite hat sich wohl geändert';
  final host = SitePolicy.hostOf(dec(await d.eval('(function(){return JSON.stringify({u:location.href});})()'))['u']?.toString() ?? '');
  final label = (found['label'] ?? s.label).toString();
  if (s.kind == 'click' && _paymentLabel.hasMatch(label)) {
    final ok = await d.handOver('💳 Zahlung machst du selbst: „$label“. Danach „Weiter“.');
    return ok ? null : 'Zahlung abgebrochen';
  }
  final risky = s.kind == 'click' && _riskyLabel.hasMatch(label);
  if (risky) {
    final prior = commits?.before(label) ?? '';
    if (prior.isNotEmpty && !await d.confirm('„$label“ noch einmal drücken?', prior)) return 'schon einmal gedrückt: „$label“ – prüfe, ob es geklappt hat';
  }
  if (allow != null) {
    if (risky) {
      Future<SeenPage> look() async {
        final p = dec(await d.eval(browserSnapshotJs));
        return SeenPage.of(url: '${p['url'] ?? ''}', label: label, text: '${p['text'] ?? ''}', elements: ((p['els'] as List?) ?? const []).cast<Map<String, dynamic>>());
      }

      final seen = await look();
      if (!await allow(host, 'submit', label)) return 'nicht freigegeben: „$label“';
      final diff = seen.changes(await look());
      if (diff.isNotEmpty) return 'die Seite hat sich nach der Freigabe geändert (${diff.first})';
      final still = dec(await d.eval(browserFindJs(s.hints)));
      if (still['ok'] != true || '${still['label'] ?? label}' != label) return '„$label“ ist nach der Freigabe nicht mehr da';
    }
    if (s.kind != 'click' && !await allow(host, 'fill', label)) return 'Ausfüllen auf $host nicht freigegeben';
  }
  final value = fillPlaceholders(s.value, params);
  final js = switch (s.kind) {
    'type' => _actJs(1, 'type', value, s.enter, 'data-jmid'),
    'select' => _actJs(1, 'select', value, false, 'data-jmid'),
    'check' => _actJs(1, 'check', value, false, 'data-jmid'),
    _ => _actJs(1, 'click', '', false, 'data-jmid'),
  };
  if (risky) await commits?.mark(label);
  final r = dec(await d.eval(js));
  if (r['ok'] != true) return (r['error'] ?? 'Aktion fehlgeschlagen').toString();
  await d.settle();
  return null;
}

/// Nur für Tests: Aktions-Skript erzeugen.
String debugActJs(int id, String action, [String text = '', bool submit = false]) => _actJs(id, action, text, submit);
