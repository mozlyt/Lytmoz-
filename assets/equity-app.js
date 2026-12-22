// App 38 — Equity: share classes, shareholders, the cap table and the share ledger.
// The cap table is always worked out from the ledger. The ledger is append-only: a mistake is fixed with a new entry
// (a transfer back or a cancellation), so the history of who owned what stays complete.
(function(){
 if(!window.LZ)return;
 var LZ=window.LZ,sb=LZ.sb,esc=LZ.esc,UI=LZ.ui.for('Equity', 'pie');
 var S={data:null,error:null,tab:'cap',editClass:null,editHolder:null};
 var KIND={issue:'Issue',transfer:'Transfer',cancel:'Cancellation'},HK={person:'Person',company:'Company',trust:'Trust',other:'Other'};
 function rpc(fn,args){return sb.rpc(fn,args||{}).then(function(r){if(r.error)throw r.error;return r.data;});}
 function friendly(e){var m=e&&e.message||'Something went wrong.';if(/schema cache|PGRST202|Could not find the function/i.test(m))return 'Equity needs its database update before it can be used.';if(/42501|permission/i.test(m))return 'Your account does not have permission to do that in Equity.';return m;}
 function root(){return document.getElementById('eq-root');}
 function load(){return rpc('eq_context').then(function(d){S.data=d;S.error=null;},function(e){S.error=friendly(e);});}
 function open(){var r=root();if(r)r.innerHTML='<p class="muted">Loading ownership records…</p>';load().then(paint);}
 function num(v){return new Intl.NumberFormat('en-GH',{maximumFractionDigits:0}).format(Number(v)||0);}
 function pct(v){return (Math.round((Number(v)||0)*100)/100).toFixed(2)+'%';}
 function money(v,c){return v==null?'—':new Intl.NumberFormat('en-GH',{style:'currency',currency:c||'GHS',maximumFractionDigits:4}).format(Number(v)||0);}
 // Cap table from holders' holdings: shares per class, share of all issued shares and share of votes.
 function capTable(holders,classes){
  var votes={},rows=[],totalShares=0,totalVotes=0;(classes||[]).forEach(function(c){votes[c.id]=Number(c.votes_per_share)||0;});
  (holders||[]).forEach(function(h){var by={},s=0,v=0;(h.holdings||[]).forEach(function(x){var n=Number(x.shares)||0;if(n<=0)return;by[x.class_id]=n;s+=n;v+=n*(votes[x.class_id]||0);});
   if(s>0){rows.push({id:h.id,name:h.name,kind:h.kind,byClass:by,shares:s,votes:v});totalShares+=s;totalVotes+=v;}});
  rows.forEach(function(r){r.pct=totalShares?r.shares*100/totalShares:0;r.votePct=totalVotes?r.votes*100/totalVotes:0;});
  rows.sort(function(a,b){return b.shares-a.shares||String(a.name).localeCompare(String(b.name));});
  return {rows:rows,totalShares:totalShares,totalVotes:totalVotes};
 }
 function classOf(id){return (S.data.classes||[]).filter(function(c){return c.id===id;})[0];}
 function holderOf(id){return (S.data.holders||[]).filter(function(h){return h.id===id;})[0];}
 function stats(t){var c=S.data.classes||[];return '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:8px"><div class="card"><small class="muted">Shareholders</small><h3>'+t.rows.length+'</h3></div><div class="card"><small class="muted">Shares issued</small><h3>'+num(t.totalShares)+'</h3></div><div class="card"><small class="muted">Share classes</small><h3>'+c.length+'</h3></div><div class="card"><small class="muted">Ledger entries</small><h3>'+(S.data.ledger||[]).length+'</h3></div></div>';}
 function tabs(){return '<div class="row" style="gap:8px;flex-wrap:wrap">'+[['cap','Cap table'],['holders','Shareholders'],['classes','Share classes'],['ledger','History']].map(function(t){return '<button class="btn small '+(S.tab===t[0]?'':'ghost')+'" data-eq-tab="'+t[0]+'">'+t[1]+'</button>';}).join('')+'</div>';}
 function capView(t){
  var cls=S.data.classes||[];
  if(!t.rows.length)return '<div class="card stack"><strong>Cap table</strong><p class="muted">No shares have been issued yet. Add a share class and a shareholder, then record an issue.</p></div>';
  return '<div class="card stack"><div class="row between"><strong>Cap table</strong><span class="pill">'+num(t.totalShares)+' shares</span></div><div class="stack">'+t.rows.map(function(r){
   return '<article class="card stack" style="gap:6px"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>'+esc(r.name)+'</strong><span class="pill">'+pct(r.pct)+'</span></div>'+
    '<div class="muted">'+cls.filter(function(c){return r.byClass[c.id];}).map(function(c){return num(r.byClass[c.id])+' '+esc(c.code);}).join(' · ')+'</div>'+
    '<div class="muted">'+pct(r.votePct)+' of the votes · '+esc(HK[r.kind]||r.kind)+'</div></article>';}).join('')+'</div>'+
   '<p class="muted" style="margin:0">Percentages are of all issued shares across classes. Votes use each class\'s votes per share.</p></div>';
 }
 function recordForm(){
  if(!S.data.can_manage)return '';var cls=(S.data.classes||[]),hs=(S.data.holders||[]);
  if(!cls.length||!hs.length)return '<div class="card"><p class="muted" style="margin:0">To record shares, first add at least one share class and one shareholder.</p></div>';
  var copt=cls.map(function(c){return '<option value="'+c.id+'">'+esc(c.code+' · '+c.name)+'</option>';}).join(''),hopt='<option value="">—</option>'+hs.map(function(h){return '<option value="'+h.id+'">'+esc(h.name)+'</option>';}).join('');
  return '<form id="eq-record" class="card stack"><strong>Record a share change</strong><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px"><label>What happened<select name="kind"><option value="issue">Issue new shares</option><option value="transfer">Transfer between shareholders</option><option value="cancel">Cancel shares</option></select></label><label>Share class<select name="class">'+copt+'</select></label><label>Number of shares<input name="shares" type="number" min="1" step="1" required></label></div>'+
   '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px"><label>From (transfer, cancel)<select name="from">'+hopt+'</select></label><label>To (issue, transfer)<select name="to">'+hopt+'</select></label></div>'+
   '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px"><label>Effective date<input name="date" type="date" required max="'+new Date().toISOString().slice(0,10)+'" value="'+new Date().toISOString().slice(0,10)+'"></label><label>Price per share (optional)<input name="price" type="number" min="0" step=".0001"></label><label>Reference (optional)<input name="reference" maxlength="80" placeholder="Board resolution, agreement no."></label></div>'+
   '<label>Note (required for a cancellation)<input name="note" maxlength="500"></label><p class="muted" style="margin:0">The share ledger cannot be edited later. A mistake is corrected with a new entry, such as a transfer back.</p><p class="msg" role="status" hidden></p><button class="btn">Record</button></form>';
 }
 function holdersView(){
  var hs=S.data.holders||[],e=S.editHolder?holderOf(S.editHolder):null,cls=S.data.classes||[];
  var form=S.data.can_manage?'<form id="eq-holder" class="card stack"'+(e?' data-lzf-keep="1"':'')+'><strong>'+(e?'Edit shareholder':'Add a shareholder')+'</strong><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px"><label>Name<input name="name" required maxlength="160" value="'+esc(e?e.name:'')+'"></label><label>Type<select name="kind">'+Object.keys(HK).map(function(k){return '<option value="'+k+'"'+(e&&e.kind===k?' selected':'')+'>'+HK[k]+'</option>';}).join('')+'</select></label></div><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px"><label>Email (optional)<input name="email" type="email" maxlength="254" value="'+esc(e?e.email:'')+'"></label><label>Phone (optional)<input name="phone" maxlength="40" value="'+esc(e?e.phone:'')+'"></label></div><label>Note (optional)<input name="note" maxlength="500" value="'+esc(e?e.note:'')+'"></label><p class="msg" role="status" hidden></p><div class="row" style="gap:8px"><button class="btn">'+(e?'Save changes':'Add shareholder')+'</button>'+(e?'<button type="button" class="btn ghost" data-eq-cancel-edit>Cancel</button>':'')+'</div></form>':'';
  return form+'<div class="card stack"><div class="row between"><strong>Shareholders</strong><span class="pill">'+hs.length+'</span></div>'+(hs.length?hs.map(function(h){var held=(h.holdings||[]).map(function(x){var c=classOf(x.class_id);return num(x.shares)+' '+esc(c?c.code:'');}).join(' · ');
   return '<article class="card stack" style="gap:4px"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>'+esc(h.name)+'</strong>'+(S.data.can_manage?'<button class="btn small ghost" data-eq-edit-holder="'+h.id+'">Edit</button>':'')+'</div><div class="muted">'+esc(HK[h.kind]||h.kind)+(h.email?' · '+esc(h.email):'')+(h.phone?' · '+esc(h.phone):'')+'</div><div class="muted">'+(held||'Holds no shares now')+'</div>'+(h.note?'<div class="muted">'+esc(h.note)+'</div>':'')+'</article>';}).join(''):'<p class="muted">No shareholders yet.</p>')+'</div>'+(cls.length?'':'');
 }
 function classesView(){
  var cs=S.data.classes||[],e=S.editClass?classOf(S.editClass):null;
  var form=S.data.can_manage?'<form id="eq-class" class="card stack"'+(e?' data-lzf-keep="1"':'')+'><strong>'+(e?'Edit share class':'Add a share class')+'</strong><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:8px"><label>Code<input name="code" required maxlength="12" placeholder="ORD" value="'+esc(e?e.code:'')+'"></label><label>Name<input name="name" required maxlength="80" placeholder="Ordinary shares" value="'+esc(e?e.name:'')+'"></label><label>Votes per share<input name="votes" type="number" min="0" max="1000" step=".0001" required value="'+(e?e.votes_per_share:1)+'"></label></div><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:8px"><label>Par value<input name="par" type="number" min="0" step=".0001" required value="'+(e?e.par_value:0)+'"></label><label>Currency<select name="currency">'+['GHS','USD','NGN'].map(function(c){return '<option'+(e&&e.currency===c?' selected':'')+'>'+c+'</option>';}).join('')+'</select></label><label>Authorized shares (blank = no limit)<input name="authorized" type="number" min="1" step="1" value="'+(e&&e.authorized_shares!=null?e.authorized_shares:'')+'"></label></div>'+(e?'<label><span>Open for new issues</span><select name="active"><option value="true"'+(e.active?' selected':'')+'>Yes</option><option value="false"'+(e.active?'':' selected')+'>No, closed</option></select></label>':'')+'<label>Note (optional)<input name="note" maxlength="500" value="'+esc(e?e.note:'')+'"></label><p class="msg" role="status" hidden></p><div class="row" style="gap:8px"><button class="btn">'+(e?'Save changes':'Add class')+'</button>'+(e?'<button type="button" class="btn ghost" data-eq-cancel-edit>Cancel</button>':'')+'</div></form>':'';
  return form+'<div class="card stack"><div class="row between"><strong>Share classes</strong><span class="pill">'+cs.length+'</span></div>'+(cs.length?cs.map(function(c){return '<article class="card stack" style="gap:4px"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>'+esc(c.code)+' · '+esc(c.name)+'</strong>'+(S.data.can_manage?'<button class="btn small ghost" data-eq-edit-class="'+c.id+'">Edit</button>':'')+'</div><div class="muted">'+num(c.issued)+' issued'+(c.authorized_shares!=null?' of '+num(c.authorized_shares)+' authorized':'')+' · '+esc(c.votes_per_share)+' vote(s) per share · par '+money(c.par_value,c.currency)+(c.active?'':' · closed')+'</div>'+(c.note?'<div class="muted">'+esc(c.note)+'</div>':'')+'</article>';}).join(''):'<p class="muted">No share classes yet.</p>')+'</div>';
 }
 function ledgerView(){var l=S.data.ledger||[];return '<div class="card stack"><strong>Share history</strong>'+(l.length?'<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Date</th><th>What</th><th>Shares</th><th>From → To</th><th>Details</th></tr></thead><tbody>'+l.map(function(x){return '<tr><td>'+esc(x.effective_date)+'</td><td>'+esc(KIND[x.kind]||x.kind)+'</td><td>'+num(x.shares)+' '+esc(x.class_code)+'</td><td>'+esc(x.from||'—')+' → '+esc(x.to||'—')+'</td><td>'+esc([x.price_per_share!=null?money(x.price_per_share,x.currency)+' each':'',x.reference,x.note,x.by?'by '+x.by:''].filter(Boolean).join(' · '))+'</td></tr>';}).join('')+'</tbody></table></div>':'<p class="muted">Nothing recorded yet.</p>')+'</div>';}
 function paint(){var r=root();if(!r)return;if(S.error){r.innerHTML='<p class="msg err">'+esc(S.error)+'</p><button class="btn ghost" data-eq-retry>Try again</button>';return;}if(!S.data){r.innerHTML='<p class="muted">Loading…</p>';return;}
  var t=capTable(S.data.holders,S.data.classes);
  r.innerHTML=stats(t)+tabs()+(S.tab==='holders'?holdersView():S.tab==='classes'?classesView():S.tab==='ledger'?ledgerView():recordForm()+capView(t))+'<div class="card"><strong>What this app keeps</strong><p class="muted" style="margin:0">Equity is the company\'s register of who owns which shares. It does not move money, sign documents or file anything with the Registrar. Keep the signed agreements in Documents.</p></div>';}
 function fail(f,x){var m=f.querySelector('.msg');if(m){LZ.setMsg(m,friendly(x),'err');m.hidden=false;}}
 document.addEventListener('click',function(e){var b;
  if((b=e.target.closest('[data-eq-tab]'))){S.tab=b.dataset.eqTab;S.editClass=S.editHolder=null;paint();return;}
  if(e.target.closest('[data-eq-retry]')){open();return;}
  if((b=e.target.closest('[data-eq-edit-class]'))){S.editClass=Number(b.dataset.eqEditClass);paint();return;}
  if((b=e.target.closest('[data-eq-edit-holder]'))){S.editHolder=Number(b.dataset.eqEditHolder);paint();return;}
  if(e.target.closest('[data-eq-cancel-edit]')){S.editClass=S.editHolder=null;paint();}});
 document.addEventListener('submit',function(e){var f=e.target,v;
  if(f.id==='eq-class'){e.preventDefault();v=Object.fromEntries(new FormData(f));rpc('eq_class_save',{id_:S.editClass,code_:v.code,name_:v.name,votes_per_share_:Number(v.votes),par_value_:Number(v.par),currency_:v.currency,authorized_shares_:v.authorized===''?null:Number(v.authorized),note_:v.note,active_:v.active===undefined?true:v.active==='true'}).then(function(){S.editClass=null;UI.ok('Share class saved.');}).then(load).then(paint).catch(function(x){fail(f,x);});}
  else if(f.id==='eq-holder'){e.preventDefault();v=Object.fromEntries(new FormData(f));rpc('eq_holder_save',{id_:S.editHolder,name_:v.name,kind_:v.kind,email_:v.email,phone_:v.phone,note_:v.note}).then(function(){S.editHolder=null;UI.ok('Shareholder saved.');}).then(load).then(paint).catch(function(x){fail(f,x);});}
  else if(f.id==='eq-record'){e.preventDefault();v=Object.fromEntries(new FormData(f));
   var c=classOf(Number(v.class)),from=v.kind==='issue'?null:(v.from?Number(v.from):null),to=v.kind==='cancel'?null:(v.to?Number(v.to):null),fh=from&&holderOf(from),th=to&&holderOf(to);
   var what=v.kind==='issue'?'Issue '+num(v.shares)+' '+(c?c.code:'')+' shares to '+(th?th.name:'?'):v.kind==='transfer'?'Transfer '+num(v.shares)+' '+(c?c.code:'')+' shares from '+(fh?fh.name:'?')+' to '+(th?th.name:'?'):'Cancel '+num(v.shares)+' '+(c?c.code:'')+' shares held by '+(fh?fh.name:'?');
   UI.confirm({title:what+'?',points:['Effective '+v.date+'.','The share ledger cannot be edited afterwards. A mistake is fixed with a new entry.'],action:'Record it',
    run:function(){return rpc('eq_record',{kind_:v.kind,class_id_:Number(v.class),from_holder_:from,to_holder_:to,shares_:Number(v.shares),price_per_share_:v.price===''?null:Number(v.price),effective_date_:v.date,reference_:v.reference,note_:v.note});},done:'Recorded in the share ledger.'})
   .then(function(ok){if(ok)return load().then(paint);});}});
 window.LZEquity={open:open,capTable:capTable};
})();
