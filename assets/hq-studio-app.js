// App 52 — Studio: one read-only place to see HQ and every connected business together.
// HQ's own figures come from studio_context (counts and totals only). Each connected business (MOZLYT today) is read
// through its door by the biz-bridge function, with the door's read actions only: "summary" for its key figures and
// "list" for its latest items. Studio never calls an action that changes something, and never reaches a business's
// database directly; the bridge checks what this person may read. A business connected later shows up here by itself.
(function(){
 if(!window.LZ)return;
 var LZ=window.LZ,sb=LZ.sb,esc=LZ.esc;
 var READS=['summary','list'];       // the only door actions Studio ever asks for
 var S={data:null,error:null,sum:{},lists:{},busy:{}};
 function rpc(fn,args){return sb.rpc(fn,args||{}).then(function(r){if(r.error)throw r.error;return r.data;});}
 function readable(action){return READS.indexOf(action)>=0;}
 function read(business,part,action){
  if(!readable(action))return Promise.reject(new Error('Studio only reads.'));
  return sb.auth.getSession().then(function(s){
   var h={'Content-Type':'application/json',apikey:LZ.cfg.supabaseKey};
   if(s.data.session)h.Authorization='Bearer '+s.data.session.access_token;
   return fetch(LZ.cfg.supabaseUrl+'/functions/v1/biz-bridge',{method:'POST',headers:h,body:JSON.stringify({business:business,part:part,action:action,args:{}})})
    .then(function(r){return r.json().catch(function(){return {};}).then(function(d){if(!r.ok)throw new Error(d.error||'The business did not answer.');return d;});});
  });
 }
 function friendly(e){var m=e&&e.message||'Something went wrong.';if(/schema cache|PGRST202|Could not find the function/i.test(m))return 'Studio needs its database update before it can be used.';if(/42501|permission/i.test(m)&&!/[.!?]$/.test(m))return 'Your account does not have permission to open Studio.';return m;}
 function root(){return document.getElementById('hqstudio-root');}
 function when(t){return t?new Date(t).toLocaleString([], {day:'numeric',month:'short',hour:'2-digit',minute:'2-digit'}):'';}
 function words(s){return String(s==null?'':s).replace(/_/g,' ').replace(/^\w/,function(c){return c.toUpperCase();});}
 function num(v){return v==null||v===''?'':Number(v).toLocaleString(undefined,{maximumFractionDigits:2});}
 function money(cents,cur){return (cur?cur+' ':'')+(Number(cents||0)/100).toLocaleString(undefined,{minimumFractionDigits:2,maximumFractionDigits:2});}
 function show(v){if(v==null||v==='')return '';if(typeof v==='boolean')return v?'Yes':'No';if(Array.isArray(v))return v.map(function(x){return typeof x==='object'?[x.qty,x.name].filter(Boolean).join(' × '):String(x);}).join(', ');if(typeof v==='object')return JSON.stringify(v);return /^\d{4}-\d{2}-\d{2}T/.test(String(v))?when(v):String(v);}
 function tile(label,value){return '<div class="card" style="padding:12px;gap:2px;display:flex;flex-direction:column"><span class="muted" style="font-size:13px">'+esc(label)+'</span><strong style="font-size:22px">'+esc(String(value))+'</strong></div>';}
 function grid(inner){return '<div class="grid" style="display:grid;grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:8px">'+inner+'</div>';}
 function hq(){
  var d=S.data,due=(d.due||[]);
  return '<div class="card stack" data-lzf-keep="1"><div style="display:flex;justify-content:space-between;align-items:baseline;gap:8px;flex-wrap:wrap"><h2 class="dh">Lytmoz HQ</h2><span class="muted" style="font-size:13px">As of '+esc(when(d.at))+'</span></div>'+
   grid((d.hq||[]).map(function(x){return tile(x.label,num(x.value));}).join('')+(due.length?due.map(function(x){return tile('Still due ('+x.invoices+' invoice'+(x.invoices===1?'':'s')+')',money(x.cents,x.currency));}).join(''):tile('Still due','Nothing')))+'</div>';
 }
 function business(b){
  var head='<div style="display:flex;justify-content:space-between;align-items:baseline;gap:8px;flex-wrap:wrap"><h2 class="dh">'+esc(b.name)+'</h2><span class="pill">Read only</span></div>';
  if(!b.enabled)return '<div class="card stack">'+head+'<p class="muted" style="margin:0">Switched off in Connected businesses.</p></div>';
  if(!b.ready)return '<div class="card stack">'+head+'<p class="muted" style="margin:0">Not set up yet. The owner finishes the link in Connected businesses.</p></div>';
  if(!(b.parts||[]).length)return '<div class="card stack">'+head+'<p class="muted" style="margin:0">You have no job in '+esc(b.name)+', so there is nothing for you to read here.</p></div>';
  var sm=S.sum[b.key],figs='';
  if(b.summary){figs=!sm?'<p class="muted" style="margin:0">Loading figures…</p>':sm.error?'<p class="msg err" style="margin:0">'+esc(sm.error)+'</p>':grid(Object.keys(sm.data||{}).map(function(k){return tile(words(k),num(sm.data[k]));}).join('')||'<p class="muted" style="margin:0">No figures to show.</p>');}
  var parts=(b.parts||[]).map(function(p){var key=b.key+'.'+p.part,L=S.lists[key];
   var body=!L?'':L.loading?'<p class="muted" style="margin:0">Loading…</p>':L.error?'<p class="msg err" style="margin:0">'+esc(L.error)+'</p>':
    (L.rows.length?L.rows.slice(0,10).map(function(r){var bits=[p.status&&r[p.status]?words(r[p.status]):'',p.amount&&r[p.amount]!=null?num(r[p.amount]):'',p.at&&r[p.at]?when(r[p.at]):''].filter(Boolean).join(' · ');
      var extra=(p.show||[]).map(function(s){var v=show(r[s[0]]);return v?'<span>'+esc(s[1])+': '+esc(v)+'</span>':'';}).filter(Boolean).join('<br>');
      return '<div class="item" style="display:block"><strong>'+esc(String((p.title&&r[p.title])||('#'+(r[p.id_field||'id']||''))))+'</strong>'+(bits?'<br><span class="muted" style="font-size:13px">'+esc(bits)+'</span>':'')+(extra?'<div class="muted" style="font-size:13px;margin-top:4px">'+extra+'</div>':'')+'</div>';}).join('')+(L.rows.length>10?'<p class="muted" style="margin:0;font-size:13px">Showing the latest 10 of '+L.rows.length+'.</p>':''):'<p class="muted" style="margin:0">Nothing here right now.</p>');
   return '<div class="stack" style="gap:6px"><div style="display:flex;justify-content:space-between;align-items:center;gap:8px"><strong>'+esc(p.label||words(p.part))+'</strong><button type="button" class="btn small ghost" data-hs-list="'+esc(key)+'">'+(L&&!L.loading?'Refresh':'Show latest')+'</button></div>'+body+'</div>';}).join('');
  return '<div class="card stack">'+head+figs+parts+'<p class="muted" style="margin:0;font-size:13px">Studio only reads '+esc(b.name)+'. To act on this work, use the app it belongs to, such as Sales or Helpdesk.</p></div>';
 }
 function later(){return '<div class="card stack"><h2 class="dh">More systems</h2><p class="muted" style="margin:0;font-size:14px">Other systems appear here by themselves once the owner connects them in Connected businesses.</p></div>';}
 function paint(){var r=root();if(!r)return;if(S.error){r.innerHTML='<p class="msg err">'+esc(S.error)+'</p><button class="btn ghost" data-hs-retry>Try again</button>';return;}if(!S.data){r.innerHTML='<p class="muted">Loading…</p>';return;}
  r.innerHTML=hq()+(S.data.businesses||[]).map(business).join('')+later();}
 function summaries(){return Promise.all((S.data.businesses||[]).filter(function(b){return b.enabled&&b.ready&&b.summary&&(b.parts||[]).length;}).map(function(b){
  return read(b.key,b.parts[0].part,'summary').then(function(d){S.sum[b.key]={data:d.data||{}};},function(e){S.sum[b.key]={error:friendly(e)};}).then(paint);}));}
 function list(key){var i=key.indexOf('.'),biz=key.slice(0,i),part=key.slice(i+1);if(S.busy[key])return Promise.resolve();S.busy[key]=true;S.lists[key]={loading:true};paint();
  return read(biz,part,'list').then(function(d){S.lists[key]={rows:Array.isArray(d.data)?d.data:[]};},function(e){S.lists[key]={error:friendly(e)};}).then(function(){S.busy[key]=false;paint();});}
 function open(){S.data=null;S.error=null;S.sum={};S.lists={};paint();
  return rpc('studio_context').then(function(d){S.data=d;paint();return summaries();},function(e){S.error=friendly(e);paint();});}
 document.addEventListener('click',function(e){var b;if(!e.target.closest||!e.target.closest('#hqstudio-root'))return;
  if(e.target.closest('[data-hs-retry]')){open();return;}
  if((b=e.target.closest('[data-hs-list]'))){list(b.dataset.hsList);}});
 window.LZHqStudio={open:open,readable:readable,reads:READS.slice()};
})();
