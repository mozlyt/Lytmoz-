// In-memory stand-in for the App 13 database functions, for browser checks only (rules are tested in tests/db).
(function(){
var orig=window.supabase.createClient, staff=window.__ROLE==='staff', ME=staff?'s1':'u1';
function pad(n){return ('0'+n).slice(-2)} function iso(d){return d.getFullYear()+'-'+pad(d.getMonth()+1)+'-'+pad(d.getDate())}
function at(dayOffset,h,m){var d=new Date();d.setHours(h,m||0,0,0);d.setDate(d.getDate()+dayOffset);return d.toISOString()}
// the kickoff stays later today than the call: 15:00, or an hour after the call when the checks run late
var STARTED=new Date(Math.max(new Date().setHours(0,0,0,0), Date.now()-30*60000)).toISOString();
var KICK=new Date(Math.min(Math.max(new Date().setHours(15,0,0,0), new Date(STARTED).getTime()+60*60000), new Date().setHours(22,30,0,0))).toISOString();
function qq(data){var single=false;var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:single?(data[0]||null):data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){single=true;return p}; return function(){return p}; }, apply:function(){return p}}); return p;}
var staffL=[{id:'u1',name:'Mensah Augustus'},{id:'s1',name:'Ama Mensah'},{id:'s2',name:'Kofi Boateng'}];
var clients=[{id:'c1',name:'Acme Bakery',projects:[{id:1,name:'Bakery website'}]},{id:'c2',name:'Gold Coast Tours',projects:[]}];
var nm=function(id){var x=staffL.concat(clients).filter(function(p){return p.id===id})[0];return x?x.name:null};
var S=[{id:1,title:'Website kickoff',client_id:'c1',project_id:1,starts_at:KICK,ends_at:new Date(new Date(KICK).getTime()+60*60000).toISOString(),location_kind:'office',location:'Lytmoz office',agenda:'Scope and timeline',organizer:'s1',attendees:['s2'],status:'scheduled',history:[{at:at(-1,9),kind:'created',actor_name:'Ama Mensah'}]},
 {id:2,title:'Discovery call',client_id:null,guest_name:'Kofi Mensah',guest_contact:'024 000 0000',starts_at:STARTED,ends_at:new Date(new Date(STARTED).getTime()+30*60000).toISOString(),location_kind:'phone',organizer:'s2',attendees:[],status:'confirmed',history:[]}];
var nid=10; function ok(v){return Promise.resolve({data:v,error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
function vis(a){return !staff||a.organizer===ME||a.attendees.indexOf(ME)>=0}
function full(a){return {id:a.id,title:a.title,client_id:a.client_id,client_name:nm(a.client_id),guest_name:a.guest_name||null,guest_contact:a.guest_contact||null,project_id:a.project_id||null,project_name:a.project_id?'Bakery website':null,
  starts_at:a.starts_at,ends_at:a.ends_at,location_kind:a.location_kind,location:a.location||null,agenda:a.agenda||null,organizer:a.organizer,organizer_name:nm(a.organizer),status:a.status,outcome:a.outcome||null,
  can_edit:!staff||a.organizer===ME,attendees:a.attendees.map(function(x){return{id:x,name:nm(x)}}),history:a.history.slice().reverse()}}
var F={
 ap_choices:function(){ if(window.__APERR) return err('Could not find the function public.ap_choices without parameters in the schema cache'); return ok({manager:!staff,me:ME,staff:staffL.filter(function(s){return s.id!=='u1'||!staff}),clients:staff?[]:clients}); },
 ap_list:function(a){ var f=new Date(a.from_),t=new Date(a.to_); return ok(S.filter(function(x){return vis(x)&&new Date(x.starts_at)<t&&new Date(x.ends_at)>f&&(!a.mine_only||x.organizer===ME||x.attendees.indexOf(ME)>=0)}).sort(function(x,y){return x.starts_at<y.starts_at?-1:1}).map(function(x){var g=full(x);
   return {id:g.id,title:g.title,starts_at:g.starts_at,ends_at:g.ends_at,status:g.status,location_kind:g.location_kind,who:g.client_name||g.guest_name,is_guest:!g.client_id,project_name:g.project_name,organizer:g.organizer,organizer_name:g.organizer_name,attendees:x.attendees.map(nm),mine:x.organizer===ME||x.attendees.indexOf(ME)>=0,can_edit:g.can_edit}})); },
 ap_get:function(a){ var x=S.filter(function(y){return y.id===a.aid})[0]; if(!x||!vis(x)) return err('Appointment not found.'); return ok(full(x)); },
 ap_save:function(a){ if(window.__CLASH) return err('Kofi Boateng already has "Website kickoff" at 15:00.');
   var row={title:a.title_,client_id:a.client_,guest_name:a.guest_name_,guest_contact:a.guest_contact_,project_id:a.project_,starts_at:a.starts_,ends_at:a.ends_,location_kind:a.location_kind_,location:a.location_,agenda:a.agenda_,organizer:a.organizer_||ME,attendees:a.attendees_||[]};
   if(a.aid){var x=S.filter(function(y){return y.id===a.aid})[0]; var moved=x.starts_at!==a.starts_; Object.assign(x,row); x.history.push({at:new Date().toISOString(),kind:moved?'rescheduled':'updated',detail:moved?{to:a.starts_}:{},actor_name:nm(ME)}); return ok(x.id);}
   row.id=++nid; row.status='scheduled'; row.history=[{at:new Date().toISOString(),kind:'created',actor_name:nm(ME)}]; S.push(row); return ok(row.id); },
 ap_set_status:function(a){ var x=S.filter(function(y){return y.id===a.aid})[0]; x.status=a.status_; if(a.status_==='completed') x.outcome=a.note_; x.history.push({at:new Date().toISOString(),kind:a.status_,note:a.note_,actor_name:nm(ME)}); return ok(a.status_); }
};
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 if(staff){ c.auth.getUser=function(){return Promise.resolve({data:{user:{id:'s1',email:'ama@lytmoz.com'}}})}; c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:'s1'}}}})}; }
 c.from=function(t){ if(t==='profiles'&&staff) return qq([{id:'s1',name:'Ama Mensah',role:'staff',email:'ama@lytmoz.com'}]); return ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]); if(F[n]) return F[n](a||{}); if(staff&&n==='my_org_role') return ok('staff'); return orpc(n,a); };
 return c;
};
})();
