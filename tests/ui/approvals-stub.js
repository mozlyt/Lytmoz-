// In-memory stand-in for the App 17 database functions, for browser checks only (rules are tested in tests/db).
(function(){
var orig=window.supabase.createClient, staff=window.__ROLE==='staff', HEAD=!!window.__AVHEAD, ME=staff?(HEAD?'h1':'s1'):'u1';
var names={u1:'Mensah Augustus',s1:'Ama Mensah',h1:'Kofi Boateng',f1:'Efua Asante'};
function ago(h){return new Date(Date.now()-h*3600000).toISOString()}
function qq(data){var single=false;var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:single?(data[0]||null):data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){single=true;return p}; return function(){return p}; }, apply:function(){return p}}); return p;}
var LBL={dept_head:'Department head',finance_admin:'Finance',owner:'The owner',senior:'A more senior person',people_admin:'People admin',security_admin:'Security admin'};
var POL=[{kind:'document',min_amount_cents:0,steps:['dept_head']},{kind:'general',min_amount_cents:0,steps:['dept_head']},
 {kind:'purchase',min_amount_cents:0,steps:['dept_head']},{kind:'purchase',min_amount_cents:100000,steps:['dept_head','finance_admin']},{kind:'purchase',min_amount_cents:1000000,steps:['dept_head','finance_admin','owner']}];
function route(k,c){var r=POL.filter(function(p){return p.kind===k&&p.min_amount_cents<=(c||0)}).sort(function(a,b){return b.min_amount_cents-a.min_amount_cents})[0];return r?r.steps:null}
var G=[
 {id:41,kind:'request_purchase',title:'Camera kit',subject:{details:'For client shoots',amount_cents:1500000,currency:'GHS',departments:'Design',link:'https://example.com/kit'},requested_by:'s1',status:'pending',created_at:ago(30),
  steps:[{rule:'dept_head',decision:'approve',by:'h1',note:'Needed',at:ago(20)},{rule:'finance_admin',decision:'approve',by:'f1',note:null,at:ago(10)},{rule:'owner'}]},
 {id:42,kind:'request_general',title:'Work from home Friday',subject:{details:'Waiting for a delivery'},requested_by:'s1',status:'pending',created_at:ago(5),steps:[{rule:'dept_head'}]},
 {id:43,kind:'request_document',title:'Acme contract v2',subject:{details:'Revised terms'},requested_by:'s1',status:'rejected',created_at:ago(50),closed_at:ago(40),steps:[{rule:'dept_head',decision:'reject',by:'h1',note:'Clause 4 needs legal review',at:ago(40)}]}];
var nid=50; function ok(v){return Promise.resolve({data:v,error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
function get(id){return G.filter(function(a){return a.id===id})[0]}
function next(a){for(var i=0;i<a.steps.length;i++) if(!a.steps[i].decision) return i; return -1}
function canDecide(a){ if(a.status!=='pending'||a.requested_by===ME) return false; var i=next(a); if(i<0) return false; var r=a.steps[i].rule;
  if(a.steps.some(function(s){return s.by===ME})) return false; return r==='owner'?ME==='u1':r==='dept_head'?(ME==='h1'||ME==='u1'):r==='finance_admin'?(ME==='f1'||ME==='u1'):false; }
function steps(a){return a.steps.map(function(s,i){return {step:i+1,rule:s.rule,who:LBL[s.rule],decision:s.decision||null,decided_by:s.by?names[s.by]:null,note:s.note||null,decided_at:s.at||null}})}
function waiting(a){var i=next(a);return a.status==='pending'&&i>=0?LBL[a.steps[i].rule]:null}
var F={
 apv_inbox:function(){ if(window.__AVERR) return err('Could not find the function public.apv_inbox without parameters in the schema cache');
   var items=G.filter(canDecide).map(function(a){var i=next(a);return {source:'approval',id:a.id,title:a.title,who:names[a.requested_by],since:a.created_at,kind:a.kind,step:i+1,steps:a.steps.length,as:LBL[a.steps[i].rule],amount_cents:a.subject.amount_cents==null?null:a.subject.amount_cents,currency:a.subject.currency||null}});
   if(!staff){ items=items.concat([{source:'leave',id:51,title:'Annual leave: 21 Dec – 22 Dec (2 days)',who:'Ama Mensah',since:ago(8)},{source:'timesheet',id:61,title:'Timesheet, week of 07 Dec (38.5 h)',who:'Ama Mensah',since:ago(7)},
     {source:'work',id:71,title:'Unreviewed copy',who:'Ama Mensah',since:ago(6)},{source:'payment',id:81,title:'Payment MOMO-123',who:'Acme Bakery',since:ago(4),amount_cents:250000,currency:'GHS'},
     {source:'invite',id:91,title:'Invite Esi Owusu as Designer',who:'Kofi Boateng',since:ago(3)},{source:'prototype',id:99,title:'Prototype: Bakery landing page',who:'Kofi Boateng',since:ago(2)}]); }
   var counts={}; items.forEach(function(x){counts[x.source]=(counts[x.source]||0)+1});
   return ok({items:items,counts:counts,is_owner:!staff,can_request:staff}); },
 apv_get:function(a){ var x=get(a.aid); if(!x) return err('Request not found.');
   return ok({id:x.id,kind:x.kind,title:x.title,subject:x.subject,status:x.status,created_at:x.created_at,closed_at:x.closed_at||null,requested_by:x.requested_by,requester:names[x.requested_by],steps:steps(x),can_decide:canDecide(x),can_withdraw:x.requested_by===ME&&x.status==='pending',waiting_on:waiting(x)}); },
 apv_decide:function(a){ if(window.__AVDENY) return ok({ok:false,error:'You already decided an earlier step; another person must decide this one.'});
   var x=get(a.aid), i=next(x); x.steps[i].decision=a.approve_?'approve':'reject'; x.steps[i].by=ME; x.steps[i].note=a.note_; x.steps[i].at=new Date().toISOString();
   if(!a.approve_) x.status='rejected'; else if(next(x)<0) x.status='approved'; if(x.status!=='pending') x.closed_at=new Date().toISOString(); return ok({ok:true,status:x.status}); },
 apv_request:function(a){ var st=route(a.kind_,a.amount_cents_); var x={id:++nid,kind:'request_'+a.kind_,title:a.title_,subject:{details:a.details_,amount_cents:a.amount_cents_,currency:a.amount_cents_!=null?a.currency_:undefined,needed_by:a.needed_by_,link:a.link_,departments:'Design'},requested_by:ME,status:'pending',created_at:new Date().toISOString(),steps:st.map(function(r){return{rule:r}})};
   G.push(x); return ok(x.id); },
 apv_withdraw:function(a){ var x=get(a.aid); x.status='cancelled'; x.closed_at=new Date().toISOString(); return ok(true); },
 apv_mine:function(){ return ok(G.filter(function(a){return a.requested_by===ME}).map(function(a){return {id:a.id,kind:a.kind,title:a.title,status:a.status,created_at:a.created_at,closed_at:a.closed_at||null,amount_cents:a.subject.amount_cents==null?null:a.subject.amount_cents,currency:a.subject.currency||null,
   steps_total:a.steps.length,steps_done:a.steps.filter(function(s){return s.decision==='approve'}).length,waiting_on:waiting(a)}}).reverse()); },
 apv_history:function(){ var out=[]; G.forEach(function(a){a.steps.forEach(function(s,i){ if(s.by===ME) out.push({id:a.id,kind:a.kind,title:a.title,requester:names[a.requested_by],status:a.status,decision:s.decision,note:s.note,decided_at:s.at,step:i+1}); })}); return ok(out); },
 apv_policies_list:function(){ return ok(POL.map(function(p){return Object.assign({labels:p.steps.map(function(r){return LBL[r]})},p)})); },
 apv_policy_save:function(a){ if(!a.rows_.some(function(r){return r.min_amount_cents===0})) return err('The first row must start at 0.');
   POL=POL.filter(function(p){return p.kind!==a.kind_}).concat(a.rows_.map(function(r){return {kind:a.kind_,min_amount_cents:r.min_amount_cents,steps:r.steps}})); return ok(a.rows_.length); }
};
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 if(staff){ c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:'ama@lytmoz.com'}}})}; c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})}; }
 c.from=function(t){ if(t==='profiles'&&staff) return qq([{id:ME,name:names[ME],role:'staff',email:'ama@lytmoz.com'}]); return ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]); if(F[n]) return F[n](a||{}); if(staff&&n==='my_org_role') return ok('staff'); return orpc(n,a); };
 return c;
};
})();
