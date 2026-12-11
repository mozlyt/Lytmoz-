// In-memory stand-in for the App 16 database functions, for browser checks only (rules are tested in tests/db).
(function(){
var orig=window.supabase.createClient, staff=window.__ROLE==='staff', ME=staff?'s1':'u1';
function pad(n){return ('0'+n).slice(-2)} function day(o){var d=new Date();d.setDate(d.getDate()+o);return d.getFullYear()+'-'+pad(d.getMonth()+1)+'-'+pad(d.getDate())}
function at(h){var d=new Date();d.setHours(h,0,0,0);return d.toISOString()}
function qq(data){var single=false;var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:single?(data[0]||null):data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){single=true;return p}; return function(){return p}; }, apply:function(){return p}}); return p;}
var TODAY=day(0);
var L=[{id:1,name:'Errands'}];
var I=[{id:11,title:'Renew domain',notes:'lytmoz.com expires soon',due_on:day(-2),starred:true,repeat:'none',done:false,list_id:null},
 {id:12,title:'Call the printer',notes:null,due_on:TODAY,starred:false,repeat:'none',done:false,list_id:null},
 {id:13,title:'Check the inbox',notes:null,due_on:TODAY,starred:false,repeat:'daily',done:false,list_id:null},
 {id:14,title:'Plan Q1 offers',notes:null,due_on:day(7),starred:false,repeat:'none',done:false,list_id:null},
 {id:15,title:'Buy printer ink',notes:null,due_on:null,starred:false,repeat:'none',done:false,list_id:1},
 {id:16,title:'Pay the electricity bill',notes:null,due_on:day(-1),starred:false,repeat:'none',done:true,done_at:new Date().toISOString(),list_id:null}];
var nid=100, lid=10; function ok(v){return Promise.resolve({data:v,error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
function full(t){var l=L.filter(function(x){return x.id===t.list_id})[0]; return Object.assign({},t,{list_name:l?l.name:null,overdue:!t.done&&t.due_on&&t.due_on<TODAY})}
function next(d,r){var x=new Date(d+'T00:00:00'); do{ x.setDate(x.getDate()+(r==='weekly'?7:1)); }while(x.toISOString().slice(0,10)<=TODAY && false); var s=x.getFullYear()+'-'+pad(x.getMonth()+1)+'-'+pad(x.getDate()); return s<=TODAY?day(1):s}
var F={
 td_items:function(a){ if(window.__TDERR) return err('Could not find the function public.td_items(list_, view_) in the schema cache');
   var v=a.view_, O=I.filter(function(t){return !t.done});
   var items=I.filter(function(t){ return v==='today'?!t.done&&t.due_on&&t.due_on<=TODAY: v==='upcoming'?!t.done&&t.due_on>TODAY: v==='starred'?!t.done&&t.starred: v==='all'?!t.done: v==='done'?t.done: !t.done&&t.list_id===a.list_; });
   items.sort(function(x,y){return (x.due_on||'9')<(y.due_on||'9')?-1:(x.due_on||'9')>(y.due_on||'9')?1:(y.starred-x.starred)||x.id-y.id});
   return ok({today:TODAY,items:items.map(full),lists:L.map(function(l){return{id:l.id,name:l.name,open:O.filter(function(t){return t.list_id===l.id}).length}}),
     counts:{today:O.filter(function(t){return t.due_on&&t.due_on<=TODAY}).length,overdue:O.filter(function(t){return t.due_on&&t.due_on<TODAY}).length,upcoming:O.filter(function(t){return t.due_on>TODAY}).length,starred:O.filter(function(t){return t.starred}).length,all:O.length}}); },
 td_day:function(){ return ok({today:TODAY,todos:[],work_open:3,
   work:[{id:21,title:'Send invoice to Acme',due_on:day(-1),status:'assigned',priority:'high',overdue:true}],
   reviews:[{id:22,title:'Logo options',from:'Kofi Boateng',submitted_at:new Date().toISOString()}],
   appointments:[{id:1,title:'Quote meeting',starts_at:at(10),ends_at:at(11),status:'confirmed',location_kind:'office'}],
   site_jobs:[{id:1,title:'Install POS',starts_at:at(14),ends_at:at(16),status:'scheduled',site_address:'12 Ring Road, Accra'}],
   tickets:[{id:21,subject:'Checkout error',status:'open',priority:'urgent',overdue:true}]}); },
 td_save:function(a){ if(a.tid){ var t=I.filter(function(x){return x.id===a.tid})[0]; Object.assign(t,{title:a.title_,notes:a.notes_,due_on:a.due_,list_id:a.list_,starred:a.starred_,repeat:a.repeat_}); return ok(t.id); }
   I.push({id:++nid,title:a.title_,notes:a.notes_,due_on:a.due_,starred:a.starred_,repeat:a.repeat_,done:false,list_id:a.list_}); return ok(nid); },
 td_done:function(a){ var t=I.filter(function(x){return x.id===a.tid})[0]; t.done=a.done_; t.done_at=a.done_?new Date().toISOString():null; var n=null;
   if(a.done_&&t.repeat!=='none'){ I.push({id:++nid,title:t.title,notes:t.notes,due_on:next(t.due_on,t.repeat),starred:t.starred,repeat:t.repeat,done:false,list_id:t.list_id}); t.repeat='none'; n=nid; } return ok(n); },
 td_delete:function(a){ I=I.filter(function(x){return x.id!==a.tid}); return ok(true); },
 td_list_save:function(a){ if(a.lid){ L.filter(function(l){return l.id===a.lid})[0].name=a.name_; return ok(a.lid); }
   if(L.some(function(l){return l.name.toLowerCase()===a.name_.trim().toLowerCase()})) return err('You already have a list called '+a.name_+'.'); L.push({id:++lid,name:a.name_}); return ok(lid); },
 td_list_delete:function(a){ I.forEach(function(t){ if(t.list_id===a.lid) t.list_id=null; }); L=L.filter(function(l){return l.id!==a.lid}); return ok(true); }
};
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 if(staff){ c.auth.getUser=function(){return Promise.resolve({data:{user:{id:'s1',email:'ama@lytmoz.com'}}})}; c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:'s1'}}}})}; }
 c.from=function(t){ if(t==='profiles'&&staff) return qq([{id:'s1',name:'Ama Mensah',role:'staff',email:'ama@lytmoz.com'}]); return ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]); if(F[n]) return F[n](a||{}); if(staff&&n==='my_org_role') return ok('staff'); return orpc(n,a); };
 return c;
};
})();
