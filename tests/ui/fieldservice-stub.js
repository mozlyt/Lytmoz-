// In-memory stand-in for the App 14 database functions, for browser checks only (rules are tested in tests/db).
(function(){
var orig=window.supabase.createClient, staff=window.__ROLE==='staff', ME=staff?'s1':'u1';
function at(dayOffset,h,m){var d=new Date();d.setHours(h,m||0,0,0);d.setDate(d.getDate()+dayOffset);return d.toISOString()}
function qq(data){var single=false;var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:single?(data[0]||null):data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){single=true;return p}; return function(){return p}; }, apply:function(){return p}}); return p;}
var staffL=[{id:'u1',name:'Mensah Augustus'},{id:'s1',name:'Ama Mensah'},{id:'s2',name:'Kofi Boateng'}];
var clients=[{id:'c1',name:'Acme Bakery',projects:[{id:1,name:'Bakery website'}]},{id:'c2',name:'Gold Coast Tours',projects:[]}];
var nm=function(id){var x=staffL.concat(clients).filter(function(p){return p.id===id})[0];return x?x.name:null};
var NOW=function(){return new Date().toISOString()};
var S=[{id:1,title:'Install POS terminals',client_id:'c1',project_id:1,job_type:'installation',priority:'high',site_address:'12 Ring Road Central, Accra (opposite the Total station)',site_contact:'Ama 024 000 0000',description:'Two terminals at the front counter.',
   starts_at:at(0,9),ends_at:at(0,12),lead:'s1',crew:['s2'],status:'scheduled',items:[{id:11,kind:'check',label:'Test card payment',done:false},{id:12,kind:'check',label:'Train two cashiers',done:false}],history:[{at:at(-1,9),kind:'created',actor_name:'Mensah Augustus',detail:{}}]},
 {id:2,title:'Fix router',client_id:'c2',job_type:'repair',priority:'urgent',site_address:'5 Oxford Street, Osu',starts_at:null,ends_at:null,lead:null,crew:[],status:'unscheduled',items:[],history:[]},
 {id:3,title:'Repair oven sensor',client_id:'c1',job_type:'repair',priority:'normal',site_address:'12 Ring Road Central, Accra',starts_at:at(0,13),ends_at:at(0,15),lead:'s2',crew:[],status:'scheduled',items:[],history:[]}];
var nid=10, iid=100; function ok(v){return Promise.resolve({data:v,error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
function on(j){return j.lead===ME||j.crew.indexOf(ME)>=0} function vis(j){return !staff||on(j)}
function get(id){return S.filter(function(y){return y.id===id})[0]}
function log(j,kind,detail,note){j.history.push({at:NOW(),kind:kind,detail:detail||{},note:note||null,actor_name:nm(ME)})}
function full(j){return {id:j.id,title:j.title,client_id:j.client_id,client:nm(j.client_id),project_id:j.project_id||null,project_name:j.project_id?'Bakery website':null,job_type:j.job_type,priority:j.priority,site_address:j.site_address,
  site_contact:j.site_contact||null,description:j.description||null,starts_at:j.starts_at,ends_at:j.ends_at,status:j.status,lead:j.lead,lead_name:nm(j.lead),arrived_at:j.arrived_at||null,finished_at:j.finished_at||null,report:j.report||null,signed_by:j.signed_by||null,
  can_plan:!staff,can_work:!staff||on(j),crew:j.crew.map(function(x){return{id:x,name:nm(x)}}),items:j.items.map(function(i){return Object.assign({done_by:i.done?nm(ME):null,added_by:null,qty:null},i)}),history:j.history.slice().reverse()}}
var F={
 fs_choices:function(){ if(window.__FSERR) return err('Could not find the function public.fs_choices without parameters in the schema cache'); return ok({manager:!staff,me:ME,staff:staff?[]:staffL,clients:staff?[]:clients}); },
 fs_list:function(a){ var f=new Date(a.from_),t=new Date(a.to_); return ok(S.filter(function(x){return vis(x)&&((x.starts_at&&new Date(x.starts_at)<t&&new Date(x.ends_at)>f)||(!x.starts_at&&!a.mine_only&&x.status==='unscheduled'))&&(!a.mine_only||on(x))}).map(function(x){var g=full(x);
   return {id:g.id,title:g.title,client:g.client,project_name:g.project_name,job_type:g.job_type,priority:g.priority,site_address:g.site_address,starts_at:g.starts_at,ends_at:g.ends_at,status:g.status,lead:g.lead,lead_name:g.lead_name,crew:x.crew.map(nm),
     checks_done:x.items.filter(function(i){return i.kind==='check'&&i.done}).length,checks_total:x.items.filter(function(i){return i.kind==='check'}).length,mine:on(x),can_work:g.can_work}})); },
 fs_get:function(a){ var x=get(a.jid); if(!x||!vis(x)) return err('Site job not found.'); return ok(full(x)); },
 fs_save:function(a){ if(window.__CLASH) return err('Kofi Boateng is on site job "Repair oven sensor" at 13:00.');
   var row={title:a.title_,client_id:a.client_,project_id:a.project_,job_type:a.job_type_,priority:a.priority_,site_address:a.site_address_,site_contact:a.site_contact_,description:a.description_,starts_at:a.starts_,ends_at:a.ends_,lead:a.lead_,crew:a.crew_||[],status:a.starts_?'scheduled':'unscheduled'};
   if(a.jid){var x=get(a.jid); var moved=x.starts_at!==a.starts_; Object.assign(x,row); log(x,a.starts_?(moved?'scheduled':'updated'):'unscheduled',moved&&a.starts_?{to:a.starts_}:{}); return ok(x.id);}
   row.id=++nid; row.items=(a.checklist_||[]).map(function(l){return{id:++iid,kind:'check',label:l,done:false}}); row.history=[]; S.push(row); log(row,'created'); return ok(row.id); },
 fs_set_status:function(a){ var x=get(a.jid); x.status=a.status_; if(a.status_==='on_site') x.arrived_at=NOW(); log(x,a.status_,null,a.note_); return ok(a.status_); },
 fs_item_set:function(a){ var x=S.filter(function(j){return j.items.some(function(i){return i.id===a.item})})[0], i=x.items.filter(function(i){return i.id===a.item})[0]; i.done=a.done_; log(x,a.done_?'checked':'unchecked',{item:i.label}); return ok(a.done_); },
 fs_item_add:function(a){ var x=get(a.jid); x.items.push({id:++iid,kind:a.kind_,label:a.label_,qty:a.qty_,done:false}); log(x,a.kind_==='part'?'part_added':'check_added',a.kind_==='part'?{part:a.label_,qty:a.qty_}:{item:a.label_}); return ok(iid); },
 fs_complete:function(a){ var x=get(a.jid), open=x.items.filter(function(i){return i.kind==='check'&&!i.done}).length; if(open) return err(open+' checklist item(s) still open. Tick them before finishing.');
   x.status='completed'; x.report=a.report_; x.signed_by=a.signed_by_; x.finished_at=NOW(); log(x,'completed',{signed_by:a.signed_by_},a.report_); return ok('completed'); },
 fs_note:function(a){ log(get(a.jid),'note',null,a.note_); return ok(1); }
};
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 if(staff){ c.auth.getUser=function(){return Promise.resolve({data:{user:{id:'s1',email:'ama@lytmoz.com'}}})}; c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:'s1'}}}})}; }
 c.from=function(t){ if(t==='profiles'&&staff) return qq([{id:'s1',name:'Ama Mensah',role:'staff',email:'ama@lytmoz.com'}]); return ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]); if(F[n]) return F[n](a||{}); if(staff&&n==='my_org_role') return ok('staff'); return orpc(n,a); };
 return c;
};
})();
