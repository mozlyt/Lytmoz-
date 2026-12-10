// In-memory stand-in for the App 11 database functions, for browser checks only (rules are tested in tests/db).
(function(){
var orig=window.supabase.createClient, staff=window.__ROLE==='staff', ME=staff?'s1':'u1';
function iso(d){return d.getFullYear()+'-'+('0'+(d.getMonth()+1)).slice(-2)+'-'+('0'+d.getDate()).slice(-2)}
function mon(s){var d=new Date(s+'T00:00:00'),k=(d.getDay()+6)%7;d.setDate(d.getDate()-k);return iso(d)}
var today=iso(new Date()), thisMon=mon(today), lastMon=(function(){var d=new Date(thisMon+'T00:00:00');d.setDate(d.getDate()-7);return iso(d)})();
function qq(data){var single=false;var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:single?(data[0]||null):data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){single=true;return p}; return function(){return p}; }, apply:function(){return p}}); return p;}
var names={u1:'Mensah Augustus',s1:'Ama Mensah',s2:'Kofi Boateng'};
var tasks=[{id:11,title:'Build home page',project_name:'Bakery website',project_id:1},{id:12,title:'Team training',project_name:null,project_id:null}];
var S={sheets:[{id:1,person:'s1',week_start:thisMon,status:'draft',history:[]},{id:2,person:'s2',week_start:lastMon,status:'submitted',submitted_at:new Date().toISOString(),history:[{at:new Date().toISOString(),kind:'submitted',actor_name:'Kofi Boateng'}]}],
 entries:[{id:1,sheet:1,person:'s1',entry_date:thisMon,minutes:150,work_item_id:11,task_title:'Build home page',project_name:'Bakery website',billable:true,note:'Hero section'},
          {id:2,sheet:2,person:'s2',entry_date:lastMon,minutes:480,work_item_id:null,task_title:null,project_name:null,billable:false,note:'Client workshop prep'}]};
var nid=10; function ok(v){return Promise.resolve({data:v,error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
function sheet(p,w){return S.sheets.filter(function(s){return s.person===p&&s.week_start===w})[0]}
var F={
 ts_week:function(a){ if(window.__TSERR) return err('Could not find the function public.ts_week(week, who) in the schema cache'); var p=a.who||ME, w=mon(a.week), sh=sheet(p,w);
   return ok({week_start:w,person:p,person_name:names[p],sheet:sh?{id:sh.id,status:sh.status,decision_note:sh.note||null,decided_by_name:sh.by||null,submitted_at:sh.submitted_at}:null,
     can_edit:p===ME&&staff&&(!sh||/draft|returned/.test(sh.status)), can_decide:!!sh&&sh.status==='submitted'&&p!==ME,
     entries:S.entries.filter(function(e){return sh&&e.sheet===sh.id}), tasks:p===ME?tasks:[], history:sh?sh.history.slice().reverse():[]}); },
 ts_log:function(a){ if(a.minutes_>1440) return err('Enter between 1 minute and 24 hours.'); var w=mon(a.day_), sh=sheet(ME,w); if(!sh){sh={id:++nid,person:ME,week_start:w,status:'draft',history:[]};S.sheets.push(sh)}
   if(!/draft|returned/.test(sh.status)) return err('This week is '+sh.status+' and cannot be changed.');
   var t=tasks.filter(function(x){return x.id===a.task})[0], row={sheet:sh.id,person:ME,entry_date:a.day_,minutes:a.minutes_,work_item_id:a.task,task_title:t?t.title:null,project_name:t?t.project_name:null,billable:!!(t&&t.project_id&&a.billable_),note:a.note_};
   if(a.eid){Object.assign(S.entries.filter(function(e){return e.id===a.eid})[0],row);return ok(a.eid)} row.id=++nid; S.entries.push(row); return ok(row.id); },
 ts_delete:function(a){ S.entries=S.entries.filter(function(e){return e.id!==a.eid}); return ok(null); },
 ts_submit:function(a){ var sh=sheet(ME,mon(a.week)); sh.status='submitted'; sh.history.push({at:new Date().toISOString(),kind:'submitted',actor_name:names[ME]}); return ok('submitted'); },
 ts_queue:function(){ return ok(staff?[]:S.sheets.filter(function(s){return s.status==='submitted'&&s.person!==ME}).map(function(s){var es=S.entries.filter(function(e){return e.sheet===s.id});
   return {id:s.id,person:s.person,person_name:names[s.person],week_start:s.week_start,submitted_at:s.submitted_at||new Date().toISOString(),minutes:es.reduce(function(t,e){return t+e.minutes},0),billable_minutes:es.reduce(function(t,e){return t+(e.billable?e.minutes:0)},0)}})); },
 ts_decide:function(a){ var sh=S.sheets.filter(function(s){return s.id===a.sid})[0]; sh.status=a.approve?'approved':'returned'; sh.note=a.note_; sh.by=names[ME]; sh.history.push({at:new Date().toISOString(),kind:sh.status,note:a.note_,actor_name:names[ME]}); return ok(sh.status); },
 ts_report:function(a){ if(staff) return err('Not permitted.'); var es=S.entries.filter(function(e){var s=S.sheets.filter(function(x){return x.id===e.sheet})[0];return s.status==='approved'||(a.include_submitted&&s.status==='submitted')});
   var by=function(k,n){var m={};es.forEach(function(e){var key=e[k]||'Internal work';m[key]=m[key]||{name:n(e),minutes:0,billable_minutes:0};m[key].minutes+=e.minutes;if(e.billable)m[key].billable_minutes+=e.minutes});return Object.keys(m).map(function(x){return m[x]})};
   return ok({total_minutes:es.reduce(function(t,e){return t+e.minutes},0),billable_minutes:es.reduce(function(t,e){return t+(e.billable?e.minutes:0)},0),by_project:by('project_name',function(e){return e.project_name||'Internal work'}),by_person:by('person',function(e){return names[e.person]})}); }
};
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 if(staff){ c.auth.getUser=function(){return Promise.resolve({data:{user:{id:'s1',email:'ama@lytmoz.com'}}})}; c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:'s1'}}}})}; }
 c.from=function(t){ if(t==='profiles'&&staff) return qq([{id:'s1',name:'Ama Mensah',role:'staff',email:'ama@lytmoz.com'}]); return ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]); if(F[n]) return F[n](a||{}); if(staff&&n==='my_org_role') return ok('staff'); return orpc(n,a); };
 return c;
};
})();
