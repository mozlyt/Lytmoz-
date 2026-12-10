// In-memory stand-in for the App 12 database functions, for browser checks only (rules are tested in tests/db).
(function(){
var orig=window.supabase.createClient, staff=window.__ROLE==='staff', ME=staff?'s1':'u1';
function iso(d){return d.getFullYear()+'-'+('0'+(d.getMonth()+1)).slice(-2)+'-'+('0'+d.getDate()).slice(-2)}
function mon(s){var d=new Date(s+'T00:00:00');d.setDate(d.getDate()-(d.getDay()+6)%7);return iso(d)}
function add(s,n){var d=new Date(s+'T00:00:00');d.setDate(d.getDate()+n);return iso(d)}
var today=iso(new Date()), M=mon(today);
function qq(data){var single=false;var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:single?(data[0]||null):data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){single=true;return p}; return function(){return p}; }, apply:function(){return p}}); return p;}
var S={people:[{id:'s1',name:'Ama Mensah',daily_minutes:480,work_days:[1,2,3,4,5]},{id:'s2',name:'Kofi Boateng',daily_minutes:360,work_days:[1,2,3,4]}],
 tasks:{s1:[{id:11,title:'Build home page',due_on:add(today,2),status:'in_progress',project_name:'Bakery website'},{id:12,title:'Order form',due_on:add(today,-1),status:'assigned',project_name:'Bakery website'}],
        s2:[{id:21,title:'Tour booking API',due_on:add(today,4),status:'assigned',project_name:'Tours app'}]},
 items:[{id:1,person:'s1',day:M,minutes:300,kind:'task',work_item_id:11,title:'Build home page',project_name:'Bakery website'},{id:2,person:'s1',day:M,minutes:240,kind:'meeting',title:'Client call'},
        {id:3,person:'s2',day:add(M,1),minutes:480,kind:'leave',title:'Annual leave'}]};
var nid=10; function ok(v){return Promise.resolve({data:v,error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
function cap(p,d){var dow=((new Date(d+'T00:00:00').getDay()+6)%7)+1;return p.work_days.indexOf(dow)>=0?p.daily_minutes:0}
function canPlan(id){return !staff||id===ME}
var F={
 pl_board:function(a){ if(window.__PLERR) return err('Could not find the function public.pl_board(week) in the schema cache'); var w=mon(a.week);
   var ps=S.people.filter(function(p){return !staff||p.id===ME}).map(function(p){var its=S.items.filter(function(i){return i.person===p.id&&i.day>=w&&i.day<=add(w,6)});
     return {id:p.id,name:p.name,me:p.id===ME,can_plan:canPlan(p.id),can_set_capacity:!staff,daily_minutes:p.daily_minutes,work_days:p.work_days,
       days:[0,1,2,3,4,5,6].map(function(i){var d=add(w,i);return {day:d,capacity:cap(p,d),planned:its.filter(function(x){return x.day===d}).reduce(function(t,x){return t+x.minutes},0)}}),
       items:its.map(function(i){return Object.assign({},i)}),
       open_tasks:(S.tasks[p.id]||[]).map(function(t){return Object.assign({planned:S.items.some(function(i){return i.work_item_id===t.id})},t)})}});
   return ok({week_start:w,people:ps}); },
 pl_save:function(a){ if(!canPlan(a.person)) return err('You cannot plan work for this person.'); if(window.__SAVEERR) return err('That would plan more than 16 hours on one day.');
   var p=S.people.filter(function(x){return x.id===a.person})[0], t=(S.tasks[a.person]||[]).filter(function(x){return x.id===a.task})[0];
   var row={person:a.person,day:a.day_,minutes:a.minutes_,kind:a.kind_,work_item_id:a.task,title:t?t.title:a.title_,project_name:t?t.project_name:null,note:a.note_};
   if(a.pid){Object.assign(S.items.filter(function(i){return i.id===a.pid})[0],row)} else {row.id=++nid;S.items.push(row)}
   var tot=S.items.filter(function(i){return i.person===a.person&&i.day===a.day_}).reduce(function(s,i){return s+i.minutes},0);
   return ok({id:a.pid||nid,planned:tot,capacity:cap(p,a.day_),over_capacity:tot>cap(p,a.day_)}); },
 pl_delete:function(a){ S.items=S.items.filter(function(i){return i.id!==a.pid}); return ok(null); },
 pl_set_capacity:function(a){ var p=S.people.filter(function(x){return x.id===a.person})[0]; p.daily_minutes=a.daily_minutes_; p.work_days=a.work_days_.slice().sort(); return ok(null); }
};
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 if(staff){ c.auth.getUser=function(){return Promise.resolve({data:{user:{id:'s1',email:'ama@lytmoz.com'}}})}; c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:'s1'}}}})}; }
 c.from=function(t){ if(t==='profiles'&&staff) return qq([{id:'s1',name:'Ama Mensah',role:'staff',email:'ama@lytmoz.com'}]); return ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]); if(F[n]) return F[n](a||{}); if(staff&&n==='my_org_role') return ok('staff'); return orpc(n,a); };
 return c;
};
})();
