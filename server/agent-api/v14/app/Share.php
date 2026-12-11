<?php
/**
 * Geteilte Chats: Die App verschlüsselt auf dem Gerät, hier liegt nur der unlesbare Block.
 * Schlüssel = PBKDF2(Geheimnis aus dem Link-Anhang (#…, erreicht den Server nie) + Code, den der Empfänger eintippt).
 * Entschlüsselt wird im Browser des Empfängers.
 */
declare(strict_types=1);

final class Share
{
    const MAX_BLOB = 3 * 1024 * 1024;   // Base64 des verschlüsselten Chats
    const MAX_PER_USER = 100;
    const DAYS = [1, 7, 30, 365];

    private static function dir(): string
    {
        $d = Api::storage() . '/shares';
        Api::dir($d);
        return $d;
    }

    private static function file(string $id): string { return self::dir() . '/' . $id . '.json'; }

    private static function read(string $id): ?array
    {
        if (!preg_match('/^[0-9a-f]{32}$/', $id)) return null;
        $f = self::file($id);
        if (!is_file($f)) return null;
        $j = json_decode((string)@file_get_contents($f), true);
        if (!is_array($j)) return null;
        if ((int)($j['exp'] ?? 0) > 0 && (int)$j['exp'] < time()) { @unlink($f); return null; }
        return $j;
    }

    /** Alle Freigaben einer Person (ohne Inhalt). */
    private static function mine(string $sub): array
    {
        $out = [];
        foreach (glob(self::dir() . '/*.json') ?: [] as $f) {
            $id = basename($f, '.json');
            $j = self::read($id);
            if ($j === null || !hash_equals((string)($j['sub'] ?? ''), $sub)) continue;
            $out[] = ['id' => $id, 'created' => (int)$j['t'], 'expires' => (int)$j['exp'], 'bytes' => strlen((string)$j['blob']), 'views' => (int)($j['views'] ?? 0)];
        }
        usort($out, fn($a, $b) => $b['created'] <=> $a['created']);
        return $out;
    }

    /** POST /share (mit Zugangs-Token): op = create | list | delete */
    public static function api(array $who, array $req, string $base): never
    {
        $sub = (string)$who['sub'];
        $op = (string)($req['op'] ?? '');
        if ($op === 'list') Api::json(['ok' => true, 'shares' => self::mine($sub)]);
        if ($op === 'delete') {
            $id = (string)($req['id'] ?? '');
            $j = self::read($id);
            if ($j !== null && hash_equals((string)$j['sub'], $sub)) @unlink(self::file($id));
            Api::json(['ok' => true, 'shares' => self::mine($sub)]);
        }
        if ($op !== 'create') Api::fail(400, 'Unbekannte Aktion');
        $blob = (string)($req['blob'] ?? '');
        $days = (int)($req['days'] ?? 7);
        if (!in_array($days, self::DAYS, true)) Api::fail(400, 'Ungültige Laufzeit');
        if ($blob === '' || strlen($blob) > self::MAX_BLOB || !preg_match('#^[A-Za-z0-9+/]+={0,2}$#', $blob)) Api::fail(400, 'Inhalt fehlt oder ist zu groß (max. 2 MB)');
        if (count(self::mine($sub)) >= self::MAX_PER_USER) Api::fail(409, 'Zu viele geteilte Chats – bitte erst alte Links löschen');
        $id = bin2hex(random_bytes(16));
        $exp = time() + $days * 86400;
        $ok = @file_put_contents(self::file($id), json_encode(['sub' => $sub, 't' => time(), 'exp' => $exp, 'v' => 1, 'blob' => $blob]), LOCK_EX);
        if ($ok === false) Api::fail(500, 'Speichern fehlgeschlagen');
        $host = (isset($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off' ? 'https' : 'http') . '://' . ($_SERVER['HTTP_HOST'] ?? 'localhost');
        Api::json(['ok' => true, 'id' => $id, 'expires' => $exp, 'url' => $host . $base . '/s/' . $id]);
    }

    /** GET /s/<id>/data – der verschlüsselte Block (ohne Schlüssel wertlos). */
    public static function data(string $id): never
    {
        $j = self::read($id);
        if ($j === null) Api::fail(404, 'Diesen geteilten Chat gibt es nicht (mehr).');
        // Aufrufe grob mitzählen (nur Zahl, keine Adressen)
        $j['views'] = (int)($j['views'] ?? 0) + 1;
        @file_put_contents(self::file($id), json_encode($j), LOCK_EX);
        header('X-Robots-Tag: noindex, nofollow');
        Api::json(['ok' => true, 'v' => (int)($j['v'] ?? 1), 'expires' => (int)$j['exp'], 'blob' => (string)$j['blob']]);
    }

    /** Abgelaufene Freigaben löschen (Cron). */
    public static function cleanup(): int
    {
        $n = 0;
        foreach (glob(self::dir() . '/*.json') ?: [] as $f) {
            $j = json_decode((string)@file_get_contents($f), true);
            if (!is_array($j) || ((int)($j['exp'] ?? 0) > 0 && (int)$j['exp'] < time())) { @unlink($f); $n++; }
        }
        return $n;
    }

    /** GET /s/<id> – Seite, die im Browser entschlüsselt. */
    public static function page(string $id, string $base): never
    {
        $exists = self::read($id) !== null;
        $nonce = base64_encode(random_bytes(18));
        header('Content-Type: text/html; charset=utf-8');
        header('X-Robots-Tag: noindex, nofollow');
        header('Cache-Control: no-store');
        header("Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'nonce-$nonce'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'");
        if (!$exists) http_response_code(404);
        $b = htmlspecialchars($base);
        $dataUrl = htmlspecialchars($base . '/s/' . $id . '/data');
        $css = <<<CSS
:root{--bg:#fffaf3;--ink:#1d2433;--mut:#5d6577;--line:#ece6dc;--mint:#12b886;--mint2:#e3f8f0;--coral:#ff6b5b}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",Inter,Roboto,Arial,sans-serif}
header{border-bottom:1px solid var(--line);background:rgba(255,250,243,.9);position:sticky;top:0}
header div{max-width:820px;margin:0 auto;padding:0 20px;height:58px;display:flex;align-items:center;gap:10px}
.logo{display:flex;align-items:center;gap:9px;font-weight:800;font-size:19px;text-decoration:none;color:inherit}
.logo b{display:grid;place-items:center;width:30px;height:30px;border-radius:10px;background:linear-gradient(135deg,#12b886,#3b82f6 60%,#8b5cf6);color:#fff;font-size:16px}
header span{margin-left:auto;color:var(--mut);font-size:13px}
main{max-width:820px;margin:0 auto;padding:28px 20px 70px}
.box{background:#fff;border:1px solid var(--line);border-radius:22px;padding:26px;box-shadow:0 12px 32px -14px rgba(29,36,51,.16);max-width:460px;margin:40px auto}
.box h1{font-size:22px;margin:0 0 8px}.box p{color:var(--mut);margin:0 0 16px;font-size:15px}
input{width:100%;font:600 22px/1.2 ui-monospace,Menlo,monospace;letter-spacing:.12em;text-transform:uppercase;text-align:center;padding:14px;border:1.5px solid var(--line);border-radius:14px;background:#fffdf9;color:var(--ink)}
input:focus{outline:none;border-color:var(--mint)}
button{margin-top:12px;width:100%;font:600 16px/1 inherit;padding:14px;border:0;border-radius:14px;background:var(--mint);color:#fff;cursor:pointer}
button:disabled{opacity:.5;cursor:default}.err{color:var(--coral);font-size:14px;margin-top:10px;min-height:20px}
.small{font-size:13px;color:var(--mut)}
#chat h1{font-size:28px;letter-spacing:-.02em;margin:0 0 4px}#chat h2{font-size:21px;margin:22px 0 8px}#chat h3{font-size:17px;margin:18px 0 6px}
.q{background:#f6f1e9;border:1px solid var(--line);border-radius:18px 18px 4px 18px;padding:12px 16px;margin:22px 0 14px auto;max-width:86%;width:fit-content}
.a{margin:0 0 8px}.a p,.q p{margin:0 0 10px}.a p:last-child,.q p:last-child{margin-bottom:0}
.who{font-size:12px;font-weight:700;text-transform:uppercase;letter-spacing:.07em;color:var(--mint);margin:18px 0 4px}
#chat a{color:#2563eb;word-break:break-word}#chat ul,#chat ol{padding-left:22px;margin:0 0 10px}
#chat table{border-collapse:collapse;margin:8px 0 12px;display:block;overflow-x:auto;font-size:14px}#chat th,#chat td{border:1px solid var(--line);padding:6px 10px;text-align:left}#chat th{background:#f6f1e9}
#chat code{background:#f3eee6;border-radius:6px;padding:1px 5px;font-size:.92em}#chat pre{background:#1d2433;color:#f3eee6;border-radius:12px;padding:14px;overflow-x:auto;font-size:13.5px}#chat pre code{background:none;padding:0;color:inherit}
#chat blockquote{border-left:3px solid var(--line);margin:0 0 10px;padding:2px 14px;color:var(--mut)}
footer{max-width:820px;margin:0 auto;padding:0 20px 40px;color:var(--mut);font-size:13px}
CSS;
        $js = <<<'JS'
(function(){
'use strict';
var $=function(i){return document.getElementById(i)};
var dataUrl=document.body.getAttribute('data-url');
var secret=(location.hash||'').replace(/^#/,'');
var enc=new TextEncoder(),dec=new TextDecoder();
function b64(s){var b=atob(s),u=new Uint8Array(b.length);for(var i=0;i<b.length;i++)u[i]=b.charCodeAt(i);return u}
function rotl(x,n){return (x<<n)|(x>>>(32-n))}
function chacha20(key,nonce,data){
  var k=new DataView(key.buffer,key.byteOffset,32),nv=new DataView(nonce.buffer,nonce.byteOffset,12);
  var st=new Uint32Array(16),x=new Uint32Array(16),out=new Uint8Array(data.length),ks=new Uint8Array(64),kv=new DataView(ks.buffer);
  st[0]=0x61707865;st[1]=0x3320646e;st[2]=0x79622d32;st[3]=0x6b206574;
  for(var i=0;i<8;i++)st[4+i]=k.getUint32(i*4,true);
  for(i=0;i<3;i++)st[13+i]=nv.getUint32(i*4,true);
  function qr(a,b,c,d){x[a]+=x[b];x[d]=rotl(x[d]^x[a],16);x[c]+=x[d];x[b]=rotl(x[b]^x[c],12);x[a]+=x[b];x[d]=rotl(x[d]^x[a],8);x[c]+=x[d];x[b]=rotl(x[b]^x[c],7)}
  for(var off=0,ctr=1;off<data.length;off+=64,ctr++){
    st[12]=ctr;x.set(st);
    for(var r=0;r<10;r++){qr(0,4,8,12);qr(1,5,9,13);qr(2,6,10,14);qr(3,7,11,15);qr(0,5,10,15);qr(1,6,11,12);qr(2,7,8,13);qr(3,4,9,14)}
    for(i=0;i<16;i++)kv.setUint32(i*4,(x[i]+st[i])>>>0,true);
    var n=Math.min(64,data.length-off);
    for(i=0;i<n;i++)out[off+i]=data[off+i]^ks[i];
  }
  return out;
}
async function hmac(key,data){
  var k=await crypto.subtle.importKey('raw',key,{name:'HMAC',hash:'SHA-256'},false,['sign']);
  return new Uint8Array(await crypto.subtle.sign('HMAC',k,data));
}
async function open(blob,code){
  var all=b64(blob);if(all.length<44)throw new Error('kurz');
  var pw=enc.encode(secret+':'+code),salt=enc.encode('junels-share-v1');
  var base=await crypto.subtle.importKey('raw',pw,'PBKDF2',false,['deriveBits']);
  var master=new Uint8Array(await crypto.subtle.deriveBits({name:'PBKDF2',hash:'SHA-256',salt:salt,iterations:150000},base,256));
  var ek=await hmac(master,enc.encode('enc')),mk=await hmac(master,enc.encode('mac'));
  var body=all.subarray(0,all.length-32),tag=all.subarray(all.length-32);
  var want=await hmac(mk,body),diff=0;for(var i=0;i<32;i++)diff|=want[i]^tag[i];
  if(diff!==0)throw new Error('code');
  var plain=chacha20(ek,body.subarray(0,12),body.subarray(12));
  var ds=new DecompressionStream('gzip');
  var buf=await new Response(new Blob([plain]).stream().pipeThrough(ds)).arrayBuffer();
  return JSON.parse(dec.decode(buf));
}
function esc(s){return s.replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;')}
function inline(s){
  s=esc(s);
  s=s.replace(/`([^`]+)`/g,'<code>$1</code>');
  s=s.replace(/!\[([^\]]*)\]\([^)]*\)/g,'$1');
  s=s.replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g,'<a href="$2" target="_blank" rel="noopener noreferrer nofollow">$1</a>');
  s=s.replace(/\*\*([^*]+)\*\*/g,'<strong>$1</strong>').replace(/(^|[\s(])\*([^*\s][^*]*)\*/g,'$1<em>$2</em>').replace(/(^|[\s(])_([^_\s][^_]*)_/g,'$1<em>$2</em>');
  return s;
}
function md(text){
  var lines=String(text||'').replace(/\r/g,'').split('\n'),out=[],i=0,p=[];
  function flush(){if(p.length){out.push('<p>'+p.map(inline).join('<br>')+'</p>');p=[]}}
  while(i<lines.length){
    var l=lines[i];
    if(/^```/.test(l)){flush();var c=[];i++;while(i<lines.length&&!/^```/.test(lines[i])){c.push(lines[i]);i++}i++;out.push('<pre><code>'+esc(c.join('\n'))+'</code></pre>');continue}
    var h=l.match(/^(#{1,4})\s+(.*)$/);
    if(h){flush();var n=Math.min(h[1].length+1,4);out.push('<h'+n+'>'+inline(h[2])+'</h'+n+'>');i++;continue}
    if(/^\s*\|.*\|\s*$/.test(l)&&i+1<lines.length&&/^\s*\|?[\s:|-]+\|?\s*$/.test(lines[i+1])){
      flush();var cells=function(r){return r.trim().replace(/^\||\|$/g,'').split('|').map(function(x){return x.trim()})};
      var t='<table><thead><tr>'+cells(l).map(function(x){return '<th>'+inline(x)+'</th>'}).join('')+'</tr></thead><tbody>';i+=2;
      while(i<lines.length&&/^\s*\|.*\|\s*$/.test(lines[i])){t+='<tr>'+cells(lines[i]).map(function(x){return '<td>'+inline(x)+'</td>'}).join('')+'</tr>';i++}
      out.push(t+'</tbody></table>');continue}
    var ul=/^\s*[-*•]\s+/,ol=/^\s*\d+[.)]\s+/;
    if(ul.test(l)||ol.test(l)){flush();var o=ol.test(l),re=o?ol:ul,it=[];
      while(i<lines.length&&re.test(lines[i])){it.push('<li>'+inline(lines[i].replace(re,''))+'</li>');i++}
      out.push((o?'<ol>':'<ul>')+it.join('')+(o?'</ol>':'</ul>'));continue}
    if(/^>\s?/.test(l)){flush();var q=[];while(i<lines.length&&/^>\s?/.test(lines[i])){q.push(lines[i].replace(/^>\s?/,''));i++}out.push('<blockquote>'+q.map(inline).join('<br>')+'</blockquote>');continue}
    if(l.trim()===''){flush();i++;continue}
    p.push(l);i++;
  }
  flush();return out.join('');
}
function show(c){
  var h='<h1>'+esc(c.title||'Chat')+'</h1><div class="small">'+esc(c.date||'')+' · geteilt aus Junels</div>';
  (c.entries||[]).forEach(function(e){
    if(e.role==='user'){h+='<div class="q">'+md(e.text)+'</div>';return}
    h+='<div class="who">Junels</div><div class="a">'+md(e.text);
    if(e.links&&e.links.length){h+='<ul>'+e.links.map(function(k){
      var u=/^https?:\/\//.test(k.url||'')?k.url:'';
      return '<li>'+(u?'<a href="'+esc(u)+'" target="_blank" rel="noopener noreferrer nofollow">'+esc(k.title||u)+'</a>':esc(k.title||''))+(k.note?' – '+esc(k.note):'')+'</li>'}).join('')+'</ul>'}
    h+='</div>';
  });
  $('chat').innerHTML=h;$('gate').style.display='none';$('chat').style.display='block';
  document.title=(c.title||'Chat')+' – Junels';
}
var blob=null;
async function go(){
  var code=$('code').value.toUpperCase().replace(/[^A-Z0-9]/g,'');
  if(code.length<6){$('err').textContent='Bitte den vollständigen Code eingeben.';return}
  $('btn').disabled=true;$('err').textContent='';
  try{
    if(!blob){var r=await fetch(dataUrl,{cache:'no-store'});if(!r.ok)throw new Error('weg');blob=(await r.json()).blob}
    show(await open(blob,code));
  }catch(e){
    $('err').textContent=e&&e.message==='weg'?'Diesen geteilten Chat gibt es nicht mehr.':(e&&e.message==='code'?'Der Code passt nicht. Bitte noch einmal prüfen.':'Entschlüsseln fehlgeschlagen. Ist der Link vollständig (mit dem Teil hinter #)?');
    $('btn').disabled=false;
  }
}
if(!window.crypto||!crypto.subtle||typeof DecompressionStream==='undefined'){$('err').textContent='Dieser Browser ist zu alt für die Entschlüsselung. Bitte einen aktuellen Browser nehmen.';$('btn').disabled=true}
else if(document.body.getAttribute('data-ok')!=='1'){$('gate').innerHTML='<h1>Nicht mehr verfügbar</h1><p>Diesen geteilten Chat gibt es nicht oder er ist abgelaufen.</p>'}
else if(secret.length<16){$('gate').innerHTML='<h1>Link unvollständig</h1><p>Der Teil hinter dem Zeichen # fehlt. Bitte den ganzen Link öffnen, so wie du ihn bekommen hast.</p>'}
else{$('btn').addEventListener('click',go);$('code').addEventListener('keydown',function(e){if(e.key==='Enter')go()});$('code').focus()}
})();
JS;
        echo '<!doctype html><html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            . '<meta name="robots" content="noindex,nofollow"><meta name="referrer" content="no-referrer"><meta name="theme-color" content="#fffaf3">'
            . '<title>Geteilter Chat – Junels</title><style>' . $css . '</style></head>'
            . '<body data-url="' . $dataUrl . '" data-ok="' . ($exists ? '1' : '0') . '">'
            . '<header><div><a class="logo" href="' . $b . '/"><b>J</b>Junels</a><span>Ende-zu-Ende verschlüsselt</span></div></header>'
            . '<main><div class="box" id="gate"><h1>Geteilter Chat</h1>'
            . '<p>Dieser Chat ist verschlüsselt. Gib den Code ein, den du dazu bekommen hast. Entschlüsselt wird nur hier in deinem Browser.</p>'
            . '<input id="code" inputmode="text" autocomplete="off" autocapitalize="characters" spellcheck="false" maxlength="12" placeholder="XXXX-XXXX" aria-label="Code">'
            . '<button id="btn" type="button">Chat öffnen</button><div class="err" id="err" role="alert"></div></div>'
            . '<article id="chat" style="display:none"></article></main>'
            . '<footer>Der Server speichert nur unlesbare Daten. Schlüssel und Code verlassen diesen Browser nicht.</footer>'
            . '<script nonce="' . htmlspecialchars($nonce) . '">' . $js . '</script></body></html>';
        exit;
    }
}
