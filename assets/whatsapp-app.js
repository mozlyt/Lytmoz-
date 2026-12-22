// App 41 — WhatsApp, free version: chat with a client on WhatsApp in one tap, and keep each conversation in HQ.
// HQ does not send or receive WhatsApp messages itself: that needs Meta's paid WhatsApp Business service. Open WhatsApp
// opens a chat with the client on your phone (a wa.me link, free), and you log what was said here, so it stays with
// the client next to their chat and email log. A logged conversation is never edited or deleted; a wrong one is voided
// with a reason. Needs whatsapp.log or the owner.
(function(){
 if(!window.LZ)return;
 var LZ=window.LZ,sb=LZ.sb,esc=LZ.esc,UI=LZ.ui.for('WhatsApp', 'phone');
 var S={data:null,error:null,client:null,log:null,q:''};
 // a number as WhatsApp wants it: digits only, with the country code; a Ghana number written with a leading 0 gets 233
 function digits(p){var d=String(p==null?'':p).replace(/[^0-9]/g,'');return /^0[0-9]{9}$/.test(d)?'233'+d.slice(1):d;}
 function valid(p){return /^[0-9]{9,15}$/.test(digits(p));}
 function link(p,text){var d=digits(p);if(!valid(d))return '';return 'https://wa.me/'+d+(text&&String(text).trim()?'?text='+encodeURIComponent(String(text).trim()):'');}
 function rpc(fn,args){return sb.rpc(fn,args||{}).then(function(r){if(r.error)throw r.error;return r.data;});}
 function friendly(e){var m=e&&e.message||'Something went wrong.';if(/schema cache|PGRST202|Could not find the function/i.test(m))return 'WhatsApp needs its database update before it can be used.';if(/42501|permission/i.test(m)&&!/[.!?]$/.test(m))return 'Your account does not have permission to use WhatsApp in HQ.';return m;}
 function root(){return document.getElementById('whatsapp-root');}
 function load(){return rpc('whatsapp_context',{client_:S.client}).then(function(d){S.data=d;S.log=S.client?d.log:null;S.error=null;},function(e){S.error=friendly(e);});}
 function open(){S.client=null;S.log=null;var r=root();if(r)r.innerHTML='<p class="muted">Loading…</p>';return load().then(paint);}
 function when(t){return t?new Date(t).toLocaleString([], {day:'numeric',month:'short',year:'numeric',hour:'2-digit',minute:'2-digit'}):'';}
 function localNow(){var d=new Date();d.setMinutes(d.getMinutes()-d.getTimezoneOffset());return d.toISOString().slice(0,16);}
 function client(){return (S.data.clients||[]).filter(function(c){return c.id===S.client;})[0]||{};}
 function about(){
  return '<div class="card stack"><h2 class="dh">How WhatsApp works in HQ</h2><p class="muted" style="margin:0;font-size:14px">Open WhatsApp starts a chat with the client on your phone, at no cost. HQ cannot send or receive WhatsApp messages by itself, because that needs Meta\'s paid WhatsApp Business service. After a conversation, log what was said here so it stays with the client.</p></div>';}
 function clients(){
  var ql=S.q.toLowerCase(),cs=(S.data.clients||[]).filter(function(c){return !ql||(c.name+' '+(c.phone||'')+' '+(c.email||'')).toLowerCase().indexOf(ql)>=0;});
  return '<div class="card stack"><div class="row between" style="gap:12px;flex-wrap:wrap"><h2 class="dh">Clients</h2><label style="flex:0 1 260px"><span class="sr">Search clients</span><input type="search" id="wa-q" placeholder="Search clients" autocomplete="off" value="'+esc(S.q)+'"></label></div>'+
   (cs.length?cs.map(function(c){return '<button type="button" class="item" data-wa-open="'+esc(c.id)+'" style="width:100%;text-align:left"><div class="main"><strong>'+esc(c.name)+'</strong><span>'+(c.phone?'+'+esc(c.phone):'No WhatsApp number on file')+'</span></div><span class="muted" style="font-size:13px">'+(c.logged?c.logged+' conversation'+(c.logged===1?'':'s')+' · '+esc(when(c.last_at)):'Nothing logged')+'</span></button>';}).join(''):'<p class="muted" style="margin:0">No clients found.</p>')+'</div>';
 }
 function thread(){
  var c=client(),log=S.log||[];
  var head='<button class="btn small ghost" data-wa-back>Back to clients</button><div class="card stack"><div class="row between" style="gap:8px;flex-wrap:wrap"><div><h2 class="dh">'+esc(c.name||'Client')+'</h2><p class="muted" style="margin:4px 0 0">'+(c.phone?'WhatsApp +'+esc(c.phone):'No WhatsApp number on file. Type it below.')+'</p></div><button type="button" class="btn small ghost" data-wa-chat>Open chat</button></div>'+
   '<form id="wa-start" class="stack" data-lzf-keep="1"><label>WhatsApp number, with the country code<input name="phone" inputmode="tel" maxlength="20" required value="'+esc(c.phone||'')+'" placeholder="233538729743"></label><label>First message (optional)<textarea name="text" rows="2" maxlength="1000" placeholder="Hello, this is Lytmoz…"></textarea></label><p class="msg" role="status" hidden></p><button class="btn">Open WhatsApp</button></form>'+
   '<p class="muted" style="margin:0;font-size:13px">WhatsApp opens on your phone. Nothing is sent until you press send there.</p></div>';
  var form='<form id="wa-add" class="card stack" data-lzf-keep="1"><strong>Log a conversation</strong><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px"><label>Who wrote<select name="direction"><option value="sent">We wrote to the client</option><option value="received">The client wrote to us</option></select></label><label>When<input type="datetime-local" name="at" max="'+localNow()+'" value="'+localNow()+'"></label><label>WhatsApp number<input name="phone" inputmode="tel" required maxlength="20" value="'+esc(c.phone||'')+'"></label></div><label>What was said<textarea name="summary" rows="4" required maxlength="5000" placeholder="Paste the messages or write a short summary"></textarea></label><p class="msg" role="status" hidden></p><button class="btn">Log conversation</button></form>';
  var items=log.length?log.map(function(l){var v=!!l.voided_at;return '<div class="card stack" style="gap:4px'+(v?';opacity:.6':'')+'"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>'+(v?'<s>':'')+(l.direction==='sent'?'We wrote':'The client wrote')+(v?'</s>':'')+'</strong><span class="pill">'+esc(when(l.occurred_at))+'</span></div><span class="muted" style="font-size:13px">'+esc(['+'+l.phone,'logged by '+(l.logged_by||'a team member')].join(' · '))+'</span><p style="margin:0;white-space:pre-wrap">'+esc(l.summary)+'</p>'+
    (v?'<span class="muted" style="font-size:13px">Voided'+(l.voided_by?' by '+esc(l.voided_by):'')+': '+esc(l.void_reason||'')+'</span>':((l.mine||S.data.owner)?'<div><button type="button" class="btn small ghost" data-wa-void="'+l.id+'">Void</button></div>':''))+'</div>';}).join(''):'<div class="card"><p class="muted" style="margin:0">No conversations logged for this client yet.</p></div>';
  return head+form+'<div class="stack"><strong>WhatsApp with this client</strong>'+items+'</div>';
 }
 function paint(){var r=root();if(!r)return;if(S.error){r.innerHTML=about()+'<p class="msg err">'+esc(S.error)+'</p><button class="btn ghost" data-wa-retry>Try again</button>';return;}if(!S.data){r.innerHTML='<p class="muted">Loading…</p>';return;}
  r.innerHTML=S.client?thread():about()+clients();}
 function openClient(id){S.client=id;return load().then(paint);}
 function formMsg(f,t){var m=f.querySelector('.msg');if(m){LZ.setMsg(m,t,'err');m.hidden=false;}}
 document.addEventListener('input',function(e){if(e.target.id==='wa-q'){S.q=e.target.value;var pos=e.target.selectionStart;paint();var q=document.getElementById('wa-q');if(q){q.focus();try{q.setSelectionRange(pos,pos);}catch(_){}}}});
 document.addEventListener('click',function(e){var b;if(!e.target.closest||!e.target.closest('#whatsapp-root'))return;
  if(e.target.closest('[data-wa-retry]')){open();return;}
  if((b=e.target.closest('[data-wa-open]'))){openClient(b.dataset.waOpen);return;}
  if(e.target.closest('[data-wa-back]')){S.client=null;S.log=null;load().then(paint);return;}
  if(e.target.closest('[data-wa-chat]')){if(window.LZChatWith)LZChatWith(S.client);else UI.fail('Open Client messages to chat with this client.');return;}
  if((b=e.target.closest('[data-wa-void]'))){var id=Number(b.dataset.waVoid);
   UI.ask({title:'Void this logged conversation?',fields:[{name:'reason',label:'Reason (kept with the entry)',type:'textarea',required:true,min:3}],action:'Void',run:function(v){return rpc('whatsapp_log_void',{id_:id,reason_:v.reason});},done:'Entry voided.'}).then(function(ok){if(ok)return load().then(paint);});}});
 document.addEventListener('submit',function(e){var f=e.target,v;
  if(f.id==='wa-start'){e.preventDefault();v=Object.fromEntries(new FormData(f));var url=link(v.phone,v.text);
   if(!url){formMsg(f,'Type the WhatsApp number with the country code, for example 233538729743.');return;}
   window.open(url,'_blank','noopener');var add=document.getElementById('wa-add');if(add){var p=add.querySelector('[name="phone"]'),d=add.querySelector('[name="direction"]'),s=add.querySelector('[name="summary"]');if(p)p.value=digits(v.phone);if(d)d.value='sent';if(s&&!s.value&&v.text)s.value=String(v.text).trim();}return;}
  if(f.id!=='wa-add')return;e.preventDefault();v=Object.fromEntries(new FormData(f));
  if(!valid(v.phone)){formMsg(f,'Type the WhatsApp number with the country code, for example 233538729743.');return;}
  rpc('whatsapp_log_add',{client_:S.client,direction_:v.direction,phone_:digits(v.phone),summary_:v.summary,occurred_at_:v.at?new Date(v.at).toISOString():null})
   .then(function(){UI.ok('Conversation logged.');return load().then(paint);}).catch(function(x){formMsg(f,friendly(x));});});
 window.LZWhatsApp={open:open,digits:digits,link:link};
})();
