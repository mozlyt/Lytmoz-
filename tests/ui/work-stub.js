// In-memory stand-in for the connections database functions (bz_*, wr_*) and the biz-bridge function, for browser
// checks only (rules are tested in tests/db/connections_foundation_test.sql and tests/bridge).
(function(){
var orig=window.supabase.createClient, staff=window.__ROLE==='staff', JOB=window.__JOB||'order', ME=staff?'s1':'u1';
var names={u1:'Mensah Augustus',s1:JOB==='order'?'Ama Mensah':JOB==='delivery'?'Akos Stock':'Esi Reception',s2:'Efua Orders'};
function ago(h){return new Date(Date.now()-h*3600000).toISOString()}
function ok(v){return Promise.resolve({data:v,error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
var MOZ={orders:{label:'Customer orders',kind:'orders',app:19,id:'id',show:[['customer_phone','Phone'],['address','Address'],['delivery_method','Delivery'],['items','Items']],
   actions:[{key:'set',label:'Update the order',changes:true,args:{p_id:{type:'int',from:'id'},p_status:{type:'choice',choices:['confirmed','paid','delivered','cancelled'],label:'Move to'},p_note:{type:'text',max:500,optional:true,label:'Note (a reason is needed to cancel)'}}}],
   rows:[{id:101,customer_name:'Yaw Boateng',customer_phone:'0240000002',address:'Madina',delivery_method:'rider',items:[{name:'Massage mat',qty:2}],status:'new',total:160,created_at:ago(5)},
         {id:102,customer_name:'Abena Ofori',customer_phone:'0240000003',address:'Tema',delivery_method:'pickup',items:[{name:'Massage chair',qty:1}],status:'paid',total:4000,created_at:ago(1)}]},
 stock_orders:{label:'Franchise stock orders',kind:'business_orders',app:19,id:'id',show:[['reference','Reference'],['pieces','Pieces']],
   actions:[{key:'decide',label:'Confirm or reject',changes:true,args:{p_id:{type:'int',from:'id'},p_confirm:{type:'bool',label:'Confirm'},p_note:{type:'text',max:500,optional:true}}}],
   rows:[{id:7,franchise:'MOZLYT GH Madina',reference:'MS200A',pieces:30,status:'pending',amount:900,created_at:ago(30)}]},
 deliveries:{label:'MOZLYT deliveries',kind:'deliveries',app:66,id:'id',show:[['needs','Needs'],['items','Items'],['address','Deliver to'],['customer_phone',"Customer's phone"],['rider','Rider'],['free_riders','Riders you can send it to'],['vehicle','Vehicle'],['stage_times','Times'],['franchise','Franchise'],['hq_note','Notes so far']],
   actions:[{key:'send',label:'Send to a rider',changes:true,args:{p_id:{type:'int',from:'id'},p_phone:{type:'text',max:30,label:"The rider's phone number"}}},{key:'handled',label:'Problem handled',changes:true,args:{p_id:{type:'int',from:'id'},p_note:{type:'text',max:500,label:'What was done about it'}}}],
   rows:[{id:61,title:'Abena Ofori · order #102',status:'new',needs_person:true,needs:'No rider yet',items:'Massage chair x1',address:'Tema Community 25',customer_phone:'0240000003',free_riders:'Kwame Mensah · 0245551111 (online), Esi Owusu · 0206667777',vehicle:'bike',franchise:'MOZLYT GH (GH)',fee:15,created_at:ago(0.4)},
         {id:62,title:'Kofi Asante · order #98',status:'out',needs_person:true,needs:'Rider reported a problem: Customer not answering',items:'Massage gun x1',address:'Osu, Oxford Street',customer_phone:'0240000009',rider:'Kwame Mensah · 0245551111',vehicle:'bike',stage_times:'accepted 09:12 · picked up 09:40 · out 09:46',franchise:'MOZLYT GH (GH)',fee:20,created_at:ago(1.5)},
         {id:63,title:'Yaw Boateng · order #101',status:'accepted',needs_person:false,needs:null,items:'Massage mat x2',address:'Madina',rider:'Esi Owusu · 0206667777',vehicle:'bike',stage_times:'accepted 10:02',franchise:'MOZLYT GH (GH)',fee:15,created_at:ago(0.7)}]},
 support:{label:'Customer chats',kind:'conversations',app:15,id:'user_id',show:[['last','Last message'],['phone','Phone']],
   actions:[{key:'open',label:'Open the conversation',changes:true,args:{p_user:{type:'uuid',from:'user_id'}}},{key:'reply',label:'Reply',changes:true,args:{p_user:{type:'uuid',from:'user_id'},p_body:{type:'text',max:1000,label:'Reply'}}}],
   rows:[{user_id:'00000000-0000-0000-0000-00000000cc01',name:'Kwame Buyer',phone:'0550000001',last:'Where is my order?',waiting:true,last_at:ago(2)}]}};
var FARM={produce_orders:{label:'Produce orders',kind:'orders',app:19,id:'order_no',show:[['produce','Produce'],['kilos','Kilos']],
   actions:[{key:'step',label:'Move the order',changes:true,args:{p_order:{type:'int',from:'order_no'},p_step:{type:'choice',choices:['packed','collected','cancelled']}}}],
   rows:[{order_no:1,buyer:'Adwoa Market Stall',produce:'Tomatoes',kilos:50,stage:'placed',total:900,placed_at:ago(3)}]}};
var BIZ={mozlyt:{name:'MOZLYT',parts:MOZ,title:{orders:'customer_name',stock_orders:'franchise',support:'name',deliveries:'title'},status:{orders:'status',stock_orders:'status',deliveries:'status'},at:{orders:'created_at',stock_orders:'created_at',support:'last_at',deliveries:'created_at'},amount:{orders:'total',stock_orders:'amount',deliveries:'fee'}},
 farm:{name:'Green Valley Farm',parts:FARM,title:{produce_orders:'buyer'},status:{produce_orders:'stage'},at:{produce_orders:'placed_at'},amount:{produce_orders:'total'}}};
var JOBS={order:['mozlyt.orders','farm.produce_orders'],reception:['mozlyt.support'],delivery:['mozlyt.deliveries']};
function can(b,p){return !staff||JOBS[JOB].indexOf(b+'.'+p)>=0}
var THREAD=[{id:1,from_admin:false,body:'Where is my order?',created_at:ago(2)}];
var cards=[], seq=1, hist={};
function openOf(b,p,r){ if(p==='support') return r.waiting; if(p==='deliveries') return r.needs_person; var s=r.status||r.stage; return ['new','confirmed','paid','pending','placed','packed'].indexOf(s)>=0; }
function sync(b,p){ var B=BIZ[b],P=B.parts[p]; P.rows.forEach(function(r){ var sid=String(r[P.id]), c=cards.filter(function(x){return x.business===b&&x.part===p&&x.source_id===sid})[0], o=openOf(b,p,r);
   if(!c){ c={id:seq++,business:b,business_name:B.name,part:p,label:P.label,kind:P.kind,app_no:P.app,source_id:sid,opened_at:r[B.at[p]],due_at:new Date(new Date(r[B.at[p]]).getTime()+4*3600000).toISOString(),assigned_to:null,assignee:null,escalation:0,first_action_at:null}; cards.push(c); hist[c.id]=[{at:c.opened_at,event:'arrived',who:null,detail:{}}]; }
   c.title=r[B.title[p]]; c.status=B.status[p]?r[B.status[p]]:null; c.amount=B.amount[p]!=null?r[B.amount[p]]:null; if(c.open&&!o){c.closed_at=new Date().toISOString();hist[c.id].push({at:c.closed_at,event:'closed',detail:{}})} c.open=o; }); }
function view(c){ var x=Object.assign({},c); x.mine=c.assigned_to===ME; x.overdue=c.open&&new Date(c.due_at)<new Date(); x.needs_cover=c.open&&c.assigned_to==='s2'; return x; }
var F={
 bz_who:function(){ var parts=[]; Object.keys(BIZ).forEach(function(b){ Object.keys(BIZ[b].parts).forEach(function(p){ var P=BIZ[b].parts[p]; if(can(b,p)) parts.push({business:b,name:BIZ[b].name,part:p,label:P.label,kind:P.kind,app_no:P.app,app_name:P.app===19?'Sales':P.app===66?'Shipping & Delivery':'Helpdesk',id_field:P.id,show:P.show,actions:P.actions}); }); }); return ok({owner:!staff,manager:!staff,parts:parts}); },
 wr_stats:function(a){ var mine=cards.filter(function(c){return c.open&&c.assigned_to===ME&&c.app_no===a.app_no_&&can(c.business,c.part)}).length, un=cards.filter(function(c){return c.open&&!c.assigned_to&&c.app_no===a.app_no_&&can(c.business,c.part)}).length;
   return ok({mine:mine,unassigned:un,overdue:cards.filter(function(c){return c.open&&c.app_no===a.app_no_&&new Date(c.due_at)<new Date()}).length,escalated:cards.filter(function(c){return c.open&&c.escalation&&c.app_no===a.app_no_}).length,done_today:0,first_action_minutes:12}); },
 wr_queue:function(a){ var v=a.view_; return ok(cards.filter(function(c){ if(!can(c.business,c.part)||(a.app_no_&&c.app_no!==a.app_no_)||(a.business_&&c.business!==a.business_)) return false; if(a.q_&&c.title.toLowerCase().indexOf(a.q_.toLowerCase())<0&&c.source_id!==a.q_) return false;
   return v==='mine'?c.open&&c.assigned_to===ME:v==='open'?c.open&&!c.assigned_to:v==='team'?c.open:v==='overdue'?c.open&&new Date(c.due_at)<new Date():v==='escalated'?c.open&&c.escalation>0:v==='cover'?c.open&&c.assigned_to==='s2':v==='done'?!c.open:false; }).map(view)); },
 wr_take:function(a){ var c=cards.filter(function(x){return x.id===a.card_})[0]; if(c.assigned_to&&staff) return err('Someone already has this. Ask a manager to move it.'); c.assigned_to=ME; c.assignee=names[ME]; hist[c.id].push({at:new Date().toISOString(),event:'taken',who:names[ME],detail:{}}); return ok(view(c)); },
 wr_people:function(){ return ok([{id:'s1',name:'Ama Mensah',open_items:1,on_leave:false},{id:'s2',name:'Efua Orders',open_items:0,on_leave:true}]); },
 wr_assign:function(a){ var c=cards.filter(function(x){return x.id===a.card_})[0]; if(c.assigned_to&&c.assigned_to!==a.person_&&!a.why_) return err('Say why you are moving it (at least 3 characters).'); c.assigned_to=a.person_; c.assignee=names[a.person_]; hist[c.id].push({at:new Date().toISOString(),event:'assigned',who:names[ME],detail:{why:a.why_}}); return ok(view(c)); },
 wr_release:function(a){ var c=cards.filter(function(x){return x.id===a.card_})[0]; c.assigned_to=null; c.assignee=null; hist[c.id].push({at:new Date().toISOString(),event:'released',who:names[ME],detail:{why:a.why_}}); return ok(view(c)); },
 wr_escalate:function(a){ var c=cards.filter(function(x){return x.id===a.card_})[0]; if(a.why_.length<5) return err('Say what is wrong (at least 5 characters).'); c.escalation++; c.escalation_reason=a.why_; hist[c.id].push({at:new Date().toISOString(),event:'escalated',who:names[ME],detail:{level:c.escalation,why:a.why_}}); return ok(view(c)); },
 wr_note:function(a){ hist[a.card_].push({at:new Date().toISOString(),event:'note',who:names[ME],detail:{text:a.text_}}); return ok(true); },
 wr_history:function(a){ return ok(hist[a.card_]||[]); }
};
var REG={businesses:[{key:'mozlyt',name:'MOZLYT',enabled:false,has_key:false,has_public_key:false,version:0,pending:{by:'studio',at:ago(1),parts:[{key:'orders',label:'Customer orders',kind:'orders'},{key:'stock_orders',label:'Franchise stock orders',kind:'business_orders'},{key:'support',label:'Customer chats',kind:'conversations'}]},parts:[]}],
 kinds:[{kind:'orders',label:'Customer orders',app_no:19,app_name:'Sales'},{kind:'business_orders',label:'Orders between businesses',app_no:19,app_name:'Sales'},{kind:'conversations',label:'Customer conversations',app_no:15,app_name:'Helpdesk'},{kind:'deliveries',label:'Deliveries and riders',app_no:66,app_name:'Shipping & Delivery'}],recent:[{at:ago(1),business:'mozlyt',part:'-',action:'description.proposed',ok:true,who:null,detail:{}},{at:ago(2),business:'mozlyt',part:'-',action:'registered',ok:true,who:'Mensah Augustus',detail:{}}]};
function rec(b,a,d){REG.recent.unshift({at:new Date().toISOString(),business:b,part:'-',action:a,ok:true,who:'Mensah Augustus',detail:d||{}})}
F.bz_overview=function(){ return ok(JSON.parse(JSON.stringify(REG))); };
F.bz_description_accept=function(a){ var b=REG.businesses[0]; b.version++; b.parts=b.pending.parts.map(function(p){var k=REG.kinds.filter(function(x){return x.kind===p.kind})[0]; return {part:p.key,label:p.label,kind:p.kind,moved:false,app_no:k.app_no,app_name:k.app_name,actions:1,open:0}}); b.pending=null; rec('mozlyt','description.accepted'); return ok({ok:true,version:b.version}); };
F.bz_make_key=function(){ REG.businesses[0].has_key=true; rec('mozlyt','key.made'); return ok('9f2c'+'0'.repeat(56)+'ab12'); };
F.bz_set_public_key=function(a){ if((a.key_||'').length<20) return err('That does not look like a public key.'); REG.businesses[0].has_public_key=true; return ok(true); };
F.bz_set_enabled=function(a){ if(!a.why_||a.why_.length<3) return err('Give a reason (at least 3 characters).'); var b=REG.businesses[0]; if(a.on_&&!b.has_key) return err('Set up the door key first.'); b.enabled=a.on_; rec('mozlyt',a.on_?'switched.on':'switched.off',{why:a.why_}); return ok(true); };
F.bz_part_route=function(a){ if(!a.why_||a.why_.length<3) return err('Give a reason (at least 3 characters).'); var p=REG.businesses[0].parts.filter(function(x){return x.part===a.part_})[0], k=REG.kinds.filter(function(x){return x.kind===a.kind_})[0]; p.kind=k.kind; p.app_no=k.app_no; p.app_name=k.app_name; p.moved=true; rec('mozlyt','part.routed',{why:a.why_}); return ok({ok:true,app:{no:k.app_no,name:k.app_name}}); };
F.bz_register=function(a){ if(!/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(a.door_url_)) return err('new row for relation "connected_businesses" violates check constraint'); REG.businesses.push({key:a.key_,name:a.name_,enabled:false,has_key:false,has_public_key:false,version:0,pending:null,parts:[]}); rec(a.key_,'registered'); return ok(true); };
window.__BRIDGE=[];
var ofetch=window.fetch;
window.fetch=function(u,o){
  if(String(u).indexOf('/functions/v1/biz-bridge')<0) return ofetch.apply(this,arguments);
  var b=JSON.parse(o.body); window.__BRIDGE.push(b); var B=BIZ[b.business], P=B&&B.parts[b.part], res;
  if(!P||!can(b.business,b.part)) res=[403,{error:'You do not have this job. Ask the owner.'}];
  else if(b.action==='list'){ sync(b.business,b.part); res=[200,{data:P.rows,business:b.business,name:B.name}]; }
  else { var r=P.rows.filter(function(x){return String(x[P.id])===String(b.item)})[0], c=cards.filter(function(x){return x.business===b.business&&x.part===b.part&&x.source_id===String(b.item)})[0];
    if(b.action==='set'){ if(b.args.p_status==='cancelled'&&!b.args.p_note) res=[400,{error:'Say why the order is cancelled.'}]; else if(!b.args.p_status) res=[400,{error:'Choose a valid status.'}]; else { r.status=b.args.p_status; res=[200,{data:{id:r.id,status:r.status},business:b.business,name:B.name}]; } }
    else if(b.action==='decide'){ if(b.args.p_confirm===null||b.args.p_confirm===undefined) res=[400,{error:'Choose yes or no for confirm.'}]; else { r.status=b.args.p_confirm?'confirmed':'rejected'; res=[200,{data:r.status,business:b.business,name:B.name}]; } }
    else if(b.action==='open'){ res=[200,{data:THREAD,business:b.business,name:B.name}]; }
    else if(b.action==='reply'){ if(!b.args.p_body) res=[400,{error:'Fill in body.'}]; else { THREAD.push({id:THREAD.length+1,from_admin:true,body:b.args.p_body,created_at:new Date().toISOString()}); r.waiting=false; res=[200,{data:THREAD,business:b.business,name:B.name}]; } }
    else if(b.action==='send'){ var ph=String(b.args.p_phone||'').replace(/\D/g,'').slice(-9); if(ph.length<9) res=[400,{error:"Write the rider's phone number."}]; else if(ph!=='245551111'&&ph!=='206667777') res=[400,{error:'No approved rider of this franchise has that phone number.'}]; else { r.status='offered'; r.rider=ph==='245551111'?'Kwame Mensah · 0245551111':'Esi Owusu · 0206667777'; r.needs_person=false; r.needs=null; r.free_riders=null; r.hq_note='01 Jan 10:20 · '+names[ME]+' (Lytmoz HQ): sent it to '+r.rider.split(' · ')[0]; sync(b.business,b.part); res=[200,{data:r,business:b.business,name:B.name}]; } }
    else if(b.action==='handled'){ if(!b.args.p_note||b.args.p_note.trim().length<3) res=[400,{error:'Write what was done about the problem.'}]; else { r.hq_note='01 Jan 10:25 · '+names[ME]+' (Lytmoz HQ): problem "Customer not answering" handled: '+b.args.p_note; r.needs_person=false; r.needs=null; sync(b.business,b.part); res=[200,{data:r,business:b.business,name:B.name}]; } }
    else if(b.action==='step'){ r.stage=b.args.p_step; res=[200,{data:{order_no:r.order_no,stage:r.stage},business:b.business,name:B.name}]; }
    else res=[403,{error:'That action is not allowed.'}];
    if(res[0]===200&&c){ c.first_action_at=c.first_action_at||new Date().toISOString(); if(!c.assigned_to){c.assigned_to=ME;c.assignee=names[ME];} hist[c.id].push({at:new Date().toISOString(),event:'action',who:names[ME],detail:{action:b.action}}); }
  }
  return Promise.resolve(new Response(JSON.stringify(res[1]),{status:res[0],headers:{'Content-Type':'application/json'}}));
};
function qq(data){var single=false;var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:single?(data[0]||null):data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){single=true;return p}; return function(){return p}; }, apply:function(){return p}}); return p;}
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 if(staff){ c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:'ama@lytmoz.com'}}})}; c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})}; }
 else { var og=c.auth.getSession.bind(c.auth); c.auth.getSession=function(){return og().then(function(s){ if(!s.data.session) s.data.session={access_token:'x',user:{id:ME}}; return s; })}; }
 c.from=function(t){ if(t==='profiles'&&staff) return qq([{id:ME,name:names[ME],role:'staff',email:'ama@lytmoz.com'}]); return ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]); if(F[n]) return F[n](a||{}); if(staff&&n==='my_org_role') return ok('staff'); if(staff&&n==='hd_agent') return ok(JOB==='reception'); return orpc(n,a); };
 return c;
};
})();
