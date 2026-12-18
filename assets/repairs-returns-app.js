// App 65 — Repairs & Returns: customer return authorizations and repair cases.
// Wave 4: a case can be handed to a team member (Handled by); they are notified and see it in My Day.
// App frame (owner's standard, 18 Dec 2026): the overseer opens on Overview (figures, Needs you, people, activity);
// staff open on My work (the cases handed to them, with their actions). Functions are the sideways tabs.
(function(){
 if(!window.LZ)return;
 var LZ=window.LZ,sb=LZ.sb,esc=LZ.esc,UI=LZ.ui.for('Repairs & Returns', 'wrench'),F=function(){return LZ.frame;};
 var S={data:null,error:null,tab:null,me:null,showNew:false};
 var CLOSED=['closed','returned','cancelled','refunded','exchanged','rejected'];
 var TABS_ALL=[['cases','All cases'],['returns','Returns'],['repairs','Repairs'],['history','History']];
 function rpc(fn,args){return sb.rpc(fn,args||{}).then(function(r){if(r.error)throw r.error;return r.data;});}
 function friendly(e){var m=e&&e.message||'Something went wrong.';if(/schema cache|PGRST202|Could not find the function/i.test(m))return 'Repairs & Returns needs its database migration before it can be used.';if(/42501|permission/i.test(m))return 'Your account does not have permission to perform that action.';return m;}
 function root(){return document.getElementById('rr-root');}
 function load(){return Promise.all([rpc('rr_context'),S.me?Promise.resolve(S.me):(LZ.me?LZ.me().catch(function(){return null;}):Promise.resolve(null))]).then(function(r){S.data=r[0];S.me=r[1];S.error=null;},function(e){S.error=friendly(e);});}
 function open(sub){S.tab=sub&&/^[a-z]+$/.test(sub)?sub:null;S.showNew=false;var r=root();if(r)r.innerHTML='<p class="muted">Loading repair and return cases…</p>';load().then(paint);}
 function note(f,t){var n=f.querySelector('.msg');if(n){n.hidden=false;LZ.setMsg(n,t,'err');}}
 function isOpen(c){return CLOSED.indexOf(c.status)<0;}
 function mine(c){return S.me&&c.handler===S.me.id;}
 function view(){return F().viewFor(S.data.can_review||S.data.can_manage&&F().isOwner());}
 function lbl(s){return String(s||'').replace(/_/g,' ');}
 function tone(c){var d=F().days(c.created_at);return !isOpen(c)?'':d>=14?'late':d>=7?'slow':'';}
 var next={return:{requested:['approved','rejected'],approved:['received'],received:['inspected'],inspected:['refunded','exchanged','closed']},repair:{intake:['diagnosing','cancelled'],diagnosing:['awaiting_parts','in_repair','cancelled'],awaiting_parts:['in_repair','cancelled'],in_repair:['quality_check','awaiting_parts','cancelled'],quality_check:['in_repair','ready'],ready:['returned']}};
 function action(c){var options=((next[c.case_type]||{})[c.status]||[]).filter(function(x){return c.status==='requested'?S.data.can_review:S.data.can_manage;});if(!options.length)return '';return '<form class="rr-transition row" data-case="'+c.id+'" style="gap:8px;flex-wrap:wrap"><select name="status" required aria-label="Next step">'+options.map(function(x){return '<option value="'+x+'">'+lbl(x)+'</option>';}).join('')+'</select><input name="note" maxlength="1000" placeholder="Update note (optional)" style="min-width:130px;flex:1"><button class="btn small">Update status</button><p class="msg" role="status" hidden></p></form>';}
 function assign(c,bare){var t=S.data.team||[];var who=bare?'':'<small class="muted">Handled by: '+esc(c.handler_name||'Not assigned')+'</small>';if(!S.data.can_manage||!isOpen(c))return '<div>'+who+'</div>';return '<form class="rr-assign row" data-case="'+c.id+'" style="gap:8px;flex-wrap:wrap;align-items:center">'+who+'<select name="handler" aria-label="Handled by"><option value="">'+(bare?'Choose who handles it':'Not assigned')+'</option>'+t.map(function(p){return '<option value="'+esc(p.id)+'"'+(p.id===c.handler?' selected':'')+'>'+esc(p.name)+'</option>';}).join('')+'</select><button class="btn small ghost">Assign</button><p class="msg" role="status" hidden></p></form>';}
 function decide(c){return '<form class="rr-transition row" data-case="'+c.id+'" style="gap:6px"><input name="note" maxlength="1000" placeholder="Reason (optional)"><button class="btn small" name="status" value="approved">Approve return</button><button class="btn small ghost" name="status" value="rejected">Reject</button><p class="msg" role="status" hidden></p></form>';}
 function form(){return S.data.can_manage?'<form id="rr-new" class="card stack"><strong>Register a case</strong><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:8px"><label>Case type<select name="type" required><option value="return">Product return</option><option value="repair">Product repair</option></select></label><label>Case reference<input name="reference" required maxlength="40" placeholder="RR-2026-001"></label></div><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:8px"><label>Customer name<input name="customer" required maxlength="160"></label><label>Contact<input name="contact" maxlength="80"></label></div><div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:8px"><label>Product code<input name="product" required maxlength="80"></label><label>Serial / batch<input name="serial" maxlength="100"></label></div><label>Original order / invoice reference<input name="order_ref" maxlength="80"></label><label>Warranty status<select name="warranty"><option value="unknown">Not verified</option><option value="in_warranty">In warranty</option><option value="out_of_warranty">Out of warranty</option></select></label><label>Issue / return reason<textarea name="reason" required minlength="5" maxlength="2000" rows="3"></textarea></label><p class="muted">This register does not issue refunds, create credit notes, change inventory or trigger shipping. Those actions remain in their finance, stock and delivery apps.</p><p class="msg" role="status" hidden></p><div class="row" style="gap:8px"><button class="btn">Create case</button><button type="button" class="btn ghost" data-rr-new="0">Cancel</button></div></form>':'';}

 // ---- Overview (overseer) ----
 function overview(){
  var a=S.data.cases||[],open=a.filter(isOpen),fr=F();
  var waiting=a.filter(function(c){return c.case_type==='return'&&c.status==='requested';});
  var unassigned=open.filter(function(c){return !c.handler;});
  var late=open.filter(function(c){return fr.days(c.created_at)>=14;});
  var k=fr.kpis([{label:'Open cases',value:open.length},{label:'Returns waiting for a decision',value:waiting.length,tone:waiting.length?'warn':''},{label:'Active repairs',value:open.filter(function(c){return c.case_type==='repair';}).length},{label:'Ready for the customer',value:a.filter(function(c){return c.status==='ready';}).length,tone:'good'},{label:'Open 14+ days',value:late.length,tone:late.length?'bad':'',hint:'Needs chasing'}]);
  var needs=[];
  if(S.data.can_review)waiting.forEach(function(c){needs.push({title:'Return '+c.reference+' · '+c.customer_name,meta:c.product_code+' · '+lbl(c.warranty_status)+' · '+c.reason,since:c.created_at,actions:decide(c)});});
  if(S.data.can_manage)unassigned.forEach(function(c){needs.push({title:'No one is handling '+c.reference,meta:(c.case_type==='return'?'Return':'Repair')+' · '+c.customer_name+' · '+lbl(c.status),since:c.created_at,actions:assign(c,true)});});
  var people={};open.concat(a.filter(function(c){return !isOpen(c)&&fr.days(c.updated_at)<=30;})).forEach(function(c){var n=c.handler_name||'Not assigned';var p=people[n]||(people[n]={name:n,open:0,done:0,oldest:null});if(isOpen(c)){p.open++;if(!p.oldest||c.created_at<p.oldest)p.oldest=c.created_at;}else p.done++;});
  var prow=Object.keys(people).map(function(n){return people[n];}).sort(function(x,y){return y.open-x.open;});
  var ptable=fr.table('rr-people',[{k:'name',label:'Person'},{k:'open',label:'Open cases'},{k:'oldest',label:'Oldest open',html:function(r){return r.oldest?fr.age(r.oldest,7,14):'—';},text:function(r){return r.oldest?fr.days(r.oldest)+' days':'';}},{k:'done',label:'Closed (30 days)'}],prow,{empty:'No cases yet. When cases are registered and handed out, each person\'s workload shows here.',share:'repairs-people'});
  var ev=(S.data.events||[]).slice(0,8);
  var atable=fr.feed(ev.map(function(e){return {when:e.created_at,ref:e.case_reference,what:lbl(e.event_type),note:e.note&&e.note!=='Case registered.'?e.note:''};}),'Nothing has happened yet.');
  return k+fr.needs(needs,'No return is waiting for your decision and every open case has someone handling it.')+fr.section('People and their cases',ptable)+fr.section('Latest activity',atable,'<button type="button" class="btn small ghost" data-rr-tab="history">Full history</button>');
 }
 // ---- My work (staff) ----
 function myWork(){
  var fr=F(),a=(S.data.cases||[]).filter(function(c){return mine(c)&&isOpen(c);}).sort(function(x,y){return x.created_at<y.created_at?-1:1;});
  if(!a.length)return fr.empty('Nothing is handed to you right now. When a manager gives you a case, it appears here and in My Day.');
  return '<div class="lzf-work">'+a.map(function(c){return '<article class="lzf-item '+tone(c)+'"><div class="lzf-item-h"><div><b>'+esc(c.reference)+' · '+(c.case_type==='return'?'Return':'Repair')+'</b><br><small>'+esc(c.customer_name)+(c.contact?' · '+esc(c.contact):'')+' · '+esc(c.product_code)+(c.serial_number?' · '+esc(c.serial_number):'')+'</small></div><div class="row" style="gap:6px"><span class="pill">'+esc(lbl(c.status))+'</span>'+fr.age(c.created_at,7,14)+'</div></div><p>'+esc(c.reason)+'</p><small>Warranty: '+esc(lbl(c.warranty_status))+(c.order_reference?' · Order '+esc(c.order_reference):'')+'</small>'+action(c)+'<div>'+fr.helpButton('Repairs & Returns',c.reference,'repairsreturns')+'</div></article>';}).join('')+'</div>';
 }
 // ---- Cases (the function tab: results as a table) ----
 function cases(){
  var fr=F(),a=(S.data.cases||[]).filter(function(c){return S.tab==='returns'?c.case_type==='return':S.tab==='repairs'?c.case_type==='repair':true;});
  var statuses={};a.forEach(function(c){statuses[c.status]=1;});
  var handlers={};a.forEach(function(c){handlers[c.handler_name||'Not assigned']=1;});
  var add=S.data.can_manage?(S.showNew?form():'<div><button type="button" class="btn" data-rr-new="1">Register a case</button></div>'):'';
  return add+fr.table('rr-cases',[
   {k:'reference',label:'Case',html:function(c){return '<b>'+esc(c.reference)+'</b><span class="lzf-sub">'+(c.case_type==='return'?'Return':'Repair')+' · '+esc(c.product_code)+'</span>';},text:function(c){return c.reference+' '+c.case_type+' '+c.product_code;}},
   {k:'customer_name',label:'Customer'},
   {k:'status',label:'Status',html:function(c){return '<span class="pill">'+esc(lbl(c.status))+'</span>';},text:function(c){return lbl(c.status);}},
   {k:'handler_name',label:'Handled by',html:function(c){return S.data.can_manage&&isOpen(c)?assign(c):esc(c.handler_name||'Not assigned');},text:function(c){return c.handler_name||'Not assigned';}},
   {k:'created_at',label:'Waiting',html:function(c){return isOpen(c)?fr.age(c.created_at,7,14):'<span class="muted">Closed</span>';},text:function(c){return isOpen(c)?fr.days(c.created_at)+' days':'closed';}},
   {k:'id',label:'Next step',html:function(c){return action(c)||'<span class="muted">—</span>';},text:function(){return '';}}
  ],a.map(function(c){var r=Object.assign({},c);r.handler_key=c.handler_name||'Not assigned';return r;}),{search:'Search case, customer or product',filters:[{k:'status',label:'Status',options:Object.keys(statuses).map(function(s){return [s,lbl(s)];})},{k:'handler_key',label:'Handled by',options:Object.keys(handlers).map(function(h){return [h,h];})}],empty:S.data.can_manage?'No cases here yet. Register the first one with the button above.':'No cases here yet.',share:'repairs-cases',rowClass:tone});
 }
 function history(){var fr=F();return fr.table('rr-history',[{k:'created_at',label:'Date',text:function(e){return fr.when(e.created_at);}},{k:'case_reference',label:'Case'},{k:'event_type',label:'Event',text:function(e){return lbl(e.event_type);}},{k:'note',label:'Details'}],S.data.events||[],{search:'Search the history',empty:'No case history recorded.',share:'repairs-history'});}
 function render(){
  if(S.error)return '<p class="msg err">'+esc(S.error)+'</p><button class="btn ghost" data-rr-retry>Try again</button>';
  if(!S.data)return '<p class="muted">Loading…</p>';
  var fr=F(),v=view(),a=S.data.cases||[],mineN=a.filter(function(c){return mine(c)&&isOpen(c);}).length;
  var tabs=v==='overseer'?[['overview','Overview']].concat(mineN?[['mine','My work',mineN]]:[]).concat(TABS_ALL):[['mine','My work',mineN]].concat(TABS_ALL);
  if(!S.tab||!tabs.some(function(t){return t[0]===S.tab;}))S.tab=tabs[0][0];
  var body=S.tab==='overview'?overview():S.tab==='mine'?myWork():S.tab==='history'?history():cases();
  return '<div class="lzf">'+fr.tabs(tabs,S.tab,'data-rr-tab')+body+'<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Repairs & Returns tracks intake, warranty checks, inspection, repair progress and customer hand-back. It does not replace Maintenance asset servicing, Inventory movements, Invoicing/refunds or Shipping & Delivery.</p></details></div>';
 }
 function paint(){var r=root();if(r)r.innerHTML=render();}
 document.addEventListener('click',function(e){var b=e.target.closest('[data-rr-tab],[data-rr-retry],[data-rr-new]');if(!b||!b.closest('[data-panel="repairsreturns"]'))return;if(b.dataset.rrTab){S.tab=b.dataset.rrTab;S.showNew=false;paint();}else if(b.dataset.rrNew!==undefined){S.showNew=b.dataset.rrNew==='1';paint();}else open(S.tab);});
 var submitter=null;document.addEventListener('click',function(e){var b=e.target.closest&&e.target.closest('form.rr-transition button[name=status]');submitter=b||null;},true);
 document.addEventListener('submit',function(e){var f=e.target,v;if(!f.closest||!f.closest('[data-panel="repairsreturns"]'))return;
  if(f.id==='rr-new'){e.preventDefault();v=Object.fromEntries(new FormData(f));rpc('rr_case_create',{case_type_:v.type,case_ref_:v.reference,customer_name_:v.customer,contact_:v.contact,product_code_:v.product,serial_number_:v.serial,order_reference_:v.order_ref,warranty_status_:v.warranty,reason_:v.reason}).then(function(){S.showNew=false;UI.ok('Case registered.');return load();}).then(paint).catch(function(x){note(f,friendly(x));});}
  else if(f.matches('.rr-assign')){e.preventDefault();v=Object.fromEntries(new FormData(f));rpc('rr_case_assign',{case_id_:Number(f.dataset.case),handler_:v.handler||null}).then(function(){UI.ok(v.handler?'Case handed over. They have been told.':'Case unassigned.');return load();}).then(paint).catch(function(x){note(f,friendly(x));});}
  else if(f.matches('.rr-transition')){e.preventDefault();v=Object.fromEntries(new FormData(f));var st=(submitter&&submitter.form===f&&submitter.value)||v.status;rpc('rr_case_transition',{case_id_:Number(f.dataset.case),next_status_:st,note_:v.note||''}).then(function(){UI.ok('Case updated: '+lbl(st)+'.');return load();}).then(paint).catch(function(x){note(f,friendly(x));});}
 });
 window.LZRepairsReturns={open:open};
})();
