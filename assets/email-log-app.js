// App 42 — Live Chat, email part: every client's email conversation kept in HQ.
// HQ cannot send or receive mail itself until company email is chosen. Until then, Write email opens your phone's email
// app with the client's address filled in, and you log each email sent or received here, so the whole conversation is
// kept next to the client's chat. A logged email is never edited or deleted; a wrong one is voided with a reason.
(function(){
 if(!window.LZ)return;
 var LZ=window.LZ,sb=LZ.sb,esc=LZ.esc,UI=LZ.ui.for('Email', 'inbox');
 var S={data:null,error:null,client:null,log:null,q:''};
 function rpc(fn,args){return sb.rpc(fn,args||{}).then(function(r){if(r.error)throw r.error;return r.data;});}
 function friendly(e){var m=e&&e.message||'Something went wrong.';if(/schema cache|PGRST202|Could not find the function/i.test(m))return 'The email log needs its database update before it can be used.';if(/42501|permission/i.test(m)&&!/[.!?]$/.test(m))return 'Your account does not have permission to use the email log.';return m;}
 function root(){return document.getElementById('email-view');}
 function load(){return rpc('email_log_context',{client_:S.client}).then(function(d){S.data=d;S.log=S.client?d.log:null;S.error=null;},function(e){S.error=friendly(e);});}
 function open(){S.client=null;S.log=null;var r=root();if(r)r.innerHTML='<p class="muted">Loading…</p>';load().then(paint);}
 function when(t){return t?new Date(t).toLocaleString([], {day:'numeric',month:'short',year:'numeric',hour:'2-digit',minute:'2-digit'}):'';}
 function localNow(){var d=new Date();d.setMinutes(d.getMinutes()-d.getTimezoneOffset());return d.toISOString().slice(0,16);}
 function client(){return (S.data.clients||[]).filter(function(c){return c.id===S.client;})[0]||{};}
 function mailbox(){var addr=(LZ.cfg&&LZ.cfg.email)||'info@lytmoz.com';
  return '<div class="card stack"><div class="row between" style="gap:12px;flex-wrap:wrap"><div><h2 class="dh">Lytmoz mailbox</h2><p class="muted" style="margin:6px 0 0;font-size:14px">Mail to '+esc(addr)+' and website alerts are forwarded to your Gmail.</p></div><a class="btn small" href="https://mail.google.com/mail/" target="_blank" rel="noopener">Open mailbox</a></div>'+
   '<p class="muted" style="margin:0;font-size:13px">HQ cannot send or receive email by itself until company email is set up. Until then, Write email opens your own email app with the client\'s address filled in, and you log each email here so the whole conversation stays with the client.</p></div>';}
 function clients(){
  var ql=S.q.toLowerCase(),cs=(S.data.clients||[]).filter(function(c){return !ql||(c.name+' '+(c.email||'')).toLowerCase().indexOf(ql)>=0;});
  return '<div class="card stack"><div class="row between" style="gap:12px;flex-wrap:wrap"><h2 class="dh">Clients</h2><label style="flex:0 1 260px"><span class="sr">Search clients</span><input type="search" id="el-q" placeholder="Search clients" autocomplete="off" value="'+esc(S.q)+'"></label></div>'+
   (cs.length?cs.map(function(c){return '<button type="button" class="item" data-el-open="'+esc(c.id)+'" style="width:100%;text-align:left"><div class="main"><strong>'+esc(c.name)+'</strong><span>'+esc(c.email||'No email address')+'</span></div><span class="muted" style="font-size:13px">'+(c.logged?c.logged+' email'+(c.logged===1?'':'s')+' · '+esc(when(c.last_at)):'No emails logged')+'</span></button>';}).join(''):'<p class="muted" style="margin:0">No clients found.</p>')+'</div>';
 }
 function thread(){
  var c=client(),log=S.log||[];
  var head='<button class="btn small ghost" data-el-back>Back to clients</button><div class="card stack"><div class="row between" style="gap:8px;flex-wrap:wrap"><div><h2 class="dh">'+esc(c.name||'Client')+'</h2><p class="muted" style="margin:4px 0 0">'+esc(c.email||'No email address on file')+'</p></div><div class="row" style="gap:6px;flex-wrap:wrap">'+
   (c.email?'<a class="btn small" href="mailto:'+encodeURIComponent(c.email)+'" data-el-write>Write email</a>':'')+'<button type="button" class="btn small ghost" data-el-chat>Open chat</button></div></div>'+
   '<p class="muted" style="margin:0;font-size:13px">After you send or receive an email, log it below so it stays with this client.</p></div>';
  var form='<form id="el-add" class="card stack" data-lzf-keep="1"><strong>Log an email</strong><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px"><label>It was<select name="direction"><option value="sent">Sent to the client</option><option value="received">Received from the client</option></select></label><label>When<input type="datetime-local" name="at" max="'+localNow()+'" value="'+localNow()+'"></label><label>Email address<input type="email" name="address" required maxlength="254" value="'+esc(c.email||'')+'"></label></div><label>Subject<input name="subject" required maxlength="200"></label><label>What it said<textarea name="summary" rows="4" required maxlength="5000" placeholder="Paste the email or write a short summary"></textarea></label><p class="msg" role="status" hidden></p><button class="btn">Log email</button></form>';
  var items=log.length?log.map(function(l){var v=!!l.voided_at;return '<div class="card stack" style="gap:4px'+(v?';opacity:.6':'')+'"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>'+(v?'<s>':'')+esc(l.subject)+(v?'</s>':'')+'</strong><span class="pill">'+(l.direction==='sent'?'Sent':'Received')+'</span></div><span class="muted" style="font-size:13px">'+esc([when(l.occurred_at),(l.direction==='sent'?'to ':'from ')+l.address,'logged by '+(l.logged_by||'a team member')].join(' · '))+'</span><p style="margin:0;white-space:pre-wrap">'+esc(l.summary)+'</p>'+
    (v?'<span class="muted" style="font-size:13px">Voided'+(l.voided_by?' by '+esc(l.voided_by):'')+': '+esc(l.void_reason||'')+'</span>':((l.mine||S.data.owner)?'<div><button type="button" class="btn small ghost" data-el-void="'+l.id+'">Void</button></div>':''))+'</div>';}).join(''):'<div class="card"><p class="muted" style="margin:0">No emails logged for this client yet.</p></div>';
  return head+form+'<div class="stack"><strong>Emails with this client</strong>'+items+'</div>';
 }
 function paint(){var r=root();if(!r)return;if(S.error){r.innerHTML=mailbox()+'<p class="msg err">'+esc(S.error)+'</p><button class="btn ghost" data-el-retry>Try again</button>';return;}if(!S.data){r.innerHTML='<p class="muted">Loading…</p>';return;}
  r.innerHTML=S.client?thread():mailbox()+clients();}
 function openClient(id){S.client=id;return load().then(paint);}
 document.addEventListener('input',function(e){if(e.target.id==='el-q'){S.q=e.target.value;var pos=e.target.selectionStart;paint();var q=document.getElementById('el-q');if(q){q.focus();try{q.setSelectionRange(pos,pos);}catch(_){}}}});
 document.addEventListener('click',function(e){var b;if(!e.target.closest||!e.target.closest('#email-view'))return;
  if(e.target.closest('[data-el-retry]')){open();return;}
  if((b=e.target.closest('[data-el-open]'))){openClient(b.dataset.elOpen);return;}
  if(e.target.closest('[data-el-back]')){S.client=null;S.log=null;load().then(paint);return;}
  if(e.target.closest('[data-el-chat]')){if(window.LZChatWith)LZChatWith(S.client);else UI.fail('Open Client messages to chat with this client.');return;}
  if(e.target.closest('[data-el-write]')){var f=document.getElementById('el-add');if(f){var d=f.querySelector('[name="direction"]');if(d)d.value='sent';}return;}
  if((b=e.target.closest('[data-el-void]'))){var id=Number(b.dataset.elVoid);
   UI.ask({title:'Void this logged email?',fields:[{name:'reason',label:'Reason (kept with the entry)',type:'textarea',required:true,min:3}],action:'Void',run:function(v){return rpc('email_log_void',{id_:id,reason_:v.reason});},done:'Entry voided.'}).then(function(ok){if(ok)return load().then(paint);});}});
 document.addEventListener('submit',function(e){var f=e.target;if(f.id!=='el-add')return;e.preventDefault();var v=Object.fromEntries(new FormData(f));
  rpc('email_log_add',{client_:S.client,direction_:v.direction,address_:v.address,subject_:v.subject,summary_:v.summary,occurred_at_:v.at?new Date(v.at).toISOString():null})
   .then(function(){UI.ok('Email logged.');return load().then(paint);}).catch(function(x){var m=f.querySelector('.msg');if(m){LZ.setMsg(m,friendly(x),'err');m.hidden=false;}});});
 window.LZEmailLog={open:open};
})();
