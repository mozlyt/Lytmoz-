// In-memory stand-in for the App 15 database functions, for browser checks only (rules are tested in tests/db).
(function(){
var orig=window.supabase.createClient, staff=window.__ROLE==='staff', ME=staff?'s1':'u1', VIEWER=!!window.__HDVIEW, NONE=!!window.__HDNONE;
var canReply=!staff||!VIEWER, canManage=!staff;
function ago(h){return new Date(Date.now()-h*3600000).toISOString()}
function qq(data){var single=false;var p=new Proxy(function(){},{get:function(t,k){ if(k==='then') return function(res,rej){return Promise.resolve({data:single?(data[0]||null):data,error:null}).then(res,rej)}; if(k==='single'||k==='maybeSingle') return function(){single=true;return p}; return function(){return p}; }, apply:function(){return p}}); return p;}
var people={u1:'Mensah Augustus',s1:'Ama Mensah',s2:'Kofi Boateng',c1:'Acme Bakery',c2:'Gold Coast Tours'};
var SLA={urgent:4,high:8,normal:24,low:72};
var T=[
 {id:21,client_id:'c1',subject:'Checkout page shows an error',status:'open',priority:'urgent',category:'problem',assignee:null,escalation:0,opened_at:ago(6),first_response_at:null,needs_reply_since:ago(6),project_id:null,
  messages:[{id:1,text:'Our checkout page shows an error since this morning.',from_admin:false,at:ago(6)},{id:2,text:'Customers cannot pay.',from_admin:false,at:ago(5)}],unread:2,history:[{at:ago(6),kind:'opened',actor_name:'Acme Bakery',detail:{}}]},
 {id:22,client_id:'c2',subject:'Can I change my plan?',status:'new',priority:'normal',category:'billing',assignee:'s2',escalation:1,opened_at:ago(3),needs_reply_since:ago(3),project_id:null,
  messages:[{id:3,text:'Can I change my plan?',from_admin:false,at:ago(3)}],unread:0,history:[{at:ago(3),kind:'opened',actor_name:'Gold Coast Tours',detail:{}}]},
 {id:23,client_id:'c1',subject:'Logo looks blurry',status:'waiting_client',priority:'low',category:'website',assignee:'u1',escalation:0,opened_at:ago(50),first_response_at:ago(49),needs_reply_since:null,project_id:1,
  messages:[{id:4,text:'Logo looks blurry on phones',from_admin:false,at:ago(50)},{id:5,text:'Can you send the original file?',from_admin:true,at:ago(49)}],unread:0,history:[]},
 {id:18,client_id:'c2',subject:'Earlier support conversation',status:'resolved',priority:'normal',category:'question',assignee:null,escalation:0,opened_at:ago(500),first_response_at:ago(499),needs_reply_since:null,resolved_at:ago(400),resolution:'Answered before Helpdesk started.',
  messages:[{id:6,text:'Hello',from_admin:false,at:ago(500)},{id:7,text:'Hi! How can we help?',from_admin:true,at:ago(499)}],unread:0,history:[{at:ago(500),kind:'opened',actor_name:null,detail:{earlier_conversation:true}}]}];
var nid=30, mid=100; function ok(v){return Promise.resolve({data:v,error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
function get(id){return T.filter(function(t){return t.id===id})[0]}
function log(t,kind,detail,note){t.history.push({at:new Date().toISOString(),kind:kind,detail:detail||{},note:note||null,actor_name:people[ME]})}
function active(t){return ['new','open','waiting_client'].indexOf(t.status)>=0}
function dueAt(t){return t.needs_reply_since?new Date(new Date(t.needs_reply_since).getTime()+SLA[t.priority]*3600000).toISOString():null}
function over(t){return (t.status==='new'||t.status==='open')&&t.needs_reply_since&&new Date(dueAt(t))<new Date()}
function row(t){return {id:t.id,subject:t.subject,client_id:t.client_id,client:people[t.client_id],status:t.status,priority:t.priority,category:t.category,assignee:t.assignee,assignee_name:people[t.assignee]||null,escalation:t.escalation,
  opened_at:t.opened_at,needs_reply_since:t.needs_reply_since,due_at:dueAt(t),overdue:!!over(t),last_at:t.messages.length?t.messages[t.messages.length-1].at:null,unread:t.unread,resolved_at:t.resolved_at||null}}
var F={
 hd_agent:function(){ return ok(!NONE); },
 hd_list:function(a){ if(window.__HDERR) return err('Could not find the function public.hd_list(q, view_) in the schema cache');
   var v=a.view_||'inbox', q=(a.q||'').toLowerCase();
   var L=T.filter(function(t){ return (v==='inbox'?active(t):v==='mine'?active(t)&&t.assignee===ME:v==='unassigned'?active(t)&&!t.assignee:v==='overdue'?over(t):v==='escalated'?active(t)&&t.escalation>0:v==='done'?!active(t):true)
     && (!q||t.subject.toLowerCase().indexOf(q)>=0||people[t.client_id].toLowerCase().indexOf(q)>=0||String(t.id)===q); });
   L.sort(function(x,y){return (over(y)?1:0)-(over(x)?1:0)||y.escalation-x.escalation||y.id-x.id});
   var A=T.filter(active);
   return ok({tickets:L.map(row),counts:{inbox:A.length,mine:A.filter(function(t){return t.assignee===ME}).length,unassigned:A.filter(function(t){return !t.assignee}).length,overdue:T.filter(over).length,escalated:A.filter(function(t){return t.escalation>0}).length},can_reply:canReply,can_manage:canManage}); },
 hd_stats:function(){ return ok({days:30,opened:4,resolved:1,active:T.filter(active).length,waiting_client:T.filter(function(t){return t.status==='waiting_client'}).length,overdue:T.filter(over).length,first_response_hours:1.5,first_response_on_time:3,first_response_count:4,by_category:{}}); },
 hd_get:function(a){ var t=get(a.tid); var r=row(t); return ok(Object.assign(r,{client_email:t.client_id+'@example.com',project_id:t.project_id||null,project_name:t.project_id?'Bakery website':null,first_response_at:t.first_response_at||null,closed_at:t.closed_at||null,resolution:t.resolution||null,sla_hours:SLA[t.priority],
   can_reply:canReply,can_manage:canManage,me:ME,messages:t.messages.slice(),history:t.history.slice().reverse(),other_tickets:T.filter(function(o){return o.client_id===t.client_id&&o.id!==t.id}).map(function(o){return{id:o.id,subject:o.subject,status:o.status}}),
   projects:t.client_id==='c1'?[{id:1,name:'Bakery website'}]:[],agents:canManage?[{id:'s1',name:'Ama Mensah'},{id:'s2',name:'Kofi Boateng'},{id:'u1',name:'Mensah Augustus'}]:[{id:ME,name:people[ME]}]})); },
 hd_seen:function(a){ get(a.tid).unread=0; return ok(1); },
 hd_reply:function(a){ var t=get(a.tid); t.messages.push({id:++mid,text:a.text_,from_admin:true,at:new Date().toISOString()}); t.first_response_at=t.first_response_at||new Date().toISOString(); t.needs_reply_since=null; if(t.status==='new') t.status='open'; log(t,'reply');
   if(a.then_) return F.hd_status({tid:a.tid,status_:a.then_,note_:a.then_==='resolved'?a.text_:null}); return ok(mid); },
 hd_status:function(a){ var t=get(a.tid), from=t.status; t.status=a.status_; if(a.status_==='resolved'){t.resolution=a.note_;t.resolved_at=new Date().toISOString();}
   log(t,a.status_==='resolved'?'resolved':a.status_==='closed'?'closed':(from==='resolved'||from==='closed')?'reopened':'status',{from:from,to:a.status_},a.status_==='resolved'?a.note_:null); return ok(a.status_); },
 hd_assign:function(a){ var t=get(a.tid), from=people[t.assignee]; t.assignee=a.person; log(t,'assigned',{from:from,to:people[a.person]}); return ok(a.person); },
 hd_triage:function(a){ var t=get(a.tid); if(a.priority_!==t.priority) log(t,'priority',{from:t.priority,to:a.priority_}); if(a.category_!==t.category) log(t,'category',{from:t.category,to:a.category_});
   t.priority=a.priority_; t.category=a.category_; t.project_id=a.project_; return ok(true); },
 hd_escalate:function(a){ var t=get(a.tid); t.escalation++; if(t.priority==='low'||t.priority==='normal') t.priority='high'; log(t,'escalated',{level:t.escalation},a.reason_); return ok(t.escalation); },
 hd_note:function(a){ log(get(a.tid),'note',null,a.note_); return ok(1); },
 hd_clients:function(){ return ok([{id:'c1',name:'Acme Bakery'},{id:'c2',name:'Gold Coast Tours'}]); },
 hd_open:function(a){ var t={id:++nid,client_id:a.client_,subject:a.subject_,status:'open',priority:a.priority_,category:a.category_,assignee:null,escalation:0,opened_at:new Date().toISOString(),needs_reply_since:new Date().toISOString(),messages:[],unread:0,history:[]};
   T.push(t); log(t,'opened',{by_staff:true},a.details_); return ok(t.id); }
};
window.supabase.createClient=function(){
 var c=orig.apply(this,arguments), orpc=c.rpc.bind(c), ofrom=c.from.bind(c); window.__RPC=window.__RPC||[];
 if(staff){ c.auth.getUser=function(){return Promise.resolve({data:{user:{id:'s1',email:'ama@lytmoz.com'}}})}; c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:'s1'}}}})}; }
 c.from=function(t){ if(t==='profiles'&&staff) return qq([{id:'s1',name:'Ama Mensah',role:'staff',email:'ama@lytmoz.com'}]); return ofrom(t); };
 c.rpc=function(n,a){ window.__RPC.push([n,a]); if(F[n]) return F[n](a||{}); if(staff&&n==='my_org_role') return ok('staff'); return orpc(n,a); };
 return c;
};
})();
