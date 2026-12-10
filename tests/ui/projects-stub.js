// In-memory stand-in for the App 10 database functions, for browser checks only (rules are tested in tests/db).
(function(){
var orig=window.supabase.createClient, staff=window.__ROLE==='staff', ME=staff?'s1':'u1';
var d=function(n){var x=new Date();x.setDate(x.getDate()+n);return x.toISOString().slice(0,10)}, now=function(){return new Date().toISOString()};
function qq(data){var single=false;var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:single?(data[0]||null):data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){single=true;return p}; return function(){return p}; }, apply:function(){return p}}); return p;}
var people=[{id:'u1',name:'Mensah Augustus'},{id:'s1',name:'Ama Mensah'},{id:'s2',name:'Kofi Boateng'}];
var clients=[{id:'c1',name:'Acme Bakery'},{id:'c2',name:'Gold Coast Tours'}];
var S={projects:[{id:1,name:'Bakery website',client_id:'c1',owner_id:'s1',status:'active',stage:3,plan:'Launch',starts_on:d(-10),due_on:d(20),description:'Five pages and online ordering',updated_at:now()},
 {id:2,name:'Tours booking app',client_id:'c2',owner_id:'s2',status:'on_hold',stage:2,plan:'Network',starts_on:d(-40),due_on:d(-2),description:null,updated_at:now()}],
 tasks:[{id:11,project_id:1,title:'Build home page',status:'submitted',priority:'high',due_on:d(3),assignee:'s2',assigned_by:'s1',reviewer:'s1'},{id:12,project_id:1,title:'Order form',status:'assigned',priority:'normal',due_on:d(-1),assignee:'s1',assigned_by:'u1',reviewer:'u1'}],
 hist:[{project_id:1,at:new Date(Date.now()-86400000).toISOString(),kind:'created',actor:'u1',detail:{}},{project_id:1,at:new Date(Date.now()-3600000).toISOString(),kind:'task_added',actor:'s1',detail:{title:'Build home page'}}]};
var nm=function(id){var p=people.concat(clients).filter(function(x){return x.id===id})[0];return p?p.name:null};
function role(p){ if(!staff) return 'manage'; if(p.owner_id===ME) return 'owner'; if(S.tasks.some(function(t){return t.project_id===p.id&&[t.assignee,t.reviewer,t.assigned_by].indexOf(ME)>=0})) return 'view'; return null; }
function log(pid,kind,detail,text){S.hist.push({project_id:pid,at:now(),kind:kind,actor:ME,detail:detail||{},text:text||null});}
function err(m){return Promise.resolve({data:null,error:{message:m}});}
function ok(v){return Promise.resolve({data:v,error:null});}
var F={
 pt_list:function(){ if(window.__PTERR) return err('Could not find the function public.pt_list without parameters in the schema cache'); return ok(S.projects.filter(role).map(function(p){var ts=S.tasks.filter(function(t){return t.project_id===p.id}),open=ts.filter(function(t){return /^(assigned|in_progress|submitted|returned)$/.test(t.status)});
   return {id:p.id,name:p.name,status:p.status,stage:p.stage,due_on:p.due_on,starts_on:p.starts_on,owner_id:p.owner_id,owner_name:nm(p.owner_id),client_name:nm(p.client_id),my_role:role(p),open_tasks:open.length,overdue_tasks:open.filter(function(t){return t.due_on&&t.due_on<d(0)}).length,done_tasks:ts.filter(function(t){return t.status==='approved'}).length};})); },
 pt_choices:function(){ if(staff&&!S.projects.some(function(p){return p.owner_id===ME})) return err('Not permitted.'); return ok({can_create:!staff,clients:staff?[]:clients,people:people}); },
 pt_get:function(a){var p=S.projects.filter(function(x){return x.id===a.pid})[0]; if(!p||!role(p)) return err('Project not found.');
   return ok({my_role:role(p),project:Object.assign({},p,{owner_name:nm(p.owner_id),client_name:nm(p.client_id)}),
     tasks:S.tasks.filter(function(t){return t.project_id===p.id}).map(function(t){return Object.assign({},t,{assignee_name:nm(t.assignee),reviewer_name:nm(t.reviewer)})}),
     history:S.hist.filter(function(h){return h.project_id===p.id}).slice().reverse().map(function(h){return Object.assign({},h,{actor_name:nm(h.actor)})})}); },
 pt_save:function(a){ if(window.__SAVEERR) return err('Finish or cancel the open tasks before completing the project.');
   if(a.pid==null){ var id=S.projects.length+1; S.projects.push({id:id,name:a.name_,client_id:a.client_,owner_id:a.owner_,status:a.status_,stage:1,plan:'Network',starts_on:a.starts_,due_on:a.due_,description:a.description_,updated_at:now()}); log(id,'created'); return ok(id); }
   var p=S.projects.filter(function(x){return x.id===a.pid})[0]; if(p.status!==a.status_) log(p.id,'status',{from:p.status,to:a.status_}); var diff={}; if(p.name!==a.name_) diff.name=[p.name,a.name_]; if(p.due_on!==a.due_) diff.due_on=[p.due_on,a.due_];
   if(Object.keys(diff).length) log(p.id,'updated',diff); Object.assign(p,{name:a.name_,description:a.description_,owner_id:a.owner_,status:a.status_,starts_on:a.starts_,due_on:a.due_}); return ok(p.id); },
 pt_note:function(a){ log(a.pid,'note',{},a.text_); return ok(null); },
 work_assign:function(a){ if(window.__ASSIGNERR) return err('You cannot assign work to this person.'); var id=100+S.tasks.length; S.tasks.push({id:id,project_id:a.project_,title:a.title_,status:'assigned',priority:a.priority_,due_on:a.due_,assignee:a.assignee_,assigned_by:ME,reviewer:ME}); log(a.project_,'task_added',{title:a.title_}); return ok(id); },
 work_act:function(a){ var t=S.tasks.filter(function(x){return x.id===a.item})[0], to={start:'in_progress',submit:'submitted',approve:'approved',return:'returned',cancel:'cancelled'}[a.act]; log(t.project_id,'task_status',{title:t.title,from:t.status,to:to}); t.status=to; return ok(to); }
};
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 if(staff){ var ga=c.auth.getUser; c.auth.getUser=function(){return Promise.resolve({data:{user:{id:'s1',email:'ama@lytmoz.com'}}})}; c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:'s1'}}}})}; }
 c.from=function(t){ if(t==='profiles'&&staff) return qq([{id:'s1',name:'Ama Mensah',role:'staff',email:'ama@lytmoz.com'}]); return ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]); if(F[n]) return F[n](a||{}); if(staff&&n==='my_org_role') return ok('staff'); return orpc(n,a); };
 return c;
};
})();
